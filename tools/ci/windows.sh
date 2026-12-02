#!/usr/bin/env bash
# Builds and tests Klash's desktop app on Windows from a clean system. CI
# runs it on windows-latest under Git Bash:
#
#   tools/ci/windows.sh
#
# MSVC cannot link the core: Go's c-archive for Windows is built for the
# GNU ABI (MinGW-w64). So the whole toolchain is MinGW, the GCC flavour
# that Go documents: Qt's own MinGW build, and the MinGW that Qt ships
# with it. Go, Qt and ECM come from their upstream releases, the KDE
# frameworks and MauiKit are built from source with
# tools/setup_macos_deps.sh. None of that touches the app's own files.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local/kde6}"
QT_VERSION="6.12.1"
QT_ROOT="${QT_ROOT:-$HOME/.local/qt}"
WORK="${WORK:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/klash-ci}"

echo ">>> Go"
# The version the core's go.mod names: its toolchain line if it has one,
# else its go line
GO_VERSION="$(awk '/^toolchain /{print $2; exit}' "$ROOT/clash/go.mod")"
[ -n "$GO_VERSION" ] || GO_VERSION="go$(awk '/^go /{print $2; exit}' "$ROOT/clash/go.mod")"
GOROOT="$HOME/.local/$GO_VERSION"
if [ ! -x "$GOROOT/bin/go.exe" ]; then
    mkdir -p "$HOME/.local"
    curl -fsSL "https://go.dev/dl/${GO_VERSION}.windows-amd64.zip" -o "$HOME/.local/go.zip"
    unzip -q -o "$HOME/.local/go.zip" -d "$HOME/.local"
    mv "$HOME/.local/go" "$GOROOT"
    rm "$HOME/.local/go.zip"
fi
export PATH="$GOROOT/bin:$PATH"
go version

echo ">>> Qt $QT_VERSION (MinGW)"
# win64_mingw is Qt's GCC MinGW-w64 build; the MinGW it is built with, and
# that it needs at link time, is a separate tool archive
QT_DIR="$QT_ROOT/$QT_VERSION/mingw_64"
# aqt puts tools under Tools/<name>; find it whether or not it is there yet
MINGW_DIR="$(ls -d "$QT_ROOT"/Tools/mingw*_64 2>/dev/null | head -1 || true)"
if [ ! -d "$QT_DIR" ] || [ -z "$MINGW_DIR" ]; then
    # A venv on Windows keeps its executables in Scripts/, with a suffix
    if [ ! -x "$HOME/.local/aqt-venv/Scripts/aqt.exe" ]; then
        python3 -m venv "$HOME/.local/aqt-venv"
        "$HOME/.local/aqt-venv/Scripts/python.exe" -m pip install -q aqtinstall
    fi
    AQT="$HOME/.local/aqt-venv/Scripts/aqt.exe"
    # Printed for the log: the names the two installs below are given by
    "$AQT" list-qt windows desktop --arch "$QT_VERSION" || true
    "$AQT" list-tool windows desktop --toolvariant "$QT_VERSION" || true
    if [ ! -d "$QT_DIR" ]; then
        "$AQT" install-qt windows desktop "$QT_VERSION" win64_mingw \
            -m qtmultimedia qtshadertools -O "$QT_ROOT" >/dev/null
    fi
    "$AQT" install-tool windows desktop win64_mingw 1510 \
        -O "$QT_ROOT" >/dev/null
    MINGW_DIR="$(ls -d "$QT_ROOT"/Tools/mingw*_64 2>/dev/null | head -1 || true)"
fi
[ -n "$MINGW_DIR" ] || { echo "MinGW not found under $QT_ROOT/Tools"; ls -R "$QT_ROOT/Tools" || true; exit 1; }
export PATH="$MINGW_DIR/bin:$PATH"
gcc --version | head -1
"$QT_DIR/bin/qmake.exe" -query QT_VERSION

# The frameworks' builds name a prefix path of their own (PREFIX, Qt),
# which keeps an inherited CMAKE_PREFIX_PATH out; tools/setup_macos_deps.sh
# appends this root to it, and Qt's own find_package(Qt6) reads it too
export Qt6_ROOT="$QT_DIR"

echo ">>> ECM"
if [ ! -f "$PREFIX/share/ECM/cmake/ECMConfig.cmake" ]; then
    mkdir -p "$PREFIX/src"
    [ -d "$PREFIX/src/ecm" ] || git clone -q --depth 1 --branch v6.23.0 \
        https://invent.kde.org/frameworks/extra-cmake-modules.git "$PREFIX/src/ecm"
    cmake -S "$PREFIX/src/ecm" -B "$PREFIX/src/ecm/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DBUILD_HTML_DOCS=OFF -DBUILD_MAN_DOCS=OFF -DBUILD_QTHELP_DOCS=OFF -DBUILD_TESTING=OFF >/dev/null
    cmake --build "$PREFIX/src/ecm/build" >/dev/null
    cmake --install "$PREFIX/src/ecm/build" >/dev/null
fi

echo ">>> KDE frameworks and MauiKit"
"$ROOT/tools/setup_macos_deps.sh" "$PREFIX"

echo ">>> core archive"
(cd "$ROOT/clash" && python3 build_clash.py)

echo ">>> Klash"
cmake -S "$ROOT" -B "$WORK/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$PREFIX;$QT_DIR" \
    -DCMAKE_C_COMPILER="$MINGW_DIR/bin/gcc.exe" \
    -DCMAKE_CXX_COMPILER="$MINGW_DIR/bin/g++.exe" \
    -DKLASH_QML_IMPORT_DIR="$PREFIX/lib/qml"
cmake --build "$WORK/build" -j "$(nproc)" --target klash klash_unit_tests klash_snapshot

# The Qt DLLs and the frameworks' ones are not next to the executables
export PATH="$QT_DIR/bin:$PREFIX/lib:$MINGW_DIR/bin:$PATH"

echo ">>> unit tests"
"$WORK/build/bin/klash_unit_tests.exe"

echo ">>> the UI loads"
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    "$ROOT/tools/ci/ui_check.sh" "$WORK/build/bin/klash_snapshot.exe"
