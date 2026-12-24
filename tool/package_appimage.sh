#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bundle=${1:-$repo_root/build/linux/x64/release/bundle}
version=${2:-$(awk '$1=="version:" {print $2; exit}' "$repo_root/pubspec.yaml")}
output=${3:-$repo_root/dist}
if [[ $bundle == --help || $bundle == -h ]]; then
  echo "Usage: $0 [bundle-dir] [version] [output-dir] [portable-dir]"
  exit 0
fi
[[ $(uname -sm) == 'Linux x86_64' ]] || { echo 'Use an x86-64 Linux builder.' >&2; exit 1; }
mkdir -p "$output"
output=$(realpath "$output")
workspace=$(mktemp -d "$output/.appimage.XXXXXXXX")
trap 'rm -rf "$workspace"' EXIT
appdir=$workspace/AppDir
root=$appdir/usr/lib/axichat
mkdir -p "$root" "$appdir/usr/share/metainfo"
cp -a "$bundle/." "$root/"
for file in axichat data/icudtl.dat share/applications/im.axi.axichat.desktop \
            share/icons/hicolor/256x256/apps/im.axi.axichat.png \
            lib/{libapp,libflutter_linux_gtk,libdeltachat_wrap,libpdfium,libsqlcipher}.so \
            lib/libWPEWebKit-2.0.so.1 lib/wpe-webkit-2.0/{WPEWebProcess,WPENetworkProcess}; do
  [[ -s "$root/$file" ]] || { echo "Missing Linux runtime file: $file" >&2; exit 1; }
done
icon="$workspace/im.axi.axichat.png"
cp "$repo_root/assets/icons/generated/app_icon_linux_256.png" "$icon"
cp "$repo_root/packaging/flatpak/im.axi.axichat.metainfo.xml" "$appdir/usr/share/metainfo/"
deploy=${AXICHAT_LINUXDEPLOY_BIN:-linuxdeploy}
export APPIMAGE_EXTRACT_AND_RUN=1 NO_STRIP=1 ARCH=x86_64 VERSION="${version#v}"
args=(--appdir "$appdir" --desktop-file "$repo_root/linux/im.axi.axichat.desktop"
      --icon-file "$icon" --custom-apprun "$repo_root/packaging/appimage/axichat-launcher.sh"
      --deploy-deps-only "$root/axichat" --deploy-deps-only "$root/lib"
      --deploy-deps-only "$root/lib/wpe-webkit-2.0")
LD_LIBRARY_PATH="$root/lib" "$deploy" "${args[@]}"
cp -a "$bundle/." "$root/"
if [[ ! "$root/axi-wpe-webkit-2.0" -ef "$root/lib/wpe-webkit-2.0" ]]; then
  python3 "$repo_root/tool/patch_linux_wpe_runtime_paths.py" "$root/lib/libWPEWebKit-2.0.so.1"
fi
rm -f "$appdir"/usr/lib/lib{mount,blkid}.so* "$root"/lib/lib{mount,blkid}.so*
for lib in "$appdir"/usr/lib/*.so*; do
  [[ -f $lib && ! -L $lib ]] || continue
  name=${lib##*/}
  case $name in
    libglib-2.0.so.*|libgio-2.0.so.*|libgobject-2.0.so.*|libgmodule-2.0.so.*|libgthread-2.0.so.*)
      rm "$lib"
      ;;
    *)
      [[ -f "$root/lib/$name" ]] || continue
      case $name in
        libWPEWebKit-2.0.so.1|libWPEBackend-fdo-1.0.so.1|libwpe-1.0.so.1) ;;
        *) cmp -s "$lib" "$root/lib/$name" || continue ;;
      esac
      ln -sf "axichat/lib/$name" "$lib"
      ;;
  esac
done
ln -s AppRun "$appdir/axichat"
[[ -x "$appdir/AppRun" ]]
while IFS= read -r -d '' file; do
  if [[ $(head -c4 "$file" | od -An -tx1 | tr -d ' ') != 7f454c46 ]]; then continue; fi
  deps=$(LD_LIBRARY_PATH="$root/lib:$appdir/usr/lib" ldd "$file" 2>&1) || {
    printf 'Failed to inspect %s\n%s\n' "$file" "$deps" >&2
    exit 1
  }
  deps=${deps//"$appdir"\//./}
  if [[ $deps == *'not found'* || $deps == *'/work/'* ]]; then
    printf 'Unresolved or build-local dependency in %s\n%s\n' "$file" "$deps" >&2
    exit 1
  fi
done < <(find "$appdir/usr/lib" -type f -print0)
name=axichat-x86_64.AppImage
if [[ -n ${AXICHAT_APPIMAGE_RUNTIME_FILE:-} ]]; then
  "${AXICHAT_APPIMAGETOOL_BIN:-appimagetool}" --no-appstream --runtime-file "$AXICHAT_APPIMAGE_RUNTIME_FILE" "$appdir" "$workspace/$name"
else
  (cd "$workspace"; LDAI_NO_APPSTREAM=1 "$deploy" --appdir "$appdir" --output appimage)
  images=("$workspace"/*.AppImage)
  [[ ${#images[@]} == 1 && -s ${images[0]} ]] || { echo 'Expected exactly one new AppImage.' >&2; exit 1; }
  if [[ ${images[0]} != "$workspace/$name" ]]; then mv "${images[0]}" "$workspace/$name"; fi
fi
[[ -s $workspace/$name ]]
chmod 755 "$workspace/$name"
mv "$workspace/$name" "$output/$name"
if [[ -n ${4:-} ]]; then
  tar -cf - -C "$appdir" . | gzip -9n > "$output/axichat-linux.tar.gz"
  [[ ! -e $4 ]] || { echo "Existing portable directory: $4" >&2; exit 1; }
  mv "$appdir" "$4"
fi
