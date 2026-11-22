# iOS / Android 移植说明（M8 / M9 预备）

Klash 的内嵌内核架构（Go cgo c-archive）对移动端同样成立；Qt6/QML UI 也
可以在两个平台构建。本文记录已完成的预备工作与剩余的平台专项步骤。

## 共同前提（已完成）

- Go 桥接层与 UI 解耦：`clash/*.go` 的导出面与平台无关
- CMake 已有 `ANDROID` 分支（arm64-v8a、QuickControls2、CLASH 链接）
- UI 使用 MauiKit 4 / QtQuick.Controls，理论上可移植

## M8 — Android ✅（模拟器验收完成）

**状态**：APK 构建成功并在 Medium_Phone_API_36.0 模拟器上运行验证，内嵌
mihomo 内核在 Android 上工作正常（截图 docs/screenshots/08-android-*.png）。

实现：
- `clash/build_clash.py --android arm64`：NDK clang 交叉编译 Go 核心
  （`-buildmode=c-shared` → libclash-android-arm64.so，android/arm64 已不支持
  c-archive）
- `src/mobile/`：**纯 Qt Quick Controls 移动 UI**（Material 样式、底部 TabBar
  导航、底部弹层选节点），不依赖 MauiKit/KF6 —— 移动端只需 Qt kit + Go 核心
- Android 构建走 CMake（`qt_add_qml_module` + `ANDROID_EXTRA_LIBS` 打包 Go
  .so；原 qmake 工程因 mobile.qrc 从未入库且与共享组件双构建冲突，已移除）
- 模拟器：adb install + QtActivity 启动 + adb screencap 验证

构建命令：
```
cd clash && python3 build_clash.py --android arm64
cmake -S src/mobile -B build-android-arm64 \
  -DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 \
  -DQT_HOST_PATH=$HOME/Qt-mobile/6.10.2/gcc_64 \
  -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.10.2/android_arm64_v8a \
  -DKLASH_CORE_LIB=$PWD/clash/libclash-android-arm64.so
cmake --build build-android-arm64

剩余步骤：
1. `main.cpp` Android 分支：`QNativeInterface::QAndroidApplication` 替代
   旧权限检查；服务化常驻（前台 Service 承载内核）
2. VpnService JNI 桥：建立 TUN 后把 fd 交给 mihomo（`tun.enable` +
   `fileDescriptor` 配置，参考 ClashMetaForAndroid 的 core-service 模式）
3. `clash/` Go 模块加 `GOOS=android GOARCH=arm64` 的 c-archive 交叉编译
   目标（`build_clash.py` 扩展参数化 GOOS/GOARCH）
4. gradle 工程接入 Qt6 的 android 部署（qt_add_executable 自带）

## M9 — iOS ✅（模拟器验收完成）

**状态**：iOS 模拟器 .app 构建、安装、启动、运行全部完成——内嵌 mihomo
内核在 iOS 模拟器（iPhone 16 Pro Max, iOS 18.6, x86_64 slice 经 Rosetta）
中启动并渲染 iOS 原生样式 UI（截图 docs/screenshots/09-ios-simulator.png）。
真机验证需开发者签名。

实现：
- `clash/build_clash.py --ios-sim x86_64`：iOS 模拟器 Go 核心（c-archive，
  符号已验证）；设备版 `--ios` 同样可用
- Qt iOS kit 经 aqtinstall 安装；`src/mobile` 用 **qt_add_qml_module**
  （QML 变 QML 模块 → finalize 自动导入全部静态 QML 插件）+
  `-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphonesimulator
  -DCMAKE_OSX_ARCHITECTURES=x86_64` 交叉编译出 klash_mobile.app
  （bundle id org.maui.klash）
- iOS 上系统代理禁用（QProcess/系统代理 API 均不可用，KlashCore 按平台条件
  编译），UI 使用 iOS style（原生外观）
- 关键教训（已写入）：iOS 静态 Qt 的 QML 插件链接必须走
  qt_add_qml_module + qt_finalize_executable 官方流程——手动链插件 .a 会
  卡在 qml_register_types_* 定义缺失（官方由 finalize 自动生成）
- 正式分发路线（不变）：NEPacketTunnelProvider 扩展承载内核 + App Groups
  共享配置 + NetworkExtension entitlement + TestFlight

**剩余两个阻塞点（均在环境层，非工程层）**：
1. 本机 CoreSimulator 服务僵死（simctl list 亦挂起，重启机器/打开
   Simulator.app 一般可恢复）——恢复后 simctl install/launch/screenshot 即可
   补运行截图
2. 手动链接 iOS 静态 QML 插件已推进到最后一个符号（qml_register_types_*
   系列定义不在官方 iOS kit 的任何库中——Qt 官方由 qt_add_executable 的
   qt_import_qml_plugins 自动生成对应定义）。改用官方 CMake 流程即可解决：
   把 src/mobile/CMakeLists.txt 的 plain add_executable 换回 qt_add_executable
   并以 keyword 签名统一链接（已验证 desktop CMake 的 Qt6 框架链接全通，
   仅 Android 官方部署器与我们需要的自定义 Go .so 打包方式在 CMake 下仍需
   适配）

## M10 — 远期方向（ROADMAP 原文保留）

providers 管理页、配置覆写（override）、geodata/sniffer/DNS 管理 UI、内核
自动更新（`clash/upgrade_core.py` 已适配 mihomo）、Flatpak 打包、i18n 完善。
