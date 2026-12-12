#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
flutter_version_file="${repo_root}/shorebird.yaml"
builder="${AXICHAT_ANDROID_BUILDER:-shorebird}"
flavor="${AXICHAT_ANDROID_FLAVOR:-production}"
artifact="${AXICHAT_ANDROID_ARTIFACT:-apk}"
default_flutter_version="$(awk '$1 == "flutter_version:" {print $2; exit}' "${flutter_version_file}")"
if [[ -z "${default_flutter_version}" ]]; then
  echo "Missing flutter_version in ${flutter_version_file}" >&2
  exit 1
fi
flutter_version="${AXICHAT_FLUTTER_VERSION:-${default_flutter_version}}"
output_dir="${AXICHAT_RELEASE_OUTPUT_DIR:-${repo_root}/dist}"

usage() {
  cat <<'EOF'
Usage: ./tool/release_android.sh [options] -- [flutter build args]

Options:
  --builder <shorebird|flutter>  Build with Shorebird (default) or plain Flutter.
  --flavor <name>                Flutter flavor to build. Default: production.
  --artifact <apk|appbundle>     Android artifact type. Default: apk.
  --flutter-version <version>    Flutter version passed to Shorebird release.
  --output-dir <dir>             Release output directory. Default: dist.
  -h, --help                     Show this help text.

Examples:
  ./tool/release_android.sh
  ./tool/release_android.sh --artifact apk -- --dart-define=EMAIL_PUBLIC_TOKEN=axichatpublictoken
  ./tool/release_android.sh --builder flutter --artifact apk -- --dart-define=FOO=bar

Notes:
  Shorebird defaults Android releases to app bundles. Axichat APK releases must
  pass an APK artifact explicitly. Use --artifact apk with this wrapper; the
  wrapper passes --artifact=apk to Shorebird. Flutter build args go after the
  second --.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --builder)
      builder="$2"
      shift 2
      ;;
    --flavor)
      flavor="$2"
      shift 2
      ;;
    --artifact)
      artifact="$2"
      shift 2
      ;;
    --flutter-version)
      flutter_version="$2"
      shift 2
      ;;
    --output-dir)
      output_dir="$2"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

cd "${repo_root}"

flutter pub get
dart run build_runner build

case "${builder}" in
  shorebird)
    shorebird release android \
      --flavor "${flavor}" \
      --artifact="${artifact}" \
      --flutter-version="${flutter_version}" \
      -- \
      "$@"
    ;;
  flutter)
    flutter build "${artifact}" \
      --release \
      --flavor "${flavor}" \
      "$@"
    ;;
  *)
    echo "Unsupported builder: ${builder}" >&2
    exit 1
    ;;
esac

artifact_root="${repo_root}/build/app/outputs"
case "${artifact}" in
  apk)
    artifact_dir="${artifact_root}/flutter-apk"
    metadata="${artifact_root}/apk/${flavor}/release/output-metadata.json"
    artifact_names="$(python3 - "${metadata}" "${flavor}" <<'PY'
import json
import sys

path, flavor = sys.argv[1:]
with open(path, encoding="utf-8") as source:
    metadata = json.load(source)
if metadata["variantName"] != flavor + "Release" or not metadata["elements"]:
    sys.exit("Missing release variant in " + path)
for element in metadata["elements"]:
    abis = [f["value"] for f in element["filters"] if f["filterType"] == "ABI"]
    print("-".join(["app", *abis, flavor, "release.apk"]))
PY
)"
    ;;
  appbundle)
    artifact_dir="${artifact_root}/bundle/${flavor}Release"
    artifact_names="app-${flavor}-release.aab"
    ;;
  *)
    echo "Unsupported artifact: ${artifact}" >&2
    exit 1
    ;;
esac

built_artifacts=()
while IFS= read -r name; do
  if [[ ! -f "${artifact_dir}/${name}" ]]; then
    echo "Missing release artifact: ${artifact_dir}/${name}" >&2
    exit 1
  fi
  built_artifacts+=("${artifact_dir}/${name}")
done <<< "${artifact_names}"

mkdir -p "${output_dir}"
copied_artifacts=()
for artifact_path in "${built_artifacts[@]}"; do
  destination_path="${output_dir}/$(basename "${artifact_path}")"
  cp "${artifact_path}" "${destination_path}"
  copied_artifacts+=("${destination_path}")
done

"${repo_root}/tool/write_sha256_files.sh" "${copied_artifacts[@]}"
