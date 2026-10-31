# 交接说明（Handoff）

> 写给接手本项目的 AI 助手（Claude Code）。
> 生成时间：2026-10-31。项目：Trusted Minecraft Launcher（TMCL）。

## 1. 项目是什么

把 **HMCL 3.16.4**（Java/JavaFX 的 Minecraft 启动器，约 17 万行）用 **原生 Swift/SwiftUI** 重写，macOS 为主平台，iPadOS/iOS 保持可编译。

- 行为权威：`/Users/TrustedInstaller/Documents/Claude Code/HMCL-3.16.4`（只读）
- 风格权威：`/Users/TrustedInstaller/Documents/Xcode/MathAtlas`（只读，工程结构与 UI 设计语言）
- 用户要求：不"拼正方形"式界面；重长期工程健康、可维护、可扩展、模块化；遵循标准 Apple 代码风格。

## 2. 用户已明确的原则

1. UI 复刻 MathAtlas 的设计语言（Liquid Glass 面板、圆角卡片、弹簧动画、SplitView + 侧边栏）。
2. 全量功能分期做，节奏由助手判断。
3. **禁止命令行修改 `project.pbxproj`**（历史上手改导致 Xcode 打不开工程）；工程设置只走 Xcode 图形界面或用户本人操作。
4. 交接后继续遵守：编译验证可用，但每次改动都要查运行期日志。

## 3. 当前状态（2026-10-31 22:50）

| 项 | 状态 |
|---|---|
| macOS 构建 | ✅ BUILD SUCCEEDED |
| iOS / iPadOS（generic Simulator） | ✅ BUILD SUCCEEDED |
| 模拟器 runtime | ❌ 本机未安装，无法启动模拟器 |
| 模板 UI | ❌ `ContentView.swift` / `Item.swift` / `Trusted_Minecraft_LauncherApp.swift` 仍是 Xcode 模板，未替换 |
| 单元测试 | ❌ 尚无 |
| Git | 分支 `main`，remote `origin` 已配置，历史提交 1 个 |

### 已完成的源文件（16 个，约 1800 行）

```
Trusted Minecraft Launcher/
├── Models/Common/Platform.swift          平台与架构判定、Mojang 平台名映射
├── Models/Common/Constants.swift         Mojang 端点、legacy asset index 哈希
├── Models/Common/AppDirectories.swift    跨平台目录（应用数据 / 默认游戏目录）
├── Models/Version/Rule.swift             version json 的 rules 求值
├── Models/Version/Arguments.swift        启动参数与占位符替换
├── Models/Version/Artifact.swift         Maven 坐标
├── Models/Version/DownloadInfo.swift     单个下载条目
├── Models/Version/Library.swift          库、natives 描述符、local 库
├── Models/Version/MinecraftVersion.swift 版本 json 模型 + 合并/继承
├── Core/Networking/HTTPClient.swift      协议 + URLSession 实现 + 指数退避重试
├── Core/Download/FileDownloader.swift    .part 续传 + SHA-1 + 原子替换 + 流式摘要
├── Core/Common/JSONCoding.swift          统一日期解码（Java 风格时间戳）
└── Core/Version/VersionManifest.swift    官方清单 + 元数据拉取（含 SHA-1 校验）
```

## 4. 关键技术决策（含理由）

| 决策 | 理由 |
|---|---|
| macOS 关闭 App Sandbox，iOS 保持 | 启动器必须 `exec` 任意 `java`、读写共享的 `~/Library/Application Support/minecraft`、把子进程 stdio 接回界面；沙盒下实测触发 `deny(1) user-preference-read` 且无法运行游戏 |
| 默认游戏目录 `~/Library/Application Support/minecraft` | 与 HMCL 完全一致，可直接复用用户已有的 `.minecraft`，避免重新下载数十 GB |
| 单 target、无 SPM | MathAtlas 范式，降低工程复杂度与迁移成本 |
| 所有类型默认 MainActor，纯数据/IO 标 `nonisolated` | 工程设置 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`；与 MathAtlas 的 `nonisolated struct` 一致 |
| HTTP 与文件下载分离 | 小 JSON 走 `HTTPClient`（内存）；大文件走 `FileDownloader` 流式写盘，避免整文件进内存 |
| 错误全中文 `LocalizedError` | 直接呈现给用户，无需二次翻译 |
| 目录访问集中在 `AppDirectories` | 避免业务层拼沙盒路径，也便于跨平台 |

## 5. HMCL 关键事实速查（已核对源码，供实现对照）

### 磁盘布局（`DefaultGameRepository`）

```
<gameDir>/versions/<id>/<id>.json          版本描述
<gameDir>/versions/<id>/<id>.jar           客户端 jar（jar 字段缺省 = id）
<gameDir>/versions/<id>/natives-<platform>/ 解压后的 native
<gameDir>/libraries/<maven 路径>            依赖库
<gameDir>/assets/{objects,indexes,log_configs,virtual/<assetId>}
<gameDir>/{saves,backups,schematics,mods,resourcepacks,modpack.json}
```

### 版本继承（`game/Version.java`）

- `priorityMC = 0`、`priorityLoader = 30000`；`patches` 按 priority 升序合并。
- `resolve()` 递归合并父版本；`toPatch()` 产出隐藏的 `resolved.<id>`。
- `minimumLauncherVersion` 取父子最大值；无 `inheritsFrom` 时 `jar = id`。
- 引用不存在的父版本：忽略该版本（HMCL 只 warning）。

### 启动（`launch/DefaultLauncher.java`）

占位符全集：`auth_player_name / auth_session / auth_access_token / auth_uuid / version_name / profile_name / version_type / game_directory / user_type / assets_index_name / user_properties / resolution_width / resolution_height / library_directory / libraries_directory / classpath_separator / primary_jar / primary_jar_name / file_separator / language / game_assets / assets_root / natives_directory`。

- classpath = 所有 `appliesToCurrentEnvironment() && !isNative()` 的库 + 版本 jar。
- macOS 额外 `-Xdock:name` / `-Xdock:icon`；非 Windows 设 `-Duser.home=<gameDir 父目录>`。
- 默认 JVM 参数含 G1 调优（`-XX:+UseG1GC -XX:G1MixedGCCountTarget=5 -XX:G1NewSizePercent=20 -XX:G1ReservePercent=20 -XX:MaxGCPauseMillis=50 -XX:G1HeapRegionSize=32m`）。
- natives 解压：跳过 `.sha1`/`.git`；`useNativeGLFW`/`useNativeOpenAL` 时跳过对应文件。
- 环境变量：`INST_NAME/INST_ID/INST_DIR/INST_MC_DIR/INST_JAVA` + 各模组加载器标志。

### 认证（`auth/microsoft/MicrosoftService.java`）

`login.live.com` 取 access_token → `user.auth.xboxlive.com/user/authenticate`（RPS，`RpsTicket="d="+token`）→ `xsts.auth.xboxlive.com/xsts/authorize`（`SandboxId=RETAIL`、`RelyingParty="rp://api.minecraftservices.com/"`）→ 取 `displayClaims.xui[0].uhs` → `api.minecraftservices.com/authentication/login_with_xbox`（`XBL3.0 x=<uhs>;<xsts>`）→ `entitlements/mcstore`（必须 200）→ `minecraft/profile` 取 uuid/name。

### 任务模型（`task/Task.java`）

DAG：`run()` = dependents → `execute()` → dependencies → 完成事件；`significance` 控制是否显示/记日志；进度 1 秒节流。

### 库安装（`download/DefaultDependencyManager.java`）

`installLibraryAsync` 先 remove 再 add patch；给定 installer 文件时依次尝试 Cleanroom → NeoForge → Forge → OptiFine。

### Java 平台映射（`java/JavaManager.java`）

`mac-os` / `mac-os-arm64`；macOS 可执行文件在 `jre.bundle/Contents/Home/bin/java`；ARM64 通过 Rosetta 2 兼容 x86_64。

## 6. 踩过的坑

1. **`/tmp/hmcl-notes` 已被系统清理**：之前 34 份 HMCL 通读笔记（561 KB，覆盖 929 个 Java 文件）存放于 `/tmp`，一天后消失。教训——笔记必须写在仓库内（建议 `docs/reference/hmcl-notes/`），不要依赖 `/tmp`。
2. **不要在命令行编辑 `project.pbxproj`**：曾因未加引号的 `[sdk=macosx*]` 键导致 `xcodebuild` 报 "Unable to read project"。任何设置改动走 GUI。
3. `write` 之后立刻 `edit` 同一文件会报 "file changed since it was read"，需先 `read` 再改。
4. 本机只有 SDK，没有模拟器 runtime，iOS 只能 `generic` 编译验证。
5. Xcode 控制台里的 `NSXPCDecoder validateAllowedClass` 与 `<decode: bad range>` 属于系统框架 XPC 噪音（我们进程也会打印，但无法在 App 侧修复）；`com.apple.ironwood.support` 那条才是真实问题，已通过关闭沙盒解决。
6. 关闭沙盒只在重新构建后的产物生效；Xcode 里需重新 Run。

## 7. 未决问题（需向用户确认）

1. 主窗口布局：是否按 MathAtlas 的 `NavigationSplitView`（左侧实例列表、右侧详情）？用户曾说「UI 需要我设计」，后来又说「朝着 UI 复刻的方案去做」——两者有张力，动手前应先给出线框让用户确认。
2. 是否保留 HMCL 的隐藏 patches 机制（`resolved.<id>`），还是用更直观的实例模型。
3. 首期是否包含模组加载器安装与整合包（工作量大，建议放到 UI 可用之后）。
4. iOS/iPadOS 的定位：只读实例浏览，还是仅保证可编译。

## 8. 下一步（建议顺序 + 验收标准）

1. **`GameRepository`**：扫描 `versions/`、纠正 json 与目录名不一致、读取 `inheritsFrom`、提供 `getVersionJar` / `getLibraryFile` / `getNativeDirectory`。验收：对一份真实 `.minecraft` 目录能列出全部实例并解析出合并后的版本。
2. **`Version.resolve`**：递归合并父版本 + patches 排序。验收：对含 `inheritsFrom` 的 Fabric 版本，解析结果的 libraries/mainClass 与 HMCL 一致。
3. **assets 完整性**：下载 index、按 hash 校验 `objects`、virtual/resources 重建。验收：缺失对象能被检出并补齐。
4. **安装编排**：把下载/解压/校验拆成可并发、可取消、可汇报进度的任务图。验收：安装 1.21 全程可取消且中断后重跑可续传。
5. **启动命令**：实现占位符替换与 JVM 参数拼装，先做 dry-run 打印命令。验收：与 HMCL 生成的命令逐项对比。
6. **认证**：Microsoft OAuth（device code 或 authorization code + PKCE）。
7. **UI**：先做实例列表 + 启动按钮 + 设置面板的最小闭环，再逐页复刻 MathAtlas 风格。

## 9. 与用户协作的约定

- 每次改动：构建 macOS + iOS → 查运行期日志 → 更新 `docs/` → 简要汇报。
- 有疑问立即问，不要猜测 UI 设计或产品范围。
- 不要在未授权时 `git commit` / `git push`。
