import Foundation

/// 按协议粒度区分签到目标：CN 按角色 UID，OS 按通行证账号（避免多区服重复签到报 `-5003`）。
public enum CheckinTarget: Sendable, Hashable {
    case cnRole(accountID: UUID, role: GameRole)
    case osGame(accountID: UUID, game: GameID)

    public var accountID: UUID {
        switch self {
        case .cnRole(let accountID, _), .osGame(let accountID, _):
            accountID
        }
    }

    public var game: GameID {
        switch self {
        case .cnRole(_, let role):
            role.game
        case .osGame(_, let game):
            game
        }
    }

    public var region: AccountRegion {
        switch self {
        case .cnRole:
            .cn
        case .osGame:
            .os
        }
    }

    public var roleUID: String? {
        switch self {
        case .cnRole(_, let role):
            role.uid
        case .osGame:
            nil
        }
    }

    public var roleNickname: String? {
        switch self {
        case .cnRole(_, let role):
            role.nickname
        case .osGame:
            nil
        }
    }
}

public struct ResignStatus: Sendable, Equatable, Hashable {
    /// 当前可用于补签的资格次数（接口 `quality_cnt`）。
    public let availableCount: Int
    public let dailyRemaining: Int
    public let monthlyRemaining: Int

    public init(availableCount: Int, dailyRemaining: Int, monthlyRemaining: Int) {
        self.availableCount = availableCount
        self.dailyRemaining = dailyRemaining
        self.monthlyRemaining = monthlyRemaining
    }

    public var effectiveRemaining: Int {
        min(availableCount, monthlyRemaining)
    }

    public var canResignNow: Bool {
        availableCount > 0 && dailyRemaining > 0 && monthlyRemaining > 0
    }
}

/// 签到状态模型；各游戏缺失字段显式为可选。
public struct CheckinStatus: Sendable, Equatable, Hashable {
    public let isSignedToday: Bool
    public let totalSignDays: Int
    /// CN/OS 崩坏3 接口不返回漏签计数，此时为 `nil`。
    public let missedDays: Int?
    /// 服务端日期 `"YYYY-MM-DD"`；OS `circle/info` 不返回该字段，此时为 `nil`。
    public let serverDate: String?
    /// CN 全系与 OS 崩坏3 无补签能力，此时为 `nil`。
    public let resign: ResignStatus?

    public init(
        isSignedToday: Bool,
        totalSignDays: Int,
        missedDays: Int? = nil,
        serverDate: String? = nil,
        resign: ResignStatus? = nil
    ) {
        self.isSignedToday = isSignedToday
        self.totalSignDays = totalSignDays
        self.missedDays = missedDays
        self.serverDate = serverDate
        self.resign = resign
    }

    public var canResign: Bool {
        guard let resign, let missedDays else {
            return false
        }
        return missedDays > 0 && resign.canResignNow
    }
}

public struct CheckinResult: Sendable, Equatable, Hashable {
    public let alreadySigned: Bool
    public let totalSignDays: Int?

    public init(alreadySigned: Bool, totalSignDays: Int? = nil) {
        self.alreadySigned = alreadySigned
        self.totalSignDays = totalSignDays
    }
}

public enum CheckinActionType: String, Sendable, Codable, Hashable {
    case sign
    case resign
    case bbsMission = "bbs_mission"
}

public enum CheckinLogStatus: String, Sendable, Codable, Hashable {
    case succeeded
    case alreadySigned = "already_signed"
    case needsCaptcha = "needs_captcha"
    case failed
}

/// 结构化签到日志；仅存状态枚举与错误码，不固化本地化文案。
public struct CheckinLog: Sendable, Codable, Identifiable, Equatable, Hashable {
    public let id: UUID
    public let accountID: UUID
    public let game: GameID
    public let roleUID: String?
    public let roleNickname: String?
    public let actionType: CheckinActionType
    public let status: CheckinLogStatus
    public let errorCode: String?
    public let serverRetcode: Int?
    /// 仅用于折叠技术诊断，不得直接作为常规 UI 主提示展示。
    public let rawServerMessage: String?
    public let executedAt: Date

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        game: GameID,
        roleUID: String? = nil,
        roleNickname: String? = nil,
        actionType: CheckinActionType,
        status: CheckinLogStatus,
        errorCode: String? = nil,
        serverRetcode: Int? = nil,
        rawServerMessage: String? = nil,
        executedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.game = game
        self.roleUID = roleUID
        self.roleNickname = roleNickname
        self.actionType = actionType
        self.status = status
        self.errorCode = errorCode
        self.serverRetcode = serverRetcode
        self.rawServerMessage = rawServerMessage
        self.executedAt = executedAt
    }
}

public struct CNMissionSummary: Sendable, Equatable, Hashable {
    public let totalPoints: Int
    public let todayTotalPoints: Int
    public let alreadyReceivedPoints: Int
    public let canGetPoints: Int

    public init(
        totalPoints: Int,
        todayTotalPoints: Int,
        alreadyReceivedPoints: Int,
        canGetPoints: Int
    ) {
        self.totalPoints = totalPoints
        self.todayTotalPoints = todayTotalPoints
        self.alreadyReceivedPoints = alreadyReceivedPoints
        self.canGetPoints = canGetPoints
    }
}
