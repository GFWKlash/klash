#!/usr/bin/env bash
# Build (if needed) and run the headless core smoke test.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLASH_DIR="$ROOT/clash"
TESTS_DIR="$ROOT/tests/smoke"
BUILD_DIR="$ROOT/build"
SMOKE_HOME="/tmp/klash-smoke-home"

mkdir -p "$BUILD_DIR"

if [ ! -f "$CLASH_DIR/clash.a" ]; then
    echo "[smoke] building core archive..."
    (cd "$CLASH_DIR" && python3 build_clash.py)
fi

EXTRA_LDFLAGS=""
case "$(uname -s)" in
    Darwin)
        EXTRA_LDFLAGS="-framework CoreFoundation -framework Security"
        ;;
    Linux)
        EXTRA_LDFLAGS="-lresolv"
        ;;
esac

echo "[smoke] compiling smoke_test.c..."
clang "$TESTS_DIR/smoke_test.c" "$CLASH_DIR/clash.a" \
    -I "$CLASH_DIR" \
    -o "$BUILD_DIR/klash_smoke" \
    -lpthread -ldl -lresolv $EXTRA_LDFLAGS

echo "[smoke] fresh scratch home: $SMOKE_HOME"
rm -rf "$SMOKE_HOME"

"$BUILD_DIR/klash_smoke"
