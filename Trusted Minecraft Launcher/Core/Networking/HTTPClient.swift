//
//  HTTPClient.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import Foundation

// MARK: - 请求与响应

/// HTTP 方法。启动器只用到这几种，不追求完整覆盖。
nonisolated enum HTTPMethod: String, Sendable {

    case get = "GET"
    case head = "HEAD"
    case post = "POST"
}

/// 一次 HTTP 请求。
///
/// 值类型 + `Sendable`，可以安全地跨任务传递；不持有任何连接状态，
/// 连接生命周期完全由 ``HTTPClient`` 实现管理。
nonisolated struct HTTPRequest: Sendable {

    var url: URL
    var method: HTTPMethod = .get
    var headers: [String: String] = [:]
    var body: Data?
    var timeout: TimeInterval = 30

    init(
        url: URL,
        method: HTTPMethod = .get,
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval = 30
    ) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
        self.timeout = timeout
    }
}

/// 一次 HTTP 响应。响应头键统一小写，便于大小写不敏感地查找。
nonisolated struct HTTPResponse: Sendable {

    let statusCode: Int
    let headers: [String: String]
    let data: Data

    var isSuccess: Bool {
        (200..<300).contains(statusCode)
    }

    /// 读取响应头时忽略大小写。
    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

// MARK: - 客户端协议

/// 可替换的 HTTP 传输层。
///
/// 所有网络访问都应经过这一层：便于在测试里注入假实现，也便于将来统一
/// 处理代理、镜像源与重试策略。
///
/// 注意：大文件下载不走这里，而是由 ``FileDownloader`` 直接使用
/// `URLSession.bytes(for:)` 流式写盘，避免把整个文件读进内存。
nonisolated protocol HTTPClient: Sendable {

    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

// MARK: - 错误

/// 网络层错误。对外文案统一为中文，便于直接呈现在界面上。
nonisolated enum HTTPError: LocalizedError, Equatable {

    /// 响应不是 `HTTPURLResponse`。
    case invalidResponse(URL)
    /// 服务端返回了非 2xx 状态码。
    case unacceptableStatus(code: Int, url: URL)
    /// 传输失败（超时、连接中断等），保留原始描述便于排查。
    case transport(message: String, url: URL)
    /// 重试次数耗尽。
    case retryExhausted(attempts: Int, lastError: String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse(let url):
            return "服务器返回了无法识别的响应：\(url.absoluteString)"
        case .unacceptableStatus(let code, let url):
            return "服务器返回错误状态码 \(code)：\(url.absoluteString)"
        case .transport(let message, let url):
            return "网络请求失败：\(message)（\(url.absoluteString)）"
        case .retryExhausted(let attempts, let lastError):
            return "已重试 \(attempts) 次仍失败：\(lastError)"
        }
    }
}

// MARK: - 重试策略

/// 指数退避重试策略。
///
/// 只对「值得重试」的失败生效：超时、连接被重置、5xx 与 429。
/// 4xx（除 429）通常意味着请求本身有问题，重试没有意义。
nonisolated struct RetryPolicy: Sendable {

    var maxAttempts: Int
    var initialDelay: TimeInterval
    var multiplier: Double
    var maximumDelay: TimeInterval

    static let `default` = RetryPolicy(
        maxAttempts: 3,
        initialDelay: 0.6,
        multiplier: 2,
        maximumDelay: 8
    )

    /// 第 `attempt` 次失败（从 1 开始）后是否还应重试。
    func shouldRetry(attempt: Int, error: Error) -> Bool {
        guard attempt < maxAttempts else { return false }
        return Self.isTransient(error)
    }

    /// 第 `attempt` 次失败后的等待时间。
    func delay(afterAttempt attempt: Int) -> TimeInterval {
        let raw = initialDelay * pow(multiplier, Double(max(0, attempt - 1)))
        return min(raw, maximumDelay)
    }

    private static func isTransient(_ error: Error) -> Bool {
        if let httpError = error as? HTTPError {
            switch httpError {
            case .unacceptableStatus(let code, _):
                return code == 429 || (500...599).contains(code)
            case .transport:
                return true
            case .invalidResponse, .retryExhausted:
                return false
            }
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut,
                 .networkConnectionLost,
                 .cannotConnectToHost,
                 .cannotFindHost,
                 .dnsLookupFailed,
                 .notConnectedToInternet,
                 .resourceUnavailable:
                return true
            default:
                return false
            }
        }

        return false
    }
}

// MARK: - URLSession 实现

/// 基于 `URLSession` 的 ``HTTPClient``。
///
/// 内部串行执行重试，不引入额外并发；调用方若需要并发，自行控制同时在途的请求数。
nonisolated struct URLSessionHTTPClient: HTTPClient, @unchecked Sendable {

    private let session: URLSession
    private let retryPolicy: RetryPolicy

    init(session: URLSession = .shared, retryPolicy: RetryPolicy = .default) {
        self.session = session
        self.retryPolicy = retryPolicy
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var attempt = 0
        var lastError: Error?

        while attempt < retryPolicy.maxAttempts {
            attempt += 1
            try Task.checkCancellation()

            do {
                let response = try await perform(request)
                guard response.isSuccess else {
                    throw HTTPError.unacceptableStatus(code: response.statusCode, url: request.url)
                }
                return response
            } catch {
                lastError = error
                guard retryPolicy.shouldRetry(attempt: attempt, error: error) else { break }
                let delay = retryPolicy.delay(afterAttempt: attempt)
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }

        if attempt > 1 {
            throw HTTPError.retryExhausted(
                attempts: attempt,
                lastError: lastError?.localizedDescription ?? "未知错误"
            )
        }
        throw lastError ?? HTTPError.invalidResponse(request.url)
    }

    private func perform(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: request.timeout)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.httpBody = request.body
        for (field, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: field)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HTTPError.transport(message: error.localizedDescription, url: request.url)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw HTTPError.invalidResponse(request.url)
        }

        var headers: [String: String] = [:]
        for (key, value) in httpResponse.allHeaderFields {
            if let key = key as? String, let value = value as? String {
                headers[key.lowercased()] = value
            }
        }

        return HTTPResponse(statusCode: httpResponse.statusCode, headers: headers, data: data)
    }
}
