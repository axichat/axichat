#!/bin/sh

set -eu

appdir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
bundle_root="${appdir}/usr/lib/axichat"
bundle_lib_dir="${bundle_root}/lib"

if [ "${1:-}" = --install-desktop ]; then
  id=im.axi.axichat
  data=${XDG_DATA_HOME:-"$HOME/.local/share"}
  executable="$appdir/axichat"
  if [ "${APPDIR:-}" -ef "$appdir" ]; then
    executable=${APPIMAGE:?Missing AppImage path}
  fi
  case "$data" in /*) ;; *) echo 'Expected an absolute data directory.' >&2; exit 1 ;; esac
  case "$executable" in /*) ;; *) echo 'Expected an absolute executable path.' >&2; exit 1 ;; esac
  case "$executable$data" in *[[:cntrl:]]*) echo 'Invalid desktop path.' >&2; exit 1 ;; esac
  [ -x "$executable" ] || { echo "Cannot run $executable" >&2; exit 1; }
  entry="$data/applications/$id.desktop"
  marker=X-Axichat-Portable=true
  if [ -L "$entry" ] || { [ -e "$entry" ] && ! grep -Fxq "$marker" "$entry"; }; then
    echo "Keeping existing desktop entry: $entry" >&2
    exit 1
  fi
  mkdir -p "$data/applications" "$data/$id"
  icon="$data/$id/portable.png"
  tmp=$(mktemp -d "$data/.axichat-desktop.XXXXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  cp "$bundle_root/share/icons/hicolor/256x256/apps/$id.png" "$tmp/icon"
  {
    sed '/^Exec=/d; /^Icon=/d' "$bundle_root/share/applications/$id.desktop"
    printf '%s\n' "$marker"
    printf 'Exec="%s"\n' "$(printf '%s\n' "$executable" | sed 's/\\/\\\\\\\\/g; s/["$`]/\\\\&/g; s/%/%%/g')"
    printf 'Icon=%s\n' "$(printf '%s\n' "$icon" | sed 's/\\/\\\\/g')"
  } > "$tmp/entry"
  mv -f "$tmp/icon" "$icon"
  mv -f "$tmp/entry" "$entry"
  echo "Installed Axichat desktop entry: $entry"
  exit 0
fi

if [ ! -x /usr/bin/bwrap ] || [ ! -x /usr/bin/xdg-dbus-proxy ]; then
  message='Axichat requires bubblewrap and xdg-dbus-proxy for the WebKit sandbox. Install both packages with your system package manager.'
elif ! command -v xdg-user-dir >/dev/null 2>&1; then
  message='Axichat requires xdg-user-dirs to locate your Documents folder. Install xdg-user-dirs with your system package manager.'
else
  message=''
fi
if [ -n "$message" ]; then
  echo "$message" >&2
  if command -v zenity >/dev/null 2>&1; then zenity --error --text="$message" || true; fi
  exit 1
fi

ld_library_path="${bundle_lib_dir}:${appdir}/usr/lib"
if [ -n "${LD_LIBRARY_PATH:-}" ]; then
  ld_library_path="${ld_library_path}:${LD_LIBRARY_PATH}"
fi
export LD_LIBRARY_PATH="${ld_library_path}"

cd "${bundle_root}"
exec ./axichat "$@"
