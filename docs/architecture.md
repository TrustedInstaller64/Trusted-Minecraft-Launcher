# Trusted Minecraft Launcher — 架构与接口契约

> 版本：v0.1（骨架草案，待用户确认 UI 后定稿）
> 参考实现：HMCL 3.16.4（`/Users/TrustedInstaller/Documents/Claude Code/HMCL-3.16.4`）——行为权威
> 风格与架构范本：MathAtlas（`/Users/TrustedInstaller/Documents/Xcode/MathAtlas`）——工程与 UI 权威

---

## 1. 目标与边界

把 HMCL 3.16.4 的**全部功能**用原生 Swift/SwiftUI 重写为 macOS 应用，行为对齐 HMCL（版本解析、下载、安装、认证、启动、模组、整合包），界面按 MathAtlas 的设计语言复刻，不"拼正方形"。

**范围内**：Minecraft 版本安装与启动、Java 运行时管理、微软/离线/authlib-injector 认证、模组加载器安装（Forge/NeoForge/Fabric/Quilt/LiteLoader/OptiFine/Cleanroom/LegacyFabric）、资源下载与断点续传、整合包导入导出（Modrinth/CurseForge/MultiMC/Server）、模组/资源包/光影/存档管理、崩溃分析、设置与主题、多语言。

**范围外（本期）**：联机房间（Terracotta）、皮肤渲染 3D 预览、账号绑定第三方服务、自动更新（后续阶段）、Windows/Linux 平台适配。

---

## 2. 硬约束

1. **编译验证已授权**：可用 `xcodebuild` 构建 macOS 与 iOS Simulator（含 iPad），但不得为了改工程设置而直接编辑 `project.pbxproj`——用户曾因手改该文件导致 Xcode 无法打开工程。所有工程设置变更必须走 Xcode 图形界面（Computer Use）或由用户操作。
2. **单 app target**，不新增 target、不引入 SPM 依赖（MathAtlas 范式）。
3. 工程启用 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`：**所有类型默认 MainActor**；纯数据模型/编解码/可在后台执行的类型必须显式标 `nonisolated`，与 MathAtlas 的 `nonisolated struct ChatMessage` 一致。
4. Swift language mode 5（工程现为 `SWIFT_VERSION = 5.0`），不使用 Swift 6 严格并发语法糖。
5. 文件同步式 group（`PBXFileSystemSynchronizedRootGroup`）：新增 `.swift` 放进 `Trusted Minecraft Launcher/` 即自动入 target。
6. 新增源文件用英文 ASCII 文件名；注释与用户可见文案用中文。
7. **macOS 关闭 App Sandbox，iOS/iPadOS 保持系统沙盒**。启动器必须 `exec` 任意 `java`、读写共享的 `~/Library/Application Support/minecraft`、把 JVM 子进程的 stdio 接回界面，这些在 App Sandbox 下无法实现（实测：沙盒下启动即触发 `deny(1) user-preference-read` 等拒绝日志）。iOS 侧只做只读实例浏览与配套功能。
8. **控制台日志是排查的第一现场**：改动后除构建验证外，还要用 `log show --last 10m --predicate 'process == "Trusted Minecraft Launcher"' --style compact` 检查运行期错误（沙盒拒绝、XPC 解码告警、崩溃），发现异常必须主动上报给用户。

---

## 3. 目录结构

```
Trusted Minecraft Launcher/          ← 同步 group，以下全部自动入 target
├── App/
│   ├── TrustedMinecraftLauncherApp.swift   @main + 窗口/命令
│   ├── AppDelegate.swift                   NSApplicationDelegate（窗口、激活策略）
│   └── AppEnvironment.swift                依赖装配（唯一构造点）
├── Models/                          纯领域模型，nonisolated，无 I/O
│   ├── Version/MinecraftVersion.swift      版本 JSON 模型（对应 HMCL Version）
│   ├── Version/Library.swift                库与 native 描述
│   ├── Version/Arguments.swift              游戏/JVM 参数与规则
│   ├── Version/AssetIndex.swift             资源索引
│   ├── Version/DownloadInfo.swift           下载信息
│   ├── Instance/GameInstance.swift          实例（目录+版本+加载器摘要）
│   ├── Instance/ModLoader.swift             枚举与版本信息
│   ├── Account/Account.swift                账号模型（三类）
│   ├── Java/JavaRuntime.swift               运行时模型
│   ├── Modpack/ModpackManifest.swift        整合包清单
│   └── Common/…                             错误、结果、通用编解码
├── Core/                            服务层，可 I/O、可并发，不含 UI
│   ├── Layout/LauncherLayout.swift          目录布局常量与推导
│   ├── Layout/GameRepository.swift          版本发现/解析/classpath
│   ├── Layout/ConfigurationStore.swift      配置读写（原子+备份）
│   ├── Net/HTTPClient.swift                 统一请求、重试、代理
│   ├── Net/DownloadProvider.swift           Mojang / BMCLAPI / 镜像
│   ├── Net/DownloadSources.swift            源注册表
│   ├── Net/CacheRepository.swift            ETag/Last-Modified 缓存
│   ├── Net/FileDownloader.swift             分块、断点续传、校验
│   ├── Net/DownloadList.swift               批量下载与并发
│   ├── Install/GameInstaller.swift          版本 jar/库/资源安装
│   ├── Install/LoaderInstallers/*.swift     各加载器安装器
│   ├── Install/JavaInstaller.swift          Java 运行时获取
│   ├── Install/ModpackInstaller.swift       整合包导入
│   ├── Install/ModpackExporter.swift        整合包导出
│   ├── Auth/MicrosoftAuth.swift             OAuth 设备码/授权码
│   ├── Auth/XboxLive.swift                  XBL/XSTS 链
│   ├── Auth/MinecraftServices.swift         profile/entitlements
│   ├── Auth/AuthlibInjector.swift           第三方认证服务器
│   ├── Launch/LaunchCommandBuilder.swift    命令行拼装
│   ├── Launch/NativesExtractor.swift        native 解压
│   ├── Launch/GameProcess.swift             进程、日志流、退出
│   ├── Launch/LaunchScriptWriter.swift      .sh/.command 脚本
│   ├── Java/JavaLocator.swift               本机扫描
│   ├── Addon/AddonScanner.swift             jar 元数据识别
│   └── Support/CrashAnalyzer.swift          崩溃报告分析
├── Stores/                          可观察状态，@MainActor
│   ├── LauncherSettings.swift               全局设置（didSet 持久化）
│   ├── InstanceStore.swift                  实例列表与选中
│   ├── AccountStore.swift                   账号列表与当前账号
│   ├── JavaStore.swift                      运行时列表
│   ├── DownloadCenter.swift                 任务树与聚合进度
│   ├── GameSession.swift                    运行中的游戏会话
│   └── AppState.swift                       跨页状态（导航、模态）
├── Views/                           页面
│   ├── Shell/RootView.swift
│   ├── Sidebar/SidebarView.swift
│   ├── Instances/{InstanceListView,InstanceDetailView}.swift
│   ├── Download/{VersionListView,LoaderPickerView}.swift
│   ├── Accounts/{AccountListView,AddAccountView}.swift
│   ├── Settings/{SettingsView,JavaSettingsView,DownloadSettingsView}.swift
│   ├── Mods/{AddonListView,ModpackImportView}.swift
│   ├── Logs/{LogConsoleView,CrashReportView}.swift
│   └── About/AboutView.swift
├── Components/                      设计系统与可复用件
│   ├── Accent.swift  GlassEffectView.swift  CardView.swift
│   ├── SectionHeader.swift  BadgeView.swift  EmptyStateView.swift
│   ├── ProgressRow.swift  PathField.swift  CopyableCode.swift
│   └── ...
├── Resources/                       （Localizable.xcstrings、图标、内置 json）
└── docs/                            架构、开发、测试、数据格式
```

> 注：`docs/`、`scripts/` 位于仓库根目录（与 MathAtlas 一致），不进 target。

---

## 4. 分层与依赖规则

| 层 | 允许依赖 | 禁止 |
|---|---|---|
| `Models/` | Foundation | I/O、网络、SwiftUI、AppKit |
| `Core/` | Models、Foundation、Darwin/Compression | SwiftUI、AppKit（`LaunchScriptWriter`/`GameProcess` 除外） |
| `Stores/` | Models、Core、Observation | SwiftUI 视图类型、AppKit |
| `Views/` | Stores、Components、Models | 直接做网络/文件 I/O（除 NSOpenPanel 等系统面板） |
| `Components/` | SwiftUI、AppKit、Accent | 业务类型 |

四层单向依赖。视图只做三件事：收集输入、调用 store 方法、展示错误。

---

## 5. 核心领域模型（契约）

```swift
// Models/Version/MinecraftVersion.swift
nonisolated struct MinecraftVersion: Codable, Identifiable, Sendable {
    var id: String
    var version: String?            // 人类可读版本号（如 "1.20.1"）
    var type: String                // release / snapshot / old_beta / …
    var inheritsFrom: String?
    var mainClass: String?
    var minecraftArguments: String? // 旧格式
    var arguments: Arguments?       // 新格式
    var libraries: [Library]
    var assetIndex: AssetIndex?
    var assets: String?
    var downloads: [String: DownloadInfo]
    var javaVersion: JavaVersion?
    var logging: Logging?
    var complianceLevel: Int?
    var releaseTime: Date?
    var time: Date?
    var priority: Int               // HMCL 用 0/30000 区分 MC 与加载器
    var hidden: Bool
    var patches: [MinecraftVersion] // 加载器补丁
}
extension MinecraftVersion {
    func resolved(using provider: VersionProvider) throws -> MinecraftVersion
    func resolvedPreservingPatches(using provider: VersionProvider) throws -> MinecraftVersion
}
```

```swift
nonisolated protocol VersionProvider {
    func version(id: String) throws -> MinecraftVersion?
}
```

```swift
// Models/Version/Library.swift
nonisolated struct Library: Codable, Hashable, Sendable {
    var name: String                      // "org.lwjgl:lwjgl:3.3.1"
    var downloads: LibraryDownloads?
    var url: String?
    var natives: [String: String]?
    var extract: ExtractRule?
    var rules: [Rule]?
    var hint: String?                     // "local" → 实例内库
    var fileName: String?
    var checksums: [String: String]?
}
extension Library {
    var isNative: Bool
    func path(for platform: Platform) -> String
    func resolvedURL(_ defaultBase: URL) -> URL?
}
```

```swift
// Models/Instance/GameInstance.swift
nonisolated struct GameInstance: Identifiable, Codable, Hashable, Sendable {
    var id: String                // = 目录名（版本 id）
    var directoryName: String
    var versionId: String
    var displayName: String
    var loader: ModLoader?        // 从 mainClass/patches 推断
    var loaderVersion: String?
    var gameVersion: String?
    var javaPath: String?         // nil = 自动
    var memory: MemorySettings
    var jvmArguments: [String]
    var gameArguments: [String]
    var environmentVariables: [String: String]
    var preLaunchCommand: String?
    var postExitCommand: String?
}
```

```swift
// Models/Account/Account.swift
nonisolated enum AccountKind: String, Codable, Sendable { case microsoft, offline, authlibInjector }

nonisolated struct Account: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var kind: AccountKind
    var username: String          // 游戏内名称
    var uuid: UUID
    var accessToken: String?
    var refreshToken: String?
    var expiresAt: Date?
    var authServer: String?       // authlib-injector
    var skinModel: SkinModel
}
```

```swift
// Core/Net/DownloadProvider.swift
nonisolated protocol DownloadProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    func versionManifest() -> URL
    func versionJSON(id: String, url: URL?) -> URL
    func assetIndex(id: String, hash: String) -> URL
    func assetObject(hash: String) -> URL
    func library(_ path: String, fallback: URL) -> URL
    func javaList(platform: String) -> URL?
}
```

```swift
// Core/Net/FileDownloader.swift
protocol FileDownloader {
    /// 断点续传 + 期望校验；已存在且校验通过直接返回。
    func download(from url: URL,
                  to destination: URL,
                  expected: Checksum?,
                  progress: @escaping @Sendable (Int64, Int64) -> Void) async throws
}

nonisolated struct Checksum: Sendable { var algorithm: Algorithm; var value: String }
```

```swift
// Core/Launch/LaunchCommandBuilder.swift
nonisolated struct LaunchOptions: Sendable {
    var javaExecutable: URL
    var javaVersion: Int
    var memory: MemorySettings
    var jvmArguments: [String]
    var gameArguments: [String]
    var environment: [String: String]
    var workingDirectory: URL
    var nativeDirectory: URL
    var width: Int?, height: Int?
    var fullscreen: Bool
    var serverAddress: String?
}

struct LaunchCommand: Sendable {
    var executable: URL
    var arguments: [String]
    var environment: [String: String]
    var workingDirectory: URL
}

protocol LaunchCommandBuilding {
    func build(version: MinecraftVersion, account: Account,
               options: LaunchOptions) throws -> LaunchCommand
}
```

---

## 6. 服务契约

```swift
// Core/Layout/GameRepository.swift
protocol GameRepository {
    var root: URL { get }
    func versionDirectory(_ id: String) -> URL
    func versionJSON(_ id: String) -> URL
    func versionJar(_ id: String) -> URL
    func librariesDirectory() -> URL
    func assetsDirectory() -> URL
    func nativeDirectory(_ id: String, platform: Platform) -> URL
    func discoveredVersions() throws -> [String]
    func readVersion(_ id: String) throws -> MinecraftVersion
    func classpath(for version: MinecraftVersion) -> [URL]
    func save(_ version: MinecraftVersion) throws
}
```

```swift
// Core/Install/GameInstaller.swift
protocol GameInstaller {
    func ensureComplete(_ version: MinecraftVersion, integrityCheck: Bool) async throws
}
```

```swift
// Core/Auth/…
protocol AuthService {
    func beginDeviceCodeFlow() async throws -> DeviceCodeChallenge
    func pollForToken(_ challenge: DeviceCodeChallenge) async throws -> Account
    func refresh(_ account: Account) async throws -> Account
    func validate(_ account: Account) async throws -> Bool
}
```

```swift
// Core/Launch/GameProcess.swift
@MainActor final class GameProcess {
    private(set) var isRunning: Bool
    private(set) var recentLines: [String]        // 环形缓冲
    func start(_ command: LaunchCommand) throws
    func stop() async
    var onExit: ((Int32) -> Void)?
    var onOutput: ((String) -> Void)?
}
```

---

## 7. 状态层契约（Stores）

```swift
@MainActor @Observable final class LauncherSettings {
    // 每个字段 didSet 写入 UserDefaults（MathAtlas AppSettings 范式）
    var gameDirectory: URL
    var downloadSourceID: String
    var language: AppLanguage
    var theme: ThemeMode
    var maxConcurrentDownloads: Int
    var autoSelectJava: Bool
    var proxy: ProxyConfiguration
    // 配置写入磁盘走 ConfigurationStore（原子替换 + 备份）
}
```

```swift
@MainActor @Observable final class DownloadCenter {
    private(set) var rootTasks: [LauncherTask]
    var isBusy: Bool
    var aggregateProgress: Double
    func installGame(versionId: String, source: DownloadProvider) -> LauncherTask
    func installLoader(_ loader: ModLoader, into instance: GameInstance) -> LauncherTask
    func cancelAll()
}
```

任务模型（对应 HMCL `Task` DAG，但用 async/await + 可观察树）：

```swift
@MainActor @Observable final class LauncherTask: Identifiable {
    enum State { case ready, running, succeeded, failed, cancelled }
    let id: UUID
    let title: String
    private(set) var state: State
    private(set) var stage: String?
    private(set) var progress: Double        // 0...1，节流 0.5s
    private(set) var children: [LauncherTask]
    private(set) var error: Error?
}
```

**规则**：任务在后台 `Task.detached` 执行；进度通过 `await MainActor.run` 回写；1 秒内多次进度更新做合并（HMCL 的 VarHandle 合并 + 1s 节流等价物）。

---

## 8. 磁盘布局

应用数据目录（`~/Library/Application Support/TrustedMinecraftLauncher/`）：

```
config.json              全局设置
accounts.json            账号（token 明文存 Keychain，其余存此文件）
java/                    下载的 Java 运行时
cache/                   下载缓存（ETag、部分文件 .part）
logs/                    启动器日志
```

游戏目录（默认 `~/Library/Application Support/minecraft/`，可改）：

```
versions/<id>/<id>.json        版本定义
versions/<id>/<id>.jar         客户端 jar
versions/<id>/natives-macos/   解压后的 native
libraries/…                    Maven 布局
assets/{indexes,objects,log_configs,virtual}/…
mods/ resourcepacks/ shaderpacks/ saves/ schematics/ backups/
```

与 HMCL 完全一致，可直接复用现有 `.minecraft`。

---

## 9. 错误与本地化

- 每个业务域一个 `LocalizedError` 枚举（中文 `errorDescription`），视图只展示 `error.localizedDescription`。
- UI 文案全部走 `Locales` 计算属性 + `Localizable.xcstrings`（MathAtlas `LocaleManager` 范式），不硬编码中文到视图。
- 存储层错误必须区分：只读（文件损坏已保留）、权限、磁盘满、校验失败。

---

## 10. 分期计划

| 阶段 | 交付 | 验收（不编译期） |
|---|---|---|
| P0 | 骨架：目录、Models 全量、Layout、ConfigurationStore、Accent/Glass 组件、空 Shell | 类型自洽、文件树符合本文 |
| P1 | 版本解析与仓库：Version JSON 解码、resolve 合并、patches、经典/旧版兼容 | 用 HMCL 真实 json 做解码评审 |
| P2 | 下载引擎：HTTP、多源、缓存、断点续传、校验、批量 | 逐条对照 HMCL FileDownloadTask/DownloadList |
| P3 | 安装：原版安装、资源、库、Java 获取；加载器安装器 | 对照各 InstallTask |
| P4 | 认证：MS OAuth + XBL + profile、离线、authlib | 对照 MicrosoftService/OAuth |
| P5 | 启动：命令拼装、natives、日志、进程、脚本 | 对照 DefaultLauncher 全部占位符 |
| P6 | 模组与整合包：扫描、导入导出 | 对照 modpack 各格式 |
| P7 | UI 全量页面 + 设置 + 崩溃分析 | 目视 + MathAtlas 风格清单 |

---

## 11. 待用户确认

1. UI 页面清单与视觉方向（用户将提供设计）。
2. 默认游戏目录是否用 `~/Library/Application Support/minecraft`。
3. 是否保留 HMCL 的"隐藏版本/patches"概念（建议保留，加载器安装依赖它）。
4. 首期是否需要整合包与模组管理（工作量大，可放 P6）。
