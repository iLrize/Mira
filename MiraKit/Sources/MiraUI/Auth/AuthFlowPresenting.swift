import MiraDomain
import SwiftUI

/// 插件化登录视图契约，产出 `AuthenticatedCredentials` 交由 `FeatureAccounts` 统一落盘。
@MainActor
public protocol AuthFlowPresenting: Sendable {
    var descriptor: AuthMethodDescriptor { get }
    var displayTitle: String { get }
    var subtitle: String { get }
    var systemImage: String { get }

    func makeView(
        region: AccountRegion,
        onAuthenticated: @escaping @Sendable (AuthenticatedCredentials) async throws -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) -> AnyView
}
