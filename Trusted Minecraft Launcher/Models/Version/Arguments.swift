//
//  Arguments.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// version json 里的一条启动参数。对应 HMCL `game/Argument.java`。
///
/// 形态有两种：
/// - 纯字符串：`"-cp"`、`"${classpath}"`
/// - 带条件对象：`{ "rules": [...], "value": "..." | ["...", "..."] }`
nonisolated enum Argument: Codable, Hashable, Sendable {

    struct Conditional: Codable, Hashable, Sendable {
        var rules: [Rule]
        var value: [String]

        init(rules: [Rule] = [], value: [String]) {
            self.rules = rules
            self.value = value
        }

        /// 条件命中时返回全部 value；每个 value 是**一个**命令行 token，不再按空格切分。
        func values(_ platform: Platform, enabledFeatures: Set<String>) -> [String] {
            Rule.isAllowed(rules, platform: platform, enabledFeatures: enabledFeatures) ? value : []
        }
    }

    case plain(String)
    case conditional(Conditional)

    /// 该参数在当前环境下展开出的 token 列表。
    func values(_ platform: Platform, enabledFeatures: Set<String> = []) -> [String] {
        switch self {
        case .plain(let value): [value]
        case .conditional(let conditional): conditional.values(platform, enabledFeatures: enabledFeatures)
        }
    }

    // MARK: - Codable

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let string = try? single.decode(String.self) {
            self = .plain(string)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rules = try container.decodeIfPresent([Rule].self, forKey: .rules) ?? []
        let value: [String]
        if let string = try? container.decode(String.self, forKey: .value) {
            value = [string]
        } else {
            value = try container.decode([String].self, forKey: .value)
        }
        self = .conditional(Conditional(rules: rules, value: value))
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .plain(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .conditional(let conditional):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(conditional.rules, forKey: .rules)
            try container.encode(conditional.value, forKey: .value)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case rules
        case value
    }
}

/// version json 的 `arguments` 字段。对应 HMCL `game/Arguments.java`。
nonisolated struct Arguments: Codable, Hashable, Sendable {

    var game: [Argument]
    var jvm: [Argument]

    init(game: [Argument] = [], jvm: [Argument] = []) {
        self.game = game
        self.jvm = jvm
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        game = try container.decodeIfPresent([Argument].self, forKey: .game) ?? []
        jvm = try container.decodeIfPresent([Argument].self, forKey: .jvm) ?? []
    }

    /// 子版本与父版本合并：子在前，父在后（子版本先出现的参数优先）。
    static func merge(_ child: Arguments?, _ parent: Arguments?) -> Arguments {
        Arguments(game: (child?.game ?? []) + (parent?.game ?? []),
                  jvm: (child?.jvm ?? []) + (parent?.jvm ?? []))
    }

    private enum CodingKeys: String, CodingKey {
        case game
        case jvm
    }
}

/// 参数占位符替换。对应 HMCL `Arguments.parseArguments` 里的 `${...}` 处理。
nonisolated enum ArgumentSubstitution {

    /// 把 `${key}` 替换为 `values[key]`；找不到的占位符原样保留（与 HMCL 一致）。
    static func apply(_ token: String, values: [String: String]) -> String {
        guard token.contains("${") else { return token }
        var result = ""
        result.reserveCapacity(token.count)
        var index = token.startIndex
        while index < token.endIndex {
            if token[index] == "$", token.index(after: index) < token.endIndex,
               token[token.index(after: index)] == "{" {
                guard let end = token[token.index(index, offsetBy: 2)...].firstIndex(of: "}") else {
                    result.append(contentsOf: token[index...])
                    break
                }
                let key = String(token[token.index(index, offsetBy: 2)..<end])
                if let value = values[key] {
                    result += value
                } else {
                    result += "${\(key)}"
                }
                index = token.index(after: end)
            } else {
                result.append(token[index])
                index = token.index(after: index)
            }
        }
        return result
    }

    /// 展开参数列表并替换占位符。
    static func expand(_ arguments: [Argument], platform: Platform,
                       enabledFeatures: Set<String> = [],
                       values: [String: String]) -> [String] {
        arguments
            .flatMap { $0.values(platform, enabledFeatures: enabledFeatures) }
            .map { apply($0, values: values) }
    }
}
