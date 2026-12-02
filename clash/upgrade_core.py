import subprocess
from build_clash import get_full_version
from build_clash import build_clash


def upgrade():
    subprocess.check_output("go get github.com/metacubex/mihomo@latest", shell=True)
    subprocess.check_output("go mod tidy", shell=True)


if __name__ == '__main__':
    print("start")
    current = get_full_version()
    print("current version:", current)
    upgrade()
    new_version = get_full_version()
    print("new version:", new_version, ", start building")
    build_clash(new_version)
    print("done")
