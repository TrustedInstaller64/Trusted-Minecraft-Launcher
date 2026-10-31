//
//  Library.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// version json 的 `libraries` 条目。对应 HMCL `game/Library.java`。
nonisolated struct Library: Codable, Hashable, Sendable {

    struct Downloads: Codable, Hashable, Sendable {
        var artifact: DownloadInfo?
        var classifiers: [String: DownloadInfo]?

        init(artifact: DownloadInfo? = nil, classifiers: [String: DownloadInfo]? = nil) {
            self.artifact = artifact
            self.classifiers = classifiers
        }
    }

    struct Extract: Codable, Hashable, Sendable {
        var exclude: [String]

        init(exclude: [String] = []) {
            self.exclude = exclude
        }

        /// 该相对路径是否应从 natives 压缩包里排除（HMCL `ExtractRule.shouldExtract`）。
        func shouldExtract(_ relativePath: String) -> Bool {
            !exclude.contains { relativePath.hasPrefix($0) }
        }
    }

    /// Maven 坐标，如 `org.lwjgl:lwjgl:3.3.3:natives-macos`。
    var name: String
    var downloads: Downloads?
    /// 自定义仓库地址，缺省用 Mojang 官方 libraries 地址。
    var url: String?
    /// 原生库映射，键是平台描述符（`natives-osx`、`natives-osx-64` 等）。
    var natives: [String: String]?
    var rules: [Rule]?
    var extract: Extract?
    /// `local` 表示库文件随版本放在 `versions/<id>/libraries/` 下。
    var hint: String?
    /// MMCL 的 `MMC-filename`，覆盖默认文件名。
    var fileName: String?
    var checksums: [String]?

    init(name: String, downloads: Downloads? = nil, url: String? = nil,
         natives: [String: String]? = nil, rules: [Rule]? = nil,
         extract: Extract? = nil, hint: String? = nil, fileName: String? = nil,
         checksums: [String]? = nil) {
        self.name = name
        self.downloads = downloads
        self.url = url
        self.natives = natives
        self.rules = rules
        self.extract = extract
        self.hint = hint
        self.fileName = fileName
        self.checksums = checksums
    }

    // MARK: - 派生属性

    /// 基础坐标；`name` 不合法时返回 nil（旧版本 json 偶有脏数据）。
    var artifact: Artifact? { Artifact(name: name) }

    var isLocal: Bool { hint == "local" }

    var isNative: Bool {
        if let natives, !natives.isEmpty { return true }
        return artifact?.classifier?.hasPrefix("native") == true
    }

    var appliesToCurrentEnvironment: Bool {
        Rule.isAllowed(rules, platform: .current)
    }

    /// 当前平台命中的 native classifier；非 native 库或未命中返回 nil。
    func nativeClassifier(for platform: Platform) -> String? {
        guard let natives, !natives.isEmpty else {
            return isNative ? artifact?.classifier : nil
        }
        for descriptor in Library.nativeDescriptors(for: platform) {
            if let classifier = natives[descriptor] {
                return classifier.replacingOccurrences(of: "${arch}", with: platform.bits)
            }
        }
        return nil
    }

    /// 安装路径（相对 libraries 根）。带 `downloads.artifact` 时以其 `path` 为准。
    func path(for platform: Platform) -> String? {
        if let path = downloads?.artifact?.path, !isNative { return path }
        guard let artifact else { return nil }
        if let classifier = nativeClassifier(for: platform) {
            return artifact.withClassifier(classifier).path
        }
        return artifact.path
    }

    /// 下载地址。带 `downloads.artifact` 时以其 `url` 为准。
    func url(for platform: Platform) -> String? {
        if let url = downloads?.artifact?.url, !isNative, !url.isEmpty { return url }
        if let classifier = nativeClassifier(for: platform),
           let classifierInfo = downloads?.classifiers?[classifier], !classifierInfo.url.isEmpty {
            return classifierInfo.url
        }
        guard let path = path(for: platform) else { return nil }
        var base = url ?? Constants.defaultLibraryURL
        if !base.hasSuffix("/") { base += "/" }
        return base + path
    }

    /// 校验值：优先 `downloads`，其次 `checksums` 第一个。
    func sha1(for platform: Platform) -> String? {
        if let sha1 = downloads?.artifact?.sha1, !isNative { return sha1 }
        if let classifier = nativeClassifier(for: platform),
           let sha1 = downloads?.classifiers?[classifier]?.sha1 { return sha1 }
        return checksums?.first
    }

    /// 可能命中的 natives 描述符，按 HMCL 的顺序：无后缀 → 架构 → 位宽，
    /// 每种再试 `""` / `native` / `natives` 前缀。
    static func nativeDescriptors(for platform: Platform) -> [String] {
        let os = platform.operatingSystem.mojangName
        guard !os.isEmpty else { return [] }
        let keys = ["", platform.arch, platform.bits]
        var result: [String] = []
        for key in keys {
            let suffix = key.isEmpty ? "" : "-" + key
            result.append(os + suffix)
            result.append("native-" + os + suffix)
            result.append("natives-" + os + suffix)
        }
        return result
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case name
        case downloads
        case url
        case natives
        case rules
        case extract
        case hint
        case fileName = "MMC-filename"
        case checksums
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        downloads = try container.decodeIfPresent(Downloads.self, forKey: .downloads)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        natives = try container.decodeIfPresent([String: String].self, forKey: .natives)
        rules = try container.decodeIfPresent([Rule].self, forKey: .rules)
        extract = try container.decodeIfPresent(Extract.self, forKey: .extract)
        hint = try container.decodeIfPresent(String.self, forKey: .hint)
        fileName = try container.decodeIfPresent(String.self, forKey: .fileName)
        checksums = try container.decodeIfPresent([String].self, forKey: .checksums)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(downloads, forKey: .downloads)
        try container.encodeIfPresent(url, forKey: .url)
        try container.encodeIfPresent(natives, forKey: .natives)
        try container.encodeIfPresent(rules, forKey: .rules)
        try container.encodeIfPresent(extract, forKey: .extract)
        try container.encodeIfPresent(hint, forKey: .hint)
        try container.encodeIfPresent(fileName, forKey: .fileName)
        try container.encodeIfPresent(checksums, forKey: .checksums)
    }
}
