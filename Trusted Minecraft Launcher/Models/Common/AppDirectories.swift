//
//  AppDirectories.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import Foundation

/// 启动器在各平台上使用的目录约定。
///
/// 目录访问集中在此处，避免业务层直接拼接沙盒路径：
/// - macOS 与 HMCL 的 `~/.hmcl` 不同，采用系统推荐的 Application Support。
/// - iOS / iPadOS 没有可执行的游戏目录，但仍需要配置、缓存与下载中转目录。
nonisolated enum AppDirectories {

    /// Application Support 下的应用子目录名。
    static let applicationDirectoryName = "TrustedMinecraftLauncher"

    /// 游戏根目录名（仅 macOS 使用）。
    static let gameDirectoryName = "minecraft"

    // MARK: - 应用数据

    /// 应用数据根目录。
    ///
    /// - macOS：`~/Library/Application Support/TrustedMinecraftLauncher`
    /// - iOS / iPadOS：`<sandbox>/Library/Application Support/TrustedMinecraftLauncher`
    static var applicationSupport: URL {
        URL.applicationSupportDirectory
            .appending(path: applicationDirectoryName, directoryHint: .isDirectory)
    }

    // MARK: - 游戏目录

    /// 默认游戏目录。
    ///
    /// macOS 选择与 HMCL 完全一致的路径，以便直接复用已有的 `.minecraft`，
    /// 无需重新下载数十 GB 的资源。iOS / iPadOS 无法运行 Java 版，退化为
    /// 沙盒 `Documents/minecraft`，仅用于存放导出的配置或将来共享的实例清单。
    static var defaultGameDirectory: URL {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/\(gameDirectoryName)", directoryHint: .isDirectory)
        #else
        URL.documentsDirectory
            .appending(path: gameDirectoryName, directoryHint: .isDirectory)
        #endif
    }

    // MARK: - 工具

    /// 确保目录存在（幂等）。调用方应在写入前执行。
    static func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}
