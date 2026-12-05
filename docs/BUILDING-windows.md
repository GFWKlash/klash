# 在 Windows 上构建 Klash

Klash = Qt6/QML (MauiKit 4) 前端 + 内嵌 mihomo 内核（Go cgo c-archive）。

Windows 版整个工具链都是 MinGW-w64（GCC）：内核的 c-archive 是按 GNU ABI
生成的，MSVC 链接不了。所以 Qt 用官方的 MinGW 版本，C++ 也用它自带的
MinGW 编译。

## 1. 一条脚本

`tools/ci/windows.sh` 在 Git Bash 里从干净的系统一直做到测试和打包，CI
运行的也是它：

```bash
tools/ci/windows.sh
```

它依次做的事：

- 下载 `clash/go.mod` 指定的 Go
- 用 aqtinstall 装 Qt 6.10.2（`win64_mingw`，另加 qtmultimedia、
  qtshadertools）和配套的 MinGW 13.1。6.12 起在线仓库按工具链分了目录，
  aqtinstall 还认不出来
- 从 MSYS2 取 libintl 和 gettext 工具（KI18n 需要），只放进前缀，不把
  MSYS2 的编译器放进 PATH
- 装 ECM，以 `tools/setup_macos_deps.sh` 构建 KF6 框架、MauiMan、MauiKit
  （脚本带着 Windows 上要用的上游补丁）
- 构建内核，配置并编译 Klash，跑单元测试，加载全部页面，打包，再检验包

Go、Qt 和框架装在 `~/.local` 下，构建在 `$RUNNER_TEMP/klash-ci`（没有这个
变量时是 `/tmp/klash-ci`）。头一回约二十五分钟，大半花在下载 Qt 和从源码
构建框架上；CI 把这些缓存起来，之后一个 job 十分钟左右。

## 2. 手动构建

脚本里构建的几步是这样的（路径换成你自己的）。装好 Go、Qt（MinGW 版）、
ECM，并用 `tools/setup_macos_deps.sh` 装好框架之后，在 Git Bash 里：

```bash
export CC="C:/Qt/Tools/mingw1310_64/bin/gcc.exe"
export CXX="C:/Qt/Tools/mingw1310_64/bin/g++.exe"

cd clash && python3 build_clash.py && cd ..

cmake -B build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="C:/Users/<用户>/.local/kde6;C:/Qt/6.10.2/mingw_64" \
    -DKLASH_QML_IMPORT_DIR="C:/Users/<用户>/.local/kde6/lib/qml"
cmake --build build -j --target klash klash_unit_tests klash_snapshot
```

交给 cmake、aqt、go 的路径都要写成 Windows 的形式（`C:/...`）：Git Bash 的
`/c/...` 只是 shell 自己的习惯，这些程序不认。

`Klash.exe` 是 GUI 程序，不自带控制台。没有控制台的时候 Qt 把 `qWarning`
送去调试输出而不是 stderr，所以要在 CI 的日志里看到警告得设
`QT_FORCE_STDERR_LOGGING=1`；从终端启动时，它接上那个终端的控制台。

## 3. 打包

```bash
cmake --build build --target klash_deploy
```

（这一步要用到 CMake 3.21 才有的 `file(SIZE)`；更老的 CMake 会被脚本
开头的一句话挡下。）

得到 `build/deploy/Klash/`，以及把它整个压成的
`build/deploy/Klash-<版本>-Windows-AMD64.zip`。解压到哪里都能跑，依赖都在
文件夹里：

```
Klash/
├── Klash.exe              已去掉调试信息
├── *.dll                  Qt、框架、MauiKit 和 MinGW 的运行库
├── qt.conf                告诉 Qt 插件和 QML 模块在哪儿
├── platforms/ 等          Qt 的插件（windeployqt 放的）
├── plugins/kf6/           框架的插件
├── qml/                   Qt 和 MauiKit、Kirigami 的 QML 模块
├── data/locale/           框架和 MauiKit 的翻译
└── translations/          Qt 自己的翻译
```

KDE 的数据在包里放在 `data/` 下，不是 `share/`：Qt 在 Windows 上到程序
目录和它的 `data/` 子目录里找这些文件。而框架在 Windows 上把数据装在
前缀的 `bin/data` 下，MauiKit 装在 `share` 下，打包时两处都取。

打包分五步（`tools/windows_deploy.cmake.in`）：拷入程序，并去掉副本里的
调试信息（GNU 链接器会把 Go 归档里的 DWARF 原样带进 exe，65 MB，构建树里
的那份不动）；`windeployqt` 带上 Qt 的部分；拷入框架和 MauiKit 的库、QML
模块、插件和数据；然后读文件夹里每个 exe 和 dll 的导入表，还缺的库从 Qt
或工具链里补进来，系统自带的不管，哪个都找不到就报错；最后把文件夹整个
压成 zip。

CI 最后把 Qt、框架和工具链的目录挪开，只用系统的 PATH 从包里启动
`Klash.exe --version`（内核在它看命令行之前就起来了，所以这一步等于把 Go
内核在要发布的那份 exe 里跑了一遍），再用测试程序离屏加载全部页面，确认
包不靠构建机器上的任何东西。

## 已知事项

- 系统代理改的是 Windows 的 Internet 选项（经 WinINet），只对 LAN 连接生效：拨号和
  VPN 连接、以及后台服务用的 WinHTTP 代理不动。打开时先读回原来的设置，存进 Klash
  自己的设置里一份，关闭时原样放回；上一个会话崩溃留下的代理，在下一次启动时也从这份
  记录原样放回。这部分是照着 API 文档写的，还没有在真机上跑过。
- 只有 zip，没有安装程序；包也没有签名。
- 包里带着 QtMultimedia 和 ffmpeg（解压后约 23 MB），因为 MauiKit 的
  `ToastArea.qml` 引入了它；opengl32sw.dll 也带着（显卡驱动不灵的机器上 Qt 退到它），
  d3dcompiler_47.dll 不带（Windows 8.1 起系统自带）。
- KF6 在 Windows 上往数据目录里装的其他东西（`kf6/` 的分类、`kservices6/` 等）没进
  包，只带了 `locale/` 和 MauiKit 的 `org.mauikit.controls`；哪个框架真用到时会缺。
- `clash/clash.a` 与 `clash/clash.h` 由脚本生成，不入库（clash/.gitignore）。
- Git Bash 里 Windows 的环境变量名不保留大小写：`SystemRoot` 在那里是
  `SYSTEMROOT`。
- CI 的检验是在没有桌面的构建机上离屏加载页面，和在一个真实的 Windows
  桌面上把程序点一遍不是一回事。
