#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "$*" >&2; exit 1; }
repo="$tmp/checkout with spaces & unicode é"
mkdir -p "$repo"/{tool,packaging/{linux,windows}}
cp tool/{check_linux_desktops.sh,release_linux.sh,prepare_desktop_release.sh,release_windows.ps1,write_sha256_files.sh} "$repo/tool/"
cp packaging/linux/Dockerfile "$repo/packaging/linux/"
cp packaging/windows/release.cmd "$repo/packaging/windows/"
cp packaging/desktop.json "$repo/packaging/"
cp .flutter-version shorebird.yaml pubspec.yaml pubspec.lock "$repo/"
(
  cd "$repo"
  printf '9.8.7\n' > .flutter-version
  printf 'app_id: fixture\nflutter_version: 9.8.6\n' > shorebird.yaml
  git init -q
  git add .
  git -c user.name=fixture -c user.email=fixture@example.org -c commit.gpgsign=false commit -qm 'Release fixture.'
  echo secret > .env
  echo uncommitted > pubspec.yaml
  if bash tool/prepare_desktop_release.sh 1.2.3 2>/dev/null; then fail 'Accepted a version without a build number'; fi
  bash tool/prepare_desktop_release.sh 1.2.3+4
  [[ $(cat pubspec.yaml) == uncommitted ]]
  if bash tool/prepare_desktop_release.sh 1.2.3+4 2>/dev/null; then fail 'Overwrote an existing kit'; fi
  cd dist/desktop-*
  grep -Fx 'flutter=9.8.7' release.properties
  grep -Fx 'shorebird_flutter=9.8.6' release.properties
  tar -xOzf source.tar.gz ./pubspec.yaml | grep -Fx 'version: 1.2.3+4'
  tar -tzf source.tar.gz > names
  if grep -E '(^|/)(\.env|\.git)(/|$)' names; then fail 'Leaked local state'; fi
  grep -Fx './pubspec.lock' names
  grep -Fx './packaging/desktop.json' names
  [[ -s release.cmd && -s release_windows.ps1 && -s release-linux.sh && -s check_linux_desktops.sh && -s Dockerfile ]]
  shasum -a 256 -c source.tar.gz.sha256
)
mkdir "$tmp/bin"
export PATH="$tmp/bin:$PATH" XDG_CACHE_HOME="$tmp/cache"
printf '#!/bin/sh\necho Linux x86_64\n' > "$tmp/bin/uname"
if ! command -v sha256sum >/dev/null; then
  printf '#!/bin/sh\nexec shasum -a 256 "$@"\n' > "$tmp/bin/sha256sum"
fi
cat > "$tmp/bin/podman" <<'SCRIPT'
#!/bin/bash
set -eu
if [[ $1 == build ]]; then
  [[ -f ${!#}/Dockerfile && ! -e ${!#}/source.tar.gz ]]
elif [[ ${!#} != --container ]]; then
  [[ $1 == run && $5 == *:/packages:ro,Z && $* != *SHOREBIRD_TOKEN* && $* != */work:* ]]
  printf '%s\n' "${!#}" >> "$XDG_CACHE_HOME/targets"
  bash -n
  if [[ ${FAIL_TARGET:-} == "${!#}" ]]; then exit 1; fi
  exit
else
  [[ $1 == run && ${!#} == --container ]]
fi
printf '%s\n' "$1" >> "$XDG_CACHE_HOME/calls"
SCRIPT
chmod +x "$tmp/bin/"*
(
  cd "$repo"/dist/desktop-*
  bash release-linux.sh setup
  [[ $(cat "$XDG_CACHE_HOME/calls") == $'build\nrun' ]]
  (
    mkdir linux
    touch linux/axichat-linux-amd64.deb linux/axichat-linux.tar.gz linux/axichat-x86_64.AppImage
    bash check_linux_desktops.sh
    [[ $(cat "$XDG_CACHE_HOME/targets") == $'debian\nubuntu\nfedora\narch\nopensuse' ]]
    if FAIL_TARGET=debian bash check_linux_desktops.sh debian > "$tmp/check-log" 2>&1; then
      fail 'Ignored desktop check failure'
    fi
    grep -Fq 'FAILED: debian desktop check' "$tmp/check-log"
  )
  (
    mkdir "$tmp/apt"
    for cmd in bash dirname sed sha256sum uname shasum; do
      ln -s "$(command -v "$cmd")" "$tmp/apt/$cmd"
    done
    printf '#!/bin/bash\n[[ $* == "-s install podman" && $mode == cached ]]\n' > "$tmp/apt/apt-get"
    printf '#!/bin/bash\necho "$*" >> calls\nexit 42\n' > "$tmp/apt/sudo"
    chmod +x "$tmp/apt/"{apt-get,sudo}
    export PATH="$tmp/apt"
    for mode in cached missing; do
      : > calls
      if mode=$mode bash release-linux.sh setup; then fail 'Unexpected setup success'; else [[ $? == 42 ]]; fi
      if [[ $mode == cached ]]; then
        [[ $(<calls) == 'apt-get install podman' ]]
      else
        [[ $(<calls) == 'apt-get update' ]]
      fi
    done
  )
  mkdir -p "$tmp/kit/linux"
  cp release.properties source.tar.gz "$tmp/kit/"
  sed -e "s|/work/|$tmp/work/|g" -e "s|/kit/|$tmp/kit/|g" release-linux.sh > "$tmp/kit/inner.sh"
  build="$tmp/work/$(sed -n 's/^source=//p' release.properties)/build"
  bundle="$build/linux/x64/release/bundle"
  manifest="$build/shorebird/release-linux.json"
  mkdir -p "$bundle/data/flutter_assets" "$bundle/lib" "$build/shorebird"
  echo '{"release_type":"linux","release_version":"1.2.3+4","flutter_version":"9.8.6","app_id":"fixture"}' > "$manifest"
  echo '{"version":"1.2.3","build_number":"4"}' > "$bundle/data/flutter_assets/version.json"
  echo app > "$bundle/lib/libapp.so"
  cat > "$tmp/bin/shorebird" <<'SCRIPT'
#!/bin/sh
test "$CARGO_HOME" = "$(dirname "$XDG_CACHE_HOME")/work/cargo" || exit 1
echo "$@" > "$XDG_CACHE_HOME/upload"
SCRIPT
  chmod +x "$tmp/bin/shorebird"
  (
    cd "$tmp/kit/linux"
    archive=axichat-linux.tar.gz image=axichat-x86_64.AppImage deb=axichat-linux-amd64.deb
    echo archive > "$archive"
    echo deb > "$deb"
    cat > "$image" <<'SCRIPT'
#!/bin/sh
touch "$XDG_CACHE_HOME/executed"
SCRIPT
    chmod +x "$image"
    for file in "$archive" "$image" "$deb"; do sha256sum "$file" > "$file.sha256"; done
    sha256sum "$manifest" "$bundle/lib/libapp.so" "$archive" "$image" "$deb" \
      "$archive.sha256" "$image.sha256" "$deb.sha256" > "$build/packaged.sha256"
    bash ../inner.sh publish --container
    [[ $(cat "$XDG_CACHE_HOME/upload") == "release --upload-from $manifest" ]]
    rm "$XDG_CACHE_HOME/upload"
    chmod -x "$image"
    for action in publish verify; do
      if bash ../inner.sh "$action" --container > log 2>&1; then fail "Accepted non-executable AppImage on $action"; fi
      grep -q 'Missing execute permission' log
    done
    chmod +x "$image"
    echo '# changed' >> "$image"
    sha256sum "$image" > "$image.sha256"
    for action in publish verify; do
      if bash ../inner.sh "$action" --container > log 2>&1; then fail "Accepted replaced AppImage on $action"; fi
      grep -q 'changed release files' log
    done
    [[ ! -e $XDG_CACHE_HOME/upload && ! -e $XDG_CACHE_HOME/executed ]]
  )
  cp "$build/packaged.sha256" "$tmp/previous"
  mv "$tmp/kit/linux" "$tmp/kit/pending"
  # shellcheck disable=SC2016
  sed '/^"\$src\/tool\/package_appimage.sh"/,/^verify "\$stage"$/c\
cp pending/axichat-* "$stage/"
' "$tmp/kit/inner.sh" > "$tmp/kit/repackage.sh"
  (
    # shellcheck disable=SC2329
    cp() {
      if [[ $1 == -a ]]; then echo 'Transfer interrupted' >&2; return 1; fi
      command cp "$@"
    }
    export -f cp
    if bash "$tmp/kit/repackage.sh" package --container > "$tmp/log" 2>&1; then fail 'Ignored copy failure'; fi
    grep -q 'Transfer interrupted' "$tmp/log"
    cmp "$tmp/previous" "$build/packaged.sha256"
  )
  printf 'damage' >> source.tar.gz
  if bash release-linux.sh build >/dev/null 2>&1; then fail 'Accepted damaged source'; fi
  [[ $(cat "$XDG_CACHE_HOME/calls") == $'build\nrun\nrun\nrun' ]]
)
bundle="$tmp/bundle"
output="$tmp/work/output"
mkdir -p "$bundle"/{lib/wpe-webkit-2.0,data} "$output"
mkdir -p "$bundle/share/applications" "$bundle/share/icons/hicolor/256x256/apps"
cp linux/im.axi.axichat.desktop "$bundle/share/applications/"
cp assets/icons/generated/app_icon_linux_256.png "$bundle/share/icons/hicolor/256x256/apps/im.axi.axichat.png"
for file in axichat data/icudtl.dat lib/{libapp,libflutter_linux_gtk,libdeltachat_wrap,libpdfium,libsqlcipher}.so \
            lib/libWPEWebKit-2.0.so.1 lib/wpe-webkit-2.0/{WPEWebProcess,WPENetworkProcess}; do
  echo original > "$bundle/$file"
done
printf '\177ELF' > "$bundle/lib/libpdfium.so"
wpe=lib/libWPEWebKit-2.0.so.1
printf './lib/wpe-webkit-2.0\0' > "$bundle/$wpe"
cat > "$tmp/bin/ldd" <<'SCRIPT'
#!/bin/sh
if [ -n "${MOUNT_ERROR:-}" ]; then echo 'libmount.so.1: version MOUNT_2_40 not found' >&2; fi
echo "libapp.so => ${LD_LIBRARY_PATH%%:*}/libapp.so"
SCRIPT
cat > "$bundle/axichat" <<'SCRIPT'
#!/bin/sh
printf '%s\n' "$1"
SCRIPT
chmod +x "$bundle/axichat"
cat > "$tmp/bin/linuxdeploy" <<'SCRIPT'
#!/bin/bash
set -eu
if [[ $3 == --output ]]; then exit 0; fi
cp "$8" "$2/AppRun"
echo 'patched by linuxdeploy' > "$2/usr/lib/libWPEWebKit-2.0.so.1"
cp "$2/usr/lib/axichat/lib/libflutter_linux_gtk.so" "$2/usr/lib/"
echo 'builder GLib' > "$2/usr/lib/libglib-2.0.so.0"
echo 'builder mount' > "$2/usr/lib/libmount.so.1"
ln -s libmount.so.1 "$2/usr/lib/libmount.so"
echo 'builder blkid' > "$2/usr/lib/libblkid.so.1"
echo altered > "$2/usr/lib/axichat/lib/libapp.so"
SCRIPT
cat > "$tmp/bin/appimagetool" <<'SCRIPT'
#!/bin/bash
echo image > "${!#}"
SCRIPT
chmod +x "$tmp/bin/"*
echo unrelated > "$output/other.AppImage"
if AXICHAT_APPIMAGE_RUNTIME_FILE='' bash tool/package_appimage.sh "$bundle" 1.2.3 "$output" 2>/dev/null; then
  fail 'Accepted a stale AppImage'
fi
[[ $(cat "$output/other.AppImage") == unrelated ]]
if MOUNT_ERROR=1 AXICHAT_APPIMAGE_RUNTIME_FILE=fixture bash tool/package_appimage.sh "$bundle" 1.2.3 "$output" > "$tmp/ldd-log" 2>&1; then
  fail 'Ignored a missing library version on stderr'
fi
grep -q 'MOUNT_2_40 not found' "$tmp/ldd-log"
AXICHAT_APPIMAGE_RUNTIME_FILE=fixture bash tool/package_appimage.sh "$bundle" 1.2.3 "$output" "$output/portable"
[[ $(cat "$output/portable/usr/lib/axichat/lib/libapp.so") == original ]]
[[ $(cat "$output/axichat-x86_64.AppImage") == image ]]
mkdir "$tmp/extracted"
tar -xzf "$output/axichat-linux.tar.gz" -C "$tmp/extracted"
for name in libWPEWebKit-2.0.so.1 libflutter_linux_gtk.so; do
  [[ "$tmp/extracted/usr/lib/$name" -ef "$tmp/extracted/usr/lib/axichat/lib/$name" ]]
done
[[ ! -e "$tmp/extracted/usr/lib/libglib-2.0.so.0" ]]
[[ ! -e "$tmp/extracted/usr/lib/libmount.so.1" && ! -L "$tmp/extracted/usr/lib/libmount.so" ]]
[[ ! -e "$tmp/extracted/usr/lib/libblkid.so.1" ]]
extracted="$tmp/extracted/usr/lib/axichat"
printf './lib/wpe-webkit-2.0\0' | cmp - "$bundle/$wpe"
printf './axi-wpe-webkit-2.0\0' | cmp - "$extracted/$wpe"
[[ "$extracted/axi-wpe-webkit-2.0/WPEWebProcess" -ef "$extracted/lib/wpe-webkit-2.0/WPEWebProcess" ]]
printf '/usr/lib/x86_64-linux-gnu/wpe-webkit-2.0\0' > "$bundle/$wpe"
python3 tool/patch_linux_wpe_runtime_paths.py "$bundle/$wpe"
python3 tool/patch_linux_wpe_runtime_paths.py "$bundle/$wpe"
grep -aq '^./axi-wpe-webkit-2.0' "$bundle/$wpe"
[[ "$bundle/axi-wpe-webkit-2.0" -ef "$bundle/lib/wpe-webkit-2.0" ]]
mkdir "$tmp/host"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/zenity"
chmod +x "$tmp/bin/zenity"
sed "s|/usr/bin/|$tmp/host/|g" "$tmp/extracted/AppRun" > "$tmp/launcher"
cp "$tmp/launcher" "$tmp/extracted/AppRun"
for helper in bwrap xdg-dbus-proxy; do
  if "$tmp/extracted/axichat" 2>"$tmp/error"; then fail "Started without $helper"; fi
  grep -q 'bubblewrap and xdg-dbus-proxy' "$tmp/error"
  cp "$tmp/bin/zenity" "$tmp/host/$helper"
done
ln -s "$(command -v dirname)" "$tmp/host/dirname"
if PATH="$tmp/host" "$tmp/extracted/axichat" 2>"$tmp/error"; then fail 'Started without xdg-user-dir'; fi
grep -q 'xdg-user-dirs' "$tmp/error"
cp "$tmp/bin/zenity" "$tmp/bin/xdg-user-dir"
[[ $(cd / && APPDIR="$tmp/foreign" "$tmp/extracted/axichat" 'argument with spaces') == 'argument with spaces' ]]
(
  export XDG_DATA_HOME="$tmp/user data"
  entry="$XDG_DATA_HOME/applications/im.axi.axichat.desktop"
  icon="$XDG_DATA_HOME/im.axi.axichat/portable.png"
  APPDIR="$tmp/foreign" "$tmp/extracted/axichat" --install-desktop
  grep -Fxq "Exec=\"$(cd "$tmp/extracted" && pwd -P)/axichat\"" "$entry"
  image="$tmp/Axichat 100%.AppImage"
  cp "$tmp/extracted/AppRun" "$image"
  APPDIR="$tmp/extracted" APPIMAGE="$image" "$tmp/extracted/AppRun" --install-desktop
  grep -Fxq "Exec=\"$tmp/Axichat 100%%.AppImage\"" "$entry"
  grep -Fxq "Icon=$icon" "$entry"
  grep -Fxq 'StartupWMClass=im.axi.axichat' "$entry"
  cmp "$icon" assets/icons/generated/app_icon_linux_256.png
  echo unrelated > "$entry"
  if "$tmp/extracted/axichat" --install-desktop 2>/dev/null; then fail 'Overwrote another launcher'; fi
  [[ $(cat "$entry") == unrelated ]]
)
echo 'Desktop release fixture checks passed.'
