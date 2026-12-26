import SwiftUI

#if os(iOS)
    import UIKit

    /// iOS 顶层模态呈现器：沿 `presentedViewController` 链叠加弹出避免抢占现有 `.sheet`，并在退场动画完成后回调以防连续弹窗撞上 `isBeingDismissed`。
    @MainActor
    public final class TopMostModalPresenter {
        private weak var presentedController: UIViewController?
        private var dismissDelegate: SheetDismissDelegate?

        public init() {}

        public enum DetentPreference: Sendable {
            case medium
            case mediumAndLarge
            case large
        }

        public func present<Content: View>(
            detents: DetentPreference = .mediumAndLarge,
            @ViewBuilder content: () -> Content,
            onInteractiveDismiss: @escaping @MainActor () -> Void
        ) {
            guard let hostVC = Self.findTopMostViewController() else {
                onInteractiveDismiss()
                return
            }

            let hosting = UIHostingController(rootView: content())
            hosting.modalPresentationStyle = .pageSheet

            if let sheet = hosting.sheetPresentationController {
                switch detents {
                case .medium:
                    sheet.detents = [.medium()]
                case .mediumAndLarge:
                    sheet.detents = [.medium(), .large()]
                case .large:
                    sheet.detents = [.large()]
                }
                sheet.prefersGrabberVisible = true
                let delegate = SheetDismissDelegate(onDismiss: onInteractiveDismiss)
                sheet.delegate = delegate
                self.dismissDelegate = delegate
            }

            self.presentedController = hosting
            hostVC.present(hosting, animated: true)
        }

        public func dismiss(completion: @escaping @MainActor () -> Void) {
            // 先清空代理，防止编程关闭与手势关闭重复回调。
            dismissDelegate?.disable()
            dismissDelegate = nil

            guard let controller = presentedController else {
                completion()
                return
            }
            presentedController = nil

            if controller.presentingViewController != nil && !controller.isBeingDismissed {
                controller.dismiss(animated: true) {
                    Task { @MainActor in
                        completion()
                    }
                }
            } else {
                completion()
            }
        }

        private static func findTopMostViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let activeScene =
                scenes.first { $0.activationState == .foregroundActive }
                ?? scenes.first { $0.activationState == .foregroundInactive }
                ?? scenes.first
            let keyWindow =
                activeScene?.windows.first(where: \.isKeyWindow)
                ?? activeScene?.windows.first
            guard var current = keyWindow?.rootViewController else {
                return nil
            }
            while let next = current.presentedViewController, !next.isBeingDismissed {
                current = next
            }
            return current
        }
    }

    private final class SheetDismissDelegate: NSObject, UISheetPresentationControllerDelegate {
        private var onDismiss: (@MainActor () -> Void)?

        init(onDismiss: @escaping @MainActor () -> Void) {
            self.onDismiss = onDismiss
        }

        func disable() {
            onDismiss = nil
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            let callback = onDismiss
            onDismiss = nil
            Task { @MainActor in
                callback?()
            }
        }
    }
#endif
