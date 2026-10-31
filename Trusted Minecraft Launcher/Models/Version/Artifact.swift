//
//  Artifact.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//

import Foundation

/// Maven 坐标 `group:artifact:version[:classifier][@extension]`。
/// 对应 HMCL `game/Artifact.java`。
nonisolated struct Artifact: Hashable, Sendable, CustomStringConvertible {

    var group: String
    var artifact: String
    var version: String
    var classifier: String?
    var `extension`: String

    init(group: String, artifact: String, version: String,
         classifier: String? = nil, extension: String = "jar") {
        self.group = group
        self.artifact = artifact
        self.version = version
        self.classifier = classifier
        self.extension = `extension`
    }

    /// 解析 `org.lwjgl:lwjgl:3.3.3:natives-macos` 或 `foo:bar:1.0@zip`。
    init?(name: String) {
        guard !name.isEmpty else { return nil }

        var body = name
        var ext = "jar"
        if let at = name.lastIndex(of: "@") {
            body = String(name[..<at])
            ext = String(name[name.index(after: at)...])
        }

        let parts = body.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3 else { return nil }
        self.group = parts[0]
        self.artifact = parts[1]
        self.version = parts[2]
        self.classifier = parts.count >= 4 && !parts[3].isEmpty ? parts[3] : nil
        self.extension = ext
    }

    /// `org/lwjgl/lwjgl/3.3.3/lwjgl-3.3.3-natives-macos.jar`
    var path: String {
        var result = group.replacingOccurrences(of: ".", with: "/") + "/" + artifact + "/" + version + "/"
        result += fileName
        return result
    }

    var fileName: String {
        var result = artifact + "-" + version
        if let classifier, !classifier.isEmpty {
            result += "-" + classifier
        }
        return result + "." + `extension`
    }

    var description: String {
        var result = group + ":" + artifact + ":" + version
        if let classifier, !classifier.isEmpty {
            result += ":" + classifier
        }
        if `extension` != "jar" {
            result += "@" + `extension`
        }
        return result
    }

    /// 只替换 classifier，其余不变（用于 natives 版本）。
    func withClassifier(_ classifier: String?) -> Artifact {
        Artifact(group: group, artifact: artifact, version: version,
                 classifier: classifier, extension: `extension`)
    }
}
