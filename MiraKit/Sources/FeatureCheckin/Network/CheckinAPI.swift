import Foundation
import MiraDomain
import MiraNetwork

/// 每日签到与补签服务，内聚处理 `retcode == 0 && is_risk == true` 极验重试。
public nonisolated final class CheckinAPI: CheckinServing, Sendable {
    private let pipeline: RequestPipeline
    private let configProvider: any ProtocolConfigProviding
    private let captchaSolver: (any CaptchaSolving)?

    public init(
        pipeline: RequestPipeline,
        configProvider: any ProtocolConfigProviding,
        captchaSolver: (any CaptchaSolving)? = nil
    ) {
        self.pipeline = pipeline
        self.configProvider = configProvider
        self.captchaSolver = captchaSolver
    }

    public func fetchStatus(target: CheckinTarget, timeoutSeconds: TimeInterval? = nil) async throws -> CheckinStatus {
        guard let actID = await configProvider.checkinActID(game: target.game, region: target.region) else {
            throw MiraError.noGameRole
        }

        switch target {
        case .cnRole(let accountID, let role):
            let spec = CheckinEndpoints.cnInfo(role: role, actID: actID, timeoutSeconds: timeoutSeconds)
            let dto = try await pipeline.execute(spec, auth: .account(accountID))
            return CheckinStatus(
                isSignedToday: dto.isSign,
                totalSignDays: dto.totalSignDay,
                missedDays: dto.signCntMissed,
                serverDate: dto.today,
                resign: nil
            )

        case .osGame(let accountID, let game):
            let lang = MiHoYoAPILang.apiLang(for: .os)
            if game == .honkai3 {
                let spec = CheckinEndpoints.osHonkai3Info(actID: actID, lang: lang, timeoutSeconds: timeoutSeconds)
                let dto = try await pipeline.execute(spec, auth: .account(accountID))
                return CheckinStatus(
                    isSignedToday: dto.isSign,
                    totalSignDays: dto.totalSignDay,
                    missedDays: dto.signCntMissed,
                    serverDate: dto.today,
                    resign: nil
                )
            }

            let spec = CheckinEndpoints.osCircleInfo(
                game: game,
                actID: actID,
                lang: lang,
                timeoutSeconds: timeoutSeconds
            )
            let dto = try await pipeline.execute(spec, auth: .account(accountID))
            let resignStatus: ResignStatus?
            if let info = dto.resignInfo, info.resign {
                resignStatus = ResignStatus(
                    availableCount: info.qualityCnt,
                    dailyRemaining: max(0, info.resignLimitDaily - info.resignCntDaily),
                    monthlyRemaining: max(0, info.resignLimitMonthly - info.resignCntMonthly)
                )
            } else {
                resignStatus = nil
            }
            return CheckinStatus(
                isSignedToday: dto.signInfo.isSign,
                totalSignDays: dto.signInfo.totalSignDay,
                missedDays: dto.signInfo.signCntMissed,
                serverDate: nil,
                resign: resignStatus
            )
        }
    }

    public func performCheckin(
        target: CheckinTarget,
        interactive: Bool,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> CheckinResult {
        guard let actID = await configProvider.checkinActID(game: target.game, region: target.region) else {
            throw MiraError.noGameRole
        }

        var extraRiskHeaders: [String: String] = [:]
        var attempt = 0

        while true {
            do {
                let signResponse = try await sendSignRequest(
                    target: target,
                    actID: actID,
                    extraRiskHeaders: extraRiskHeaders,
                    timeoutSeconds: timeoutSeconds
                )

                guard let challenge = signResponse.extractCaptchaChallenge(target: target) else {
                    return CheckinResult(alreadySigned: false)
                }

                guard interactive, let captchaSolver else {
                    throw MiraError.captchaRequiredInBackground
                }
                guard attempt < 2 else {
                    throw MiraError.riskRetryExceeded
                }

                let solution = try await captchaSolver.solve(challenge)
                extraRiskHeaders = buildSignRiskRetryHeaders(version: challenge.version, solution: solution)
                attempt += 1
            } catch MiraError.alreadyCheckedIn {
                return CheckinResult(alreadySigned: true)
            }
        }
    }

    public func performResign(target: CheckinTarget) async throws -> CheckinResult {
        guard case .osGame(let accountID, let game) = target,
            GameManifest.supportsResign(game: game, in: .os),
            let actID = await configProvider.checkinActID(game: game, region: .os)
        else {
            throw MiraError.noGameRole
        }
        let lang = MiHoYoAPILang.apiLang(for: .os)
        let spec = try CheckinEndpoints.osResign(game: game, actID: actID, lang: lang)
        _ = try await pipeline.execute(spec, auth: .account(accountID))
        return CheckinResult(alreadySigned: false)
    }

    private func sendSignRequest(
        target: CheckinTarget,
        actID: String,
        extraRiskHeaders: [String: String],
        timeoutSeconds: TimeInterval?
    ) async throws -> SignResponseDTO {
        switch target {
        case .cnRole(let accountID, let role):
            let spec = try CheckinEndpoints.cnSign(role: role, actID: actID, timeoutSeconds: timeoutSeconds)
            return try await pipeline.execute(spec, auth: .account(accountID), extraRetryHeaders: extraRiskHeaders)

        case .osGame(let accountID, let game):
            let lang = MiHoYoAPILang.apiLang(for: .os)
            let spec = try CheckinEndpoints.osSign(game: game, actID: actID, lang: lang, timeoutSeconds: timeoutSeconds)
            return try await pipeline.execute(spec, auth: .account(accountID), extraRetryHeaders: extraRiskHeaders)
        }
    }

    private func buildSignRiskRetryHeaders(
        version: CaptchaVersion,
        solution: CaptchaSolution
    ) -> [String: String] {
        switch version {
        case .v4:
            return [
                "x-rpc-gt_version": "v4",
                "x-rpc-lot_number": solution.lotNumber ?? "",
                "x-rpc-captcha_output": solution.captchaOutput ?? "",
                "x-rpc-pass_token": solution.passToken ?? "",
                "x-rpc-gen_time": solution.genTime ?? "",
            ]
        case .v3:
            return [
                "x-rpc-challenge": solution.geetestChallenge ?? "",
                "x-rpc-validate": solution.geetestValidate ?? "",
                "x-rpc-seccode": solution.geetestSeccode ?? "",
            ]
        }
    }
}
