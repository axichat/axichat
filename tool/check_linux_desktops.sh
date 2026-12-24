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
  if [[ -s $bundle ]]; then install -m644 "$bundle" "$stage/roots.crt"; break; fi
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
  trap 'echo "FAILED: $target desktop check. Do not publish these packages." >&2' ERR
  "$engine" run --rm -i -v "$stage:/packages:ro,Z" "$image" bash -seu -o pipefail -- "$target" <<'CHECK'
case $1 in
  debian|ubuntu)
    export DEBIAN_FRONTEND=noninteractive
    if [[ ! -s /packages/roots.crt ]]; then
      echo 'Missing host CA bundle. Check the ca-certificates package on the Linux builder.' >&2
      exit 1
    fi
    printf '%s\n' 'Acquire::https::CAInfo "/packages/roots.crt";' > /etc/apt/apt.conf.d/99axichat
    sed -i 's|http://|https://|g' /etc/apt/sources.list.d/*.sources
    apt-get update -o APT::Update::Error-Mode=any
    apt-get install -y --no-install-recommends /packages/axichat-linux-amd64.deb
    ;;
  fedora)
    dnf install -y tar gzip gtk3 glib-networking gvfs mesa-libgbm libglvnd-glx libglvnd-egl libX11-xcb bubblewrap xdg-dbus-proxy xdg-user-dirs ;;
  arch)
    pacman -Syu --noconfirm --needed gtk3 glib-networking gvfs mesa libglvnd bubblewrap xdg-dbus-proxy xdg-user-dirs ;;
  opensuse)
    zypper --non-interactive install tar gzip libgtk-3-0 glib-networking gvfs libgbm1 libglvnd libX11-xcb1 bubblewrap xdg-dbus-proxy xdg-user-dirs ;;
esac
check_tree() (
  cd "$1/usr/lib/axichat"
  export LD_LIBRARY_PATH="$PWD/lib:$PWD/.."
  test -x /usr/bin/bwrap && test -x /usr/bin/xdg-dbus-proxy || exit 1
  command -v xdg-user-dir >/dev/null || { echo 'Missing xdg-user-dirs' >&2; exit 1; }
  test -e lib/libsecret-1.so.0 || test -e ../libsecret-1.so.0
  test -e ../libWPEWebKit-2.0.so.1 && test ../libWPEWebKit-2.0.so.1 -ef lib/libWPEWebKit-2.0.so.1 || exit 1
  for binary in axichat lib/*.so* lib/wpe-webkit-2.0/WPE* lib/wpe-webkit-2.0/injected-bundle/*.so ../*.so*; do
    [[ -f $binary && ! -L $binary ]] || continue
    if ! output=$(ldd "$binary" 2>&1) || [[ $output == *'not found'* ]]; then
      echo "$binary: $output" >&2
      exit 1
    fi
  done
)
check_gio() (
  export LD_LIBRARY_PATH="$1/usr/lib/axichat/lib:$1/usr/lib"
  for name in libgiognutls.so libgvfsdbus.so; do
    for module in /usr/lib{,64,/x86_64-linux-gnu}/gio/modules/"$name"; do
      [[ -f $module ]] || continue
      if ! output=$(ldd -r "$module" 2>&1) || [[ $output == *'undefined symbol'* || $output == *'not found'* ]]; then
        echo "$module: $output" >&2
        exit 1
      fi
      echo "Checked $module against $1"
      continue 2
    done
    echo "Missing GIO module: $name" >&2
    exit 1
  done
)
if [[ -d /opt/axichat ]]; then
  check_tree /opt/axichat
  command -v gnome-keyring-daemon
  if [[ ! -s /usr/share/dbus-1/services/org.freedesktop.portal.Desktop.service ]] ||
     ! grep -Fq 'org.freedesktop.impl.portal.FileChooser' /usr/share/xdg-desktop-portal/portals/*.portal; then
    echo 'FAILED: No desktop portal with a file chooser installed' >&2
    exit 1
  fi
  echo 'Desktop portal and file chooser installed'
  apt-get install -y --no-install-recommends xvfb xauth xdotool gvfs libgl1-mesa-dri libglx-mesa0 fonts-dejavu-core dbus-daemon dbus-bin at-spi2-core
  check_gio /opt/axichat
  echo 'Starting container system bus'
  mkdir -p /run/dbus
  dbus-uuidgen --ensure
  dbus-daemon --system --fork
  dbus-send --system --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames >/dev/null
  useradd -m tester
  install -d -m700 -o tester -g tester /run/axichat-test
  echo 'Starting test display and session bus'
  timeout 90 runuser -u tester -- env XDG_RUNTIME_DIR=/run/axichat-test xvfb-run -a dbus-run-session -- bash -seu <<'SESSION'
cd "$HOME"
[[ $(xdg-user-dir DOCUMENTS) == /* ]] || { echo 'FAILED: Documents directory lookup' >&2; exit 1; }
dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames >/dev/null
echo 'Starting GNOME Keyring'
printf test | gnome-keyring-daemon --login
gnome-keyring-daemon --start --components=secrets
echo 'Starting Axichat'
log="$XDG_RUNTIME_DIR/startup.log"
AXICHAT_CHECK_KEYRING=1 /usr/bin/axichat > "$log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
fail_startup() {
  tail -n 15 "$log" >&2
  echo "FAILED: $*" >&2
  exit 1
}
for ((i=0; i<75; i++)); do
  if ! kill -0 "$pid" 2>/dev/null; then
    status=0
    wait "$pid" || status=$?
    fail_startup "Axichat exited during startup (status $status)"
  fi
  if grep -Fxq 'Axichat credential storage available: false' "$log"; then
    fail_startup 'Axichat could not use the keyring'
  fi
  if xdotool search --onlyvisible --name '^Axichat$' >/dev/null; then
    grep -Fx 'Axichat credential storage available: true' "$log" || fail_startup 'No credential storage result'
    echo 'Axichat window visible'
    exit 0
  fi
  sleep 1
done
fail_startup 'No visible Axichat window within 75 seconds'
SESSION
fi
mkdir /tmp/portable
tar -C /tmp/portable -xzf /packages/axichat-linux.tar.gz
check_tree /tmp/portable
check_gio /tmp/portable
cd /tmp
/packages/axichat-x86_64.AppImage --appimage-extract >/dev/null
check_tree /tmp/squashfs-root
check_gio /tmp/squashfs-root
CHECK
  trap - ERR
  echo "Passed $target"
done
echo "All requested desktop checks passed: $*"
