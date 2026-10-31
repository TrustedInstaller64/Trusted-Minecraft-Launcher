//
//  Constants.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// 全局常量。对应 HMCL `org.jackhuang.hmcl.util.Constants` 与各处硬编码 URL。
nonisolated enum Constants {

    // MARK: - Mozilla 官方端点

    /// 版本列表（version_manifest_v2.json）。
    static let versionManifestURL = "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"
    /// 版本 json 的 `downloads.client.url` 缺失时的兜底前缀。
    static let defaultVersionDownloadURL = "https://launcher.mojang.com/v1/objects/"
    /// libraries 的兜底仓库。
    static let defaultLibraryURL = "https://libraries.minecraft.net/"
    /// 资产索引的兜底前缀（`<hash>/<name>.json`）。
    static let defaultIndexURL = "https://launchermeta.mojang.com/v1/packages/"
    /// 资产对象前缀（`<前两位 hash>/<hash>`）。
    static let defaultResourceURL = "https://resources.download.minecraft.net/"

    /// 旧版（1.7.10 及更早）资产索引的 SHA-1，官方 version json 里已不再提供。
    static let legacyAssetIndexHashes: [String: String] = [
        "1.8":       "f6ad102bcaa53b1a58358f16e376d548d44933ec",
        "14w31a":    "10a2a0e75b03cfb5a7196abbdf43b54f7fa61deb",
        "14w25a":    "32ff354a3be1c4dd83027111e6d79ee4d701d2c0",
        "1.7.4":     "545510a60f526b9aa8a38f9c0bc7a74235d21675",
        "1.7.10":    "1863782e33ce7b584fc45b037325a1964e095d3e",
        "1.7.3":     "f6cf726f4747128d13887010c2cbc44ba83504d9",
        "pre-1.6":   "3d8e55480977e32acd9844e545177e69a52f594b",
        "legacy":    "770572e819335b6c0a053f8378ad88eda189fc14",
    ]
}
