import argparse
import datetime
import subprocess
import sys
from pathlib import Path

MIN_IOS_VERSION = "14.0"
MIN_ANDROID_API = 28
# gVisor is the TUN stack used with a platform-provided descriptor (mobile
# VPN); mihomo leaves it out unless asked
TAGS = "with_gvisor"


def get_version():
    with open('./go.mod') as file:
        for line in file.readlines():
            if "mihomo" in line and "klash" not in line:
                version_string = line.split(" ")[-1].strip()
                # Pseudo versions look like v1.19.34-0.20250101000000-abcdefabcdef
                parts = version_string.split("-")
                if len(parts) >= 3:
                    return "{}-{}".format(parts[0], parts[-1][:6])
                return version_string
    return "unknown"


def get_full_version():
    with open('./go.mod') as file:
        for line in file.readlines():
            if "mihomo" in line and "klash" not in line:
                return line.split(" ")[-1].strip()


def build_time():
    return datetime.datetime.now().strftime("%Y-%m-%d-%H%M")


def build_clash(version, output="clash.a", env=None):
    # Always write next to this script so the cwd cannot lose the artifact
    output = str(Path(__file__).resolve().parent / output)
    command = ["go", "build", "-trimpath", "-tags", TAGS,
               "-ldflags", '-X "github.com/metacubex/mihomo/constant.Version={}" '
               '-X "github.com/metacubex/mihomo/constant.BuildTime={}"'.format(version, build_time()),
               "-buildmode=c-archive", "-o", output]
    subprocess.check_call(command, env=env)
    if not Path(output).exists():
        raise SystemExit(f"build produced no archive at {output}")


def env_with_android(abi="arm64", api=MIN_ANDROID_API):
    """Cross environment for the Android NDK toolchain."""
    import os
    import sys

    # ANDROID_NDK_HOME (a specific version) wins; otherwise the newest NDK
    # under the SDK's ndk/ directory, as the macOS SDK layout has it
    if os.environ.get("ANDROID_NDK_HOME"):
        ndk = Path(os.environ["ANDROID_NDK_HOME"])
    else:
        ndk_root = Path.home() / "Library/Android/sdk/ndk"
        versions = sorted(ndk_root.iterdir()) if ndk_root.exists() else []
        if not versions:
            raise SystemExit("Android NDK not found (set ANDROID_NDK_HOME)")
        ndk = versions[-1]

    host = "darwin-x86_64" if sys.platform == "darwin" else "linux-x86_64"
    arch = {"arm64": "aarch64", "arm": "armv7a", "x86_64": "x86_64"}[abi]
    clang = ndk / f"toolchains/llvm/prebuilt/{host}/bin/{arch}-linux-android{api}-clang"
    if not clang.exists():
        raise SystemExit(f"NDK clang not found at {clang}")

    env = os.environ.copy()
    env["GOOS"] = "android"
    env["GOARCH"] = abi
    env["CGO_ENABLED"] = "1"
    env["CC"] = str(clang)
    env["CXX"] = str(clang) + "++"
    return env


def env_with_ios(simulator=False, abi="arm64"):
    """Cross environment for the iOS toolchain (device or simulator)."""
    import os
    import subprocess

    sdk = "iphonesimulator" if simulator else "iphoneos"
    sdk_path = subprocess.check_output(
        ["xcrun", "-sdk", sdk, "--show-sdk-path"]).decode().strip()

    goarch = abi if simulator else abi
    if simulator and abi == "x86_64":
        goarch = "amd64"

    target = f"{abi}-apple-ios{MIN_IOS_VERSION}"
    if simulator:
        target += "-simulator"

    env = os.environ.copy()
    env["GOOS"] = "ios"
    env["GOARCH"] = goarch
    env["CGO_ENABLED"] = "1"
    env["CC"] = f"clang -isysroot {sdk_path} -arch {abi} -target {target}"
    env["CXX"] = env["CC"] + "++"
    return env


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--android", metavar="ABI", default=None,
                        choices=["arm64", "arm", "x86_64"],
                        help="cross-compile the core for Android")
    parser.add_argument("--ios", action="store_true",
                        help="cross-compile the core for iOS devices (arm64)")
    parser.add_argument("--ios-sim", metavar="ABI", default=None,
                        choices=["arm64", "x86_64"],
                        help="cross-compile the core for the iOS simulator")
    args = parser.parse_args()

    version = get_version()
    print("current mihomo version:", version)

    if args.android:
        # android/arm64 does not support c-archive; c-shared produces the
        # .so bundled into the APK's jniLibs
        env = env_with_android(args.android)
        output = f"libclash-android-{args.android}.so"
        # cmfa: mihomo's build for an unprivileged in-app core. Without it
        # the TUN reads /data/system/packages.xml (root only) and fails
        subprocess.check_call(["go", "build", "-trimpath", "-tags", "cmfa," + TAGS,
                               "-ldflags", '-X "github.com/metacubex/mihomo/constant.Version={}" '
                               '-X "github.com/metacubex/mihomo/constant.BuildTime={}" '
                               # Without a SONAME the app library records the
                               # build machine's absolute path as its
                               # dependency and fails to load on the device
                               '-extldflags=-Wl,-soname,{}'.format(version, build_time(), output),
                               "-buildmode=c-shared", "-o", output],
                              env=env)
        print("build shared library complete:", output)
    elif args.ios:
        env = env_with_ios(simulator=False)
        build_clash(version, "clash-ios-arm64.a", env)
        print("build static library complete: clash-ios-arm64.a")
    elif args.ios_sim:
        env = env_with_ios(simulator=True, abi=args.ios_sim)
        output = f"clash-ios-sim-{args.ios_sim}.a"
        build_clash(version, output, env)
        print("build static library complete:", output)
    else:
        build_clash(version)
        print("build static library complete: clash.a")


if __name__ == "__main__":
    run()
