//
//  Platform.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// 运行平台描述。对应 HMCL 的 `Platform`，用于规则判定与资产索引。
///
/// Minecraft 的 version json 用 Mojang 的命名（`osx`、`windows`、`linux`），
/// 与 Swift 的 `ProcessInfo` 命名不同，所有映射集中在这里。
nonisolated struct Platform: Hashable, Sendable, Codable {

    enum OperatingSystem: String, Codable, Sendable, CaseIterable {
        case windows
        case macOS
        case linux
        case unknown

        /// Mojang 规则里的 `os.name`。
        var mojangName: String {
            switch self {
            case .windows: "windows"
            case .macOS:   "osx"
            case .linux:   "linux"
            case .unknown: ""
            }
        }

        /// HMCL 的 `getMojangPlatform` 前缀。
        var assetIndexPrefix: String {
            switch self {
            case .windows: "windows"
            case .macOS:   "mac-os"
            case .linux:   "linux"
            case .unknown: ""
            }
        }
    }

    var operatingSystem: OperatingSystem
    /// Mojang 命名：`x86_64`、`x86`、`arm64`、`arm32`。
    var arch: String
    var version: String

    init(operatingSystem: OperatingSystem, arch: String, version: String) {
        self.operatingSystem = operatingSystem
        self.arch = arch
        self.version = version
    }

    /// 当前机器平台。
    static var current: Platform { Platform(operatingSystem: currentOS, arch: currentArch,
                                            version: ProcessInfo.processInfo.operatingSystemVersionString) }

    static var currentOS: OperatingSystem {
        #if os(macOS)
        .macOS
        #elseif os(Windows)
        .windows
        #elseif os(Linux)
        .linux
        #else
        .unknown
        #endif
    }

    /// 统一成 Mojang 命名，供 `natives` 描述符与 `rules` 匹配。
    static var currentArch: String {
        #if arch(x86_64)
        "x86_64"
        #elseif arch(arm64)
        "arm64"
        #elseif arch(i386)
        "x86"
        #elseif arch(arm)
        "arm32"
        #else
        "unknown"
        #endif
    }

    /// 位宽，用于 `natives` 描述符里的 `bits` 变体。
    var bits: String {
        switch arch {
        case "x86_64", "arm64": "64"
        default: "32"
        }
    }

    /// 与另一平台的兼容关系（同 arch、或 Rosetta 2 之类）。
    func isCompatible(with other: Platform) -> Bool {
        guard operatingSystem == other.operatingSystem else { return false }
        if arch == other.arch { return true }
        // macOS ARM64 可经 Rosetta 2 运行 x86_64；不反向。
        if operatingSystem == .macOS, arch == "arm64", other.arch == "x86_64" { return true }
        // Linux x86_64 可运行 x86。
        if operatingSystem == .linux, arch == "x86_64", other.arch == "x86" { return true }
        return false
    }
}
