import Foundation
import MiraDomain

/// 按认证模式拼装显式 `Cookie` 头，避免 AppNative 混入网页 Cookie 覆盖 `stoken`。
public enum CookieBuilder {
    public static func build(mode: AuthMode, session: AccountSession?) -> String? {
        guard let session else {
            return nil
        }

        var pairs: [String] = []
        switch mode {
        case .anonymous:
            return nil

        case .porteSToken:
            if let stoken = session.stoken, !stoken.isEmpty {
                pairs.append("stoken=\(stoken)")
            }
            pairs.append("mid=\(session.mid)")
            if session.region == .os {
                pairs.append("stuid=\(session.aid)")
            }

        case .appSToken:
            pairs.append("stuid=\(session.aid)")
            if let stoken = session.stoken, !stoken.isEmpty {
                pairs.append("stoken=\(stoken)")
            }
            pairs.append("mid=\(session.mid)")

        case .webCookie:
            if let ltoken = session.ltokenV2, !ltoken.isEmpty {
                pairs.append("ltoken_v2=\(ltoken)")
                pairs.append("ltmid_v2=\(session.mid)")
                pairs.append("ltuid_v2=\(session.aid)")
            }
            if let cookieToken = session.cookieTokenV2, !cookieToken.isEmpty {
                pairs.append("cookie_token_v2=\(cookieToken)")
                pairs.append("account_mid_v2=\(session.mid)")
                pairs.append("account_id_v2=\(session.aid)")
            }

        case .cookieTokenOnly:
            if let cookieToken = session.cookieTokenV2, !cookieToken.isEmpty {
                pairs.append("cookie_token_v2=\(cookieToken)")
                pairs.append("account_mid_v2=\(session.mid)")
                pairs.append("account_id_v2=\(session.aid)")
            }

        case .ltokenOnly:
            if let ltoken = session.ltokenV2, !ltoken.isEmpty {
                pairs.append("ltoken_v2=\(ltoken)")
                pairs.append("ltmid_v2=\(session.mid)")
                pairs.append("ltuid_v2=\(session.aid)")
            }
        }

        return pairs.isEmpty ? nil : pairs.joined(separator: "; ")
    }
}
