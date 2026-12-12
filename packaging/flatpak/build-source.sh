#!/usr/bin/env bash

set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
module_root="$(cd "${repo_dir}/.." && pwd)"
inputs_dir="${AXICHAT_FLATPAK_INPUTS_DIR:-${module_root}/flatpak-inputs}"
downloads_dir="${AXICHAT_FLATPAK_DOWNLOADS_DIR:-${module_root}/downloads}"
pub_cache_dir="${inputs_dir}/pub-cache"
home_dir="${module_root}/flatpak-home"

export HOME="${home_dir}"
export CARGO_HOME="${home_dir}/.cargo"
export PUB_CACHE="${pub_cache_dir}"
export PATH="${module_root}/flutter-sdk/flutter/bin:/usr/lib/sdk/rust-stable/bin:${PATH}"
export FLUTTER_SUPPRESS_ANALYTICS=true
export CI=true

required_paths=(
  "${module_root}/flutter-sdk/flutter/bin/flutter"
  "${downloads_dir}/sqlcipher-v4_10_0.c"
  "${downloads_dir}/pdfium-linux-x64.tgz"
  "${inputs_dir}/pub-cache"
  "${inputs_dir}/third_party"
  "${inputs_dir}/native-source/deltachat/.axichat-prepared"
  "${inputs_dir}/vendor/cargo"
  "${inputs_dir}/cargo-config.toml"
  "${inputs_dir}/pubspec_overrides.yaml"
)

for required_path in "${required_paths[@]}"; do
  if [[ ! -e "${required_path}" ]]; then
    echo "Missing required Flatpak source input: ${required_path}" >&2
    exit 1
  fi
done

mkdir -p "${HOME}" "${CARGO_HOME}" "${repo_dir}/.cargo"

ln -sfn "${inputs_dir}/third_party" "${repo_dir}/flatpak-third_party"
ln -sfn "${inputs_dir}/vendor/cargo" "${repo_dir}/.cargo/flatpak-cargo-vendor"
cp "${inputs_dir}/cargo-config.toml" "${repo_dir}/.cargo/config.toml"
cp "${inputs_dir}/pubspec_overrides.yaml" "${repo_dir}/pubspec_overrides.yaml"
mkdir -p "${repo_dir}/packages/delta_ffi/rust/.prepared"
cp -R "${inputs_dir}/native-source/deltachat" "${repo_dir}/packages/delta_ffi/rust/.prepared/"

python3 - "${repo_dir}/pubspec.yaml" "${downloads_dir}/sqlcipher-v4_10_0.c" \
  "${downloads_dir}/pdfium-linux-x64.tgz" <<'PYTHON'
import json
import os
import sys
from pathlib import Path


def replace_once(path_str: str, old: str, new: str) -> None:
    path = Path(path_str)
    text = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    if old not in text:
        raise SystemExit(f"Expected text not found in {path}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


pub_cache = Path(os.environ["PUB_CACHE"])
sqlcipher_source = json.dumps(str(Path(sys.argv[2]).resolve()))
replace_once(
    sys.argv[1],
    "    sqlite3:\n      source: sqlcipher\n",
    f"""    sqlite3:
      source: source
      path: {sqlcipher_source}
      defines:
        - SQLITE_HAS_CODEC
        - SQLITE_EXTRA_INIT=sqlcipher_extra_init
        - SQLITE_EXTRA_SHUTDOWN=sqlcipher_extra_shutdown
        - HAVE_STDINT_H
      additional_libraries:
        - crypto
""",
)

pdfium_path = pub_cache / "hosted/pub.dev/pdfium_dart-0.4.4/hook/build.dart"
pdfium_download = """  final response = await getPdfiumArchiveWithApiFallback(archiveUri);
  if (response.statusCode != 200) {
    throw Exception(
      'Failed to download PDFium: HTTP ${response.statusCode} $archiveUri',
    );
  }

  verifyPdfiumArchive(archiveName, response.bodyBytes);
  final archive = TarDecoder().decodeBytes(
    GZipDecoder().decodeBytes(response.bodyBytes),
  );"""
pdfium_archive = json.dumps(str(Path(sys.argv[3]).resolve())).replace("$", r"\$")
pdfium_local = f"""  final archiveBytes = await File({pdfium_archive}).readAsBytes();
  verifyPdfiumArchive(archiveName, archiveBytes);
  final archive = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(archiveBytes));"""
replace_once(str(pdfium_path), pdfium_download, pdfium_local)
PYTHON

cd "${repo_dir}"

flutter config --enable-linux-desktop
flutter pub get --offline
flutter build linux --release \
  --dart-define=ENABLE_SHOREBIRD=false \
  --dart-define=EMAIL_PUBLIC_TOKEN=axichatpublictoken

install -Dm755 build/linux/x64/release/bundle/axichat /app/axichat
install -Dm755 packaging/flatpak/run-axichat.sh /app/bin/axichat
mkdir -p /app/lib /app/data
cp -a build/linux/x64/release/bundle/lib/. /app/lib/
cp -a build/linux/x64/release/bundle/data/. /app/data/
install -Dm644 packaging/flatpak/im.axi.axichat.desktop \
  /app/share/applications/im.axi.axichat.desktop
install -Dm644 packaging/flatpak/im.axi.axichat.metainfo.xml \
  /app/share/metainfo/im.axi.axichat.metainfo.xml
install -Dm644 build/linux/x64/release/bundle/share/icons/hicolor/256x256/apps/im.axi.axichat.png \
  /app/share/icons/hicolor/256x256/apps/im.axi.axichat.png
