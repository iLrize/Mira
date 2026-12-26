import Foundation
import MiraDomain

public struct DeviceFPFieldDescriptor: Identifiable, Sendable, Hashable {
    public let key: String
    public let defaultValue: String
    public let expectsInteger: Bool

    public var id: String { key }

    public init(key: String, defaultValue: String, expectsInteger: Bool) {
        self.key = key
        self.defaultValue = defaultValue
        self.expectsInteger = expectsInteger
    }
}

/// 设备指纹 `ext_fields` 构造器：iOS 全部采集项须为字符串（传整型报 `500`）；Android 按字段区分字符串与整型。
public enum DeviceFPExtFieldsBuilder {
    public static func buildJSON(
        state: AccountDeviceState,
        region: AccountRegion,
        whitelist: [String],
        overrides: [String: String] = [:],
        now: Date = Date()
    ) throws -> String {
        var allFields = rawFields(state: state, region: region, now: now)
        for (key, value) in overrides {
            // 保持原字段类型契约：iOS 一律字符串；Android 原默认值为整型时尽量转回整型，避免触发 getFp 500。
            if state.platform == .android {
                if allFields[key] is Int64, let int64Val = Int64(value) {
                    allFields[key] = int64Val
                } else if allFields[key] is Int, let intVal = Int(value) {
                    allFields[key] = intVal
                } else {
                    allFields[key] = value
                }
            } else {
                allFields[key] = value
            }
        }

        let allowedKeys = Set(whitelist)
        let filtered: [String: Any]
        if allowedKeys.isEmpty {
            filtered = allFields
        } else {
            filtered = allFields.filter { allowedKeys.contains($0.key) }
        }
        let jsonData = try JSONSerialization.data(withJSONObject: filtered, options: [.sortedKeys])
        return String(decoding: jsonData, as: UTF8.self)
    }

    public static func defaultFieldDescriptors(
        for platform: DevicePlatform,
        deviceName: String,
        deviceModel: String,
        sysVersion: String,
        region: AccountRegion = .cn,
        now: Date = Date()
    ) -> [DeviceFPFieldDescriptor] {
        let probeState = AccountDeviceState(
            templateID: UUID(),
            platform: platform,
            deviceName: deviceName,
            deviceModel: deviceModel,
            sysVersion: sysVersion,
            channel: platform == .ios ? "appstore" : "miyoushe",
            porteDeviceID: platform == .ios ? "00000000-0000-4000-8000-000000000000" : "0123456789abcdef",
            bbsDeviceID: "00000000-0000-4000-8000-000000000000",
            seedID: "seed_placeholder",
            seedTime: String(Int64(now.timeIntervalSince1970 * 1_000)),
            deviceFP: "1000000000"
        )
        let raw = rawFields(state: probeState, region: region, now: now)
        return raw.keys.sorted().map { key in
            let value = raw[key]
            let isInt = (value is Int) || (value is Int64)
            let stringValue: String
            if let str = value as? String {
                stringValue = str
            } else if let int64Val = value as? Int64 {
                stringValue = String(int64Val)
            } else if let intVal = value as? Int {
                stringValue = String(intVal)
            } else {
                stringValue = ""
            }
            return DeviceFPFieldDescriptor(key: key, defaultValue: stringValue, expectsInteger: isInt)
        }
    }

    public static func parseExtFieldsJSON(_ raw: String) throws -> [String: String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw MiraError.invalidCredentialFormat
        }
        var result: [String: String] = [:]
        for (key, value) in object {
            let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalizedKey.isEmpty else { continue }
            if let str = value as? String {
                result[normalizedKey] = str
            } else if let number = value as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    result[normalizedKey] = number.boolValue ? "1" : "0"
                } else {
                    result[normalizedKey] = number.stringValue
                }
            }
        }
        return result
    }

    public static func rawFields(
        state: AccountDeviceState,
        region: AccountRegion,
        now: Date = Date()
    ) -> [String: Any] {
        let nowMs = Int64(now.timeIntervalSince1970 * 1_000)
        switch state.platform {
        case .ios:
            // iOS 服务端反序列化将全部 ext_fields 视为字符串映射，传数字会直接返回 code=500 内部错误。
            return [
                "IDFV": state.porteDeviceID.uppercased(),
                "deviceName": state.deviceName,
                "model": state.deviceModel,
                "osVersion": state.sysVersion,
                "vendor": "unknown",
                "packageName": region == .cn ? "com.miHoYo.Hyperion" : "com.miHoYo.HoYoLAB",
                "packageVersion": region == .cn ? "2.51.0" : "2.56.0",
                "buildTime": String(nowMs - 86_400_000 * 30),
                "cpuType": "arm64",
                "cpuCores": "6",
                "cpuSpeed": "3.78",
                "screenSize": "1206x2622",
                "screenBrightness": "0.5",
                "romCapacity": "262144",
                "romRemain": "120400",
                "ramCapacity": "8192",
                "ramRemain": "3120",
                "appMemory": "148",
                "accelerometer": "0.01x-0.02x-0.98",
                "gyroscope": "0.00x0.00x0.00",
                "magnetometer": "12.4x-21.8x-39.2",
                "isJailBreak": "0",
                "networkType": "WiFi",
                "proxyStatus": "0",
                "hasVpn": "0",
                "batteryLevel": "82",
                "batteryStatus": "1",
                "chargeStatus": "1",
                "isSimInserted": "1",
                "isPushEnabled": "1",
                "appInstallTimeDiff": String(nowMs - 86_400_000 * 14),
                "appUpdateTimeDiff": String(nowMs - 86_400_000 * 3),
            ]

        case .android:
            return [
                "androidId": state.porteDeviceID,
                "serialNumber": "unknown",
                "devId": "REL",
                "osVersion": state.sysVersion,
                "sdkVersion": "35",
                "deviceName": state.deviceName,
                "deviceInfo": "google/caiman/caiman:15/AP3A.241005.015/12366759:user/release-keys",
                "deviceType": "caiman",
                "packageName": region == .cn ? "com.mihoyo.hyperion" : "com.mihoyo.hoyolab",
                "packageVersion": region == .cn ? "2.44.0" : "2.56.0",
                "board": "caiman",
                "brand": "google",
                "hardware": "caiman",
                "manufacturer": "Google",
                "productName": "caiman",
                "model": state.deviceModel,
                "cpuType": "arm64-v8a",
                "display": "AP3A.241005.015",
                "hostname": "abfarm-release-2004",
                "buildTags": "release-keys",
                "buildType": "user",
                "buildUser": "android-build",
                "buildTime": String(nowMs - 86_400_000 * 30),
                "vendor": "unknown",
                "screenSize": "1280x2856",
                "romCapacity": "262144",
                "romRemain": "131072",
                "ramCapacity": "16384",
                "ramRemain": "7200",
                "appMemory": "512",
                "sdCapacity": Int64(256) * 1_024 * 1_024 * 1_024,
                "sdRemain": Int64(128) * 1_024 * 1_024 * 1_024,
                "ui_mode": "UI_MODE_TYPE_NORMAL",
                "accelerometer": "0.02x-0.01x9.81",
                "magnetometer": "14.1x-22.3x-38.7",
                "gyroscope": "0.00x0.00x0.00",
                "networkType": "WiFi",
                "isRoot": 0,
                "debugStatus": 0,
                "proxyStatus": 0,
                "emulatorStatus": 0,
                "isTablet": 0,
                "hasKeyboard": 0,
                "isMockLocation": 0,
                "isAirMode": 0,
                "simState": 5,
                "ringMode": 2,
                "batteryStatus": 85,
                "chargeStatus": 1,
                "appInstallTimeDiff": nowMs - 86_400_000 * 14,
                "appUpdateTimeDiff": nowMs - 86_400_000 * 3,
                "oaid": "",
                "vaid": "",
                "aaid": "",
                "adid": "",
                "app_set_id": "",
            ]
        }
    }
}
