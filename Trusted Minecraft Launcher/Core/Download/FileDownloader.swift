//
//  FileDownloader.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import CryptoKit
import Foundation

// MARK: - 下载描述

/// 一次文件下载的完整描述。
///
/// `expectedSHA1` 与 `expectedSize` 用于「已存在则跳过」和下载后校验，
/// 与 Mojang 的 `downloads` 结构一一对应；两者都可以为 `nil`（例如第三方镜像）。
nonisolated struct DownloadSpec: Sendable, Hashable {

    let url: URL
    let destination: URL
    let expectedSHA1: String?
    let expectedSize: Int64?

    init(url: URL, destination: URL, expectedSHA1: String? = nil, expectedSize: Int64? = nil) {
        self.url = url
        self.destination = destination
        self.expectedSHA1 = expectedSHA1
        self.expectedSize = expectedSize
    }
}

/// 下载进度快照。`total` 在服务器未返回 `Content-Length` 时为 `nil`。
nonisolated struct DownloadProgress: Sendable {

    let received: Int64
    let total: Int64?

    var fraction: Double? {
        guard let total, total > 0 else { return nil }
        return min(1, Double(received) / Double(total))
    }
}

// MARK: - 协议

/// 可替换的文件下载器。
///
/// 实现必须保证：
/// 1. 目标文件只在校验通过后才出现，任何失败都不会留下半个正式文件；
/// 2. 中断后再次调用可以续传，而不是从头开始；
/// 3. 校验失败时删除临时文件并抛错，交由上层决定是否重试。
nonisolated protocol FileDownloader: Sendable {

    func download(
        _ spec: DownloadSpec,
        progress: (@Sendable (DownloadProgress) -> Void)?
    ) async throws
}

// MARK: - 错误

nonisolated enum DownloadError: LocalizedError, Equatable {

    case checksumMismatch(expected: String, actual: String, file: URL)
    case sizeMismatch(expected: Int64, actual: Int64, file: URL)
    case unacceptableStatus(code: Int, url: URL)
    case serverIgnoredRange(url: URL)

    var errorDescription: String? {
        switch self {
        case .checksumMismatch(let expected, let actual, let file):
            return "文件校验失败：\(file.lastPathComponent) 期望 SHA-1 \(expected)，实际 \(actual)"
        case .sizeMismatch(let expected, let actual, let file):
            return "文件大小不符：\(file.lastPathComponent) 期望 \(expected) 字节，实际 \(actual) 字节"
        case .unacceptableStatus(let code, let url):
            return "下载失败：服务器返回 \(code)（\(url.absoluteString)）"
        case .serverIgnoredRange(let url):
            return "下载中断：服务器不支持断点续传（\(url.absoluteString)）"
        }
    }
}

// MARK: - URLSession 实现

/// 基于 `URLSession.bytes(for:)` 的流式下载器。
///
/// 采用「`.part` 临时文件 + Range 续传 + 校验后再原子替换」的流程：
/// 中途退出不会污染正式文件，下次启动可以接着下。
nonisolated struct URLSessionFileDownloader: FileDownloader, @unchecked Sendable {

    private let session: URLSession
    private let fileManager: FileManager

    init(session: URLSession = .shared, fileManager: FileManager = .default) {
        self.session = session
        self.fileManager = fileManager
    }

    func download(
        _ spec: DownloadSpec,
        progress: (@Sendable (DownloadProgress) -> Void)?
    ) async throws {
        try Task.checkCancellation()

        if try isAlreadyComplete(spec) {
            return
        }

        let destination = spec.destination
        let partURL = destination.appendingPathExtension("part")
        try fileManager.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        var received = Self.fileSize(at: partURL) ?? 0
        if let expectedSize = spec.expectedSize, received > expectedSize {
            try? fileManager.removeItem(at: partURL)
            received = 0
        }

        var request = URLRequest(url: spec.url)
        request.httpMethod = HTTPMethod.get.rawValue
        if received > 0 {
            request.setValue("bytes=\(received)-", forHTTPHeaderField: "Range")
        }

        let (bytes, response) = try await session.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw HTTPError.invalidResponse(spec.url)
        }

        switch httpResponse.statusCode {
        case 200:
            // 服务器忽略了 Range，只能从头开始。
            if received > 0 {
                try? fileManager.removeItem(at: partURL)
                received = 0
            }
            try Self.createEmptyFile(at: partURL)
        case 206:
            if !fileManager.fileExists(atPath: partURL.path) {
                try Self.createEmptyFile(at: partURL)
            }
        case 416:
            // 请求区间越界：多半是本地已经下完。
            try await finalize(spec: spec, partURL: partURL)
            return
        default:
            throw DownloadError.unacceptableStatus(code: httpResponse.statusCode, url: spec.url)
        }

        let total = spec.expectedSize
            ?? httpResponse.value(forHTTPHeaderField: "Content-Length").flatMap(Int64.init)
            .map { $0 + received }

        let handle = try FileHandle(forWritingTo: partURL)
        defer { try? handle.close() }
        try handle.seekToEnd()

        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)

        for try await byte in bytes {
            buffer.append(byte)
            received += 1

            if buffer.count >= 64 * 1024 {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                progress?(DownloadProgress(received: received, total: total))
                try Task.checkCancellation()
            }
        }

        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
        try handle.close()
        progress?(DownloadProgress(received: received, total: total))

        try await finalize(spec: spec, partURL: partURL)
    }

    // MARK: - 私有

    private func finalize(spec: DownloadSpec, partURL: URL) async throws {
        let actualSize = Self.fileSize(at: partURL) ?? 0

        if let expectedSize = spec.expectedSize, actualSize != expectedSize {
            throw DownloadError.sizeMismatch(expected: expectedSize, actual: actualSize, file: spec.destination)
        }

        if let expectedSHA1 = spec.expectedSHA1?.lowercased(), !expectedSHA1.isEmpty {
            let actual = try SHA1Digest.hexDigest(of: partURL)
            guard actual == expectedSHA1 else {
                try? fileManager.removeItem(at: partURL)
                throw DownloadError.checksumMismatch(
                    expected: expectedSHA1,
                    actual: actual,
                    file: spec.destination
                )
            }
        }

        let destination = spec.destination
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: partURL, to: destination)
    }

    /// 目标文件已存在且与期望一致时跳过下载。
    private func isAlreadyComplete(_ spec: DownloadSpec) throws -> Bool {
        let path = spec.destination.path
        guard fileManager.fileExists(atPath: path) else { return false }

        if let expectedSize = spec.expectedSize {
            guard Self.fileSize(at: spec.destination) == expectedSize else { return false }
        }

        if let expectedSHA1 = spec.expectedSHA1?.lowercased(), !expectedSHA1.isEmpty {
            return try SHA1Digest.hexDigest(of: spec.destination) == expectedSHA1
        }

        return spec.expectedSHA1 == nil
    }

    private static func createEmptyFile(at url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
    }

    private static func fileSize(at url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }
        return (attributes[.size] as? NSNumber)?.int64Value
    }
}

// MARK: - SHA-1

/// 流式 SHA-1，用于校验 Mojang 提供的文件摘要。
///
/// 大文件（如 600 MB 的资源包）不应整体读入内存，因此按块读取。
nonisolated enum SHA1Digest {

    /// 校验内存中的数据（版本 json 体积很小，无需流式）。
    static func hexDigest(of data: Data) -> String {
        Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hexDigest(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = Insecure.SHA1()
        while true {
            let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
