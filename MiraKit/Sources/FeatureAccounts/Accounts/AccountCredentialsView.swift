import Foundation
import MiraDomain
import MiraUI
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// 账号凭证查看页：默认掩码遮蔽，支持显隐与复制；整串网页 Cookie 复制不含 `stoken`。
public struct AccountCredentialsView: View {
    let session: AccountSession

    @State private var revealSecrets = false
    @State private var toastMessage: String?

    public init(session: AccountSession) {
        self.session = session
    }

    private var composedWebCookie: String? {
        AccountService.exportWebCookie(for: session)
    }

    public var body: some View {
        Form {
            Section {
                Toggle(.accountCredentialsReveal, isOn: $revealSecrets)

                LabeledContent(String(localized: .accountCredentialsLoginAccount), value: session.displayName)
                copyableRow(title: "aid", value: session.aid, isSecret: false)
                copyableRow(title: "mid", value: session.mid, isSecret: false)

                if let stoken = session.stoken, !stoken.isEmpty {
                    copyableRow(title: "stoken", value: stoken, isSecret: true)
                }
                if let ltoken = session.ltokenV2, !ltoken.isEmpty {
                    copyableRow(title: "ltoken_v2", value: ltoken, isSecret: true)
                }
                if let cookieToken = session.cookieTokenV2, !cookieToken.isEmpty {
                    copyableRow(title: "cookie_token_v2", value: cookieToken, isSecret: true)
                }

                if let composedWebCookie {
                    Button {
                        copyValue(composedWebCookie, label: String(localized: .accountCredentialsWebCookie))
                    } label: {
                        HStack {
                            Text(.accountCredentialsCopyWebCookie)
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text(.accountCredentialsSectionHeader)
            } footer: {
                Text(.accountCredentialsSectionFooter)
            }
        }
        .miraToast(message: $toastMessage)
        .navigationTitle(.accountCredentialsTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func copyableRow(title: String, value: String, isSecret: Bool) -> some View {
        let displayValue = (isSecret && !revealSecrets) ? masked(value) : value
        return Button {
            copyValue(value, label: title)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(displayValue.isEmpty ? "—" : displayValue)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
                    .lineLimit(revealSecrets || !isSecret ? 3 : 1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func masked(_ raw: String) -> String {
        guard raw.count > 10 else {
            return String(repeating: "•", count: max(4, raw.count))
        }
        return "\(raw.prefix(4))••••••••\(raw.suffix(4))"
    }

    private func copyValue(_ value: String, label: String) {
        #if canImport(UIKit)
            UIPasteboard.general.string = value
        #endif
        toastMessage = String(localized: .accountCopiedItem(label))
    }
}
