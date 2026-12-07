# 在 macOS 上构建 Klash

Klash = Qt6/QML (MauiKit 4) 前端 + 内嵌 mihomo 内核（Go cgo c-archive）。

## 1. 依赖

通过 Homebrew 安装基础工具链：

```bash
brew install cmake ninja extra-cmake-modules qt go
```

（`go` 不能少：`build_clash.py` 要用它编译内核，缺了会在「Build the core
archive」一步报 `FileNotFoundError: 'go'`。）

KDE 框架（Kirigami/KCoreAddons/KI18n/KConfig/KNotifications/MauiMan/MauiKit）
Homebrew 没有打包，需要从源码构建到本地前缀：

```bash
tools/setup_macos_deps.sh           # 安装到 ~/Builds/installs/kde6
# 或指定前缀：tools/setup_macos_deps.sh /some/prefix
```

脚本会：
- 以 v6.23.0 tag 构建五个 KF6 框架（与本机 ECM 6.23 匹配）
- 构建 mauiman v4.0.2（含 macOS QtDBus 链接补丁，上游 bug）
- 构建 mauikit v4.0.2（含 Luv 图标主题修复：其 CMake 自动 clone 的
  Nitrux/luv-icon-theme master 已删除 icons.qrc 引用的图标，脚本改用
  continuous-master 分支并过滤 qrc 中从未存在过的 44 个条目；另含两个
  macOS 上游 bug 修复——WindowControls 平台 QML 缺失、BaseWindow 引用
  Linux 专属的 WindowShadow 类型导致整个模块无法编译）
- 已装过的框架自动跳过（幂等，可安全重跑）

## 2. 构建内嵌内核（mihomo c-archive）

```bash
cd clash
python3 build_clash.py      # 生成 clash.a + clash.h（约 1-3 分钟）
```

无 GUI 的内核冒烟测试（可选，验证 C ABI 层）：

```bash
tests/smoke/run_smoke.sh
```

## 3. 构建应用

```bash
cmake -B build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$HOME/Builds/installs/kde6;/opt/homebrew" \
    -DKLASH_QML_IMPORT_DIR="$HOME/Builds/installs/kde6/lib/qml"
cmake --build build -j
```

运行：`open build/src/Klash.app`（macOS 产物是 app bundle，裸可执行文件在
`build/src/Klash.app/Contents/MacOS/Klash`）。窗口打开、托盘图标出现、
日志打印 `[Clash] Core version v1.19.34` 即为正常。

## 已知事项

- `clash/clash.a` 与 `clash/clash.h` 由脚本生成，不入库（clash/.gitignore）。
- Linux 构建路径：同上，KF 框架可走发行版包（Debian/Fedora 有 mauikit 包），
  `setup_macos_deps.sh` 也可在 Linux 上使用（脚本已做 ncpu/brew 探测兼容）。
