import Foundation
import MiraDomain

/// 设备指纹签发服务（`getExtList` → 白名单裁剪 → `getFp`）；裸发 JSON，不带 `DS` 与 `x-rpc-*` 头。
public final class DeviceFPService: Sendable {
    private let transport: any HTTPTransporting

    public init(transport: any HTTPTransporting) {
        self.transport = transport
    }

    /// 确保签发 13 位 hex `device_fp`；失败回退 11 位数字串并置空 `fpUpdatedAt`。
    public func ensureFingerprint(
        for state: AccountDeviceState,
        region: AccountRegion,
        overrides: [String: String] = [:],
        forceRefresh: Bool = false
    ) async throws -> AccountDeviceState {
        if state.isManualOverride {
            return state
        }
        if !forceRefresh, state.deviceFP.count == 13, state.fpUpdatedAt != nil {
            return state
        }

        let host =
            region == .cn
            ? "https://public-data-api.mihoyo.com"
            : "https://sg-public-data-api.hoyoverse.com"
        let appName = region == .cn ? "bbs_cn" : "bbs_oversea"

        var updated = state
        do {
            let extList = try await fetchExtList(host: host, platform: state.platform, appName: appName)
            let extFieldsJSON = try DeviceFPExtFieldsBuilder.buildJSON(
                state: state,
                region: region,
                whitelist: extList,
                overrides: overrides
            )
            let issuedFP = try await requestFingerprint(
                host: host,
                state: state,
                region: region,
                appName: appName,
                extFieldsJSON: extFieldsJSON
            )
            updated.deviceFP = issuedFP
            updated.fpUpdatedAt = Date()
            MiraLog.network.info(
                "Issued device_fp region=\(region.rawValue, privacy: .public) platform=\(state.platform.rawValue, privacy: .public)"
            )
            return updated
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // 签发失败回退 11 位数字串并置空签发时间。
            updated.fpUpdatedAt = nil
            if updated.deviceFP.count != 11 {
                updated.deviceFP = DeviceTemplatePresets.randomNumericFingerprint(length: 11)
            }
            MiraLog.network.error(
                "Device FP issuance failed, applied 11-digit fallback: \(error.localizedDescription, privacy: .public)"
            )
            return updated
        }
    }

    private func fetchExtList(
        host: String,
        platform: DevicePlatform,
        appName: String
    ) async throws -> [String] {
        let urlString = "\(host)/device-fp/api/getExtList?platform=\(platform.rawValue)&app_name=\(appName)"
        guard let url = URL(string: urlString) else {
            throw MiraError.decodingFailed(endpoint: "/device-fp/api/getExtList", detail: "Invalid URL")
        }
        let response = try await transport.send(
            url: url,
            method: .get,
            headers: ["Content-Type": "application/json"],
            body: nil,
            timeout: 10
        )
        let envelope = try JSONDecoder().decode(APIEnvelope<ExtListDTO>.self, from: response.data)
        guard envelope.retcode == 0, let data = envelope.data, data.code == 200 else {
            throw MiraError.serverError(
                retcode: envelope.retcode,
                message: envelope.data?.msg ?? envelope.message,
                endpoint: "/device-fp/api/getExtList"
            )
        }
        return data.extList
    }

    private func requestFingerprint(
        host: String,
        state: AccountDeviceState,
        region: AccountRegion,
        appName: String,
        extFieldsJSON: String
    ) async throws -> String {
        guard let url = URL(string: "\(host)/device-fp/api/getFp") else {
            throw MiraError.decodingFailed(endpoint: "/device-fp/api/getFp", detail: "Invalid URL")
        }
        var payload: [String: String] = [
            "device_id": state.porteDeviceID,
            "seed_id": state.seedID,
            "seed_time": state.seedTime,
            "platform": state.platform.rawValue,
            "device_fp": state.deviceFP,
            "app_name": appName,
            "ext_fields": extFieldsJSON,
        ]
        if region == .cn {
            payload["bbs_device_id"] = state.bbsDeviceID
        } else {
            payload["hoyolab_device_id"] = state.bbsDeviceID
        }
        let body = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        let response = try await transport.send(
            url: url,
            method: .post,
            headers: ["Content-Type": "application/json"],
            body: body,
            timeout: 10
        )
        let envelope = try JSONDecoder().decode(APIEnvelope<GetFpDTO>.self, from: response.data)
        guard envelope.retcode == 0, let data = envelope.data, data.code == 200, !data.deviceFP.isEmpty else {
            throw MiraError.serverError(
                retcode: envelope.data?.code ?? envelope.retcode,
                message: envelope.data?.msg ?? envelope.message,
                endpoint: "/device-fp/api/getFp"
            )
        }
        return data.deviceFP
    }
}

private struct ExtListDTO: Decodable, Sendable {
    let code: Int
    let msg: String?
    let extList: [String]

    enum CodingKeys: String, CodingKey {
        case code
        case msg
        case extList = "ext_list"
    }
}

private struct GetFpDTO: Decodable, Sendable {
    let deviceFP: String
    let code: Int
    let msg: String?

    enum CodingKeys: String, CodingKey {
        case deviceFP = "device_fp"
        case code
        case msg
    }
}
