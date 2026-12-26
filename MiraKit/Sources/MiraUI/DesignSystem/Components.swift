import MiraDomain
import SwiftUI

/// 实色正文卡片容器（正文内容不使用 `.glassEffect()`）。
public struct SurfaceCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = MiraSpacing.medium, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MiraSurface.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(MiraSurface.hairline, lineWidth: 1)
            )
    }
}

public nonisolated enum StatusBadgeTone: Sendable {
    case neutral
    case success
    case warning
    case error
    case accent

    var tintColor: Color {
        switch self {
        case .neutral: .secondary
        case .success: MiraSemanticColor.success
        case .warning: MiraSemanticColor.warning
        case .error: MiraSemanticColor.error
        case .accent: MiraSemanticColor.accent
        }
    }
}

public struct StatusBadge: View {
    private let title: String
    private let systemImage: String?
    private let tone: StatusBadgeTone

    public init(_ title: String, systemImage: String? = nil, tone: StatusBadgeTone = .neutral) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(title)
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(tone.tintColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(tone.tintColor.opacity(0.12))
        )
    }
}

/// 悬浮状态条，使用 `GlassEffectContainer` + `.glassEffect()`。
public struct FloatingStatusBanner<Accessory: View>: View {
    private let text: String
    private let systemImage: String
    private let accessory: Accessory

    public init(
        text: String,
        systemImage: String,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.text = text
        self.systemImage = systemImage
        self.accessory = accessory()
    }

    public var body: some View {
        GlassEffectContainer {
            HStack(spacing: MiraSpacing.xSmall) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MiraSemanticColor.accent)
                Text(text)
                    .font(.subheadline)
                    .lineLimit(2)
                Spacer(minLength: MiraSpacing.xSmall)
                accessory
            }
            .padding(.horizontal, MiraSpacing.medium)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

/// 底部非交互浮动提示胶囊，不改变列表布局流。
private struct MiraToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MiraSemanticColor.success)
                        Text(message)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.regularMaterial)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(MiraSurface.hairline, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.12), radius: 10, y: 4)
                    .padding(.horizontal, MiraSpacing.medium)
                    .padding(.bottom, MiraSpacing.large)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .animation(.snappy(duration: 0.22), value: message)
            .task(id: message) {
                guard let current = message else { return }
                try? await Task.sleep(for: .milliseconds(1_800))
                if !Task.isCancelled && message == current {
                    message = nil
                }
            }
    }
}

/// 主 Tab 紧凑左对齐导航标题（保留单行高度与系统返回语义）。
private struct MiraCompactTabTitleModifier: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        #if os(iOS)
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.primary)
                            .fixedSize()
                    }
                    .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 1)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        #else
            content.navigationTitle(title)
        #endif
    }
}

extension View {
    public func miraToast(message: Binding<String?>) -> some View {
        modifier(MiraToastModifier(message: message))
    }

    public func miraCompactTabTitle(_ title: String) -> some View {
        modifier(MiraCompactTabTitleModifier(title: title))
    }
}
