import Foundation

/// 服务端时区时钟：双区签到均按 `Asia/Shanghai`（UTC+8）00:00 刷新，不可用 `Calendar.current`。
public enum MiHoYoClock {
    public static let shanghaiTimeZone: TimeZone =
        TimeZone(identifier: "Asia/Shanghai")
        ?? TimeZone(secondsFromGMT: 28_800)
        ?? .gmt

    private static let shanghaiCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = shanghaiTimeZone
        return calendar
    }()

    public static func shanghaiDateString(for date: Date = Date()) -> String {
        let components = shanghaiCalendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

/// 将 `Locale` 映射为米哈游白名单 `lang`（透传原始 BCP-47 会被部分接口拒收）。
public enum MiHoYoAPILang {
    public static func apiLang(for region: AccountRegion, locale: Locale = .current) -> String {
        if region == .cn {
            return "zh-cn"
        }
        let identifier = locale.identifier.lowercased()
        if identifier.hasPrefix("zh-hans") || identifier.hasPrefix("zh_hans") || identifier == "zh-cn"
            || identifier == "zh_cn"
        {
            return "zh-cn"
        }
        if identifier.hasPrefix("zh-hant") || identifier.hasPrefix("zh_hant") || identifier.hasPrefix("zh-tw")
            || identifier.hasPrefix("zh-hk")
        {
            return "zh-tw"
        }
        if identifier.hasPrefix("ja") {
            return "ja-jp"
        }
        if identifier.hasPrefix("ko") {
            return "ko-kr"
        }
        return "en-us"
    }
}
