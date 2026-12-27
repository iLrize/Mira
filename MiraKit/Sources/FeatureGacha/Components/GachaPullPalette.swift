import MiraUI
import SwiftUI

/// 抽卡抽数四档色板（绿 → 蓝 → 琥珀 → 珊瑚红），按卡池软/硬保底动态划分阈值。
enum GachaPullPalette {
    static let tier1 = MiraSemanticColor.adaptiveColor(lightHex: 0x1E9E63, darkHex: 0x34C77B)
    static let tier2 = MiraSemanticColor.adaptiveColor(lightHex: 0x2B7DE9, darkHex: 0x5CA4FF)
    static let tier3 = MiraSemanticColor.adaptiveColor(lightHex: 0xC88A1E, darkHex: 0xE6B34B)
    static let tier4 = MiraSemanticColor.adaptiveColor(lightHex: 0xD94B43, darkHex: 0xF06A61)

    /// 混排抽卡明细通用稀有度三色（5★/S 金、4★/A 紫、3★/B 蓝）。
    static let rarityTop = MiraSemanticColor.adaptiveColor(lightHex: 0xB87D14, darkHex: 0xF0B840)
    static let rarityMid = MiraSemanticColor.adaptiveColor(lightHex: 0x7B46C8, darkHex: 0xB282FF)
    static let rarityBase = MiraSemanticColor.adaptiveColor(lightHex: 0x3B76B8, darkHex: 0x6EA8E8)

    /// 按各卡池硬保底与软保底动态划分四档数值边界（90 抽池 30 / 55 / 74；80 抽池 28 / 50 / 65）。
    static func thresholds(hardPity: Int, softPityStart: Int) -> (firstUpper: Int, secondUpper: Int) {
        let safeSoft = max(3, softPityStart)
        let first: Int
        let second: Int
        if hardPity == 90 {
            first = 30
            second = 55
        } else if hardPity == 80 {
            first = 28
            second = 50
        } else {
            first = max(1, Int((Double(hardPity) * 0.35).rounded()))
            second = max(first + 1, Int((Double(hardPity) * 0.625).rounded()))
        }
        let clampedSecond = min(second, max(first + 1, safeSoft - 1))
        let clampedFirst = min(first, max(1, clampedSecond - 1))
        return (clampedFirst, clampedSecond)
    }

    static func color(for pullCost: Int, hardPity: Int, softPityStart: Int) -> Color {
        let bounds = thresholds(hardPity: hardPity, softPityStart: softPityStart)
        if pullCost <= bounds.firstUpper {
            return tier1
        }
        if pullCost <= bounds.secondUpper {
            return tier2
        }
        if pullCost < softPityStart {
            return tier3
        }
        return tier4
    }
}
