import MiraDomain
import SwiftUI

#if os(iOS)
    import UIKit
#elseif os(macOS)
    import AppKit
#endif

public nonisolated enum MiraSpacing {
    public static let xSmall: CGFloat = 8
    public static let small: CGFloat = 12
    public static let medium: CGFloat = 16
    public static let large: CGFloat = 20
}

/// 语义表面层级（深色模式采用分级深灰而非纯黑）。
public nonisolated enum MiraSurface {
    public static var canvas: Color {
        #if os(iOS)
            Color(uiColor: .systemGroupedBackground)
        #else
            Color(nsColor: .windowBackgroundColor)
        #endif
    }

    public static var card: Color {
        #if os(iOS)
            Color(uiColor: .secondarySystemGroupedBackground)
        #else
            Color(nsColor: .controlBackgroundColor)
        #endif
    }

    public static var elevated: Color {
        #if os(iOS)
            Color(uiColor: .tertiarySystemGroupedBackground)
        #else
            Color(nsColor: .underPageBackgroundColor)
        #endif
    }

    public static var hairline: Color {
        Color.primary.opacity(0.08)
    }
}

/// 状态语义色与游戏主题色；显式 `nonisolated` 避免动态色闭包在 SwiftUI 后台渲染线程触发 `MainActor` 断言崩溃。
public nonisolated enum MiraSemanticColor {
    public static let success = adaptiveColor(lightHex: 0x1E9E63, darkHex: 0x34C77B)
    public static let warning = adaptiveColor(lightHex: 0xC88A1E, darkHex: 0xE6B34B)
    public static let error = adaptiveColor(lightHex: 0xD94B43, darkHex: 0xF06A61)
    public static let accent = Color.accentColor

    public static func gameAccent(for game: GameID) -> Color {
        switch game {
        case .honkai2:
            adaptiveColor(lightHex: 0xC94872, darkHex: 0xF07AA1)
        case .honkai3:
            adaptiveColor(lightHex: 0x1F7EC4, darkHex: 0x54B3F5)
        case .tearsOfThemis:
            adaptiveColor(lightHex: 0xB2465D, darkHex: 0xE0788D)
        case .genshin:
            adaptiveColor(lightHex: 0x9C7222, darkHex: 0xD6AE5C)
        case .starRail:
            adaptiveColor(lightHex: 0x4658B8, darkHex: 0x7E90F5)
        case .zzz:
            adaptiveColor(lightHex: 0x5C8A1A, darkHex: 0xA8D43A)
        case .petitPlanet:
            adaptiveColor(lightHex: 0x378F64, darkHex: 0x66C493)
        }
    }

    public static func adaptiveColor(lightHex: UInt32, darkHex: UInt32) -> Color {
        let light = rgbComponents(lightHex)
        let dark = rgbComponents(darkHex)
        #if os(iOS)
            return Color(
                uiColor: UIColor { traits in
                    let c = traits.userInterfaceStyle == .dark ? dark : light
                    return UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
                }
            )
        #elseif os(macOS)
            return Color(
                nsColor: NSColor(name: nil) { appearance in
                    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    let c = isDark ? dark : light
                    return NSColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
                }
            )
        #else
            return Color(red: light.r, green: light.g, blue: light.b)
        #endif
    }

    private static func rgbComponents(_ hex: UInt32) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return (r, g, b)
    }
}

public struct MonospacedMetricModifier: ViewModifier {
    public init() {}

    public func body(content: Content) -> some View {
        content.monospacedDigit()
    }
}

extension View {
    public func miraMonospacedMetric() -> some View {
        modifier(MonospacedMetricModifier())
    }
}
