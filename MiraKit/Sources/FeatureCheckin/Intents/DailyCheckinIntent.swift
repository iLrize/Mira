import AppIntents
import Foundation
import MiraDomain
import MiraUI

/// 注册至 `AppDependencyManager` 的依赖容器；后台 Intent 冷启动不走 SwiftUI 环境，需由此注入。
public nonisolated final class CheckinIntentDependencies: Sendable {
    public let queueRunner: CheckinQueueRunner
    public let preferencesStore: any AppPreferencesStoring
    /// 执行前失效进程内 Keychain 缓存，确保读取跨进程最新凭证。
    public let invalidateSessionCache: (@Sendable () async -> Void)?

    public init(
        queueRunner: CheckinQueueRunner,
        preferencesStore: any AppPreferencesStoring,
        invalidateSessionCache: (@Sendable () async -> Void)? = nil
    ) {
        self.queueRunner = queueRunner
        self.preferencesStore = preferencesStore
        self.invalidateSessionCache = invalidateSessionCache
    }
}

public struct FeatureCheckinIntentsPackage: AppIntentsPackage {}

/// 后台一键签到 Intent（10s 超时，遇极验直接记 `needs_captcha`）；不遵循 `ProvidesDialog`，改由应用原生通知汇报结果。
public struct DailyCheckinIntent: AppIntent {
    // AppIntents 元数据提取器要求编译期字面量键，对应词条同时注册于主 App Localizable.xcstrings。
    public static let title: LocalizedStringResource = "checkin.intent.title"
    public static let description = IntentDescription("checkin.intent.description")
    public static let openAppWhenRun = false

    @Parameter(
        title: "checkin.intent.return.summary.title",
        description: "checkin.intent.return.summary.description",
        default: false
    )
    public var returnSummary: Bool

    @Dependency
    private var dependencies: CheckinIntentDependencies

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        await dependencies.invalidateSessionCache?()
        let notificationMode = dependencies.preferencesStore.checkinNotificationMode()
        let items = try await dependencies.queueRunner.buildTargets()
        guard !items.isEmpty else {
            let emptyMessage = String(localized: .checkinIntentEmptyAccounts)
            await CheckinNotificationService.postEmptyAccountsNotice(
                message: emptyMessage,
                mode: notificationMode
            )
            return .result(value: returnSummary ? emptyMessage : nil)
        }

        let summary = try await dependencies.queueRunner.runBatch(
            targets: items.map(\.target),
            interactive: false,
            timeoutSeconds: 10,
            skipLocallySignedToday: true
        )
        let message = CheckinNotificationService.formatSummaryMessage(summary)

        await CheckinNotificationService.postCheckinResult(
            summary: summary,
            message: message,
            mode: notificationMode
        )

        MiraLog.intents.info(
            "DailyCheckinIntent finished ok=\(summary.succeededCount, privacy: .public) already=\(summary.alreadySignedCount, privacy: .public) captcha=\(summary.needsCaptchaCount, privacy: .public) failed=\(summary.failedCount, privacy: .public) returnSummary=\(returnSummary, privacy: .public)"
        )
        return .result(value: returnSummary ? message : nil)
    }
}
