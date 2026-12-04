<h1 align="center">
  <img src="src/assets/logo.png" alt="Klash" width="200">
  <br>Klash<br>
</h1>

A cross-platform Clash GUI with an embedded [mihomo](https://github.com/MetaCubeX/mihomo) core.
The desktop app is built with Qt 6 and MauiKit 4; the Android and iOS apps share its backend
with a plain Qt Quick Controls UI.

| Platform | How traffic reaches the core | Status |
|---|---|---|
| Linux, macOS | Local mixed proxy, optional system proxy | Working |
| Android | System VPN (`VpnService` + TUN) | Working, verified on the emulator |
| iOS | Network Extension (packet tunnel) | Builds; needs signing to run on a device |
| Windows | Local mixed proxy, optional system proxy | Built and packaged by CI; not tried by hand on a desktop |

## Architecture

```
QML ── KlashCore / models ── KlashCoreClient ── klashCall(json) ── mihomo (Go, c-archive)
```

- The core exposes one C function, `klashCall`, that takes and returns JSON
  (`clash/klash_core.h`, `clash/api.go`). mihomo's REST controller is never started.
- `KlashCoreClient` (`src/core`) is the only C++ that talks to the core. Its transport is
  swappable: in-process on desktop and Android, relayed to the Network Extension on iOS.
- `KlashCore` caches state for QML; the models update incrementally (no resets per poll).

See [docs/MOBILE.md](docs/MOBILE.md) for the mobile VPN design and [docs/UX.md](docs/UX.md)
for the interaction spec.

## Building (desktop)

Requirements: CMake ≥ 3.20, Qt ≥ 6.5, KF6 (CoreAddons, I18n), ECM, MauiKit 4, Go ≥ 1.24.

On macOS, `tools/setup_macos_deps.sh` builds the KDE dependencies Homebrew does not ship;
see [docs/BUILDING-macos.md](docs/BUILDING-macos.md).

On Windows the whole toolchain is MinGW, as MSVC cannot link the core: from Git Bash,
`tools/ci/windows.sh` sets it up, builds, tests and packages; see
[docs/BUILDING-windows.md](docs/BUILDING-windows.md).

```bash
cd clash && python3 build_clash.py && cd ..   # builds clash/clash.a
cmake -S . -B build -G Ninja
cmake --build build
```

## Tests

```bash
bash tests/smoke/run_smoke.sh                 # drives the core through klashCall
cmake --build build --target klash_unit_tests && ./build/tests/unit/klash_unit_tests
cmake --build build --target klash_snapshot   # offscreen UI screenshots
```

## Mobile

Android and iOS builds use `src/mobile` as a standalone CMake project; commands are in
[docs/MOBILE.md](docs/MOBILE.md).
