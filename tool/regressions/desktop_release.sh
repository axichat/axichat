#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "$*" >&2; exit 1; }
repo="$tmp/checkout with spaces & unicode é"
mkdir -p "$repo"/{tool,packaging/{linux,windows}}
cp tool/{release_linux.sh,prepare_desktop_release.sh,release_windows.ps1,write_sha256_files.sh} "$repo/tool/"
cp packaging/linux/Dockerfile "$repo/packaging/linux/"
cp packaging/windows/release.cmd "$repo/packaging/windows/"
cp packaging/desktop.json "$repo/packaging/"
cp .flutter-version shorebird.yaml pubspec.yaml pubspec.lock "$repo/"
(
  cd "$repo"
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
  tar -xOzf source.tar.gz ./pubspec.yaml | grep -Fx 'version: 1.2.3+4'
  tar -tzf source.tar.gz > names
  if grep -E '(^|/)(\.env|\.git)(/|$)' names; then fail 'Leaked local state'; fi
  grep -Fx './pubspec.lock' names
  grep -Fx './packaging/desktop.json' names
  [[ -s release.cmd && -s release_windows.ps1 && -s release-linux.sh && -s Dockerfile ]]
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
  printf 'damage' >> source.tar.gz
  if bash release-linux.sh build >/dev/null 2>&1; then fail 'Accepted damaged source'; fi
  [[ $(wc -l < "$XDG_CACHE_HOME/calls") -eq 2 ]]
)
bundle="$tmp/bundle"
output="$tmp/output"
mkdir -p "$bundle"/{lib/wpe-webkit-2.0,data} "$output"
for file in axichat data/icudtl.dat lib/{libapp,libflutter_linux_gtk,libdeltachat_wrap,libpdfium,libsqlcipher}.so \
            lib/libWPEWebKit-2.0.so.1 lib/wpe-webkit-2.0/{WPEWebProcess,WPENetworkProcess}; do
  echo original > "$bundle/$file"
done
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
AXICHAT_APPIMAGE_RUNTIME_FILE=fixture bash tool/package_appimage.sh "$bundle" 1.2.3 "$output" "$output/portable"
[[ $(cat "$output/portable/usr/lib/axichat/lib/libapp.so") == original ]]
[[ $(cat "$output/axichat-x86_64.AppImage") == image ]]
mkdir "$tmp/extracted"
tar -xzf "$output/axichat-linux.tar.gz" -C "$tmp/extracted"
[[ $(cd / && "$tmp/extracted/axichat" 'argument with spaces') == 'argument with spaces' ]]
echo 'Desktop release fixture checks passed.'
