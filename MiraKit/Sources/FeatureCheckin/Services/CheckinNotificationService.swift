import Foundation
import MiraDomain
import MiraUI
import UserNotifications

/// 每日签到原生本地通知投递器（`UNUserNotificationCenter`）。
public nonisolated enum CheckinNotificationService {
    public static let checkinResultCategoryID = CheckinNotificationConstants.categoryID

    public static func shouldDeliver(mode: CheckinNotificationMode, summary: CheckinBatchSummary) -> Bool {
        switch mode {
        case .off:
            false
        case .issuesOnly:
            summary.needsCaptchaCount > 0 || summary.failedCount > 0
        case .all:
            true
        }
    }

    public static func notificationTitle(for summary: CheckinBatchSummary) -> String {
        if summary.needsCaptchaCount > 0 {
            String(localized: .checkinNotifyTitleCaptcha)
        } else if summary.failedCount > 0 {
            String(localized: .checkinNotifyTitleFailed)
        } else {
            String(localized: .checkinNotifyTitleCompleted)
        }
    }

    public static func formatSummaryMessage(_ summary: CheckinBatchSummary) -> String {
        var parts: [String] = []
        if summary.succeededCount > 0 {
            parts.append(String(localized: .checkinSummarySucceeded(summary.succeededCount)))
        }
        if summary.alreadySignedCount > 0 {
            parts.append(String(localized: .checkinSummaryAlreadySigned(summary.alreadySignedCount)))
        }
        if summary.needsCaptchaCount > 0 {
            parts.append(String(localized: .checkinSummaryNeedsCaptcha(summary.needsCaptchaCount)))
        }
        if summary.failedCount > 0 {
            parts.append(String(localized: .checkinSummaryFailed(summary.failedCount)))
        }
        return parts.isEmpty
            ? String(localized: .checkinSummaryAllDone)
            : parts.joined(separator: " · ")
    }

    public static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            MiraLog.intents.error(
                "Failed to request notification authorization: \(error.localizedDescription, privacy: .public)"
            )
            return false
        }
    }

    public static func postCheckinResult(
        summary: CheckinBatchSummary,
        message: String,
        mode: CheckinNotificationMode
    ) async {
        guard shouldDeliver(mode: mode, summary: summary) else {
            MiraLog.intents.info(
                "Skipping native checkin notification due to preference mode=\(mode.rawValue, privacy: .public)"
            )
            return
        }

        await deliverNotification(
            title: notificationTitle(for: summary),
            body: message,
            identifierPrefix: "mira.checkin"
        )
    }

    public static func postEmptyAccountsNotice(message: String, mode: CheckinNotificationMode) async {
        guard mode != .off else {
            return
        }
        await deliverNotification(
            title: String(localized: .checkinNotifyTitleSkipped),
            body: message,
            identifierPrefix: "mira.checkin.empty"
        )
    }

    private static func deliverNotification(
        title: String,
        body: String,
        identifierPrefix: String
    ) async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()

        // 未授权时先申请 provisional 权限，避免后台快捷指令通知被静默丢弃。
        if settings.authorizationStatus == .notDetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound, .badge, .provisional])
                settings = await center.notificationSettings()
                MiraLog.intents.info(
                    "Requested provisional notification authorization in background status=\(settings.authorizationStatus.rawValue, privacy: .public)"
                )
            } catch {
                MiraLog.intents.error(
                    "Failed to request provisional notification authorization: \(error.localizedDescription, privacy: .public)"
                )
            }
        }

        guard
            settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
        else {
            MiraLog.intents.notice(
                "Skipping native checkin notification: authorization status=\(settings.authorizationStatus.rawValue, privacy: .public)"
            )
            return
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = checkinResultCategoryID
        content.userInfo = [
            CheckinNotificationConstants.targetTabKey: CheckinNotificationConstants.targetTabTodayValue
        ]

        let identifier = "\(identifierPrefix).\(UUID().uuidString)"
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil
        )
        do {
            try await center.add(request)
            MiraLog.intents.info(
                "Posted native checkin notification id=\(identifier, privacy: .public) status=\(settings.authorizationStatus.rawValue, privacy: .public)"
            )
        } catch {
            MiraLog.intents.error(
                "Failed to post native checkin notification: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
