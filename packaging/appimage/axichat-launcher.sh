#!/bin/sh

set -eu

appdir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
bundle_root="${appdir}/usr/lib/axichat"
bundle_lib_dir="${bundle_root}/lib"

if [ ! -x /usr/bin/bwrap ] || [ ! -x /usr/bin/xdg-dbus-proxy ]; then
  message='Axichat requires bubblewrap and xdg-dbus-proxy for the WebKit sandbox. Install both packages with your system package manager.'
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
