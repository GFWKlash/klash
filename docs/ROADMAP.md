# Klash 开发路线图

> 2026-11-21 制定。决策基线：① 立即迁移到 mihomo（Clash.Meta）内核；② 保持内嵌内核
> 架构（Go cgo c-archive 直接链入 Qt 应用，无外部守护进程）；③ Linux / macOS /
> Android / iOS 四平台并重（架构约束从第一天生效，平台专项集成放后期）；④ 技术栈
> 现代化到 Qt6 + KF6 + MauiKit 4。

## 里程碑总览

| 阶段 | 里程碑 | 内容 | 验证平台 | 状态 |
|---|---|---|---|---|
| 一 | **M1** mihomo 内核迁移 | Go 层重写 + 新增写操作导出 | headless 冒烟测试 | ✅ 03c6f9f |
| 一 | **M0** Qt6/KF6/MauiKit4 现代化 | CMake + QML import 迁移 | macOS + Linux | ✅ 3b59297 |
| 二 | **M2** 数据层 + 内核真正启动 + Home 页 | ClashCoreHelper/模型/QML 绑定 | macOS + Linux | ✅ 9bd3e8b |
| 二 | **M3** 代理页：节点选择 + 延迟测试 | **MVP 完成：最小可用客户端** | macOS + Linux | ✅ 6f936f7 |
| 三 | **M4** 设置页 + 配置热更新 | 全部 config setter 接 UI | macOS + Linux | ✅ fba1609 |
| 三 | **M5** 订阅/配置文件管理 | URL 导入、热切换、托盘快捷切换 | macOS + Linux | ✅ 0b2e951 |
| 三 | **M6** 日志页 + 连接页 + 规则页 | 查看/过滤/关闭连接 | macOS + Linux | ✅ 4610200 |
| 四 | **M7** 系统代理 + 打包分发 | macOS/Linux helper、desktop/metainfo/图标、CI | macOS + Linux | ✅ 本提交 |
| 四 | **M8** Android | VpnService + TUN + gradle 模板 | Android | ✅ 模拟器验收（7504b6b，docs/screenshots/08-*） |
| 四 | **M9** iOS | NEPacketTunnelProvider + gomobile framework | iOS | ✅ 模拟器验收（97a8b04，docs/screenshots/09-ios-simulator.png）；真机签名验证待设备 |
| 五 | **M10** 远期 | providers UI、geodata/sniffer 管理、Flatpak 等 | — | 📋 方向级保留 |

M1 与 M0 相互独立可并行；M2 依赖两者。

---

## M1 — mihomo 内核迁移（首选启动项）

**改动文件**：`clash/go.mod`、`clash/main.go`、`clash/config.go`、`clash/proxies.go`、
`clash/rules.go`、`clash/log.go`、`clash/build_clash.py`；`klash_bridge.h/.c` 不变。

1. **go.mod**：`github.com/metacubex/mihomo` 最新版；五个 .go 文件 import 路径
   `Dreamacro/clash/*` → `metacubex/mihomo/*`（子包名相同）。API 差异处（如
   `config.ParseRawConfig` → `config.Parse`）以实际源码为准逐一核对。
2. **保留现有导出**（C ABI 名不变，C++ 侧零改动）：`initClashCore`/`run`/
   `verifyClashConfig`/`clashUpdateConfig`/`clashGetConfigs`/`getClashVersion`/
   config getters+setters/proxies getters/rules getters/traffic statistics/log
   redirect。`parseDefaultConfigThenStart` 中的规范化逻辑（mixed-port 回退 7890、
   external-controller 空闲端口探测）原样保留；`StoreSelected` 改为 **true**（持久化
   节点选择）。
   > 后来在 ux-design 分支：整个 REST 控制器（external-controller/secret）被
   > 移除——GUI 改走 `klashCall`，控制器地址不再存在；本条的「保留」仅是当时的
   > 计划，不描述现状。
3. **新增导出**（补齐写操作，这是 GUI 可用的关键）：
   - `selectProxy(group, name)` — 代理组节点切换（mihomo `constant.Selector.Set`）
   - `urlTestDelay(name, url, timeout)` — 主动延迟测试（proxy `URLTest`）
   - 代理组结构 getter（组内节点列表、当前选中 `Now()`）
   - providers getters — mihomo 独有能力
   - connections 快照 JSON + `closeConnection(id)` — 遍历 statistic manager
   - 完成 `proxies.go:88` 的 TODO：proxy type → 字符串映射
4. **build_clash.py**：升级到现代 Go 工具链，保留 `-buildmode=c-archive`；增加
   darwin/arm64。
5. **验证（关键，GUI 尚未接入）**：headless 冒烟测试（`klash --check-core` 等效，
   独立 C 测试程序）：加载现代订阅示例配置 → `run()` → 打印 proxies/rules/traffic →
   `curl -x 127.0.0.1:7890` 验证真实代理转发、节点切换后出口变化。

## M0 — Qt6 / KF6 / MauiKit 4 现代化

**改动文件**：`CMakeLists.txt`、`src/CMakeLists.txt`、`src/main.cpp`、`src/main.qml`、
`src/views/*.qml`、`src/qml.qrc`。

1. 顶层 CMake：`find_package(Qt6 6.5+ COMPONENTS Quick Qml QuickControls2 Widgets)`；
   `KF6 6.0 COMPONENTS I18n CoreAddons`；MauiKit 4；删除 Qt5QuickCompiler（Qt6 已
   移除）。
2. `src/CMakeLists.txt`：改链 Qt6 目标；用 `qt_add_qml_module`（URI `org.maui.klash`，
   与 main.cpp 的 `KLASH_URI` 一致）替代 qrc，获得 QML 缓存。
3. QML：MauiKit 1.3 import → MauiKit 4 命名空间（以 MauiKit 4 示例应用为准核对）；
   Kirigami import 升到 KF6 版或按需移除。
4. main.cpp：移除 `AA_EnableHighDpiScaling`/`AA_UseHighDpiPixmaps`（Qt6 默认）；
   Android 分支 `QtAndroidExtras` → `QNativeInterface::QAndroidApplication`。
5. **验证**：macOS 与 Linux 构建通过、应用启动显示原有占位 UI。
6. **风险与兜底**：MauiKit 4 在 macOS 的获取（Craft/自制 formula）与 iOS 支持属实验
   性——M0 期间调研；若不可行，iOS 里程碑降级为纯 QQC2 样式兜底，不阻塞主线。

## M2 — C++/QML 数据层 + 内核真正启动 + Home 页

**改动文件**：`src/helpers/ClashCoreHelper.h/.cpp`（重写）、新增 `src/models/`、
`src/main.cpp`、`src/views/MainView.qml`（改为 HomePage）。

1. **`ClashCoreHelper`** 重写为 QML 单例（`qmlRegisterSingletonType`，main.cpp 在
   `engine.load` 前注册）：`Q_PROPERTY`：`coreRunning/coreVersion/mode/
   externalController/secret`；`Q_INVOKABLE`：`startCore()`（调用 `run()` 并解析返回
   JSON）/`updateConfig(path)`/`verifyConfig(content)`/`getConfigs()`；信号
   `coreStarted/coreStopped/errorOccurred`。阻塞的 Go 调用一律放 `QtConcurrent`，
   避免冻结 UI 线程。
2. **新增模型**：`ProxiesModel`（`QAbstractListModel`，包 getProxiesCount/
   getProxyKeyAt 及各 info getters，roles：name/type/delay/alive/supportUDP/addr）、
   `TrafficMonitor`（QTimer 1s 轮询实时/总流量，暴露 up/down/totalUp/totalDown
   属性）。
3. **main.cpp**：替换 `main.cpp:84` 注释——应用启动即启动内核（可由设置关闭）；托盘
   开关语义改为「真实核心状态」（mihomo 库模式无干净的 stop API，则内核随应用常驻、
   开关控制系统代理，M7 生效）；用 `QLockFile` 单实例 + "Configure..." 只 raise 已有
   窗口（解决 `main.cpp:123` TODO）。
4. **HomePage**（替换占位符）：核心状态卡（版本/运行状态/当前模式）、实时网速与总
   流量、模式快捷切换（rule/global/direct，调 `setConfigTunnelMode`）。
5. **验证**：macOS/Linux 运行 → 内核启动 → 控制台出现 `klash.core` 日志 → `curl` 走
   代理产生流量 → Home 页网速实时跳动。

## M3 — 代理页：节点选择 + 延迟测试（MVP 完成）

**改动文件**：`clash/proxies.go`（M1 已加导出）、新增 `src/views/ProxiesPage.qml`、
`src/models/ProxiesModel`（扩展）、`src/views/DesktopSidebar.qml`、`src/main.qml`。

1. 代理组列表（Maui.ListBrowser）→ 点击进入组内节点网格（GridBrowserDelegate）：
   当前选中节点标记、延迟徽章按色阶显示（<200ms 绿 / <500ms 黄 / 超时红）、节点
   类型/UDP 标记。
2. 选择节点 → `selectProxy`；每组「测速」按钮 → 后台并发 `urlTestDelay` 后刷新模型。
3. **打通导航**（修复所有 UI 桩）：DesktopSidebar 的 `onClicked`（现仅 console.log）
   与 main.qml headBar 菜单真正用 StackView push 页面；侧边栏模型加入 Proxies 项。
4. **验证**：导入真实订阅，切换节点后 `curl ipinfo.io` 出口随之变化，测速按钮批量
   刷新延迟。
5. **至此为最小可用客户端**：能加载配置、跑内核、选节点、看流量。

## M4 — 设置页 + 配置热更新

- 新增 `src/views/SettingsPage.qml` + `ConfigController`：端口（http/socks/mixed/
  redir/tproxy）、模式、IPv6、allow-lan、绑定地址、日志级别、TUN 开关（桌面）；setter
  经重解析 raw config 后热应用；GUI 自身偏好（自动启动内核、记住窗口等）用
  `QSettings` 持久化。
- 验证：改端口立即生效（curl 新端口）。

## M5 — 订阅/配置文件管理

- `ProfileController`：profiles 目录（`QStandardPaths::AppDataLocation`）；文件/URL
  导入（`QNetworkAccessManager`，解析 `subscription-userinfo` 显示流量/到期）；保存前
  `verifyClashConfig`；切换即 `clashUpdateConfig` 热更新；托盘 Profile 子菜单快捷切换
  （修复 `main.cpp:107-126` 全部 TODO）；可选定时自动更新。
- 验证：导入订阅 URL → 切换配置 → 代理列表随之变化。

## M6 — 日志页 + 连接页 + 规则页 ✅

已随 ux-design 分支落地，与最初设想的两处差异：日志不再由回调注入
（`KlashRedirectLog` 已删除），而是 Go 侧 2000 条环形缓冲（`clash/logs.go`）+
`LogModel` 每 250ms 拉取；整个 REST 控制器已移除，页面数据走 `klashCall`。

- Data 页 Logs tab：`src/models/LogModel.{h,cpp}`（级别过滤、尾随、复制、清空）。
- Data 页 Connections tab：`src/models/ConnectionsModel.{h,cpp}`（1s 轮询、
  按 id 差量更新、行内关闭连接）。
- Data 页 Rules tab：`src/models/RulesModel.{h,cpp}`，payload/类型搜索。

## M7 — 系统代理集成 + 打包分发（Linux/macOS）

- 实现 `MacOSDesktopProxyHelper`（`networksetup` 遍历网络服务设 web/secure/socks
  代理）与 `UnixDesktopProxyHelper`（KDE `kwriteconfig6 kioslaverc`、GNOME
  `gsettings`）；「随内核启动自动设系统代理」选项。
- 补齐缺失打包文件：`org.kde.klash.desktop`、`org.kde.klash.metainfo.xml`、
  `assets/klash.svg`；macOS 用 macdeployqt/Craft 出 dmg；GitHub Actions CI
  （Linux + macOS 构建矩阵）。

## M8 — Android

- 补 `android_files/`（AndroidManifest、VpnService 等），ABI 升 arm64-v8a；Qt6
  Android 工具链 + `QNativeInterface::QAndroidApplication`；VpnService JNI 桥
  （建立 VPN 拿 fd 传入 mihomo TUN）——参考 ClashMetaForAndroid 的 core-service 模式。

## M9 — iOS

- Qt6 iOS 工具链 + Xcode 工程；mihomo 经 gomobile bind（或 `GOOS=ios` c-archive）
  编入 **NEPacketTunnelProvider 扩展**（先例：ProjectClash/Clash）；
  entitlements/NetworkExtension 权限、TestFlight 分发。MauiKit 4 iOS 不成熟时降级
  QQC2 样式。

## M10 — 远期方向

providers 管理页、配置覆写（override）、geodata/sniffer/DNS 管理 UI、内核自动更新
（沿 `upgrade_core.py` 思路）、Flatpak、i18n 完善（`KLocalizedString` 已就位）。

---

## 风险与对策

| 风险 | 对策 |
|---|---|
| MauiKit 4 在 macOS/iOS 可用性不确定 | M0 期调研；不行则 iOS 用 QQC2 降级样式，桌面主线不受影响 |
| mihomo 库模式无官方 stop API | 内核随应用常驻；托盘开关改为系统代理开关（ClashX 同款语义） |
| Go 导出为阻塞调用 | 全部经 QtConcurrent 线程化，结果回主线程更新模型 |
| Qt6 + cgo 在 iOS 工具链复杂 | 放最后里程碑，先例已验证可行 |

## 参考资料

- [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo)（内核源码）与
  [配置文档](https://wiki.metacubex.one/en/config/general)
- [ProjectClash/Clash](https://github.com/ProjectClash/Clash)（mihomo + iOS
  NetworkExtension 先例）
- [Go Wiki: Mobile](https://go.dev/wiki/Mobile)（gomobile bind）
- [metacubexd](https://github.com/MetaCubeX/metacubexd)（官方 Web 面板，连接/流量
  展示交互可参考；Klash 已移除 REST 控制器，外接面板无法连入，仅作设计参考）
