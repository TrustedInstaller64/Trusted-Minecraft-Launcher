//
//  DownloadInfo.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// version json 中任意一条可下载项。对应 HMCL `game/DownloadInfo.java`。
nonisolated struct DownloadInfo: Codable, Hashable, Sendable {

    /// 相对仓库根的路径（libraries/assets 条目携带）。版本 jar 条目没有。
    var path: String?
    var url: String
    var sha1: String?
    var size: Int?

    init(path: String? = nil, url: String, sha1: String? = nil, size: Int? = nil) {
        self.path = path
        self.url = url
        self.sha1 = sha1
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        path = try container.decodeIfPresent(String.self, forKey: .path)
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        sha1 = try container.decodeIfPresent(String.self, forKey: .sha1)
        size = try container.decodeIfPresent(Int.self, forKey: .size)
    }

    var isUsable: Bool { !url.isEmpty }
}

/// version json `downloads` 的键。对应 HMCL `game/DownloadType.java`。
///
/// json 里键名是小写带下划线的形式，这里用 rawValue 保持原样。
nonisolated enum DownloadType: String, Codable, Sendable, CaseIterable {

    case client
    case server
    case windowsServer = "windows_server"
    case clientMappings = "client_mappings"
    case serverMappings = "server_mappings"
    case clientSlim = "client_slim"
    case serverSlim = "server_slim"
    case clientArm64 = "client_arm64"
}
