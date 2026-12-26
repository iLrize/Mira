import Foundation
import MiraDomain

public struct RawHTTPResponse: Sendable {
    public let statusCode: Int
    /// 响应头键统一归一化为小写，规避 HTTP/2 与 HTTP/1.1 大小写不一致。
    public let normalizedHeaders: [String: String]
    public let data: Data

    public init(statusCode: Int, normalizedHeaders: [String: String], data: Data) {
        self.statusCode = statusCode
        self.normalizedHeaders = normalizedHeaders
        self.data = data
    }
}

/// 底层 HTTP 传输抽象，供 `MiraNetworkTests` 注入离线 Mock 桩验证单飞换票与风控重试。
public protocol HTTPTransporting: Sendable {
    func send(
        url: URL,
        method: HTTPMethod,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> RawHTTPResponse
}

/// 隔离式 `URLSession` 传输实现。
/// 强制禁用系统共享 `HTTPCookieStorage`，确保多账号并行请求绝不发生系统级 Cookie 串号。
public final class URLSessionHTTPClient: HTTPTransporting, Sendable {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)
    }

    public func send(
        url: URL,
        method: HTTPMethod,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> RawHTTPResponse {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.timeoutInterval = timeout
        request.httpBody = body
        request.httpShouldHandleCookies = false
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw MiraError.decodingFailed(endpoint: url.path, detail: "Non-HTTP URLResponse")
            }
            var normalized: [String: String] = [:]
            for (rawKey, rawValue) in http.allHeaderFields {
                let key = String(describing: rawKey).lowercased()
                normalized[key] = String(describing: rawValue)
            }
            return RawHTTPResponse(statusCode: http.statusCode, normalizedHeaders: normalized, data: data)
        } catch let error as URLError {
            // 将 URLSession 取消还原为 Swift 原生 CancellationError，严禁吞并成网络故障。
            if error.code == .cancelled {
                throw CancellationError()
            }
            if error.code == .timedOut {
                throw MiraError.timeout
            }
            throw MiraError.networkUnavailable
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as MiraError {
            throw error
        } catch {
            throw MiraError.networkUnavailable
        }
    }
}
