//
//  MinecraftVersion.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// 一个可启动实例的 version json。对应 HMCL `game/Version.java`。
///
/// 该类型是纯数据：既可能来自 `versions/<id>/<id>.json`，也可能是
/// `resolve` 之后内存里的合并结果（`isResolved == true`）。
nonisolated struct MinecraftVersion: Codable, Hashable, Sendable, Identifiable {

    // MARK: - 原始字段

    var id: String
    var version: String?
    var type: String?
    /// 合并顺序：数值小的先合并（原版 0，模组加载器 30000）。
    var priority: Int
    /// 1.13 之前的启动参数（一整条字符串，需要按引号切分）。
    var minecraftArguments: String?
    var arguments: Arguments?
    var mainClass: String?
    var inheritsFrom: String?
    /// 复用的版本 jar 名，缺省等于 `id`。
    var jar: String?
    var assetIndex: AssetIndex?
    /// 旧字段：资产索引名（如 `1.7.10`、`legacy`、`pre-1.6`）。
    var assets: String?
    var complianceLevel: Int?
    var javaVersion: JavaVersion?
    var libraries: [Library]
    var compatibilityRules: [Rule]?
    var downloads: [String: DownloadInfo]?
    var logging: Logging?
    var releaseTime: String?
    var time: String?
    var minimumLauncherVersion: Int?
    /// 隐藏实例（如 `resolved.<id>` 这类中间产物）。
    var hidden: Bool
    /// 模组加载器写入的补丁列表。
    var patches: [MinecraftVersion]

    init(id: String) {
        self.id = id
        self.priority = MinecraftVersion.priorityMC
        self.libraries = []
        self.hidden = false
        self.patches = []
    }

    static let priorityMC = 0
    static let priorityLoader = 30000

    // MARK: - 派生属性

    var isModified: Bool { priority != MinecraftVersion.priorityMC }

    /// 当前平台的版本 jar 下载信息。
    var clientDownload: DownloadInfo? {
        if let download = downloads?[DownloadType.client.rawValue], download.isUsable {
            return download
        }
        let jarName = jar ?? id
        return DownloadInfo(url: Constants.defaultVersionDownloadURL + jarName + "/" + jarName + ".jar")
    }

    var mainClassRequired: String {
        mainClass ?? ""
    }

    /// 旧版资产索引：按内置 hash 表补全下载信息。
    var effectiveAssetIndex: AssetIndex? {
        if let assetIndex { return assetIndex }
        let assetsName = assets ?? "legacy"
        guard let hash = Constants.legacyAssetIndexHashes[assetsName] else { return nil }
        return AssetIndex(id: assetsName,
                          sha1: hash,
                          size: nil,
                          totalSize: nil,
                          url: Constants.defaultIndexURL + hash + "/" + assetsName + ".json")
    }

    var assetIndexName: String { effectiveAssetIndex?.id ?? assets ?? "legacy" }

    // MARK: - 合并

    /// 把父版本合并进当前版本（子优先）。对应 HMCL `Version.merge`。
    func merging(parent: MinecraftVersion) -> MinecraftVersion {
        var merged = self
        merged.version = version ?? parent.version
        merged.type = type ?? parent.type
        merged.minecraftArguments = minecraftArguments ?? parent.minecraftArguments
        merged.arguments = Arguments.merge(arguments, parent.arguments)
        merged.mainClass = mainClass ?? parent.mainClass
        merged.assetIndex = assetIndex ?? parent.assetIndex
        merged.assets = assets ?? parent.assets
        merged.complianceLevel = complianceLevel ?? parent.complianceLevel
        merged.javaVersion = javaVersion ?? parent.javaVersion
        merged.libraries = libraries + parent.libraries
        merged.compatibilityRules = compatibilityRules ?? parent.compatibilityRules
        if let parentDownloads = parent.downloads {
            var downloads = parentDownloads
            if let own = self.downloads {
                for (key, value) in own { downloads[key] = value }
            }
            merged.downloads = downloads
        }
        merged.logging = logging ?? parent.logging
        merged.releaseTime = releaseTime ?? parent.releaseTime
        merged.time = time ?? parent.time
        merged.minimumLauncherVersion = max(minimumLauncherVersion ?? 0,
                                             parent.minimumLauncherVersion ?? 0)
        merged.jar = jar ?? parent.jar
        return merged
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id, version, type, priority, minecraftArguments, arguments, mainClass
        case inheritsFrom, jar, assetIndex, assets, complianceLevel, javaVersion
        case libraries, compatibilityRules, downloads, logging, releaseTime, time
        case minimumLauncherVersion, hidden, patches
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? MinecraftVersion.priorityMC
        minecraftArguments = try c.decodeIfPresent(String.self, forKey: .minecraftArguments)
        arguments = try c.decodeIfPresent(Arguments.self, forKey: .arguments)
        mainClass = try c.decodeIfPresent(String.self, forKey: .mainClass)
        inheritsFrom = try c.decodeIfPresent(String.self, forKey: .inheritsFrom)
        jar = try c.decodeIfPresent(String.self, forKey: .jar)
        assetIndex = try c.decodeIfPresent(AssetIndex.self, forKey: .assetIndex)
        assets = try c.decodeIfPresent(String.self, forKey: .assets)
        complianceLevel = try c.decodeIfPresent(Int.self, forKey: .complianceLevel)
        javaVersion = try c.decodeIfPresent(JavaVersion.self, forKey: .javaVersion)
        libraries = try c.decodeIfPresent([Library].self, forKey: .libraries) ?? []
        compatibilityRules = try c.decodeIfPresent([Rule].self, forKey: .compatibilityRules)
        downloads = try c.decodeIfPresent([String: DownloadInfo].self, forKey: .downloads)
        logging = try c.decodeIfPresent(Logging.self, forKey: .logging)
        releaseTime = try c.decodeIfPresent(String.self, forKey: .releaseTime)
        time = try c.decodeIfPresent(String.self, forKey: .time)
        minimumLauncherVersion = try c.decodeIfPresent(Int.self, forKey: .minimumLauncherVersion)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        patches = try c.decodeIfPresent([MinecraftVersion].self, forKey: .patches) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(type, forKey: .type)
        if priority != MinecraftVersion.priorityMC { try c.encode(priority, forKey: .priority) }
        try c.encodeIfPresent(minecraftArguments, forKey: .minecraftArguments)
        try c.encodeIfPresent(arguments, forKey: .arguments)
        try c.encodeIfPresent(mainClass, forKey: .mainClass)
        try c.encodeIfPresent(inheritsFrom, forKey: .inheritsFrom)
        try c.encodeIfPresent(jar, forKey: .jar)
        try c.encodeIfPresent(assetIndex, forKey: .assetIndex)
        try c.encodeIfPresent(assets, forKey: .assets)
        try c.encodeIfPresent(complianceLevel, forKey: .complianceLevel)
        try c.encodeIfPresent(javaVersion, forKey: .javaVersion)
        if !libraries.isEmpty { try c.encode(libraries, forKey: .libraries) }
        try c.encodeIfPresent(compatibilityRules, forKey: .compatibilityRules)
        try c.encodeIfPresent(downloads, forKey: .downloads)
        try c.encodeIfPresent(logging, forKey: .logging)
        try c.encodeIfPresent(releaseTime, forKey: .releaseTime)
        try c.encodeIfPresent(time, forKey: .time)
        try c.encodeIfPresent(minimumLauncherVersion, forKey: .minimumLauncherVersion)
        if hidden { try c.encode(hidden, forKey: .hidden) }
        if !patches.isEmpty { try c.encode(patches, forKey: .patches) }
    }
}

// MARK: - 嵌套结构

/// `assetIndex` 字段。
nonisolated struct AssetIndex: Codable, Hashable, Sendable {
    var id: String
    var sha1: String?
    var size: Int?
    var totalSize: Int?
    var url: String?

    init(id: String, sha1: String? = nil, size: Int? = nil, totalSize: Int? = nil, url: String? = nil) {
        self.id = id
        self.sha1 = sha1
        self.size = size
        self.totalSize = totalSize
        self.url = url
    }
}

/// `javaVersion` 字段：声明该版本需要的 Java 主版本。
nonisolated struct JavaVersion: Codable, Hashable, Sendable {
    var component: String?
    var majorVersion: Int

    init(component: String? = nil, majorVersion: Int) {
        self.component = component
        self.majorVersion = majorVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        component = try c.decodeIfPresent(String.self, forKey: .component)
        majorVersion = try c.decodeIfPresent(Int.self, forKey: .majorVersion) ?? 8
    }
}

/// `logging` 字段：游戏内 log4j 配置文件的下载项。
nonisolated struct Logging: Codable, Hashable, Sendable {
    struct Client: Codable, Hashable, Sendable {
        /// 传给游戏的 `-Dlog4j.configurationFile=${path}`。
        var argument: String
        var file: DownloadInfo?
        var type: String?
        var id: String?
    }

    var client: Client?

    var isUsingLog4j: Bool { client != nil }
}
