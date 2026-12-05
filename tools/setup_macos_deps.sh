#!/usr/bin/env bash
# Build the KF6 + MauiKit frameworks klash needs from source (macOS/Linux/Windows).
# Homebrew only ships Qt6 + ECM; the KDE frameworks must be built by hand.
#
# Usage: tools/setup_macos_deps.sh [PREFIX]
#   PREFIX defaults to ~/Builds/installs/kde6
#
# KF frameworks are pinned to v6.23.0 to match the installed
# extra-cmake-modules 6.23.0 (knotifications master requires ECM >= 6.32).
#
# On Windows it is run by tools/ci/windows.sh, which sets CC, CXX and Qt6_ROOT.
set -euo pipefail

PREFIX="${1:-$HOME/Builds/installs/kde6}"
SRC_DIR="$PREFIX/src"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc)"
BREW_PREFIX="$(command -v brew >/dev/null 2>&1 && brew --prefix || true)"

QT_FLAGS_PREFIX_PATH="$PREFIX"
if command -v brew >/dev/null 2>&1; then
    QT_FLAGS_PREFIX_PATH="$QT_FLAGS_PREFIX_PATH;$BREW_PREFIX"
fi
if [ -n "${Qt6_ROOT:-}" ]; then
    QT_FLAGS_PREFIX_PATH="$QT_FLAGS_PREFIX_PATH;$Qt6_ROOT"
fi

mkdir -p "$SRC_DIR"

build() {
    local name="$1" repo="$2" tag="$3"; shift 3
    local src="$SRC_DIR/$name"

    # Skip frameworks that are already installed so re-runs are idempotent
    # (a reinstall can fail on duplicate LC_RPATH fixes with install_name_tool)
    local pkg=""
    case "$name" in
        kirigami)       pkg="KF6Kirigami" ;;
        kcoreaddons)    pkg="KF6CoreAddons" ;;
        kconfig)        pkg="KF6Config" ;;
        ki18n)          pkg="KF6I18n" ;;
        knotifications) pkg="KF6Notifications" ;;
        kwindowsystem)  pkg="KF6WindowSystem" ;;
        mauiman)        pkg="MauiMan4" ;;
        mauikit)        pkg="MauiKit4" ;;
    esac
    if [ -n "$pkg" ] && [ -f "$PREFIX/lib/cmake/$pkg/${pkg}Config.cmake" ]; then
        echo ">>> $name already installed, skipping"
        return
    fi

    if [ ! -d "$src" ]; then
        echo ">>> cloning $name ($tag)"
        git clone --depth 1 --branch "$tag" "https://invent.kde.org/$repo.git" "$src"
    fi
    if [ "$name" = "knotifications" ]; then
        # knotifications v6.23.0 demands Linux's Canberra on WIN32 whenever
        # SnoreToast is absent, even though audio notifications are optional
        # in src/CMakeLists.txt. Drop the Windows fallback onto Canberra.
        if grep -q "OR (WIN32 AND NOT WITH_SNORETOAST)" "$src/CMakeLists.txt"; then
            sed -i.bak 's/ OR (WIN32 AND NOT WITH_SNORETOAST)//' "$src/CMakeLists.txt"
        fi
    fi
    if [ "$name" = "mauiman" ]; then
        # mauiman v4.0.2 uses QDBusInterface unconditionally but only links QtDBus on
        # non-Apple UNIX; patch the guards so macOS and Windows link QtDBus too.
        if grep -q "UNIX AND NOT APPLE AND NOT ANDROID" "$src/lib/CMakeLists.txt"; then
            sed -i.bak 's/if(UNIX AND NOT APPLE AND NOT ANDROID)/if(NOT ANDROID)/' \
                "$src/lib/CMakeLists.txt" "$src/lib/src/CMakeLists.txt"
        fi
        # mauiman v4.0.2 exposes its include dir as include/MauiMan4 but consumers
        # (mauikit) include <MauiMan4/...>, which needs the parent include/ dir.
        if ! grep -q 'INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}>' "$src/lib/src/CMakeLists.txt"; then
            sed -i.bak2 's|\$<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}/MauiMan${MAUI_MAJOR_VERSION}>|$<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}>|' \
                "$src/lib/src/CMakeLists.txt"
        fi
        # mauiman v4.0.2 dereferences bus.interface() without checking for null,
        # which crashes with SIGSEGV wherever no D-Bus session exists (Windows,
        # headless environments).
        python3 - "$src/lib/src/mauimanutils.cpp" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
text = p.read_text()
old = """    const auto registeredServices = bus.interface()->registeredServiceNames();

    if (registeredServices.isValid())
    {
        m_serverRunning = registeredServices.value().contains(mauimanInterface);
    }"""
new = """    if (auto *iface = bus.interface())
    {
        const auto registeredServices = iface->registeredServiceNames();
        if (registeredServices.isValid())
        {
            m_serverRunning = registeredServices.value().contains(mauimanInterface);
        }
    }"""
if old in text:
    p.write_text(text.replace(old, new))
    print(">>> mauimanutils.cpp: guarded null bus.interface()")
PYEOF
    fi
    # mauikit v4.0.2 fixes for upstream bugs:
    # 1. On Apple and Windows, private/BaseWindow.qml names Maui.WindowShadow
    #    in a Loader, a type MauiKit registers on Linux alone (its C++ header
    #    only has QML_NAMED_ELEMENT there), which leaves the whole module
    #    failing to compile: every window in it is unavailable. The file is
    #    compiled in from the source tree, so it is fixed there, before the
    #    build. On Linux the shadow is real and the Loader stays.
    # 2. Its Apple and Windows builds bundle the Luv icon theme (auto-cloned
    #    by its CMake from Nitrux/luv-icon-theme master). The qrc references 44
    #    icons that no commit of that repo ever shipped, and master has gutted
    #    even more ("update pkg"). Fix: use the continuous-master branch (the
    #    full icon set, 1013 files) and filter the qrc down to files that exist.
    if [ "$name" = "mauikit" ]; then
        if [ "$(uname -s)" = "Darwin" ] && [ -d "$src/src/icons/luv-icon-theme/.git" ] \
                && ! git -C "$src/src/icons/luv-icon-theme" rev-parse -q --verify HEAD | grep -q "5bec845"; then
            git -C "$src/src/icons/luv-icon-theme" fetch origin continuous-master
            git -C "$src/src/icons/luv-icon-theme" checkout continuous-master
        fi
        if [ "$(uname -s)" != "Linux" ]; then
        python3 - "$src" <<'PYEOF'
import pathlib, sys
root = pathlib.Path(sys.argv[1])

# 1. The shadow Loader: no QML type on Apple or Windows, so nothing is lost by dropping it
base = root / 'src/controls.6/private/BaseWindow.qml'
text = base.read_text()
block = """    // Window shadows for CSD
    Loader
    {
        active: Maui.CSD.enabled && !Maui.Handy.isMobile && Maui.Handy.isLinux
        asynchronous: true
        sourceComponent: Maui.WindowShadow
        {
            view: control
            radius: Maui.Style.radiusV
            strength: 7.8
        }
    }
"""
if block in text:
    note = "    // Window shadows: dropped, MauiKit registers no WindowShadow type here\n"
    base.write_text(text.replace(block, note))
    print(">>> BaseWindow.qml: WindowShadow Loader removed")

# 1b. MAUIWindows forgets AbstractPlatform::darkModeEnabled() = 0 in v4.0.2,
#     and src/CMakeLists.txt sets mauikit_PLATFORM_SRCS under elseif(WIN32)
#     without adding mauiwindows.cpp to target_sources(MauiKit4)
win_h = root / 'src/platforms/windows/mauiwindows.h'
if win_h.exists():
    wtext = win_h.read_text()
    if 'darkModeEnabled' not in wtext:
        anchor = '    void notify(const QString &title, const QString &message, const QString &icon, const QString &imageUrl) override final;'
        if anchor in wtext:
            win_h.write_text(wtext.replace(anchor, anchor + '\n    bool darkModeEnabled() override final { return false; }'))
            print(">>> mauiwindows.h: added missing darkModeEnabled() override")

src_cmake = root / 'src/CMakeLists.txt'
if src_cmake.exists():
    ctext = src_cmake.read_text()
    needle = 'elseif(WIN32)\n    set(mauikit_PLATFORM_SRCS\n        platforms/windows/mauiwindows.cpp)'
    replacement = needle + '\n    target_sources(MauiKit${MAUI_MAJOR_VERSION} PRIVATE\n        platforms/windows/mauiwindows.cpp\n        platforms/windows/mauiwindows.h)'
    if needle in ctext and 'target_sources(MauiKit${MAUI_MAJOR_VERSION} PRIVATE\n        platforms/windows/mauiwindows.cpp' not in ctext:
        src_cmake.write_text(ctext.replace(needle, replacement))
        print(">>> mauikit src/CMakeLists.txt: added mauiwindows.cpp to target_sources")
PYEOF
        fi
        python3 - "$src" <<'PYEOF'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])

# 2. The bundled icon theme: the qrc lists files that were never shipped
qrc = root / 'src/icons.qrc'
if qrc.exists() and 'amarok_artist' in qrc.read_text():
    src = qrc.read_text()
    def keep(m):
        p = m.group(0)[6:-7]
        return m.group(0) if (root / 'src' / p).exists() else ''
    qrc.write_text(re.sub(r'<file>[^<]*</file>', keep, src))
    print(">>> icons.qrc filtered")
PYEOF
    fi
    echo ">>> building $name ($tag)"
    cmake -B "$src/build" -S "$src" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DKDE_INSTALL_LIBDIR=lib \
        -DCMAKE_PREFIX_PATH="$QT_FLAGS_PREFIX_PATH" \
        -DBUILD_TESTING=OFF \
        -DBUILD_PYTHON_BINDINGS=OFF \
        -DKDE_INSTALL_APP_TEMPLATES=OFF \
        "$@"
    cmake --build "$src/build" -j "$JOBS"
    cmake --install "$src/build"
    echo ">>> $name installed"
}

build kirigami       frameworks/kirigami       v6.23.0
build kcoreaddons    frameworks/kcoreaddons    v6.23.0
build kconfig        frameworks/kconfig        v6.23.0
build ki18n          frameworks/ki18n          v6.23.0
build knotifications frameworks/knotifications v6.23.0
if [ "$(uname -s)" = "Linux" ]; then
    # MauiKit requires it on X11 alone; there it is built without Wayland,
    # which would want wayland-protocols and plasma-wayland-protocols
    build kwindowsystem frameworks/kwindowsystem v6.23.0 -DKWINDOWSYSTEM_WAYLAND=OFF
fi

build mauiman        maui/mauiman              v4.0.2
build mauikit        maui/mauikit              v4.0.2 -DBUILD_DEMO=OFF

# mauikit v4.0.2, on Apple and Windows: mauikit.cpp registers WindowControls
# from private/{macos,windows}/WindowControls.qml, files it does not ship
# (the source is WindowControlsMac.qml), and neither is among the module's
# QML sources, so it is put into the install tree where the registration looks
MAUIKIT_QML="$PREFIX/lib/qml/org/mauikit/controls"
WC_SUBDIR=""
case "$(uname -s)" in
    Darwin)                WC_SUBDIR="macos" ;;
    MINGW*|MSYS*|CYGWIN*)  WC_SUBDIR="windows" ;;
esac
if [ -n "$WC_SUBDIR" ] && [ -d "$MAUIKIT_QML" ] \
        && [ ! -f "$MAUIKIT_QML/private/$WC_SUBDIR/WindowControls.qml" ] \
        && [ -f "$SRC_DIR/mauikit/src/controls.6/private/WindowControlsMac.qml" ]; then
    mkdir -p "$MAUIKIT_QML/private/$WC_SUBDIR"
    cp "$SRC_DIR/mauikit/src/controls.6/private/WindowControlsMac.qml" \
       "$MAUIKIT_QML/private/$WC_SUBDIR/WindowControls.qml"
    echo ">>> installed WindowControlsMac as private/$WC_SUBDIR/WindowControls.qml"
fi

echo ""
echo "All frameworks installed to $PREFIX"
echo "Configure klash with: cmake -DCMAKE_PREFIX_PATH=$PREFIX ..."
