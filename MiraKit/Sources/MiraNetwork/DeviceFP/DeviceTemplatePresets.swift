import Foundation
import MiraDomain

/// 内置 iOS / Android 设备模板与初始设备态工厂。
public enum DeviceTemplatePresets {
    /// 固定预设 UUID，避免每次启动重复生成预设模板。
    public static let defaultIOSTemplateID =
        UUID(uuidString: "A1000000-0000-4000-8000-000000000001") ?? UUID()
    public static let defaultAndroidTemplateID =
        UUID(uuidString: "A1000000-0000-4000-8000-000000000002") ?? UUID()

    public static let defaultIOS = DeviceTemplate(
        id: defaultIOSTemplateID,
        name: "Default iOS Device",
        platform: .ios,
        isPreset: true,
        deviceName: "iPhone",
        deviceModel: "iPhone17,1",
        sysVersion: "26.0",
        channel: "appstore"
    )

    public static let defaultAndroid = DeviceTemplate(
        id: defaultAndroidTemplateID,
        name: "Default Android Device",
        platform: .android,
        isPreset: true,
        deviceName: "Pixel 9 Pro",
        deviceModel: "Pixel 9 Pro",
        sysVersion: "15",
        channel: "miyoushe"
    )

    public static var builtInPresets: [DeviceTemplate] {
        [defaultIOS, defaultAndroid]
    }

    /// 按模板为新账号生成初始独立设备态（初始 10 位占位 `device_fp`、独立 `device_id` 与 `seed_id`）。
    public static func makeInitialDeviceState(
        from template: DeviceTemplate,
        now: Date = Date()
    ) -> AccountDeviceState {
        let seedTime = String(Int64(now.timeIntervalSince1970 * 1_000))
        let porteDeviceID: String
        let bbsDeviceID: String
        let seedID: String

        switch template.platform {
        case .ios:
            let uuid = UUID().uuidString.lowercased()
            porteDeviceID = uuid
            bbsDeviceID = uuid
            // iOS 官方使用 16 位随机十进制数转小写 hex（13–14 位）。
            let randomInt = UInt64.random(in: 1_000_000_000_000_000...9_999_999_999_999_999)
            seedID = String(randomInt, radix: 16)
        case .android:
            porteDeviceID = randomLowerHex(length: 16)
            bbsDeviceID = UUID().uuidString.lowercased()
            seedID = UUID().uuidString.lowercased()
        }

        return AccountDeviceState(
            templateID: template.id,
            platform: template.platform,
            deviceName: template.deviceName,
            deviceModel: template.deviceModel,
            sysVersion: template.sysVersion,
            channel: template.channel,
            porteDeviceID: porteDeviceID,
            bbsDeviceID: bbsDeviceID,
            seedID: seedID,
            seedTime: seedTime,
            deviceFP: randomNumericFingerprint(length: 10),
            fpUpdatedAt: nil,
            isManualOverride: false
        )
    }

    /// 生成首位非零的随机数字指纹串（初始 10 位，失败回退 11 位）。
    public static func randomNumericFingerprint(length: Int) -> String {
        guard length > 0 else {
            return ""
        }
        var output = String(Int.random(in: 1...9))
        for _ in 1..<length {
            output.append(String(Int.random(in: 0...9)))
        }
        return output
    }

    private static func randomLowerHex(length: Int) -> String {
        let digits = Array("0123456789abcdef")
        var output = String()
        output.reserveCapacity(length)
        for _ in 0..<length {
            if let digit = digits.randomElement() {
                output.append(digit)
            }
        }
        return output
    }
}
