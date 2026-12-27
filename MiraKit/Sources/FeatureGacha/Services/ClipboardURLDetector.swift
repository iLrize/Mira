import Foundation
import MiraDomain

/// 抽卡链接解析器；仅在用户主动触发时读取剪贴板，避免无故弹出系统剪贴板提示。
public nonisolated enum ClipboardURLDetector {
    public static func parse(rawText: String) -> GachaAuthKey? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = extractFirstURL(from: trimmed),
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let host = components.host?.lowercased(),
            host.contains("public-operation-") || host.contains("hk4e-api") || host.contains("webstatic")
                || host.contains("mihoyo.com") || host.contains("hoyoverse.com")
        else {
            return nil
        }

        let queryMap = Dictionary(
            (components.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let value = item.value, !value.isEmpty else {
                    return nil
                }
                return (item.name, value)
            },
            uniquingKeysWith: { _, latest in latest }
        )

        guard let authKey = queryMap["authkey"], !authKey.isEmpty else {
            return nil
        }

        let gameBiz = queryMap["game_biz"] ?? inferGameBiz(fromHost: host)
        guard let gameBiz, let resolved = GameID.from(gameBiz: gameBiz) else {
            return nil
        }

        let regionCode = queryMap["region"] ?? ""
        let authKeyVer = queryMap["authkey_ver"].flatMap(Int.init) ?? 1
        let signType = queryMap["sign_type"].flatMap(Int.init) ?? 2
        let lang = queryMap["lang"] ?? MiHoYoAPILang.apiLang(for: resolved.region)

        return GachaAuthKey(
            game: resolved.game,
            region: resolved.region,
            gameBiz: gameBiz,
            regionCode: regionCode,
            authKey: authKey,
            authKeyVersion: authKeyVer,
            signType: signType,
            lang: lang
        )
    }

    private static func extractFirstURL(from text: String) -> URL? {
        if let direct = URL(string: text), direct.scheme?.hasPrefix("http") == true {
            return direct
        }
        for token in text.split(whereSeparator: \.isWhitespace) {
            if let candidate = URL(string: String(token)), candidate.scheme?.hasPrefix("http") == true {
                return candidate
            }
        }
        return nil
    }

    private static func inferGameBiz(fromHost host: String) -> String? {
        let isOS = host.contains("hoyoverse.com") || host.contains("-sg")
        let suffix = isOS ? "global" : "cn"
        if host.contains("hk4e") {
            return "hk4e_\(suffix)"
        }
        if host.contains("hkrpg") {
            return "hkrpg_\(suffix)"
        }
        if host.contains("nap") {
            return "nap_\(suffix)"
        }
        return nil
    }
}
