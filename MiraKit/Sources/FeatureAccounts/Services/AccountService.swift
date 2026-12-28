import Foundation
import MiraDomain
import MiraNetwork

public nonisolated struct ExtFieldDescriptor: Sendable, Identifiable, Hashable {
    public var id: String { key }
    public let key: String
    public let defaultValue: String
    public let expectsInteger: Bool

    public init(key: String, defaultValue: String, expectsInteger: Bool) {
        self.key = key
        self.defaultValue = defaultValue
        self.expectsInteger = expectsInteger
    }
}

public nonisolated struct AccountsSnapshot: Sendable {
    public let sessions: [AccountSession]
    public let rolesByAccount: [UUID: [GameRole]]
    public let templates: [DeviceTemplate]
}

/// 账号落地、凭证换票、角色同步与设备模板管理的统一服务。
public final class AccountService: Sendable {
    private let sessionStore: any SessionStoring
    private let templateStore: any DeviceTemplateStoring
    private let roleStore: any RoleCacheStoring
    private let checkinLogStore: any CheckinLogStoring
    private let gachaLinker: any GachaProfileLinking
    private let bindingService: any BindingServing
    private let deviceFPService: DeviceFPService?
    private let refreshCoordinator: SessionRefreshCoordinator?
    private let noteSnapshotCache: (any NoteSnapshotCaching)?

    public init(
        sessionStore: any SessionStoring,
        templateStore: any DeviceTemplateStoring,
        roleStore: any RoleCacheStoring,
        checkinLogStore: any CheckinLogStoring,
        gachaLinker: any GachaProfileLinking,
        bindingService: any BindingServing,
        deviceFPService: DeviceFPService?,
        refreshCoordinator: SessionRefreshCoordinator?,
        noteSnapshotCache: (any NoteSnapshotCaching)? = nil
    ) {
        self.sessionStore = sessionStore
        self.templateStore = templateStore
        self.roleStore = roleStore
        self.checkinLogStore = checkinLogStore
        self.gachaLinker = gachaLinker
        self.bindingService = bindingService
        self.deviceFPService = deviceFPService
        self.refreshCoordinator = refreshCoordinator
        self.noteSnapshotCache = noteSnapshotCache
    }

    /// 按 `(region, aid)` 去重落盘并原地升级。
    @discardableResult
    public func completeLogin(_ credentials: AuthenticatedCredentials) async throws -> AccountSession {
        let existing = try await sessionStore.session(region: credentials.regionContext.region, aid: credentials.aid)

        // 优先保留既有或刚过二验的设备态，防止更换 device_id 触发风控。
        var deviceState: AccountDeviceState
        if let used = credentials.usedDeviceState {
            deviceState = used
        } else if let existing {
            deviceState = existing.deviceState
        } else {
            let templates = try await ensurePresetTemplates()
            let defaultTemplate = templates.first { $0.platform == .ios } ?? DeviceTemplatePresets.defaultIOS
            deviceState = DeviceTemplatePresets.makeInitialDeviceState(from: defaultTemplate)
        }

        if let deviceFPService {
            let boundTemplate = try? await templateStore.template(id: deviceState.templateID)
            deviceState = try await deviceFPService.ensureFingerprint(
                for: deviceState,
                region: credentials.regionContext.region,
                overrides: boundTemplate?.extFieldsOverrides ?? [:]
            )
        }

        let now = Date()
        let nextSortOrder: Int
        if let existing {
            nextSortOrder = existing.sortOrder
        } else {
            nextSortOrder = (try? await sessionStore.allSessions().count) ?? 0
        }

        // 保持 credentialTier 与 stoken 强一致：走网页重登降级为 webCookieOnly 时清空已失效的旧 stoken；
        // 凭新 stoken 重登/升级且未附带新网页 Cookie 时不沿用可能已过期的旧 Cookie，迫使下方立即换取新票。
        let resolvedSToken: String? =
            credentials.credentialTier == .fullSToken
            ? (credentials.stoken ?? existing?.stoken)
            : nil
        let isFreshSTokenWithoutWebCookie =
            credentials.credentialTier == .fullSToken
            && credentials.cookieTokenV2 == nil
            && credentials.ltokenV2 == nil
            && refreshCoordinator != nil
        let resolvedLtoken: String? = isFreshSTokenWithoutWebCookie ? nil : (credentials.ltokenV2 ?? existing?.ltokenV2)
        let resolvedCookieToken: String? =
            isFreshSTokenWithoutWebCookie ? nil : (credentials.cookieTokenV2 ?? existing?.cookieTokenV2)

        var session = AccountSession(
            id: existing?.id ?? UUID(),
            regionContext: credentials.regionContext,
            aid: credentials.aid,
            mid: credentials.mid,
            displayName: credentials.displayName.isEmpty
                ? (existing?.displayName ?? credentials.aid)
                : credentials.displayName,
            customAlias: existing?.customAlias,
            credentialTier: credentials.credentialTier,
            stoken: resolvedSToken,
            ltokenV2: resolvedLtoken,
            cookieTokenV2: resolvedCookieToken,
            cookieTokenUpdatedAt: credentials.cookieTokenV2 != nil
                ? now
                : (isFreshSTokenWithoutWebCookie ? nil : existing?.cookieTokenUpdatedAt),
            ltokenUpdatedAt: credentials.ltokenV2 != nil
                ? now
                : (isFreshSTokenWithoutWebCookie ? nil : existing?.ltokenUpdatedAt),
            deviceState: deviceState,
            sortOrder: nextSortOrder,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now
        )
        try await sessionStore.upsert(session)

        // 具备 fullSToken 但尚未拿到网页态 Cookie 时立即换票，使签到与战绩立即可用。
        if session.credentialTier == .fullSToken,
            (session.cookieTokenV2 ?? "").isEmpty || (session.ltokenV2 ?? "").isEmpty,
            let refreshCoordinator
        {
            session = try await refreshCoordinator.refreshWebTokens(for: session.id)
        }

        // 同步角色并自动重关联本地已有的同 UID 抽卡档案。
        do {
            let roles = try await bindingService.fetchRoles(accountID: session.id)
            try await roleStore.replaceRoles(accountID: session.id, roles: roles)
            try await gachaLinker.relinkAccount(accountID: session.id, roles: roles)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            MiraLog.auth.notice(
                "Initial role sync skipped after login: \(error.localizedDescription, privacy: .public)"
            )
        }

        MiraLog.auth.info(
            "Saved account=\(MiraLog.shortID(session.id), privacy: .public) region=\(session.region.rawValue, privacy: .public) tier=\(session.credentialTier.rawValue, privacy: .public)"
        )
        return session
    }

    /// 移除账号并清理会话/角色/签到日志；保留抽卡历史（仅置空 `gacha_profiles.account_id`）。
    public func removeAccount(id: UUID) async throws {
        try await sessionStore.deleteSession(id: id)
        try await roleStore.deleteRoles(accountID: id)
        try await checkinLogStore.deleteLogs(accountID: id)
        try await gachaLinker.detachAccount(accountID: id)
        noteSnapshotCache?.removeSnapshots(forAccountID: id)
        MiraLog.auth.info("Removed account=\(MiraLog.shortID(id), privacy: .public) while preserving gacha history")
    }

    public func updateCustomAlias(_ alias: String?, for accountID: UUID) async throws -> AccountSession {
        guard var session = try await sessionStore.session(id: accountID) else {
            throw MiraError.sessionExpired(accountID: accountID)
        }
        let trimmed = alias?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        session.customAlias = trimmed.isEmpty ? nil : trimmed
        session.updatedAt = Date()
        try await sessionStore.upsert(session)
        return session
    }

    public func applyTemplate(_ template: DeviceTemplate, to accountID: UUID) async throws -> AccountSession {
        guard var session = try await sessionStore.session(id: accountID) else {
            throw MiraError.sessionExpired(accountID: accountID)
        }
        let fresh = DeviceTemplatePresets.makeInitialDeviceState(from: template)
        let issued: AccountDeviceState
        if let deviceFPService {
            issued = try await deviceFPService.ensureFingerprint(
                for: fresh,
                region: session.region,
                overrides: template.extFieldsOverrides,
                forceRefresh: true
            )
        } else {
            issued = fresh
        }
        session.deviceState = issued
        session.updatedAt = Date()
        try await sessionStore.upsert(session)
        return session
    }

    /// 保持 `device_id` 与机型不变，强制重新签发 13 位 `device_fp`。
    public func reissueFingerprint(for accountID: UUID) async throws -> AccountSession {
        guard var session = try await sessionStore.session(id: accountID) else {
            throw MiraError.sessionExpired(accountID: accountID)
        }
        let template = try await templateStore.template(id: session.deviceState.templateID)
        let issued: AccountDeviceState
        if let deviceFPService {
            issued = try await deviceFPService.ensureFingerprint(
                for: session.deviceState,
                region: session.region,
                overrides: template?.extFieldsOverrides ?? [:],
                forceRefresh: true
            )
        } else {
            var localDemoState = session.deviceState
            localDemoState.fpUpdatedAt = Date()
            issued = localDemoState
        }
        session.deviceState = issued
        session.updatedAt = Date()
        try await sessionStore.upsert(session)
        return session
    }

    public func ensurePresetTemplates() async throws -> [DeviceTemplate] {
        var existing = try await templateStore.allTemplates()
        for preset in DeviceTemplatePresets.builtInPresets where !existing.contains(where: { $0.id == preset.id }) {
            try await templateStore.upsert(preset)
            existing.append(preset)
        }
        return existing
    }

    public func loadSnapshot() async throws -> AccountsSnapshot {
        let sessions = try await sessionStore.allSessions()
        let allRoles = try await roleStore.allRoles()
        let templates = try await ensurePresetTemplates()
        let grouped = Dictionary(grouping: allRoles, by: \.accountID)
        return AccountsSnapshot(sessions: sessions, rolesByAccount: grouped, templates: templates)
    }

    public func refreshRoles(for accountID: UUID) async throws -> [GameRole] {
        let roles = try await bindingService.fetchRoles(accountID: accountID)
        try await roleStore.replaceRoles(accountID: accountID, roles: roles)
        try await gachaLinker.relinkAccount(accountID: accountID, roles: roles)
        return roles
    }

    public func saveCustomTemplate(_ template: DeviceTemplate) async throws -> [DeviceTemplate] {
        try await templateStore.upsert(template)
        return try await templateStore.allTemplates()
    }

    public func deleteCustomTemplate(id: UUID) async throws -> [DeviceTemplate] {
        let current = try await templateStore.allTemplates()
        guard let target = current.first(where: { $0.id == id }), !target.isPreset else {
            return current
        }
        try await templateStore.deleteTemplate(id: id)
        return try await templateStore.allTemplates()
    }

    /// 组装网页 Cookie 字符串（不含 `stoken`）。
    public static func exportWebCookie(for session: AccountSession) -> String? {
        CookieBuilder.build(mode: .webCookie, session: session)
    }

    public static func defaultExtFieldDescriptors(
        for platform: DevicePlatform,
        deviceName: String,
        deviceModel: String,
        sysVersion: String
    ) -> [ExtFieldDescriptor] {
        DeviceFPExtFieldsBuilder.defaultFieldDescriptors(
            for: platform,
            deviceName: deviceName,
            deviceModel: deviceModel,
            sysVersion: sysVersion
        ).map {
            ExtFieldDescriptor(key: $0.key, defaultValue: $0.defaultValue, expectsInteger: $0.expectsInteger)
        }
    }

    public static func parseExtFieldsJSON(_ raw: String) throws -> [String: String] {
        try DeviceFPExtFieldsBuilder.parseExtFieldsJSON(raw)
    }
}
