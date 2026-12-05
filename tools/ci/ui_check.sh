#!/usr/bin/env bash
# Loads every page of the desktop UI with the snapshot harness and fails
# on a QML error in Klash's own files: one in a page's QML leaves that
# page blank in the app, while the harness goes on and saves a picture of
# the rest.
#
#   ui_check.sh <path to klash_snapshot>
#
# MauiKit's own files warn on their own account (a dialog footer, a focus
# policy); those are not Klash's, and are left out.
set -uo pipefail

HARNESS="${1:?path to klash_snapshot}"
OUT="${OUT:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/klash-ui-check}"
mkdir -p "$OUT"

KLASH_QML='^qrc:/(main\.qml|views/|components/)'
failed=0

# A harness that cannot load a library does not fail, it hangs: on Windows
# the loader puts up a dialog and waits, and the job sits until its own
# limit. Where the timeout command exists (the macOS runner has none) each
# page gets a few minutes, which a slow machine is still far within.
runner=""
if command -v timeout >/dev/null 2>&1; then
    runner="timeout 300"
fi

check() # name page width height
{
    local log="$OUT/$1.log"
    if ! $runner "$HARNESS" "$OUT/$1.png" 6000 "$2" "" "" "$3" "$4" > "$log" 2>&1; then
        echo "FAIL $1: the harness could not run"; failed=1
        tail -n 30 "$log"
    fi
    if ! grep -q "snapshot saved" "$log"; then
        echo "FAIL $1: nothing was rendered"; failed=1
        tail -n 30 "$log"
    fi
    if grep -qE "$KLASH_QML" "$log"; then
        echo "FAIL $1: QML errors in Klash's files:"; failed=1
        grep -E "$KLASH_QML" "$log" | head -10
    fi
    echo "checked $1"
}

check home        0 1100 720
check proxies     1 1100 720
check profiles    2 1100 720
check data        3 1100 720
check settings    4 1100 720
# The narrow layout, where the sidebar gives way to the head bar's menu
check home-narrow 0 400 640
check data-narrow 3 400 640

if [ "$failed" = 0 ]; then
    echo "every page loaded, with no QML errors in Klash's files"
fi
exit "$failed"
