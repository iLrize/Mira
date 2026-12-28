import Foundation
import MiraDomain
import MiraUI
import UserNotifications

public nonisolated struct StaminaNotificationPlan: Sendable, Equatable {
    public let identifier: String
    public let game: GameID
    public let roleUID: String
    public let fireDate: Date
    public let title: String
    public let body: String
}

/// 体力满额本地通知调度器：基于 `UNCalendarNotificationTrigger`，每次快照刷新后按固定 ID 覆写或取消待发通知。
public nonisolated enum StaminaNotificationScheduler {
    private static let minimumLeadSeconds: TimeInterval = 30

    public static func computePlan(
        for snapshot: GameNoteSnapshot,
        leadOption: StaminaNotificationLeadOption,
        now: Date = Date()
    ) -> StaminaNotificationPlan? {
        guard !snapshot.isFull(at: now) else {
            return nil
        }

        let fullDate = snapshot.fullRecoveryDate
        guard fullDate.timeIntervalSince(now) > minimumLeadSeconds else {
            return nil
        }

        let requestedLeadSeconds = TimeInterval(leadOption.rawValue * 60)
        let candidateDate = fullDate.addingTimeInterval(-requestedLeadSeconds)
        let effectiveFireDate: Date
        let actualLeadMinutes: Int

        if requestedLeadSeconds > 0 && candidateDate.timeIntervalSince(now) > minimumLeadSeconds {
            effectiveFireDate = candidateDate
            actualLeadMinutes = leadOption.rawValue
        } else {
            effectiveFireDate = fullDate
            actualLeadMinutes = 0
        }

        let gameName = DomainDisplayFormatter.gameName(snapshot.game)
        let resourceName = DomainDisplayFormatter.notePrimaryResourceName(for: snapshot.game)
        let roleName = snapshot.roleNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasOwner = !roleName.isEmpty && roleName != snapshot.roleUID

        let title: String
        let body: String
        if actualLeadMinutes > 0 {
            let hours = actualLeadMinutes / 60
            title = String(localized: .staminaAlertTitleUpcoming(gameName, resourceName))
            body =
                hasOwner
                ? String(
                    localized: .staminaAlertBodyUpcomingOwner(roleName, resourceName, hours, snapshot.maxPrimaryValue))
                : String(localized: .staminaAlertBodyUpcoming(resourceName, hours, snapshot.maxPrimaryValue))
        } else {
            title = String(localized: .staminaAlertTitleFull(gameName, resourceName))
            body =
                hasOwner
                ? String(localized: .staminaAlertBodyFullOwner(roleName, resourceName, snapshot.maxPrimaryValue))
                : String(localized: .staminaAlertBodyFull(resourceName, snapshot.maxPrimaryValue))
        }

        return StaminaNotificationPlan(
            identifier: StaminaNotificationConstants.identifier(for: snapshot.game, uid: snapshot.roleUID),
            game: snapshot.game,
            roleUID: snapshot.roleUID,
            fireDate: effectiveFireDate,
            title: title,
            body: body
        )
    }

    public static func syncAll(
        snapshots: [GameNoteSnapshot],
        visibleRoleKeys: Set<String>,
        preferencesStore: any AppPreferencesStoring,
        now: Date = Date()
    ) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let existingIDs =
            pending
            .map(\.identifier)
            .filter { $0.hasPrefix(StaminaNotificationConstants.identifierPrefix) }

        guard preferencesStore.isStaminaAlertEnabled() else {
            if !existingIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: existingIDs)
            }
            return
        }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            if !existingIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: existingIDs)
            }
            return
        }

        let leadOption = preferencesStore.staminaAlertLeadOption()
        var scheduledIDs: Set<String> = []

        for snapshot in snapshots {
            let key = GameNoteSnapshot.cacheKey(game: snapshot.game, uid: snapshot.roleUID)
            guard visibleRoleKeys.contains(key),
                let plan = computePlan(for: snapshot, leadOption: leadOption, now: now)
            else {
                continue
            }
            scheduledIDs.insert(plan.identifier)
            await enqueue(plan: plan, center: center)
        }

        let staleIDs = existingIDs.filter { !scheduledIDs.contains($0) }
        if !staleIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
        }
    }

    public static func syncSingle(
        _ snapshot: GameNoteSnapshot,
        preferencesStore: any AppPreferencesStoring,
        now: Date = Date()
    ) async {
        let center = UNUserNotificationCenter.current()
        let identifier = StaminaNotificationConstants.identifier(for: snapshot.game, uid: snapshot.roleUID)
        let roleKey = GameNoteSnapshot.cacheKey(game: snapshot.game, uid: snapshot.roleUID)
        let hiddenKeys = preferencesStore.noteDisplayPolicy().hiddenRoleKeys

        guard preferencesStore.isStaminaAlertEnabled(), !hiddenKeys.contains(roleKey) else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        let leadOption = preferencesStore.staminaAlertLeadOption()
        guard let plan = computePlan(for: snapshot, leadOption: leadOption, now: now) else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        await enqueue(plan: plan, center: center)
    }

    private static func enqueue(plan: StaminaNotificationPlan, center: UNUserNotificationCenter) async {
        let content = UNMutableNotificationContent()
        content.title = plan.title
        content.body = plan.body
        content.sound = .default
        content.categoryIdentifier = StaminaNotificationConstants.categoryID
        content.userInfo = [
            StaminaNotificationConstants.targetGameKey: plan.game.rawValue,
            StaminaNotificationConstants.targetUIDKey: plan.roleUID,
        ]

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: plan.fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
            MiraLog.notes.info(
                "Scheduled stamina alert game=\(plan.game.rawValue, privacy: .public) fireAt=\(plan.fireDate.ISO8601Format(), privacy: .public)"
            )
        } catch {
            MiraLog.notes.error(
                "Failed to schedule stamina alert: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
