# 开发约定（TMCL）

> 本文件定义"写代码时照什么来"。范式取自 MathAtlas，行为对齐 HMCL 3.16.4。

## 1. 文件与命名

- 文件名：英文 ASCII、大驼峰、与主类型同名（`LaunchCommandBuilder.swift`）。扩展用 `+`（`Array+Safe.swift`），多类型组合用小写（`Accent.swift`）。
- 文件头注释（三行，与 MathAtlas 一致）：

```swift
//
//  GameRepository.swift
//  Trusted Minecraft Launcher
//
//  Created by TrustedInstaller on 2026/10/30.
//
```

- 类型：`UpperCamelCase`；方法/变量：`lowerCamelCase`；常量：`static let`。
- 布尔属性用 `is/has/can/should` 前缀（`isRunning`、`hasUpdate`、`canLaunch`）。
- 业务名词对齐 HMCL 的英文命名（`inheritsFrom`、`assetIndex`、`natives`、`classpath`、`resolvedPreservingPatches`），不要另起中文式意译名。

## 2. 并发与隔离

- 工程默认 `MainActor` 隔离。纯数据模型、DAG 任务、网络请求体一律标 `nonisolated`。
- 后台工作用 `Task.detached` 或 `nonisolated` 方法；回主线程用 `await MainActor.run { }`。
- 长任务必须响应取消：`try Task.checkCancellation()` 出现在循环每一轮与 await 之后。
- 不用 `DispatchQueue.main.asyncAfter` 做业务编排（MathAtlas 的 splash 属于 UI 特例）。

## 3. 状态与数据流

- Store：`@MainActor @Observable final class`，注入方式 `@Environment(Type.self)`。
- 持久化字段统一 `didSet { defaults.set(...) }`；磁盘配置用 `ConfigurationStore` 原子写。
- 视图不持有业务单例；用 `@Environment` 拿 store，或由 AppEnvironment 构造后注入。
- 视图里禁止 `FileManager`/`URLSession`；必须走 Core 服务或 store 方法。
- 破坏性操作先确认（`alert`），执行失败必须把 `localizedDescription` 展示出来，不允许静默 `try?`。

## 4. 错误

- 每个域一个错误枚举，遵循 `LocalizedError`，中文 `errorDescription`：

```swift
enum InstallError: LocalizedError {
    case versionNotFound(String)
    case downloadFailed(URL, underlying: Error)
    case checksumMismatch(expected: String, actual: String)

    var errorDescription: String? { … }
}
```

- 只读态：加载失败时保留原文件、置 `isReadOnly = true`、暴露 `lastError`（MathAtlas `ProblemStore` 范式）。
- 禁止把 `Error` 直接 `print` 了事；要么抛，要么进 `lastError`。

## 5. I/O

- 写入必须原子替换：`Data.write(to:options:.atomic)` 或临时文件 + `FileManager.replaceItemAt`。
- 覆盖前保留备份（`*.backup.json`），失败回滚。
- 路径拼接用 `URL.appending(path:)`，禁止字符串拼 `/`。
- 用户可配置目录必须做穿越校验（拒绝空、`.`、`..`、含 `/`、`\`、NUL）。

## 6. 网络

- 统一走 `HTTPClient`：超时、重试（指数退避 + 抖动）、代理、`User-Agent`。
- 下载：`Range` 续传、`.part` 临时文件、完成后按 SHA-1 校验再改名。
- 缓存：ETag/Last-Modified 存 `cache/`，命中返回本地内容。
- 并发上限默认 4（可配置），单任务失败不影响同批其它任务。

## 7. 日志

- 使用 `LauncherLog`（`os.Logger` 包装 + 文件落盘），分级：debug/info/warning/error。
- 关键路径打点（下载开始/结束、校验失败、进程退出码）必须落盘，供崩溃分析。
- 禁止在视图里 `print` 调试（MathAtlas 的 `print("[STARTUP] …")` 是反例）。

## 8. UI 约定（复刻 MathAtlas）

- 设计 token 集中在 `Components/Accent.swift`：`accent = Color(white: 0.12)`、`bgPrimary`、`bgSecondary`、`border`、`textSecondary`。
- 圆角：卡片 14、容器 10、控件 8、徽章 4、图标块 6。字体：正文 13、次要 11、分节标题 10 semibold（大写）、大标题 15–20。
- 分节标题统一 `Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)`。
- 列表：`ScrollView { LazyVStack(spacing: 12) { … }.padding(16) }`；卡片 `RoundedRectangle(cornerRadius: 14)` + 1px `border` + hover 描边/阴影（0.15s easeInOut）。
- 模态：`.sheet(isPresented:)` + 显式 `.environment(...)`；确认用 `.alert`；面板背景 `GlassEffectView()`。
- 图标按钮统一 `.buttonStyle(.plain)` + `.help("说明")` + `accessibilityIdentifier`。
- 动画：`withAnimation(.spring(response: 0.35, dampingFraction: 0.85))`；页面切换 `.asymmetric(move+opacity)`。
- 禁止用裸 `Rectangle`/默认 `Form` 拼界面；每个页面必须有空态、错误态、加载态。

## 9. 测试

- Swift Testing（`@Test`/`#expect`）为主，UI 流程用 XCTest。
- 纯函数（JSON 解码、版本合并、命令拼装、规则判定）必须有测试；I/O 用注入闭包模拟失败。
- 测试隔离：环境变量指定临时目录，不碰真实游戏目录与 UserDefaults（`AppPreferences.defaults` 范式）。
- `./run_tests.sh` 一键跑全部。

## 10. 注释

- 公开 API 用 `///` 文档注释，写"为什么/约束"，不写"这是什么"。
- 复杂算法处注释引用 HMCL 出处：`/// 见 HMCL DefaultLauncher.generateCommandLine`。
- 中文注释；标识符英文。
