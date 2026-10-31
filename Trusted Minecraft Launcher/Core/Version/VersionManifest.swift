//
//  VersionManifest.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import Foundation

// MARK: - 版本清单

/// Mojang 官方版本清单（`version_manifest_v2.json`）。
///
/// 对应 HMCL 的 `VersionList` / `RemoteVersion`：只描述「有哪些版本」以及
/// 每个版本的元数据地址，不包含完整的版本 json。
nonisolated struct VersionManifest: Decodable, Sendable, Equatable {

    /// 最新正式版与最新快照的版本号。
    nonisolated struct Latest: Decodable, Sendable, Equatable {
        let release: String
        let snapshot: String
    }

    /// 清单中的一条版本记录。
    nonisolated struct Entry: Decodable, Sendable, Equatable, Identifiable {
        /// 版本 id，例如 `1.21.1`、`24w14a`。
        let id: String
        /// 版本类型：`release`、`snapshot`、`old_beta`、`old_alpha`。
        let type: String
        /// 该版本完整 json 的下载地址。
        let url: URL
        /// 完整 json 的 SHA-1，用于下载后校验。
        let sha1: String
        let releaseTime: Date?
        let time: Date?

        var isRelease: Bool { type == "release" }
        var isSnapshot: Bool { type == "snapshot" }
    }

    let latest: Latest
    let versions: [Entry]

    /// 按 id 查找版本记录。
    func entry(id: String) -> Entry? {
        versions.first { $0.id == id }
    }
}

// MARK: - 错误

/// 版本元数据相关错误。
nonisolated enum VersionServiceError: LocalizedError, Equatable {

    case invalidEndpoint(String)
    case malformedManifest(String)
    case checksumMismatch(expected: String, actual: String, url: URL)

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint(let value):
            return "版本清单地址无效：\(value)"
        case .malformedManifest(let message):
            return "无法解析版本清单：\(message)"
        case .checksumMismatch(let expected, let actual, let url):
            return "版本元数据校验失败：\(url.lastPathComponent) 期望 SHA-1 \(expected)，实际 \(actual)"
        }
    }
}

// MARK: - 服务

/// 拉取并解析官方版本清单。
nonisolated struct VersionManifestService: Sendable {

    private let client: any HTTPClient
    private let endpoint: URL

    init(
        client: any HTTPClient = URLSessionHTTPClient(),
        endpoint: URL = VersionManifestService.defaultEndpoint
    ) {
        self.client = client
        self.endpoint = endpoint
    }

    /// 官方清单地址；单独暴露出来便于测试替换。
    static let defaultEndpoint = URL(string: Constants.versionManifestURL)
        ?? URL(string: "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")!

    func fetch() async throws -> VersionManifest {
        let response = try await client.send(HTTPRequest(url: endpoint))

        do {
            return try LauncherJSON.makeDecoder().decode(VersionManifest.self, from: response.data)
        } catch {
            throw VersionServiceError.malformedManifest(error.localizedDescription)
        }
    }
}

/// 按清单条目下载并解析完整的版本 json。
///
/// 拿到 ``MinecraftVersion`` 之后即可解析继承链、库列表与启动参数；
/// 这一层不做磁盘缓存，缓存由 ``GameRepository`` 负责。
nonisolated struct VersionMetadataService: Sendable {

    private let client: any HTTPClient

    init(client: any HTTPClient = URLSessionHTTPClient()) {
        self.client = client
    }

    func fetch(_ entry: VersionManifest.Entry) async throws -> MinecraftVersion {
        let response = try await client.send(HTTPRequest(url: entry.url))

        if !entry.sha1.isEmpty {
            let actual = SHA1Digest.hexDigest(of: response.data)
            guard actual == entry.sha1.lowercased() else {
                throw VersionServiceError.checksumMismatch(
                    expected: entry.sha1,
                    actual: actual,
                    url: entry.url
                )
            }
        }

        do {
            return try LauncherJSON.makeDecoder().decode(MinecraftVersion.self, from: response.data)
        } catch {
            throw VersionServiceError.malformedManifest(
                "\(entry.id)：\(error.localizedDescription)"
            )
        }
    }
}
