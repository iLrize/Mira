import Foundation
import MiraDomain

/// 按 `RequestProfile` 与区服装配公共请求头。
public enum HeaderBuilder {
    public static func build<DTO>(
        for endpoint: EndpointSpec<DTO>,
        session: AccountSession?,
        bundle: ProtocolVersionBundle,
        lifecycleID: String
    ) -> [String: String] {
        var headers: [String: String] = [:]

        if endpoint.method == .post {
            headers["Content-Type"] = "application/json"
        }

        let device = session?.deviceState
        let platform = device?.platform ?? .ios
        let deviceName = sanitizeASCII(device?.deviceName ?? "iPhone")
        let deviceModel = sanitizeASCII(device?.deviceModel ?? "iPhone17,1")
        let sysVersion = device?.sysVersion ?? "26.0"
        let channel = device?.channel ?? (platform == .ios ? "appstore" : "miyoushe")
        let deviceFP = device?.deviceFP ?? ""

        switch endpoint.profile {
        case .deviceFP:
            break

        case .porte:
            headers["x-rpc-app_id"] = bundle.porteAppID
            headers["x-rpc-game_biz"] = endpoint.region == .cn ? "bbs_cn" : "bbs_oversea"
            headers["x-rpc-client_type"] = platform.rawValue
            headers["x-rpc-app_version"] = bundle.appVersion
            headers["x-rpc-device_id"] = device?.porteDeviceID ?? UUID().uuidString.lowercased()
            headers["x-rpc-device_name"] = percentEncodeHeaderIfNeeded(deviceName, platform: platform)
            headers["x-rpc-device_model"] = percentEncodeHeaderIfNeeded(deviceModel, platform: platform)
            headers["x-rpc-lifecycle_id"] = lifecycleID
            if !deviceFP.isEmpty {
                headers["x-rpc-device_fp"] = deviceFP
            }
            if endpoint.region == .cn {
                headers["x-rpc-sdk_version"] = platform == .ios ? "2.51.0" : "2.44.0"
                headers["x-rpc-sys_version"] = sysVersion
                headers["x-rpc-account_version"] = "2.20.1"
            } else {
                headers["x-rpc-sdk_version"] = "2.56.0"
                headers["x-rpc-aigis_v4"] = "true"
                headers["x-rpc-domain_redirect"] = "true"
                headers["x-rpc-language"] = MiHoYoAPILang.apiLang(for: .os)
                headers["x-rpc-package_name"] =
                    platform == .ios ? "com.miHoYo.HoYoLAB" : "com.mihoyo.hoyolab"
                // OS Android 官方使用 x-rpc-device_os 替代 x-rpc-sys_version。
                if platform == .ios {
                    headers["x-rpc-sys_version"] = sysVersion
                } else {
                    headers["x-rpc-device_os"] = sysVersion
                }
            }

        case .appNative:
            headers["x-rpc-client_type"] = platform.rawValue
            headers["x-rpc-app_version"] = bundle.appVersion
            headers["x-rpc-device_id"] = device?.bbsDeviceID ?? UUID().uuidString.lowercased()
            headers["x-rpc-sys_version"] = sysVersion
            headers["x-rpc-channel"] = channel
            headers["x-rpc-device_name"] = deviceName
            headers["x-rpc-device_model"] = deviceModel
            if !deviceFP.isEmpty {
                headers["x-rpc-device_fp"] = deviceFP
            }
            if endpoint.region == .cn {
                headers["x-rpc-verify_key"] = bundle.porteAppID
                headers["Referer"] = "https://app.mihoyo.com"
            } else {
                headers["Referer"] = "https://app.hoyolab.com"
                headers["x-rpc-language"] = MiHoYoAPILang.apiLang(for: .os)
                if platform == .android {
                    headers["x-rpc-app_id"] = "200373"
                }
            }

        }

        for (key, value) in endpoint.overrides.extraHeaders {
            headers[key] = value
        }
        return headers
    }

    /// 对齐 OS Android 官方规范：清洗 >127 非 ASCII 字符为空格，防止请求头编码异常。
    private static func sanitizeASCII(_ raw: String) -> String {
        String(raw.unicodeScalars.map { $0.value > 127 ? Character(" ") : Character($0) })
    }

    private static func percentEncodeHeaderIfNeeded(_ value: String, platform: DevicePlatform) -> String {
        guard platform == .android else {
            return value
        }
        return value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
    }
}
