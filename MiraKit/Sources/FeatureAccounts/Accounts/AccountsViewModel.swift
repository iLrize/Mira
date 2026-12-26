import Foundation
import MiraDomain
import MiraUI
import Observation

/// 账号、角色与设备模板管理 ViewModel，全部读写经 `AccountService` 收口。
@MainActor
@Observable
public final class AccountsViewModel {
    public var sessions: [AccountSession] = []
    public var rolesByAccount: [UUID: [GameRole]] = [:]
    public var templates: [DeviceTemplate] = []
    public var configVersion = ""
    public var isLoading = false
    public var errorPresentation: ErrorPresentation?

    private let accountService: AccountService
    private let configProvider: any ProtocolConfigProviding

    public init(
        accountService: AccountService,
        configProvider: any ProtocolConfigProviding
    ) {
        self.accountService = accountService
        self.configProvider = configProvider
    }

    public func applyWorkspaceSnapshot(sessions: [AccountSession], roles: [GameRole]) async {
        self.sessions = sessions
        self.rolesByAccount = Dictionary(grouping: roles, by: \.accountID)
        configVersion = await configProvider.configVersion
        do {
            templates = try await accountService.ensurePresetTemplates()
            errorPresentation = nil
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func reload() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let snapshot = try await accountService.loadSnapshot()
            sessions = snapshot.sessions
            rolesByAccount = snapshot.rolesByAccount
            templates = snapshot.templates
            configVersion = await configProvider.configVersion
            errorPresentation = nil
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func refreshRoles(for accountID: UUID) async {
        do {
            rolesByAccount[accountID] = try await accountService.refreshRoles(for: accountID)
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func updateAlias(_ alias: String?, for accountID: UUID) async {
        do {
            let updated = try await accountService.updateCustomAlias(alias, for: accountID)
            if let index = sessions.firstIndex(where: { $0.id == accountID }) {
                sessions[index] = updated
            }
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func applyTemplate(_ template: DeviceTemplate, to accountID: UUID) async {
        do {
            let updated = try await accountService.applyTemplate(template, to: accountID)
            if let index = sessions.firstIndex(where: { $0.id == accountID }) {
                sessions[index] = updated
            }
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func reissueFingerprint(for accountID: UUID) async {
        do {
            let updated = try await accountService.reissueFingerprint(for: accountID)
            if let index = sessions.firstIndex(where: { $0.id == accountID }) {
                sessions[index] = updated
            }
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func saveCustomTemplate(_ template: DeviceTemplate) async {
        do {
            templates = try await accountService.saveCustomTemplate(template)
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func deleteCustomTemplate(id: UUID) async {
        do {
            templates = try await accountService.deleteCustomTemplate(id: id)
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func removeAccount(id: UUID) async {
        do {
            try await accountService.removeAccount(id: id)
            await reload()
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }
}
