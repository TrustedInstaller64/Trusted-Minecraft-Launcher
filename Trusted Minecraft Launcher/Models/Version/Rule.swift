//
//  Rule.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// version json 里的 `rules` 条目。对应 HMCL `game/Rule.java`。
///
/// 判定顺序与官方启动器一致：从 `false` 开始，逐条匹配，最后一条命中规则的
/// `action` 决定结果。空 `rules` 表示无条件允许。
nonisolated struct Rule: Codable, Hashable, Sendable {

    enum Action: String, Codable, Sendable {
        case allow
        case disallow
    }

    struct OperatingSystem: Codable, Hashable, Sendable {
        /// `windows` / `osx` / `linux`。历史 json 里也出现过 `macos`。
        var name: String?
        /// 版本正则，极少使用。
        var version: String?
        /// `x86` / `x86_64` / `arm64`。
        var arch: String?

        init(name: String? = nil, version: String? = nil, arch: String? = nil) {
            self.name = name
            self.version = version
            self.arch = arch
        }
    }

    var action: Action
    var os: OperatingSystem?
    var features: [String: Bool]?

    init(action: Action = .allow, os: OperatingSystem? = nil, features: [String: Bool]? = nil) {
        self.action = action
        self.os = os
        self.features = features
    }

    /// 这条规则本身是否命中当前环境。
    ///
    /// - Parameter enabledFeatures: 已启用的特性（如 `has_custom_resolution`、
    ///   `is_demo_user`）。json 里声明为 `true` 的特性必须启用，
    ///   声明为 `false` 的特性必须未启用。
    func matches(_ platform: Platform, enabledFeatures: Set<String> = []) -> Bool {
        if let os {
            if let name = os.name {
                let expected = name == "macos" ? "osx" : name
                guard expected == platform.operatingSystem.mojangName else { return false }
            }
            if let arch = os.arch, arch != platform.arch {
                // 官方 json 对 32 位写过 `x86`，对 ARM 写过 `arm64`，都是精确匹配。
                return false
            }
            if let version = os.version, !version.isEmpty {
                guard platform.version.range(of: version, options: .regularExpression) != nil else {
                    return false
                }
            }
        }
        if let features {
            for (feature, expected) in features {
                let isEnabled = enabledFeatures.contains(feature)
                if isEnabled != expected { return false }
            }
        }
        return true
    }

    /// 整组规则的判定结果。
    static func isAllowed(_ rules: [Rule]?, platform: Platform,
                          enabledFeatures: Set<String> = []) -> Bool {
        guard let rules, !rules.isEmpty else { return true }
        var allowed = false
        for rule in rules where rule.matches(platform, enabledFeatures: enabledFeatures) {
            allowed = rule.action == .allow
        }
        return allowed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        action = try container.decodeIfPresent(Action.self, forKey: .action) ?? .allow
        os = try container.decodeIfPresent(OperatingSystem.self, forKey: .os)
        features = try container.decodeIfPresent([String: Bool].self, forKey: .features)
    }
}
