#!/usr/bin/env bash
set -euo pipefail
usage() { echo 'Usage: bash release-linux.sh setup | build | package | verify | publish'; }
case ${1:-help} in
  setup|build|package|verify|publish) action=$1 ;;
  help|--help|-h) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
[[ $(uname -sm) == 'Linux x86_64' ]] || { echo 'Use an x86-64 Linux machine.' >&2; exit 1; }
cd "$(dirname "$0")"
property() { sed -n "s/^$1=//p" release.properties; }
source_hash=$(property source)
[[ $source_hash =~ ^[a-f0-9]{64}$ ]] || exit 1
echo "$source_hash  source.tar.gz" | sha256sum -c -
if [[ ${2:-} != --container ]]; then
  if command -v podman >/dev/null; then engine=podman
  elif command -v docker >/dev/null; then engine=docker
  else
    if [[ $action != setup ]]; then echo 'Run bash release-linux.sh setup first.' >&2; exit 1; fi
    echo 'Installing Podman using your system package manager. Review its install prompt.'
    if command -v apt-get >/dev/null; then
      if ! apt-get -s install podman >/dev/null 2>&1; then
        sudo apt-get update
      fi
      sudo apt-get install podman
    elif command -v dnf >/dev/null; then sudo dnf install podman
    elif command -v pacman >/dev/null; then sudo pacman -S podman
    else echo 'Install Podman or Docker and rerun setup.' >&2; exit 1
    fi
    engine=podman
  fi
  cache="${XDG_CACHE_HOME:-$HOME/.cache}/axichat-desktop"
  (umask 077; mkdir -p "$cache")
  image="localhost/axichat-builder:$(sha256sum Dockerfile | cut -c1-16)"
  if [[ $action == setup ]]; then
    context=$(mktemp -d)
    trap 'rm -rf "$context"' EXIT
    cp Dockerfile "$context/"
    "$engine" build --build-arg "WPE_JOBS=${WPE_JOBS:-2}" -t "$image" "$context"
    rm -rf "$context"
    trap - EXIT
  fi
  opts=(--rm -i --user "$(id -u):$(id -g)" -e HOME=/work/home -v "$cache:/work:Z" -v "$PWD:/kit:Z")
  if [[ $engine == podman ]]; then opts+=(--userns=keep-id); fi
  if [[ -t 0 && -t 1 ]]; then opts+=(-t); fi
  if [[ $action == setup || $action == build || $action == publish ]]; then opts+=(-e SHOREBIRD_TOKEN); fi
  exec "$engine" run "${opts[@]}" "$image" bash /kit/release-linux.sh "$action" --container
fi

version=$(property version)
shorebird_flutter=$(property shorebird_flutter)
[[ $shorebird_flutter =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Prepare a fresh kit with a Shorebird Flutter pin.' >&2; exit 1; }
sdk="/work/flutter-$(property flutter)"
cli="/work/shorebird-$(property shorebird)"
src="/work/$source_hash"
export PATH="$sdk/bin:$cli/bin:$PATH"
export CARGO_HOME=/work/cargo
export FLUTTER_SUPPRESS_ANALYTICS=true
SOURCE_DATE_EPOCH=$(property epoch)
export SOURCE_DATE_EPOCH
if [[ $action == setup ]]; then
  mkdir -p "$HOME"
  rustc --version
  cargo --version
  install_sdk() {
    if [[ ! -d $1 ]]; then git clone --branch "$2" --depth 1 "https://github.com/$3.git" "$1"; fi
    [[ $(git -C "$1" describe --tags --exact-match) == "$2" ]] || { echo "Wrong SDK in $1" >&2; exit 1; }
  }
  install_sdk "$sdk" "$(property flutter)" flutter/flutter
  install_sdk "$cli" "v$(property shorebird)" shorebirdtech/shorebird
  flutter precache --linux
  shorebird flutter precache --flutter-version="$shorebird_flutter"
  if [[ -z ${SHOREBIRD_TOKEN:-} ]]; then shorebird login --device; fi
  exit 0
fi

archive=axichat-linux.tar.gz
image=axichat-x86_64.AppImage
deb=axichat-linux-amd64.deb
manifest="$src/build/shorebird/release-linux.json"
bundle="$src/build/linux/x64/release/bundle"
receipt="$src/build/packaged.sha256"
release_hashes() (
  cd "$1" || exit 1
  sha256sum "$manifest" "$bundle/lib/libapp.so" "$archive" "$image" "$deb" \
    "$archive.sha256" "$image.sha256" "$deb.sha256"
)
check_hashes() {
  release_hashes "$1" | cmp -s - "$2" || {
    echo 'Missing build record or changed release files. Repackage on the original builder.' >&2
    exit 1
  }
  [[ -n $(find "$1/$image" -maxdepth 0 -type f -perm -100 -print) ]] || {
    echo "Missing execute permission on $image" >&2
    exit 1
  }
}
verify() (
  cd "$1"
  for file in "$archive" "$image" "$deb"; do
    [[ -s $file && $(cat "$file.sha256") == "$(sha256sum "$file")" ]] || { echo "Invalid $file" >&2; exit 1; }
  done
  tar -tzf "$archive" ./axichat ./AppRun ./usr/lib/axichat/axichat >/dev/null
  [[ $(dpkg-deb -f "$deb" Version) == "$version" && $(dpkg-deb -f "$deb" Architecture) == amd64 ]]
  deps=$(dpkg-deb -f "$deb" Depends)
  for dep in bubblewrap xdg-dbus-proxy xdg-user-dirs xdg-desktop-portal glib-networking libgtk-3-common gnome-keyring; do
    [[ ", $deps," == *", $dep,"* ]] || { echo "Missing Debian dependency: $dep" >&2; exit 1; }
  done
  [[ $(od -An -tx1 -j8 -N3 "$image" | tr -d ' ') == 414902 ]]
  unsquashfs -s -offset "$(stat -c %s "$AXICHAT_APPIMAGE_RUNTIME_FILE")" "$image" >/dev/null
  stat -c '%n: %s bytes' "$archive" "$image" "$deb"
  echo "Debian installed size: $(dpkg-deb -f "$deb" Installed-Size) KiB"
)
if [[ $action == publish || $action == verify ]]; then
  check_hashes /kit/linux "$receipt"
  if [[ $action == verify ]]; then verify /kit/linux; exit 0; fi
fi
if [[ $action != publish && -e /kit/linux ]]; then echo 'Move the existing linux output aside first.' >&2; exit 1; fi
if [[ $action == build ]]; then
  if [[ -d $src ]]; then
    echo "Preserving the previous build under $source_hash-previous-*"
    mv -T "$src" "$src-previous-$(date +%s)"
  fi
  mkdir "$src"
  tar -xzf source.tar.gz -C "$src"
  (
    fdo=$(mktemp -d)
    trap 'rm -rf "$fdo"' EXIT
    cd "$fdo"
    curl -fsSL --retry 3 https://wpewebkit.org/releases/wpebackend-fdo-1.16.1.tar.xz -o fdo.tar.xz
    echo '544ae14012f8e7e426b8cb522eb0aaaac831ad7c35601d1cf31d37670e0ebb3b  fdo.tar.xz' | sha256sum -c -
    tar xf fdo.tar.xz
    meson setup build wpebackend-fdo-1.16.1 --prefix="$fdo/install" --libdir=lib --buildtype=release --wrap-mode=nodownload
    ninja -C build -j 2 install
    export PKG_CONFIG_PATH="$fdo/install/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    pkg-config --exact-version=1.16.1 wpebackend-fdo-1.0
    cd "$src"
    flutter pub get --enforce-lockfile
    flutter gen-l10n
    dart run build_runner build
    export LDFLAGS="-Wl,-rpath-link,$fdo/install/lib${LDFLAGS:+ $LDFLAGS}"
    shorebird release linux --no-upload --flutter-version="$shorebird_flutter" -- --dart-define-from-file=packaging/desktop.json
    if [[ ! -s "$bundle/lib/libWPEBackend-fdo-1.0.so.1" ]] ||
       ! readelf -d "$bundle/lib/libflutter_inappwebview_linux_plugin.so" | grep -F 'Shared library: [libWPEBackend-fdo-1.0.so.1]' >/dev/null; then
      echo 'The Linux webview did not bundle and link WPEBackend-FDO.' >&2
      exit 1
    fi
  )
fi

python3 - "$manifest" "$bundle/data/flutter_assets/version.json" "$version" "$shorebird_flutter" "$(property app)" <<'PY'
import json, sys
_, manifest, bundle, version, flutter, app = sys.argv
with open(manifest) as f:
    actual = json.load(f)
with open(bundle) as f:
    metadata = json.load(f)
if (actual["release_type"], actual["release_version"], actual["flutter_version"], actual["app_id"]) != ("linux", version, flutter, app):
    sys.exit("Shorebird manifest mismatch")
if metadata["version"] + "+" + metadata["build_number"] != version:
    sys.exit("Linux application version mismatch")
PY
if [[ $action == publish ]]; then
  cd "$src"
  exec shorebird release --upload-from "$manifest"
fi
stage=$(mktemp -d "$src/build/.linux.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
"$src/tool/package_appimage.sh" "$bundle" "$version" "$stage" "$stage/portable"
"$src/tool/package_deb.sh" "$stage/portable" "$version" "$stage"
rm -rf "$stage/portable"
"$src/tool/write_sha256_files.sh" "$stage/$archive" "$stage/$image" "$stage/$deb"
verify "$stage"
release_hashes "$stage" > "$stage/packaged.sha256"
transfer=$(mktemp -d /kit/.linux.XXXXXXXX)
trap 'rm -rf "$stage" "$transfer"' EXIT
cp -a "$stage"/axichat-* "$transfer/"
check_hashes "$transfer" "$stage/packaged.sha256"
mv -T "$transfer" /kit/linux
trap 'rm -rf "$stage"' EXIT
mv "$stage/packaged.sha256" "$receipt"
echo 'Test the files in linux/ on a clean desktop before running bash release-linux.sh publish.'
