#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
bash release-linux.sh verify
if command -v podman >/dev/null; then engine=podman; else engine=docker; fi
if [[ $# == 0 ]]; then set -- debian ubuntu fedora arch opensuse; fi
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp linux/axichat-linux-amd64.deb linux/axichat-linux.tar.gz linux/axichat-x86_64.AppImage "$stage/"
chmod 755 "$stage" "$stage/axichat-x86_64.AppImage"
chmod 644 "$stage/"*.deb "$stage/"*.tar.gz
for bundle in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/ca-bundle.pem; do
  if [[ -s $bundle ]]; then cp "$bundle" "$stage/roots.crt"; break; fi
done
for target in "$@"; do
  case $target in
    debian) image=docker.io/library/debian:13 ;;
    ubuntu) image=docker.io/library/ubuntu:24.04 ;;
    fedora) image=registry.fedoraproject.org/fedora:latest ;;
    arch) image=docker.io/library/archlinux:latest ;;
    opensuse) image=registry.opensuse.org/opensuse/tumbleweed:latest ;;
    *) echo "Unknown test target $target" >&2; exit 2 ;;
  esac
  echo "Checking $image"
  "$engine" run --rm -i -v "$stage:/packages:ro,Z" "$image" bash -seu -o pipefail -- "$target" <<'CHECK'
case $1 in
  debian|ubuntu)
    export DEBIAN_FRONTEND=noninteractive
    if [[ -s /packages/roots.crt ]]; then
      install -Dm644 /packages/roots.crt /etc/ssl/certs/ca-certificates.crt
      sed -i 's|http://|https://|g' /etc/apt/sources.list.d/*.sources
    fi
    apt-get update -o APT::Update::Error-Mode=any
    apt-get install -y --no-install-recommends /packages/axichat-linux-amd64.deb
    ;;
  fedora)
    dnf install -y tar gzip gtk3 glib-networking mesa-libgbm libglvnd-glx libglvnd-egl libX11-xcb bubblewrap xdg-dbus-proxy ;;
  arch)
    pacman -Syu --noconfirm --needed gtk3 glib-networking mesa libglvnd bubblewrap xdg-dbus-proxy ;;
  opensuse)
    zypper --non-interactive install tar gzip libgtk-3-0 glib-networking libgbm1 libGL1 libEGL1 libX11-xcb1 bubblewrap xdg-dbus-proxy ;;
esac
check_tree() (
  cd "$1/usr/lib/axichat"
  export LD_LIBRARY_PATH="$PWD/lib:$PWD/.."
  test -x /usr/bin/bwrap && test -x /usr/bin/xdg-dbus-proxy || exit 1
  test -e lib/libsecret-1.so.0 || test -e ../libsecret-1.so.0
  test -e ../libWPEWebKit-2.0.so.1 && test ../libWPEWebKit-2.0.so.1 -ef lib/libWPEWebKit-2.0.so.1 || exit 1
  for binary in axichat lib/*.so* lib/wpe-webkit-2.0/WPE* lib/wpe-webkit-2.0/injected-bundle/*.so ../*.so*; do
    [[ -f $binary && ! -L $binary ]] || continue
    output=$(ldd "$binary")
    if [[ $output == *'not found'* ]]; then echo "$binary: $output" >&2; exit 1; fi
  done
  for module in /usr/lib{,64,/x86_64-linux-gnu}/gio/modules/lib{giognutls,gvfsdbus}.so; do
    [[ -f $module ]] || continue
    output=$(ldd -r "$module" 2>&1)
    if [[ $output == *'undefined symbol'* || $output == *'not found'* ]]; then echo "$module: $output" >&2; exit 1; fi
  done
)
if [[ -d /opt/axichat ]]; then
  check_tree /opt/axichat
  apt-get install -y --no-install-recommends xvfb xauth xdotool libsecret-tools libgl1-mesa-dri fonts-dejavu-core dbus-daemon
  useradd -m tester
  timeout 90 runuser -u tester -- dbus-run-session -- xvfb-run -a bash -seu <<'SESSION'
cd "$HOME"
export XDG_RUNTIME_DIR="$HOME/run"
mkdir -m 700 "$XDG_RUNTIME_DIR"
printf test | gnome-keyring-daemon --unlock --components=secrets
gnome-keyring-daemon --start --components=secrets
export LD_LIBRARY_PATH=/opt/axichat/usr/lib/axichat/lib:/opt/axichat/usr/lib
printf probe | secret-tool store --label=Axichat-test app axichat-test
test "$(secret-tool lookup app axichat-test)" = probe
secret-tool clear app axichat-test
unset LD_LIBRARY_PATH
axichat &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
timeout 45 xdotool search --sync --onlyvisible --name '^Axichat$'
kill -0 "$pid"
SESSION
fi
mkdir /tmp/portable
tar -C /tmp/portable -xzf /packages/axichat-linux.tar.gz
check_tree /tmp/portable
cd /tmp
/packages/axichat-x86_64.AppImage --appimage-extract >/dev/null
check_tree /tmp/squashfs-root
CHECK
  echo "Passed $target"
done
