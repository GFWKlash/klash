# iOS / Android 移植说明（M8 / M9 预备）

Klash 的内嵌内核架构（Go cgo c-archive）对移动端同样成立；Qt6/QML UI 也
可以在两个平台构建。本文记录已完成的预备工作与剩余的平台专项步骤。

## 共同前提（已完成）

- Go 桥接层与 UI 解耦：`clash/*.go` 的导出面与平台无关
- CMake 已有 `ANDROID` 分支（arm64-v8a、QuickControls2、CLASH 链接）
- UI 使用 MauiKit 4 / QtQuick.Controls，理论上可移植

## M8 — Android

**工具链要求**：Qt for Android（qt6 + android arm64 kit）、Android SDK/NDK、
JDK 17。这些不在本开发机范围内，需在 CI 或专用构建机上执行。

已完成：
- `android_files/version.gradle.in`（CMake 生成模板，顶层 CMakeLists 在
  ANDROID 分支引用）
- 顶层 CMakeLists 的 ANDROID 分支已升级 Qt6（QuickControls2，去掉已移除的
  QtAndroidExtras）

剩余步骤：
1. `main.cpp` Android 分支：`QNativeInterface::QAndroidApplication` 替代
   旧权限检查；服务化常驻（前台 Service 承载内核）
2. VpnService JNI 桥：建立 TUN 后把 fd 交给 mihomo（`tun.enable` +
   `fileDescriptor` 配置，参考 ClashMetaForAndroid 的 core-service 模式）
3. `clash/` Go 模块加 `GOOS=android GOARCH=arm64` 的 c-archive 交叉编译
   目标（`build_clash.py` 扩展参数化 GOOS/GOARCH）
4. gradle 工程接入 Qt6 的 android 部署（qt_add_executable 自带）

## M9 — iOS

**工具链要求**：Xcode + iOS 签名/证书。本机有 Xcode 但无 iOS 签名配置，
且 Qt6 for iOS 需专用 kit 构建——无法在本环境完成验证。

已确认的技术路线（先例：ProjectClash/Clash）：
1. mihomo 以 `GOOS=ios GOARCH=arm64 -buildmode=c-archive` 编译进
   **NEPacketTunnelProvider** 扩展（packet tunnel 扩展是唯一能接管系统流量的
   合法途径），主 App 与扩展通过 App Groups 共享配置
2. UI 主 App：Qt6 for iOS 构建 QML；MauiKit 4 在 iOS 属实验性，不可用时
   降级为纯 QQC2 样式（ROADMAP 既有决策）
3. gomobile bind 可选——c-archive 直接链入扩展已足够
4. NetworkExtension entitlement、TestFlight 分发

## M10 — 远期方向（ROADMAP 原文保留）

providers 管理页、配置覆写（override）、geodata/sniffer/DNS 管理 UI、内核
自动更新（`clash/upgrade_core.py` 已适配 mihomo）、Flatpak 打包、i18n 完善。
