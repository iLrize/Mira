import Foundation
import MiraNetwork
import Testing

@testable import MiraAuthDirect

@Suite("MiraAuthDirect 风控二验信封解析契约验证")
struct DirectRiskCoordinatorTests {
    @Test("CN -3235 准确分离外层 action_ticket 与内层 risk_actions 票据及字符串 verify_type")
    func parseCNVerifyHeader() throws {
        let rawHeader = """
            {"action_ticket":"outer_login_ticket","verify_str":"{\\"verify_type\\":\\"2\\",\\"ticket\\":\\"fallback_inner\\",\\"risk_actions\\":[{\\"verify_type\\":\\"2\\",\\"ticket\\":\\"selected_risk_ticket\\",\\"text\\":\\"手机验证码验证\\"}]}"}
            """
        let parsed = try #require(DirectRiskCoordinator.parseVerifyHeader(rawHeader))
        #expect(parsed.outerActionTicket == "outer_login_ticket")
        #expect(parsed.innerTicket == "selected_risk_ticket")
        #expect(parsed.verifyType == 2)
        #expect(parsed.actionType == "verify_for_component")
    }

    @Test("OS -3239 准确解析 risk_ticket、内层 ticket 与整型 verify_type")
    func parseOSVerifyHeader() throws {
        let rawHeader = """
            {"risk_ticket":"os_risk_outer","verify_str":"{\\"ticket\\":\\"os_verify_action_ticket\\",\\"verify_type\\":2}"}
            """
        let parsed = try #require(DirectRiskCoordinator.parseVerifyHeader(rawHeader))
        #expect(parsed.outerActionTicket == nil)
        #expect(parsed.riskTicket == "os_risk_outer")
        #expect(parsed.innerTicket == "os_verify_action_ticket")
        #expect(parsed.verifyType == 2)
    }

    @Test("SmartCaptcha (verify_type=1) 同时兼容字符串与整型解析")
    func parseSmartCaptchaVerifyHeader() throws {
        let cnSmart = """
            {"action_ticket":"outer_sc","verify_str":"{\\"verify_type\\":\\"1\\",\\"ticket\\":\\"sc_ticket_cn\\"}"}
            """
        let parsedCN = try #require(DirectRiskCoordinator.parseVerifyHeader(cnSmart))
        #expect(parsedCN.verifyType == 1)
        #expect(parsedCN.innerTicket == "sc_ticket_cn")
        #expect(parsedCN.outerActionTicket == "outer_sc")

        let osSmart = """
            {"risk_ticket":"outer_os","verify_str":"{\\"verify_type\\":1,\\"ticket\\":\\"sc_ticket_os\\"}"}
            """
        let parsedOS = try #require(DirectRiskCoordinator.parseVerifyHeader(osSmart))
        #expect(parsedOS.verifyType == 1)
        #expect(parsedOS.innerTicket == "sc_ticket_os")
    }

    @Test("CN/OS Verifier 端点规格与 ActionTicketInfoDTO 嵌套 verify_info 结构严格对齐协议文档")
    func directAuthVerifierEndpointsAndDTOSchema() throws {
        // CN markRiskAction：路径为 /passport/markRiskAction，且必含 action_ticket + risk_ticket。
        let markSpec = try CNDirectAuthEndpoints.markRiskAction(actionTicket: "outer_t", riskTicket: "inner_r")
        #expect(markSpec.path == "/account/ma-cn-passport/passport/markRiskAction")
        #expect(markSpec.method == .post)
        let markBody = try #require(markSpec.bodyData)
        let markJSON = try #require(JSONSerialization.jsonObject(with: markBody) as? [String: String])
        #expect(markJSON["action_ticket"] == "outer_t")
        #expect(markJSON["risk_ticket"] == "inner_r")

        // CN getActionTicketInfo 必为 GET + Query；OS 必为 POST + Body。
        let cnInfoSpec = CNDirectAuthEndpoints.getActionTicketInfo(
            actionType: "verify_for_component",
            actionTicket: "t1"
        )
        #expect(cnInfoSpec.method == .get)
        #expect(cnInfoSpec.queryItems.contains(URLQueryItem(name: "action_ticket", value: "t1")))

        let osInfoSpec = try OSDirectAuthEndpoints.getActionTicketInfo(
            actionType: "verify_for_component",
            actionTicket: "t2"
        )
        #expect(osInfoSpec.method == .post)
        #expect(osInfoSpec.path == "/account/ma-verifier/api/getActionTicketInfo")

        // CN 核验走 verifyActionTicketPartly，OS 风控组件二验同样走 verifyActionTicketPartly。
        let cnVerifySpec = try CNDirectAuthEndpoints.verifyActionTicketPartly(
            actionType: "verify_for_component",
            actionTicket: "t1",
            verifyMethod: 1,
            mobileCaptcha: "123456"
        )
        #expect(cnVerifySpec.path == "/account/ma-cn-verifier/verifier/verifyActionTicketPartly")

        let osPartlySpec = try OSDirectAuthEndpoints.verifyActionTicketPartly(
            actionType: "verify_for_component",
            actionTicket: "t2",
            verifyMethod: 2,
            emailCaptcha: "654321"
        )
        #expect(osPartlySpec.path == "/account/ma-verifier/api/verifyActionTicketPartly")
        let osPartlyBody = try #require(osPartlySpec.bodyData)
        let osPartlyJSON = try #require(JSONSerialization.jsonObject(with: osPartlyBody) as? [String: Any])
        #expect(osPartlyJSON["verify_method"] as? Int == 2)
        #expect(osPartlyJSON["email_captcha"] as? String == "654321")
        #expect(osPartlyJSON["verify_method_combination"] == nil)

        let osVerifySpec = try OSDirectAuthEndpoints.verifyActionTicket(
            actionType: "verify_for_component",
            actionTicket: "t2",
            verifyMethodCombination: [2],
            emailCaptcha: "654321"
        )
        #expect(osVerifySpec.path == "/account/ma-verifier/api/verifyActionTicket")
        let osVerifyBody = try #require(osVerifySpec.bodyData)
        let osVerifyJSON = try #require(JSONSerialization.jsonObject(with: osVerifyBody) as? [String: Any])
        let comboDict = try #require(osVerifyJSON["verify_method_combination"] as? [String: Any])
        #expect(comboDict["verify_methods"] as? [Int] == [2])

        let osModifySpec = try OSDirectAuthEndpoints.modifyActionTicketVerifyMethod(
            actionType: "verify_for_component",
            actionTicket: "t2",
            verifyMethods: [2]
        )
        let osModifyBody = try #require(osModifySpec.bodyData)
        let osModifyJSON = try #require(JSONSerialization.jsonObject(with: osModifyBody) as? [String: Any])
        let modifyCombo = try #require(osModifyJSON["verify_method_combination"] as? [String: Any])
        #expect(modifyCombo["verify_methods"] as? [Int] == [2])

        // 验证 ActionTicketInfoDTO 准确解析嵌套 verify_info、更新后的 action_ticket 与 captcha_sent。
        let wireInfoJSON = """
            {"retcode":0,"message":"OK","data":{"action_ticket":"t2_fresh","captcha_sent":true,"verify_info":{"status":"StatusInit","verify_method_combinations":[{"verify_methods":[2]}],"chosen_methods":[],"partly_verified_methods":[]},"user_info":{"aid":"80001","mid":"mid_os","email":"u***@example.com"}}}
            """
        let envelope = try JSONDecoder().decode(APIEnvelope<ActionTicketInfoDTO>.self, from: Data(wireInfoJSON.utf8))
        let domain = try #require(envelope.data?.toDomain())
        #expect(!domain.isAlreadyVerified)
        #expect(domain.resolvedActionTicket == "t2_fresh")
        #expect(domain.captchaSent == true)
        #expect(domain.maskedEmail == "u***@example.com")
        #expect(domain.supportedNativeSingleMethods == [2])
    }
}
