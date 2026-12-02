#!/usr/bin/env bash
# Builds and tests Klash's desktop app on Linux from a clean system. CI
# runs it on ubuntu-24.04, and so can a container of it:
#
#   git archive HEAD | docker run --rm -i ubuntu:24.04 \
#       bash -c 'mkdir -p /src && tar -x -C /src && /src/tools/ci/linux.sh'
#
# (A copy of the tree, not a mounted one: the core build writes its
# archive into clash/.)
#
# Ubuntu 24.04's own packages cannot build Klash: its Go is older than
# the core needs, and it has neither KDE Frameworks 6 nor MauiKit, nor
# a new enough Qt or ECM. So Go and Qt come from their upstream
# releases, ECM and the KDE frameworks and MauiKit are built from
# source (ECM here, the rest with tools/setup_macos_deps.sh). None of
# that touches the app's own files.
set -euo pipefail

export LC_ALL=C.UTF-8
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local/kde6}"
QT_VERSION="6.12.1"
QT_ROOT="${QT_ROOT:-$HOME/.local/qt}"
WORK="${WORK:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/klash-ci}"

SUDO=""
if [ "$(id -u)" != 0 ] && command -v sudo >/dev/null; then
    SUDO="sudo"
fi

echo ">>> system packages"
$SUDO apt-get update -qq
$SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    build-essential cmake ninja-build git curl ca-certificates pkg-config \
    python3 python3-venv xz-utils gettext \
    libgl1-mesa-dev libegl1-mesa-dev libxkbcommon-dev libfontconfig1 fonts-dejavu-core \
    libglib2.0-0 libgssapi-krb5-2 libpulse0 libva2 libva-drm2 \
    libdbus-1-dev libcanberra-dev \
    libx11-dev libxfixes-dev \
    libxcb1-dev libxcb-keysyms1-dev libxcb-res0-dev libxcb-icccm4-dev libxcb-shape0-dev libxcb-xfixes0-dev \
    libxcb-cursor0 libxcb-xinerama0 libxcb-randr0 libxcb-render-util0 libxcb-image0 \
    libxcb-xkb1 libxkbcommon-x11-0 >/dev/null

mkdir -p "$HOME/.local"

echo ">>> Go"
# The version the core's go.mod names: its toolchain line if it has one,
# else its go line
GO_VERSION="$(awk '/^toolchain /{print $2; exit}' "$ROOT/clash/go.mod")"
[ -n "$GO_VERSION" ] || GO_VERSION="go$(awk '/^go /{print $2; exit}' "$ROOT/clash/go.mod")"
GOROOT="$HOME/.local/$GO_VERSION"
if [ ! -x "$GOROOT/bin/go" ]; then
    case "$(uname -m)" in
        x86_64) go_arch=amd64 ;;
        aarch64) go_arch=arm64 ;;
        *) echo "no Go for $(uname -m)"; exit 1 ;;
    esac
    curl -fsSL "https://go.dev/dl/${GO_VERSION}.linux-${go_arch}.tar.gz" \
        | tar -xz -C "$HOME/.local" && mv "$HOME/.local/go" "$GOROOT"
fi
export PATH="$GOROOT/bin:$PATH"
go version

echo ">>> Qt $QT_VERSION"
case "$(uname -m)" in
    x86_64) qt_host=linux;      qt_arch=gcc_64 ;;
    aarch64) qt_host=linux_arm64; qt_arch=gcc_arm64 ;;
    *) echo "no Qt for $(uname -m)"; exit 1 ;;
esac
QT_DIR="$QT_ROOT/$QT_VERSION/$qt_arch"
if [ ! -d "$QT_DIR" ]; then
    python3 -m venv "$HOME/.local/aqt-venv"
    "$HOME/.local/aqt-venv/bin/pip" install -q aqtinstall
    "$HOME/.local/aqt-venv/bin/aqt" install-qt "$qt_host" desktop "$QT_VERSION" "linux_$qt_arch" \
        -m qtmultimedia qtshadertools -O "$QT_ROOT" >/dev/null
fi
"$QT_DIR/bin/qmake" -query QT_VERSION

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
    -DKLASH_QML_IMPORT_DIR="$PREFIX/lib/qml"
cmake --build "$WORK/build" -j "$(nproc)" --target klash klash_unit_tests klash_snapshot

export LD_LIBRARY_PATH="$PREFIX/lib:$QT_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

echo ">>> unit tests"
"$WORK/build/bin/klash_unit_tests"

echo ">>> the UI loads"
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    "$ROOT/tools/ci/ui_check.sh" "$WORK/build/bin/klash_snapshot"
