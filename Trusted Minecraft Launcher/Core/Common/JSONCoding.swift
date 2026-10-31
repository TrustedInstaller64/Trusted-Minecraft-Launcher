//
//  JSONCoding.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import Foundation

/// 启动器统一的 JSON 编解码配置。
///
/// Mojang 的元数据使用 Java 风格的时间戳（`2024-04-23T09:12:32+00:00`），
/// Foundation 默认策略无法解析，因此集中在这里定义，避免每个模型各写一套。
nonisolated enum LauncherJSON {

    /// 解码器：容忍带/不带毫秒的 ISO 8601 时间戳。
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)

            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
                return date
            }
            if let date = try? Date.ISO8601FormatStyle().parse(string) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "无法解析时间戳：\(string)"
            )
        }
        return decoder
    }

    /// 编码器：键排序 + 缩进，便于人工 diff 与问题排查。
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
