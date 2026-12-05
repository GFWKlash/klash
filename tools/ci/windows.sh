#!/usr/bin/env bash
# Builds and tests Klash's desktop app on Windows from a clean system. CI
# runs it on windows-latest under Git Bash:
#
#   tools/ci/windows.sh
#
# MSVC cannot link the core: Go's c-archive for Windows is built for the
# GNU ABI (MinGW-w64). So the whole toolchain is MinGW, the GCC flavour
# that Go documents: Qt's own MinGW build, and the MinGW Qt ships with
# it. Go, Qt and ECM come from their upstream releases, the KDE
# frameworks and MauiKit are built from source with
# tools/setup_macos_deps.sh. None of that touches the app's own files.
#
# Paths handed to the native tools (cmake, aqt, go) are in Windows form:
# Git Bash's /c/... is a shell convention that they do not read.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local/kde6}"
# 6.10.2 is the newest Windows release aqtinstall can see the MinGW
# build of: for 6.12 the online repository was reshaped (one directory
# per toolchain) and it looks in the old place.
QT_VERSION="6.10.2"
QT_ROOT="${QT_ROOT:-$HOME/.local/qt}"
WORK="${WORK:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/klash-ci}"

winpath() # prints a Windows-style path (C:/...) for a native tool
{
    cygpath -m "$1"
}

echo ">>> Go"
# The version the core's go.mod names: its toolchain line if it has one,
# else its go line
GO_VERSION="$(awk '/^toolchain /{print $2; exit}' "$ROOT/clash/go.mod")"
[ -n "$GO_VERSION" ] || GO_VERSION="go$(awk '/^go /{print $2; exit}' "$ROOT/clash/go.mod")"
GOROOT="$HOME/.local/$GO_VERSION"
if [ ! -x "$GOROOT/bin/go.exe" ]; then
    mkdir -p "$HOME/.local"
    curl -fsSL "https://go.dev/dl/${GO_VERSION}.windows-amd64.zip" -o "$HOME/.local/go.zip"
    # The checksum the download site publishes for this archive, matched
    # against what came in: a truncated or tampered one is not to become
    # the toolchain the cache keeps for the runs after it
    want="$(curl -fsSL "https://go.dev/dl/?mode=json&include=all" \
        | python3 -c 'import json,sys; found=[f for r in json.load(sys.stdin) for f in r["files"] if f["filename"]==sys.argv[1]]; print(found[0]["sha256"] if found else "")' \
        "${GO_VERSION}.windows-amd64.zip")"
    [ -n "$want" ] || { echo "the download site publishes no checksum for ${GO_VERSION}.windows-amd64.zip"; exit 1; }
    echo "$want  $HOME/.local/go.zip" | sha256sum -c - >/dev/null \
        || { echo "the Go archive does not match its published checksum"; rm -f "$HOME/.local/go.zip"; exit 1; }
    unzip -q -o "$HOME/.local/go.zip" -d "$HOME/.local"
    mv "$HOME/.local/go" "$GOROOT"
    rm "$HOME/.local/go.zip"
fi
export PATH="$GOROOT/bin:$PATH"
go version

echo ">>> Qt $QT_VERSION (MinGW)"
# win64_mingw is Qt's GCC MinGW-w64 build; the MinGW it is built with, and
# that it needs at link time, is a separate tool archive (tools_mingw1310)
QT_DIR="$QT_ROOT/$QT_VERSION/mingw_64"
# aqt puts tools under Tools/<name>; find it whether or not it is there yet
MINGW_DIR="$(ls -d "$QT_ROOT"/Tools/mingw*_64 2>/dev/null | head -1 || true)"
if [ ! -d "$QT_DIR" ] || [ -z "$MINGW_DIR" ]; then
    # A venv on Windows keeps its executables in Scripts/, with a suffix
    if [ ! -x "$HOME/.local/aqt-venv/Scripts/aqt.exe" ]; then
        python3 -m venv "$HOME/.local/aqt-venv"
        # Pinned: the version the Qt repository layouts this script names
        # were tried with
        "$HOME/.local/aqt-venv/Scripts/python.exe" -m pip install -q "aqtinstall==3.3.0"
    fi
    AQT="$HOME/.local/aqt-venv/Scripts/aqt.exe"
    if [ ! -d "$QT_DIR" ]; then
        "$AQT" install-qt windows desktop "$QT_VERSION" win64_mingw \
            -m qtmultimedia qtshadertools -O "$(winpath "$QT_ROOT")" >/dev/null
    fi
    "$AQT" install-tool windows desktop tools_mingw1310 qt.tools.win64_mingw1310 \
        -O "$(winpath "$QT_ROOT")" >/dev/null
    MINGW_DIR="$(ls -d "$QT_ROOT"/Tools/mingw*_64 2>/dev/null | head -1 || true)"
fi
[ -n "$MINGW_DIR" ] || { echo "MinGW not found under $QT_ROOT/Tools"; ls -R "$QT_ROOT/Tools" || true; exit 1; }

# The MinGW first on PATH and pinned in CC/CXX: CMake's Ninja generator,
# the frameworks' builds and cgo all pick it up ahead of any MSVC/Clang on
# the runner
export PATH="$MINGW_DIR/bin:$PATH"
export CC="$(winpath "$MINGW_DIR/bin/gcc.exe")"
export CXX="$(winpath "$MINGW_DIR/bin/g++.exe")"
export CGO_ENABLED=1
gcc --version | head -1
"$QT_DIR/bin/qmake.exe" -query QT_VERSION

# The frameworks' builds name a prefix path of their own (PREFIX, Qt),
# which keeps an inherited CMAKE_PREFIX_PATH out; tools/setup_macos_deps.sh
# appends this root to it, and Qt's own find_package(Qt6) reads it too
export Qt6_ROOT="$(winpath "$QT_DIR")"
WIN_PREFIX="$(winpath "$PREFIX")"

echo ">>> LibIntl and gettext tools (for KI18n)"
# KI18n requires libintl on non-glibc platforms and msgfmt/msgmerge at
# configure time. Pull only gettext-runtime's C headers/libs/DLLs from
# MSYS2 into PREFIX rather than putting MSYS2's mingw64/bin on PATH
# (which would collide with Qt's MinGW 13.1.0), and append MSYS2's
# /usr/bin at the end of PATH for msgfmt/msgmerge.
MSYS_ROOT="/c/msys64"
if [ ! -f "$PREFIX/include/libintl.h" ] || [ ! -x "$MSYS_ROOT/usr/bin/msgfmt.exe" ]; then
    "$MSYS_ROOT/usr/bin/pacman.exe" -Sy --noconfirm --needed \
        gettext mingw-w64-x86_64-gettext-runtime >/dev/null
    mkdir -p "$PREFIX/include" "$PREFIX/lib" "$PREFIX/bin"
    cp "$MSYS_ROOT/mingw64/include/libintl.h" "$PREFIX/include/"
    cp "$MSYS_ROOT/mingw64/lib/libintl.dll.a" "$PREFIX/lib/"
    cp "$MSYS_ROOT/mingw64/bin"/libintl-*.dll "$MSYS_ROOT/mingw64/bin"/libiconv-*.dll "$PREFIX/bin/"
fi
export PATH="$PATH:$MSYS_ROOT/usr/bin"

echo ">>> ECM"
if [ ! -f "$PREFIX/share/ECM/cmake/ECMConfig.cmake" ]; then
    mkdir -p "$PREFIX/src"
    [ -d "$PREFIX/src/ecm" ] || git clone -q --depth 1 --branch v6.23.0 \
        https://invent.kde.org/frameworks/extra-cmake-modules.git "$PREFIX/src/ecm"
    cmake -S "$(winpath "$PREFIX/src/ecm")" -B "$(winpath "$PREFIX/src/ecm/build")" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$WIN_PREFIX" \
        -DBUILD_HTML_DOCS=OFF -DBUILD_MAN_DOCS=OFF -DBUILD_QTHELP_DOCS=OFF -DBUILD_TESTING=OFF >/dev/null
    cmake --build "$PREFIX/src/ecm/build" >/dev/null
    cmake --install "$PREFIX/src/ecm/build" >/dev/null
fi

echo ">>> KDE frameworks and MauiKit"
"$ROOT/tools/setup_macos_deps.sh" "$WIN_PREFIX"

# The toolchain is complete: whatever fails from now on, it is not worth
# making it again over. Under GitHub Actions the workflow is told so
# here, and keeps it whatever comes of the rest.
[ -z "${GITHUB_OUTPUT:-}" ] || echo "toolchain=ready" >> "$GITHUB_OUTPUT"

echo ">>> core archive"
(cd "$ROOT/clash" && python3 build_clash.py)

echo ">>> Klash"
cmake -S "$(winpath "$ROOT")" -B "$(winpath "$WORK/build")" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$(winpath "$PREFIX");$(winpath "$QT_DIR")" \
    -DKLASH_QML_IMPORT_DIR="$(winpath "$PREFIX/lib/qml")"
cmake --build "$WORK/build" -j "$(nproc)" --target klash klash_unit_tests klash_snapshot

# The Qt DLLs and the frameworks' ones are not next to the executables
export PATH="$QT_DIR/bin:$PREFIX/bin:$MINGW_DIR/bin:$PATH"

echo ">>> unit tests"
UNIT_LOG="$WORK/unit-tests.txt"
rm -f "$UNIT_LOG"
# A harness that cannot load a library does not fail, it hangs: the
# loader puts up a dialog and waits (the check of the package below says
# more). Where the timeout command exists, the run gets a few minutes,
# and whatever came of it is said with its log.
runner=""
if command -v timeout >/dev/null 2>&1; then
    runner="timeout 300"
fi
if ! $runner env QT_QPA_PLATFORM=offscreen \
        "$WORK/build/tests/unit/klash_unit_tests.exe" -o "$(winpath "$UNIT_LOG"),txt"; then
    echo "the unit tests did not run to an end:"
    cat "$UNIT_LOG" 2>/dev/null || echo "(nothing was logged)"
    exit 1
fi
cat "$UNIT_LOG"
grep -q "0 failed" "$UNIT_LOG" || { echo "the unit tests failed"; exit 1; }

echo ">>> the UI loads"
# Without a console window (piped CI), Qt on Windows sends qDebug/qWarning
# to OutputDebugString instead of stderr unless told otherwise.
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    OUT="$WORK/klash-ui-check" "$ROOT/tools/ci/ui_check.sh" "$WORK/build/tests/snapshot/klash_snapshot.exe"

echo ">>> the package"
cmake --build "$WORK/build" --target klash_deploy

# That the folder runs on its own: with Qt, the KDE frameworks and the
# MinGW it was built with all renamed out of the way, so that nothing of
# them can be found by the build machine's paths. Klash.exe is started
# first, for its version; then the harness is put into the folder, next
# to it, and started with a PATH that has none of them either, to load
# the UI from what the folder holds: a DLL left out keeps it from
# starting, a QML module left out shows up as a page that does not
# load. (The shell itself keeps its own PATH, for grep and the like:
# only those two get the bare one.)
DEPLOY="$WORK/build/deploy/Klash"
# The MinGW lives under Qt's root, as aqt lays it out: hiding the root
# takes the toolchain with it, and the two are all there is to hide
case "$MINGW_DIR" in "$QT_ROOT"/*) tops="$QT_ROOT $PREFIX" ;; *) tops="$QT_ROOT $PREFIX $MINGW_DIR" ;; esac
hidden=""
hide() { for dir in $tops; do mv "$dir" "$dir.hidden"; hidden="$hidden $dir"; done; }
# And the harness out of the folder again, whatever comes of the run
restore() { rm -f "$DEPLOY/klash_snapshot.exe"; for dir in $hidden; do mv "$dir.hidden" "$dir"; done; hidden=""; }
trap restore EXIT
hide
cp "$WORK/build/tests/snapshot/klash_snapshot.exe" "$DEPLOY/"

# The Windows directory, the one thing the harness is given a path to.
# Windows matches the names of its variables without regard to case, and
# the shell does not: it has this one under a case other than the one
# Windows writes it as. So the name is matched without regard to case.
WINDOWS_DIR="$(env | grep -i '^systemroot=' | cut -d= -f2- || true)"
[ -n "$WINDOWS_DIR" ] || { echo "SystemRoot is not in the environment:"; env | grep -i 'systemroot\|windir'; exit 1; }
SYSTEM32_WIN="$(cygpath -w "$WINDOWS_DIR/System32")"
WINDOWS_WIN="$(cygpath -w "$WINDOWS_DIR")"
HARNESS_WIN="$(cygpath -m "$DEPLOY/klash_snapshot.exe")"
KLASH_WIN="$(cygpath -m "$DEPLOY/Klash.exe")"
rc=0

# Klash.exe itself, with the system's PATH alone: it tells its version
# once the core is up, which is before it looks at its command line, so
# this starts the Go core in the very copy that goes into the zip,
# stripped as that is. Offscreen, a build machine having no desktop, and
# with its data in a directory of the run's. A GUI application without
# a console shows its version in a message box, unless told not to.
# timeout ends a run that hangs instead (a missing DLL shows the loader's
# dialog and waits): the job would sit until its own limit otherwise.
# The version number the app is built with is to be in what it printed:
# an exit alone proves little, the core having been started before the
# command line was looked at.
KLASH_VERSION="$(sed -n 's/^set(KLASH_VERSION \(.*\))$/\1/p' "$ROOT/CMakeLists.txt")"
if [ -n "$KLASH_VERSION" ] \
        && version="$(KLASH_DATA_DIR="$WORK/klash-smoke-data" QT_COMMAND_LINE_PARSER_NO_GUI_MESSAGE_BOXES=1 \
                    /usr/bin/env PATH="$SYSTEM32_WIN;$WINDOWS_WIN" /usr/bin/timeout 120 "$KLASH_WIN" --version 2>&1)" \
        && echo "$version" | grep -qF "$KLASH_VERSION"; then
    echo "Klash.exe in the folder starts: $(echo "$version" | head -n 3)"
else
    echo "Klash.exe in the folder does not start:"
    echo "$version" | tail -n 20
    rc=1
fi

# Then the harness, started the same way. cygpath gives the Windows
# forms, which a Windows process reads. Nothing else is handed on: no
# import path, as Klash.exe gets none either, so the QML modules are
# found through the folder's qt.conf, or not at all.
WRAPPER="$WORK/isolated-harness.sh"
cat > "$WRAPPER" <<EOF
#!/usr/bin/env bash
PATH="$SYSTEM32_WIN;$WINDOWS_WIN" exec "$HARNESS_WIN" "\$@"
EOF
chmod +x "$WRAPPER"
export QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software

# The logs of this run go next to the build tree's, to compare the two
PACKAGE_OUT="$WORK/klash-ui-check-package"
if OUT="$PACKAGE_OUT" "$ROOT/tools/ci/ui_check.sh" "$WRAPPER"; then
    echo "the package runs on its own"
else
    echo "the package does not run on its own"
    rc=1
fi
restore
trap - EXIT

# What the pages loading cannot show either, Klash having the system
# draw its window: whether data/ is where the frameworks find their
# data, their translations included. MauiKit looks the configuration of
# its window controls up under the same generic data location, and logs
# what it found: nothing, where the folder put that wrong.
if grep -q 'CSD QML SOURCXE QUrl("")' "$PACKAGE_OUT"/*.log; then
    echo "the frameworks find no data in the folder: the window controls' configuration, looked up as the translations are, was not found"
    rc=1
fi

# What the pages loading does not show: whether the folder made the
# harness say anything it did not say in the build tree. Paths,
# addresses and numbers are left out of the comparison, as they differ
# between the two runs by themselves; and so is the window controls' line
# above, which differs only in that the folder has what the build tree
# lacks.
distinct() { cat "$1"/*.log | sed -E '/CSD QML SOURCXE/d; s/0x[0-9a-fA-F]+/<address>/g; s/[0-9]+/N/g; s#file:/+[^ "]*#<path>#g; s#(^|[^A-Za-z])[A-Za-z]:[\\/][^ "]*#\1<path>#g' | sort -u; }
distinct "$WORK/klash-ui-check" > "$WORK/log-lines-build-tree"
distinct "$PACKAGE_OUT" > "$WORK/log-lines-package"
new_lines="$(comm -13 "$WORK/log-lines-build-tree" "$WORK/log-lines-package")"
if [ -n "$new_lines" ]; then
    echo "logged with the package, and not in the build tree:"
    echo "$new_lines" | head -n 60
fi
exit $rc
