import CryptoKit
import Foundation
import MiraDomain

/// 米哈游三套 `DS` 签名算法实现（DS1 / 业务 DS2 / Porte 账号 DS2）。
/// 所有重载均支持注入固定 `timestamp` 与 `random`，确保离线单测可直接核验官方回归向量。
public enum DSSigner {
    private static let alphanumericCharset = Array(
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    )
    private static let lowercaseAlphaCharset = Array("abcdefghijklmnopqrstuvwxyz")

    /// 计算 DS1 签名：`salt=<salt>&t=<t>&r=<r>`，适用于 CN App 原生普通接口与 WebView `getDS`。
    public static func signDS1(
        salt: String,
        platform: DevicePlatform,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        random: String? = nil
    ) -> String {
        let r = random ?? generateDS1Random(platform: platform)
        let raw = "salt=\(salt)&t=\(timestamp)&r=\(r)"
        return "\(timestamp),\(r),\(md5Hex(raw))"
    }

    /// 计算业务 DS2 签名：`salt=<salt>&t=<t>&r=<r>&b=<body>&q=<query>`。
    /// 遵循 Android 原生库约定：`r` 取 `100_000...200_000`，命中 `100_000` 时固定替换为 `642_367`。
    public static func signDS2(
        salt: String,
        body: String,
        sortedQuery: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        random: String? = nil
    ) -> String {
        let r = random ?? generateDS2Random()
        let raw = "salt=\(salt)&t=\(timestamp)&r=\(r)&b=\(body)&q=\(sortedQuery)"
        return "\(timestamp),\(r),\(md5Hex(raw))"
    }

    /// 计算 Porte 账号域 DS2 签名：公式同 DS2，但 `r` 固定为 6 位随机字母数字。
    public static func signPorteDS2(
        salt: String,
        body: String,
        sortedQuery: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        random: String? = nil
    ) -> String {
        let r = random ?? randomString(from: alphanumericCharset, length: 6)
        let raw = "salt=\(salt)&t=\(timestamp)&r=\(r)&b=\(body)&q=\(sortedQuery)"
        return "\(timestamp),\(r),\(md5Hex(raw))"
    }

    /// 按 key 的 UTF-16 区分大小写字典序排序并以 `&` 拼接、不做 URL 编码，
    /// 保证 HTTP 实际 Query 与传入 DS2 `q` 字段的顺序 100% 一致。
    public static func canonicalQueryString(from items: [URLQueryItem]) -> String {
        guard !items.isEmpty else {
            return ""
        }
        let sorted = items.sorted { lhs, rhs in
            lhs.name.utf16.lexicographicallyPrecedes(rhs.name.utf16)
        }
        return sorted.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&")
    }

    public static func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func generateDS1Random(platform: DevicePlatform) -> String {
        let charset = platform == .android ? lowercaseAlphaCharset : alphanumericCharset
        return randomString(from: charset, length: 6)
    }

    private static func generateDS2Random() -> String {
        let value = Int.random(in: 100_000...200_000)
        return value == 100_000 ? "642367" : String(value)
    }

    private static func randomString(from charset: [Character], length: Int) -> String {
        var result = String()
        result.reserveCapacity(length)
        for _ in 0..<length {
            if let char = charset.randomElement() {
                result.append(char)
            }
        }
        return result
    }
}
