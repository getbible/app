#!/usr/bin/env bash
# Run inside a clean CI distribution container, mounted at /work with /work/dist.
set -euo pipefail
cd /work
source /etc/os-release
shopt -s nullglob
manifests=(dist/*-linux-x64-manifest.json)
(( ${#manifests[@]} == 1 ))

case "$ID" in
    ubuntu|debian)
        export DEBIAN_FRONTEND=noninteractive
        apt-get -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update
        apt-get -o Acquire::Retries=3 install -y ./dist/*.deb xvfb xauth dbus-x11 python3 desktop-file-utils libgl1-mesa-dri
        ;;
    fedora)
        dnf install -y ./dist/*.rpm xorg-x11-server-Xvfb xorg-x11-xauth dbus-daemon python3 desktop-file-utils mesa-dri-drivers
        ;;
    arch)
        pacman -Syu --noconfirm --needed xorg-server-xvfb xorg-xauth dbus python desktop-file-utils
        pacman -U --noconfirm dist/*.pkg.tar.zst
        ;;
    *)
        echo "Unsupported test distribution: $ID" >&2
        exit 1
        ;;
esac

read -r version build < <(python3 - "${manifests[0]}" <<'PYTHON'
import json, sys
with open(sys.argv[1], encoding="utf-8") as source:
    metadata = json.load(source)
print(metadata["release_version"], metadata["build_number"])
PYTHON
)
case "$ID" in
    ubuntu|debian) test "$(dpkg-query -W -f='${Version}' getbible)" = "${version/-/\~}-$build" ;;
    fedora) test "$(rpm -q --qf '%{VERSION}-%{RELEASE}' getbible)" = "${version/-/\~}-$build" ;;
    arch) test "$(pacman -Q getbible)" = "getbible ${version/-/}-$build" ;;
esac

desktop-file-validate /usr/share/applications/life.getbible.mobile.desktop
test -f /usr/share/icons/hicolor/512x512/apps/life.getbible.mobile.png
test -x /usr/bin/getbible
test "$(readlink -f /usr/bin/getbible)" = /opt/getbible/getbible
# Flutter opens an OpenGL surface. Use Xvfb's software renderer inside the
# display-less container and an isolated session bus for the GTK application.
export LIBGL_ALWAYS_SOFTWARE=1
xvfb-run -a dbus-run-session -- python3 scripts/release/smoke_desktop.py /usr/bin/getbible
