import Foundation

/// 解析手动导入的 JSON、分号 Cookie 串或逐行键值文本。
public nonisolated enum CredentialTextParser {
    public static func parseKeyValuePairs(from raw: String) -> [String: String] {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = stripSurroundingQuotes(cleaned)

        if cleaned.hasPrefix("{"),
            let data = cleaned.data(using: .utf8),
            let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            var out: [String: String] = [:]
            for (key, value) in dict {
                let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
                let v = stripSurroundingQuotes(
                    String(describing: value).trimmingCharacters(in: .whitespacesAndNewlines))
                if !k.isEmpty && !v.isEmpty {
                    out[k] = v
                }
            }
            return out
        }

        // 剥离从浏览器开发者工具或 curl 复制时常带的 `Cookie:` / `cookie:` 头前缀。
        if cleaned.lowercased().hasPrefix("cookie:") {
            cleaned = String(cleaned.dropFirst("cookie:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            cleaned = stripSurroundingQuotes(cleaned)
        }

        var result: [String: String] = [:]
        let separators = CharacterSet(charactersIn: ";\r\n")
        for segment in cleaned.components(separatedBy: separators) {
            let parts = segment.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else {
                continue
            }
            let key = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = stripSurroundingQuotes(
                String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if !key.isEmpty && !value.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    private static func stripSurroundingQuotes(_ text: String) -> String {
        guard text.count >= 2 else { return text }
        if (text.hasPrefix("\"") && text.hasSuffix("\"")) || (text.hasPrefix("'") && text.hasSuffix("'")) {
            return String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }
}
