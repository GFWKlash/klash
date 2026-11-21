import subprocess
import datetime
import os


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


def build_clash(version):
    build_time = datetime.datetime.now().strftime("%Y-%m-%d-%H%M")
    command = f"""go build -trimpath -ldflags '-X "github.com/metacubex/mihomo/constant.Version={version}" \
-X "github.com/metacubex/mihomo/constant.BuildTime={build_time}"' \
-buildmode=c-archive -o clash.a """
    subprocess.check_output(command, shell=True)


def run():
    version = get_version()
    print("current mihomo version:", version)
    build_clash(version)
    print("build static library complete!")
    print("done")


if __name__ == "__main__":
    run()
