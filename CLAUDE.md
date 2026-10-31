# Trusted Minecraft Launcher

HMCL 3.16.4 的原生 Swift 重写（macOS 为主，iPadOS/iOS 保持可编译）。行为以 HMCL 为准，工程与 UI 风格以 MathAtlas 为准。

## 动工前必读

| 文档 | 内容 |
|---|---|
| [docs/architecture.md](docs/architecture.md) | 目标边界、分层规则、核心契约、磁盘布局、P0–P7 分期 |
| [docs/development.md](docs/development.md) | 代码风格、并发、错误、I/O、网络、日志、UI 设计 token、测试 |
| [docs/handoff.md](docs/handoff.md) | **当前进度、已定决策、踩过的坑、下一步清单** |

## 只读参考（不要在里面对文件做任何修改）

- HMCL 3.16.4：`/Users/TrustedInstaller/Documents/Claude Code/HMCL-3.16.4`（行为权威）
- MathAtlas：`/Users/TrustedInstaller/Documents/Xcode/MathAtlas`（工程与 UI 风格权威）

## 硬性规则

1. **禁止编辑 `project.pbxproj`**。历史上手改该文件导致 Xcode 无法打开工程。工程设置变更只能走 Xcode 图形界面，或告知用户由其操作。
2. 单 app target，**不引入 SPM 依赖**，不加 target。
3. 工程启用 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`：所有类型默认 MainActor；纯数据模型、编解码、I/O、网络类型必须显式标 `nonisolated`。
4. Swift language mode 5（`SWIFT_VERSION = 5.0`），不用 Swift 6 严格并发语法糖。
5. 新增源文件用英文 ASCII 文件名；注释与用户可见文案用中文。
6. macOS 关闭 App Sandbox（`"ENABLE_APP_SANDBOX[sdk=macosx*]" = NO`），iOS/iPadOS 保持系统沙盒。
7. 文件同步式 group：把 `.swift` 放进 `Trusted Minecraft Launcher/` 会自动入 target，无需改工程文件。

## 构建与验证

```bash
# macOS
xcodebuild -project "Trusted Minecraft Launcher.xcodeproj" \
  -scheme "Trusted Minecraft Launcher" \
  -destination 'platform=macOS' -derivedDataPath /tmp/tml-dd build

# iOS + iPadOS（同一产物，TARGETED_DEVICE_FAMILY = 1,2）
xcodebuild -project "Trusted Minecraft Launcher.xcodeproj" \
  -scheme "Trusted Minecraft Launcher" \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/tml-dd-ios build
```

本机**没有安装模拟器 runtime**，只能用 `generic` 目标编译，无法启动模拟器。

## 运行期排查

```bash
log show --last 10m --predicate 'process == "Trusted Minecraft Launcher"' --style compact
```

每次改动除构建外都要查这条日志（沙盒拒绝、XPC 告警、崩溃），发现异常主动上报。

## 代码风格（照 MathAtlas）

```swift
//
//  FileName.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/31.
//

import Foundation

/// 一句话说明职责。对应 HMCL `game/Version.java`。
nonisolated struct Foo { … }
```

- 注释用 `///` 中文，关键实现要注明「对应 HMCL 的哪个类/方法」。
- 每个域一个 `LocalizedError` 枚举，`errorDescription` 全中文。
- 文件 I/O 走注入闭包（`readData` / `writeData`），便于测试注入失败。
- 写入必须原子替换，失败不能破坏原文件。
- 状态层用 `@MainActor @Observable final class`，`didSet` 持久化；视图只收集输入、调用操作、展示错误。
- 禁止用裸 `Rectangle` / `Form` 拼界面；必须有空态、错误态、加载态。

## 当前状态（2026-10-31）

- 模型层：`Platform`、`Rule`、`Arguments`、`Artifact`、`DownloadInfo`、`Library`、`MinecraftVersion`、`Constants`、`AppDirectories`。
- Core 层：`HTTPClient`（重试策略）、`FileDownloader`（`.part` 续传 + SHA-1 + 原子替换）、`JSONCoding`、`VersionManifest` + 两个 Service。
- 尚未实现：`GameRepository`、版本继承 `resolve`、assets 完整性、安装任务编排、启动命令、认证、模组/整合包、UI（`ContentView.swift` 仍是 Xcode 模板）。

## 下一步（按顺序）

1. `GameRepository`：磁盘布局、扫描版本目录、json/目录名纠正、`inheritsFrom` 解析。
2. 版本继承链 `resolve` + patches 合并（对标 HMCL `Version.resolve`）。
3. assets 索引下载、`objects` 校验、virtual/resources 重建。
4. 安装任务编排（对应 HMCL `Task` DAG 与 `DefaultDependencyManager`）。
5. 启动命令构建（占位符表见 docs/handoff.md）。
6. 认证（Microsoft OAuth、离线、authlib-injector）。
7. UI 骨架（MathAtlas 风格：SplitView + 卡片 + GlassEffectView）。

## Git

- 分支 `main`，remote `origin` = `git@github.com:TrustedInstaller64/Trusted-Minecraft-Launcher.git`。
- 提交信息用英文 Conventional Commits，单行小写祈使式，例如 `feat: add version manifest service`。
- 不要 `git commit` 用户未要求的内容，也不要 force push。
