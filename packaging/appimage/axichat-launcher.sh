#!/bin/sh

set -eu

appdir="${APPDIR:-$(CDPATH='' cd -- "$(dirname "$0")" && pwd)}"
bundle_root="${appdir}/usr/lib/axichat"
bundle_lib_dir="${bundle_root}/lib"

ld_library_path="${bundle_lib_dir}:${appdir}/usr/lib"
if [ -n "${LD_LIBRARY_PATH:-}" ]; then
  ld_library_path="${ld_library_path}:${LD_LIBRARY_PATH}"
fi
export LD_LIBRARY_PATH="${ld_library_path}"

cd "${bundle_root}"
exec ./axichat "$@"
