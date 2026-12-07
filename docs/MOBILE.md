# 移动端（Android / iOS）

移动端是纯 Qt Quick Controls UI（`src/mobile/`，Android 用 Material、iOS 用
iOS 原生样式），与桌面共用全部 C++ 后端（`src/core/backend.cmake`）。与桌面
的本质区别：**移动端没有系统代理 API，系统流量走平台 VPN（TUN）**。

## 架构

```
            ┌──────────── App 进程 ────────────┐
QML ──► KlashCore / 模型 ──► KlashCoreClient ──► KlashCoreTransport
                                                   │
          Android / 桌面：KlashCgoTransport ────────┴──► klashCall()（同进程 mihomo）
          iOS（VPN 已连接）：TunnelTransport ──NETunnelProviderSession──►
                              KlashTunnel 扩展进程 ──► klashCall()（扩展内 mihomo）
```

- 内核唯一的 C ABI 是 `klashCall(json) -> json`（`clash/klash_core.h`）。
  iOS 上同一份 JSON 请求被原样转发给 Network Extension，App 其余代码不感知
  内核在哪个进程。
- `VpnController`（QML 单例 `Vpn`）负责状态机：Disconnected → Connecting →
  Connected → Disconnecting；内核停止或失败时拆掉接口，系统撤销 VPN 时停内核。
- 内核以 TUN 启动后若接口没起来（`core.start` 带 `tunFd`），返回错误并整体回
  滚，而不是“显示已连接、实际断网”。

## Android ✅（API 36 模拟器端到端验证）

- `android_files/`：`KlashVpnService`（前台服务，建 TUN、`detachFd()` 交给内核，
  排除本应用避免回环）、`KlashActivity`（接收 VPN 授权与通知权限结果）、
  `KlashVpn`（JNI 面）
- 内核构建标签 `cmfa,with_gvisor`：`cmfa` 跳过需要 root 的
  `/data/system/packages.xml` 读取；`with_gvisor` 提供 fd 模式需要的 gVisor 栈。
  “system” DNS 由服务在建隧道前读取底层网络 DNS，经 `dns.setSystem` 注入
- 隧道无条件接管 IPv4 与 IPv6 默认路由（v6 留在外面会绕过代理直连泄漏）；
  是否解析 AAAA 由内核自身的 ipv6 设置决定
- Android 13+ 首次连接时在应用内申请 POST_NOTIFICATIONS（前台服务的通知即
  系统可见的 VPN 状态）；系统返回键先退应用内层级（分组钻入、弹层），再走
  系统默认
- 验证结果：tun0 建立、其他应用（gstatic、GMS mtalk）的连接与 DNS 经过内核、
  断开后 tun0 与前台服务均被清理（截图 `11-android-vpn-*.png`）

构建：

Qt 版本：移动端统一用 **Qt 6.12.1**（Android、iOS 真机、iOS 模拟器），见下文
“Qt 套件”。Qt 6.12 的 Android 最低 API 28，所以 `ANDROID_PLATFORM=android-28`，
内核也按 API 28 编译。Qt 6.12.1 的 Android 包用 NDK 30 编译，用 NDK 29 构建并在
API 36 模拟器上验证通过。

```bash
cd clash && python3 build_clash.py --android arm64 && cd ..
cmake -S src/mobile -B build-android -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 \
  -DANDROID_SDK_ROOT=$ANDROID_SDK_ROOT \
  -DQT_HOST_PATH=$HOME/Qt-mobile/6.12.1/macos \
  -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.12.1/android_arm64_v8a \
  -DCMAKE_FIND_ROOT_PATH=$HOME/Qt-mobile/6.12.1/android_arm64_v8a \
  -DCMAKE_BUILD_TYPE=Release \
  -DKLASH_CORE_LIB=$PWD/clash/libclash-android-arm64.so
cmake --build build-android
```

产物 `build-android/android-build/klash_mobile.apk` 未签名；调试安装前用
`zipalign` + `apksigner`（debug keystore）签名。

已知限制：内核与 UI 同进程。App 在后台时前台服务保活；但从最近任务划掉
App 会结束进程、断开 VPN（拆成独立 `:core` 进程是后续工作）。

## iOS ⚠️（编译、模拟器启动已验证；VPN 需真机 + 签名）

- `ios/KlashTunnel/`：`PacketTunnelProvider` 在扩展里跑内核：设置隧道网络参数
  → 找到 utun fd → `core.init`（40 MiB 软内存上限，扩展上限约 50 MiB）→
  `core.start`；`handleAppMessage` 把 App 转发来的 `klashCall` 请求原样执行
- 配置文件与内核 home 放在 App Group 容器（`group.org.maui.klash`，
  `KlashPaths`），扩展才能读到；未签名/模拟器时回退到私有目录
- CMake 生成 `KlashTunnel.appex` 并嵌入 `klash_mobile.app/PlugIns/`
  （Xcode 生成器走 `XCODE_EMBED_APP_EXTENSIONS`）

最低系统 iOS 18.0（Qt 6.12 的下限）：`src/mobile/CMakeLists.txt` 显式设置
`CMAKE_OSX_DEPLOYMENT_TARGET`，否则 CMake 会用 SDK 版本（iOS 27.x）当下限；
扩展的 `MinimumOSVersion` 与之一致。

构建（模拟器，Apple Silicon 原生 arm64；6.10/6.11 只有 x86_64 模拟器包，要走
Rosetta，启动、键盘和触摸都明显变慢）：

```bash
cd clash && python3 build_clash.py --ios-sim arm64 && cd ..
cmake -S src/mobile -B build-ios-sim -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphonesimulator -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.12.1/ios_simulator_arm64 \
  -DCMAKE_FIND_ROOT_PATH=$HOME/Qt-mobile/6.12.1/ios_simulator_arm64 \
  -DQT_HOST_PATH=$HOME/Qt-mobile/6.12.1/macos \
  -DCMAKE_BUILD_TYPE=Release -DKLASH_CORE_LIB=$PWD/clash/clash-ios-sim-arm64.a
cmake --build build-ios-sim
```

构建（真机，未签名，只验证编译链接；签名见下）：

```bash
cd clash && python3 build_clash.py --ios && cd ..
cmake -S src/mobile -B build-ios-device -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_PREFIX_PATH=$HOME/Qt-mobile/6.12.1/ios \
  -DCMAKE_FIND_ROOT_PATH=$HOME/Qt-mobile/6.12.1/ios \
  -DQT_HOST_PATH=$HOME/Qt-mobile/6.12.1/macos \
  -DCMAKE_BUILD_TYPE=Release -DKLASH_CORE_LIB=$PWD/clash/clash-ios-arm64.a
cmake --build build-ios-device
```

真机上线前还需要：

1. Apple 开发者账号开通 Network Extension 能力，App 与扩展的 App ID 都加入
   `group.org.maui.klash`（`ios/*.entitlements` 已写好）
2. 用 Xcode 生成器（`-G Xcode`）配置签名团队，`--ios` 构建设备版内核
3. 真机验证：连接/断开、App 被杀后隧道仍在且重开 App 能重新接管
   （`VpnBackend::restore`）、扩展内存在 50 MiB 内

## Qt 套件（6.12.1）

全部来自 download.qt.io 官方仓库（安装器用的同一个仓库），7z 用 `bsdtar -xf`
解压到 `~/Qt-mobile/6.12.1/`。每个目标只需要 qtbase、qtdeclarative、qtsvg：

| 目录 | 仓库路径（`online/qtsdkrepository/` 下） |
|---|---|
| `android_arm64_v8a` | `all_os/android/qt6_6121/qt6_6121_arm64_v8a/qt.qt6.6121.android_arm64_v8a` |
| `ios`（真机） | `mac_x64/ios/qt6_6121/qt6_6121_device/qt.qt6.6121.qtforios.device` |
| `ios_simulator_arm64` | `mac_x64/ios/qt6_6121/qt6_6121_simulator_arm64/qt.qt6.6121.qtforios.simulator_arm64` |
| `macos`（宿主，另加 qttools） | `mac_x64/desktop/qt6_6121/qt6_6121/qt.qt6.6121.clang_64` |

交叉编译的宿主 Qt 必须和目标 Qt 同版本，所以移动端用 `~/Qt-mobile/6.12.1/macos`
当 `QT_HOST_PATH`，不用 Homebrew 的 Qt（桌面版仍用 Homebrew）。
