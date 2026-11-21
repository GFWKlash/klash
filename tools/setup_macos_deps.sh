#!/usr/bin/env bash
# Build the KF6 + MauiKit frameworks klash needs from source (macOS/Linux).
# Homebrew only ships Qt6 + ECM; the KDE frameworks must be built by hand.
#
# Usage: tools/setup_macos_deps.sh [PREFIX]
#   PREFIX defaults to ~/Builds/installs/kde6
#
# KF frameworks are pinned to v6.23.0 to match the installed
# extra-cmake-modules 6.23.0 (knotifications master requires ECM >= 6.32).
set -euo pipefail

PREFIX="${1:-$HOME/Builds/installs/kde6}"
SRC_DIR="$PREFIX/src"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc)"
BREW_PREFIX="$(command -v brew >/dev/null 2>&1 && brew --prefix || true)"

if command -v brew >/dev/null 2>&1; then
    QT_FLAGS_PREFIX_PATH="$PREFIX;$BREW_PREFIX"
else
    QT_FLAGS_PREFIX_PATH="$PREFIX"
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
    # mauikit v4.0.2 Apple builds bundle the Luv icon theme (auto-cloned by
    # its CMake from Nitrux/luv-icon-theme master). The qrc references 44
    # icons that no commit of that repo ever shipped, and master has gutted
    # even more ("update pkg"). Fix: use the continuous-master branch (the
    # full icon set, 1013 files) and filter the qrc down to files that exist.
    if [ "$name" = "mauikit" ]; then
        local luv="$src/src/icons/luv-icon-theme"
        if [ -d "$luv/.git" ] && ! git -C "$luv" rev-parse -q --verify HEAD | grep -q "5bec845"; then
            git -C "$luv" fetch origin continuous-master
            git -C "$luv" checkout continuous-master
        fi
        if [ -f "$src/src/icons.qrc" ] && grep -q "amarok_artist" "$src/src/icons.qrc"; then
            python3 - "$src" <<'PYEOF'
import re, os, sys
root = sys.argv[1]
path = os.path.join(root, 'src/icons.qrc')
src = open(path).read()
def keep(m):
    p = m.group(0)[6:-7]
    return m.group(0) if os.path.exists(os.path.join(root, 'src', p)) else ''
open(path, 'w').write(re.sub(r'<file>[^<]*</file>', keep, src))
print("icons.qrc filtered")
PYEOF
        fi
    fi
    echo ">>> building $name ($tag)"
    cmake -B "$src/build" -S "$src" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_PREFIX_PATH="$QT_FLAGS_PREFIX_PATH" \
        -DBUILD_TESTING=OFF \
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

# mauiman v4.0.2 uses QDBusInterface unconditionally but only links QtDBus on
# non-Apple UNIX; patch the guards so macOS links QtDBus too (brew Qt ships it).
# Must run before building mauiman; guarded so it is applied only once.
if ! grep -q "UNIX AND NOT ANDROID" "$SRC_DIR/mauiman/lib/CMakeLists.txt"; then
    sed -i.bak 's/if(UNIX AND NOT APPLE AND NOT ANDROID)/if(UNIX AND NOT ANDROID)/' \
        "$SRC_DIR/mauiman/lib/CMakeLists.txt" "$SRC_DIR/mauiman/lib/src/CMakeLists.txt"
fi

build mauiman        maui/mauiman              v4.0.2

# mauiman v4.0.2 exposes its include dir as include/MauiMan4 but consumers
# (mauikit) include <MauiMan4/...>, which needs the parent include/ dir.
if ! grep -q 'INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}>' "$SRC_DIR/mauiman/lib/src/CMakeLists.txt"; then
    sed -i.bak2 's|\$<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}/MauiMan${MAUI_MAJOR_VERSION}>|$<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}>|' \
        "$SRC_DIR/mauiman/lib/src/CMakeLists.txt"
fi

build mauikit        maui/mauikit              v4.0.2 -DBUILD_DEMO=OFF

# mauikit v4.0.2 macOS fixes (upstream bugs, applied to the install tree):
# 1. mauikit.cpp registers WindowControls -> private/macos/WindowControls.qml
#    on Apple but ships no such file (the source file is WindowControlsMac.qml)
# 2. private/BaseWindow.qml references Maui.WindowShadow, a linux/android-only
#    C++ type, which breaks compiling the whole module on macOS
MAUIKIT_QML="$PREFIX/lib/qml/org/mauikit/controls"
if [ -d "$MAUIKIT_QML" ]; then
    if [ ! -f "$MAUIKIT_QML/private/macos/WindowControls.qml" ] && [ -f "$SRC_DIR/mauikit/src/controls.6/private/WindowControlsMac.qml" ]; then
        mkdir -p "$MAUIKIT_QML/private/macos"
        cp "$SRC_DIR/mauikit/src/controls.6/private/WindowControlsMac.qml" \
           "$MAUIKIT_QML/private/macos/WindowControls.qml"
        echo ">>> installed WindowControlsMac as private/macos/WindowControls.qml"
    fi
    python3 - "$MAUIKIT_QML/private/BaseWindow.qml" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
text = p.read_text()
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
    p.write_text(text.replace(block, "    // Window shadows (linux-only upstream type removed for macOS builds)\n"))
    print(">>> BaseWindow.qml WindowShadow block removed")
PYEOF
fi

echo ""
echo "All frameworks installed to $PREFIX"
echo "Configure klash with: cmake -DCMAKE_PREFIX_PATH=$PREFIX ..."
