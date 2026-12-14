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
    if command -v apt-get >/dev/null; then sudo apt-get update && sudo apt-get install podman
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
sdk="/work/flutter-$(property flutter)"
cli="/work/shorebird-$(property shorebird)"
src="/work/$source_hash"
export PATH="$sdk/bin:$cli/bin:$HOME/.cargo/bin:$PATH"
export FLUTTER_SUPPRESS_ANALYTICS=true
SOURCE_DATE_EPOCH=$(property epoch)
export SOURCE_DATE_EPOCH
if [[ $action == setup ]]; then
  mkdir -p "$HOME"
  if [[ ! -x "$HOME/.cargo/bin/rustup" ]]; then
    curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --no-modify-path
  fi
  install_sdk() {
    if [[ ! -d $1 ]]; then git clone --branch "$2" --depth 1 "https://github.com/$3.git" "$1"; fi
    [[ $(git -C "$1" describe --tags --exact-match) == "$2" ]] || { echo "Wrong SDK in $1" >&2; exit 1; }
  }
  install_sdk "$sdk" "$(property flutter)" flutter/flutter
  install_sdk "$cli" "v$(property shorebird)" shorebirdtech/shorebird
  flutter precache --linux
  shorebird flutter precache --flutter-version="$(property flutter)"
  shorebird login --device
  exit 0
fi

archive=axichat-linux.tar.gz
image=axichat-x86_64.AppImage
deb=axichat-linux-amd64.deb
verify() (
  cd "$1"
  for file in "$archive" "$image" "$deb"; do
    [[ -s $file && $(cat "$file.sha256") == "$(sha256sum "$file")" ]] || { echo "Invalid $file" >&2; exit 1; }
  done
  tar -tzf "$archive" ./axichat ./AppRun ./usr/lib/axichat/axichat >/dev/null
  [[ $(dpkg-deb -f "$deb" Version) == "$version" && $(dpkg-deb -f "$deb" Architecture) == amd64 ]]
  [[ -n $(dpkg-deb -f "$deb" Depends) ]]
  ./"$image" --appimage-version
)
if [[ $action == verify ]]; then verify /kit/linux; exit 0; fi
if [[ $action != publish && -e /kit/linux ]]; then echo 'Move the existing linux output aside first.' >&2; exit 1; fi
if [[ $action == build ]]; then
  if [[ -d $src ]]; then
    echo "Preserving the previous build under $source_hash-previous-*"
    mv -T "$src" "$src-previous-$(date +%s)"
  fi
  mkdir "$src"
  tar -xzf source.tar.gz -C "$src"
  (
    cd "$src"
    flutter pub get --enforce-lockfile
    flutter gen-l10n
    dart run build_runner build
    shorebird release linux --no-upload --flutter-version="$(cat .flutter-version)" -- --dart-define-from-file=packaging/desktop.json
  )
fi

manifest="$src/build/shorebird/release-linux.json"
bundle="$src/build/linux/x64/release/bundle"
python3 - "$manifest" "$bundle/data/flutter_assets/version.json" "$version" "$(property flutter)" "$(property app)" <<'PY'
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
  verify /kit/linux
  sha256sum --check "$src/build/packaged.sha256"
  cd "$src"
  exec shorebird release --upload-from "$manifest"
fi
stage=$(mktemp -d /kit/.linux.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
"$src/tool/package_appimage.sh" "$bundle" "$version" "$stage" "$stage/portable"
"$src/tool/package_deb.sh" "$stage/portable" "$version" "$stage"
rm -rf "$stage/portable"
"$src/tool/write_sha256_files.sh" "$stage/$archive" "$stage/$image" "$stage/$deb"
verify "$stage"
mv -T "$stage" /kit/linux
sha256sum "$manifest" "$bundle/lib/libapp.so" /kit/linux/*.sha256 > "$src/build/packaged.sha256"
echo 'Test the files in linux/ on a clean desktop before running bash release-linux.sh publish.'
