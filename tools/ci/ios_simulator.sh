#!/usr/bin/env bash
# Builds the iOS app for the simulator on a macOS runner. Qt 6.12 is the
# first release with an arm64 simulator kit, so the build runs natively on
# the arm64 runners (the same combination docs/MOBILE.md verifies with).
# This proves the mobile target, its QML module and the core archive
# still compile for iOS; running the app needs a booted simulator and is
# not part of it. Nothing is signed.
#
# Needs go on PATH (the workflow pins it with actions/setup-go).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
QT_VERSION="${QT_VERSION:-6.12.1}"
QT_ROOT="${QT_ROOT:-$HOME/Qt-mobile}"

echo ">>> aqt (Qt installer)"
brew install aqtinstall ninja

echo ">>> Qt $QT_VERSION: macOS host + iOS simulator"
aqt install-qt mac_x64 desktop "$QT_VERSION" clang_64 --outputdir "$QT_ROOT"
# Read the list whole before picking from it (SIGPIPE under pipefail)
ARCHES="$(aqt list-qt mac_x64 ios --arch "$QT_VERSION")"
SIM_ARCH="$(grep -m1 -E 'simulator.*arm64|arm64.*simulator' <<<"$ARCHES" || true)"
if [ -z "$SIM_ARCH" ]; then
    echo "no arm64 simulator architecture listed for Qt $QT_VERSION:" >&2
    aqt list-qt mac_x64 ios --arch "$QT_VERSION" >&2
    exit 1
fi
echo ">>> simulator kit: $SIM_ARCH"
aqt install-qt mac_x64 ios "$QT_VERSION" "$SIM_ARCH" --outputdir "$QT_ROOT"

echo ">>> core archive (iOS simulator, arm64)"
(cd "$ROOT/clash" && python3 build_clash.py --ios-sim arm64)

echo ">>> configure"
cmake -S "$ROOT/src/mobile" -B "$ROOT/build-ios-sim-ci" -G Ninja \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT=iphonesimulator \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_PREFIX_PATH="$QT_ROOT/$QT_VERSION/$SIM_ARCH" \
    -DCMAKE_FIND_ROOT_PATH="$QT_ROOT/$QT_VERSION/$SIM_ARCH" \
    -DQT_HOST_PATH="$QT_ROOT/$QT_VERSION/macos" \
    -DCMAKE_BUILD_TYPE=Release \
    -DKLASH_CORE_LIB="$ROOT/clash/clash-ios-sim-arm64.a"

echo ">>> build"
cmake --build "$ROOT/build-ios-sim-ci"
