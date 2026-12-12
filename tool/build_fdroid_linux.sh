#!/usr/bin/env bash

set -euo pipefail

host_packages=(
  gcc
  make
  libc-dev
  pkg-config
  perl
  rustup
  git
  python3
  curl
  unzip
  xz-utils
)

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "This script is intended to run on Linux." >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
metadata_path="${repo_root}/fdroid/metadata/im.axi.axichat.yml"
flutter_version_path="${repo_root}/.flutter-version"

if [[ ! -f "${metadata_path}" ]]; then
  echo "Missing metadata file: ${metadata_path}" >&2
  exit 1
fi

if [[ ! -f "${flutter_version_path}" ]]; then
  echo "Missing Flutter version pin: ${flutter_version_path}" >&2
  exit 1
fi

latest_build_path="$(mktemp)"
flutter_install_temp_dir=""
cleanup() {
  rm -f "${latest_build_path}"
  if [[ -n "${flutter_install_temp_dir}" ]]; then
    rm -rf -- "${flutter_install_temp_dir}"
  fi
}
trap cleanup EXIT

awk '
  /^  - versionName:/ {
    block = ""
    capture = 1
  }
  capture {
    if (/^AllowedAPKSigningKeys:/) {
      capture = 0
      next
    }
    block = block $0 ORS
  }
  END {
    printf "%s", block
  }
' "${metadata_path}" > "${latest_build_path}"

if [[ ! -s "${latest_build_path}" ]]; then
  echo "No F-Droid build block found in ${metadata_path}." >&2
  exit 1
fi

if grep -Eq '^[[:space:]]+disable:' "${latest_build_path}"; then
  echo "The latest F-Droid build block is disabled." >&2
  exit 1
fi

cd "${repo_root}"

expected_commit="$(awk '/^[[:space:]]+commit:/ {print $2; exit}' "${latest_build_path}")"
expected_flutter_version="$(tr -d '\r\n' < "${flutter_version_path}")"
expected_rust_toolchain="$(awk '/^[[:space:]]+- rustup default / {print $4; exit}' "${latest_build_path}")"

ensure_java() {
  local java_home_candidate

  if command -v javac >/dev/null 2>&1 && command -v java >/dev/null 2>&1; then
    return
  fi

  for java_home_candidate in \
    "${JAVA_HOME:-}" \
    /opt/android-studio/jbr \
    /usr/lib/jvm/default-java \
    /usr/lib/jvm/java-17-openjdk-amd64 \
    /usr/lib/jvm/java-17-openjdk
  do
    if [[ -n "${java_home_candidate}" && -x "${java_home_candidate}/bin/javac" && -x "${java_home_candidate}/bin/java" ]]; then
      export JAVA_HOME="${java_home_candidate}"
      export PATH="${JAVA_HOME}/bin:${PATH}"
      return
    fi
  done
}

ensure_host_packages() {
  local need_install=0
  local required_commands=(
    git
    python3
    rustup
    curl
    unzip
    xz
  )

  for cmd in "${required_commands[@]}"; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
      need_install=1
      break
    fi
  done

  if [[ "${need_install}" -eq 0 ]]; then
    return
  fi

  if ! command -v apt-get >/dev/null 2>&1; then
    echo "Missing required host tools and apt-get is unavailable." >&2
    exit 1
  fi

  if ! command -v sudo >/dev/null 2>&1; then
    echo "Missing required host tools and sudo is unavailable to install them." >&2
    exit 1
  fi

  sudo apt-get update
  sudo apt-get install -y "${host_packages[@]}"
}

install_flutter_if_needed() {
  local flutter_parent flutter_target archive_name archive_path download_url
  local detected_version downloaded_root installed_version flutter_bin

  flutter_parent="${FLUTTER_PARENT:-${HOME}/sdk}"
  flutter_target="${flutter_parent}/axichat-flutter-${expected_flutter_version}"

  if [[ -n "${FLUTTER_ROOT:-}" && -x "${FLUTTER_ROOT}/bin/flutter" ]]; then
    flutter_root="${FLUTTER_ROOT}"
  elif command -v flutter >/dev/null 2>&1; then
    flutter_bin="$(command -v flutter)"
    flutter_root="$(cd "$(dirname "${flutter_bin}")/.." && pwd)"
  else
    flutter_root="${flutter_target}"
  fi

  if [[ -x "${flutter_root}/bin/flutter" ]]; then
    detected_version="$(flutter_version "${flutter_root}/bin/flutter")"
    if [[ "${detected_version}" == "${expected_flutter_version}" ]]; then
      export FLUTTER_ROOT="${flutter_root}"
      return
    fi
  fi

  mkdir -p "${flutter_parent}"
  flutter_root="${flutter_target}"
  if [[ -e "${flutter_root}" ]]; then
    if [[ -x "${flutter_root}/bin/flutter" ]]; then
      detected_version="$(flutter_version "${flutter_root}/bin/flutter")"
      if [[ "${detected_version}" == "${expected_flutter_version}" ]]; then
        export FLUTTER_ROOT="${flutter_root}"
        return
      fi
    fi
    echo "Refusing to overwrite existing Flutter target: ${flutter_root}" >&2
    exit 1
  fi

  archive_name="flutter_linux_${expected_flutter_version}-stable.tar.xz"
  download_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${archive_name}"
  flutter_install_temp_dir="$(mktemp -d "${flutter_parent}/.axichat-flutter.XXXXXX")"
  archive_path="${flutter_install_temp_dir}/${archive_name}"
  downloaded_root="${flutter_install_temp_dir}/flutter"

  curl -L --fail "${download_url}" -o "${archive_path}"
  tar -xf "${archive_path}" -C "${flutter_install_temp_dir}"
  if [[ ! -x "${downloaded_root}/bin/flutter" ]]; then
    echo "Downloaded Flutter archive does not contain bin/flutter." >&2
    exit 1
  fi
  installed_version="$(flutter_version "${downloaded_root}/bin/flutter")"
  if [[ "${installed_version}" != "${expected_flutter_version}" ]]; then
    echo "Downloaded Flutter version ${installed_version} does not match ${expected_flutter_version}." >&2
    exit 1
  fi
  rm -f "${archive_path}"
  mv "${downloaded_root}" "${flutter_root}"
  rmdir "${flutter_install_temp_dir}"
  flutter_install_temp_dir=""

  export FLUTTER_ROOT="${flutter_root}"
}

flutter_version() {
  python3 - "$1" <<'PY'
import json
import subprocess
import sys

flutter = sys.argv[1]

try:
    output = subprocess.check_output(
        [flutter, "--version", "--machine"],
        stderr=subprocess.STDOUT,
        text=True,
    )
    print(json.loads(output)["frameworkVersion"])
    raise SystemExit(0)
except Exception:
    pass

output = subprocess.check_output(
    [flutter, "--version"],
    stderr=subprocess.STDOUT,
    text=True,
)
parts = output.splitlines()[0].split()
if len(parts) < 2:
    raise SystemExit("Could not determine Flutter version.")
print(parts[1])
PY
}

ensure_android_components() {
  local sdkmanager

  sdkmanager="${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager"
  if [[ ! -x "${sdkmanager}" ]]; then
    echo "Missing sdkmanager at ${sdkmanager}." >&2
    echo "Install Android command-line tools first." >&2
    exit 1
  fi

  if ! ( set +o pipefail; yes | "${sdkmanager}" --licenses >/dev/null ); then
    echo "Failed to accept Android SDK licenses." >&2
    exit 1
  fi
  "${sdkmanager}" \
    "ndk;${ndk_version}" \
    "platforms;android-34" \
    "platforms;android-35" \
    "platforms;android-36" \
    "platforms;android-37.0" \
    "build-tools;36.0.0" \
    "cmake;3.22.1"
}

ensure_host_packages
ensure_java

if ! command -v javac >/dev/null 2>&1 || ! command -v java >/dev/null 2>&1; then
  echo "A JDK is required. Set JAVA_HOME to a valid JDK or install one." >&2
  exit 1
fi

current_commit="$(git rev-parse HEAD)"

if [[ "${ALLOW_NON_METADATA_COMMIT:-0}" != "1" && "${current_commit}" != "${expected_commit}" ]]; then
  echo "Current HEAD is ${current_commit}, but metadata expects ${expected_commit}." >&2
  echo "Checkout ${expected_commit} first, or rerun with ALLOW_NON_METADATA_COMMIT=1." >&2
  exit 1
fi

install_flutter_if_needed

if [[ -z "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}" ]]; then
  echo "Set ANDROID_HOME or ANDROID_SDK_ROOT before running this script." >&2
  exit 1
fi

export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT}}"
export ANDROID_SDK_ROOT="${ANDROID_HOME}"

ndk_version="$(awk '/^[[:space:]]+ndk:/ {print $2; exit}' "${latest_build_path}")"
export ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${ANDROID_HOME}/ndk/${ndk_version}}}"
export ANDROID_NDK_ROOT="${ANDROID_NDK_HOME}"

if [[ ! -d "${ANDROID_HOME}" ]]; then
  echo "Android SDK not found: ${ANDROID_HOME}" >&2
  exit 1
fi

ensure_android_components

if [[ ! -d "${ANDROID_NDK_HOME}" ]]; then
  echo "Android NDK not found: ${ANDROID_NDK_HOME}" >&2
  exit 1
fi

if [[ ! -x "${FLUTTER_ROOT}/bin/flutter" ]]; then
  echo "Flutter binary not found: ${FLUTTER_ROOT}/bin/flutter" >&2
  exit 1
fi

actual_flutter_version="$(flutter_version "${FLUTTER_ROOT}/bin/flutter")"

if [[ "${actual_flutter_version}" != "${expected_flutter_version}" ]]; then
  echo "Flutter version ${actual_flutter_version} does not match metadata version ${expected_flutter_version}." >&2
  echo "Point FLUTTER_ROOT at Flutter ${expected_flutter_version} before running this script." >&2
  exit 1
fi

vercode="$(awk '/^[[:space:]]+versionCode:/ {print $2; exit}' "${latest_build_path}")"
if [[ ! "${vercode}" =~ ^[0-9]+$ ]] ||
  ((10#${vercode} < 2000 || 10#${vercode} > 2999)); then
  echo "F-Droid version code ${vercode} is outside the supported arm64 range 2000-2999." >&2
  exit 1
fi
build_number="$((10#${vercode} - 2000))"
flutter_dart_defines=(--dart-define=ENABLE_SHOREBIRD=false)
if ((10#${vercode} > 2017)); then
  flutter_dart_defines+=(--dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true --dart-define=AXICHAT_DISTRIBUTION=fdroid)
fi
output_path="$(awk '/^[[:space:]]+output:/ {print $2; exit}' "${latest_build_path}")"
default_email_public_token="$(grep -o 'EMAIL_PUBLIC_TOKEN=[^[:space:]]*' "${latest_build_path}" | head -n 1 | cut -d= -f2)"
email_public_token="${EMAIL_PUBLIC_TOKEN:-${default_email_public_token}}"

export PUB_CACHE="${repo_root}/.pub-cache"
export CARGO_HOME="${CARGO_HOME:-/tmp/axichat-cargo-home}"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-/tmp/axichat-cargo-target}"
mkdir -p "${CARGO_HOME}" "${CARGO_TARGET_DIR}"
export PATH="${CARGO_HOME}/bin:${HOME}/.cargo/bin:${PATH}"

printf 'sdk.dir=%s\nflutter.sdk=%s\n' "${ANDROID_HOME}" "${FLUTTER_ROOT}" > android/local.properties

"${FLUTTER_ROOT}/bin/flutter" config --no-analytics
rustup default "${expected_rust_toolchain}"
rustup target add aarch64-linux-android

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo is not available on PATH after rustup setup." >&2
  exit 1
fi

"${FLUTTER_ROOT}/bin/flutter" pub get

python3 tool/patch_fdroid_in_app_update.py "${PUB_CACHE}"
python3 tool/strip_dev_flutter_plugins.py

find "${PUB_CACHE}/hosted/pub.dev" -mindepth 2 -maxdepth 2 \
  \( -name example -o -name test -o -name tests -o -name benchmark -o -name benchmarks \
     -o -name windows -o -name linux -o -name macos -o -name ios -o -name web -o -name extension \) \
  -prune -exec rm -rf {} +

"${FLUTTER_ROOT}/bin/dart" run build_runner build

rm -rf .dart_tool/build android/.gradle .gradle-user-home

"${FLUTTER_ROOT}/bin/flutter" build apk \
  --flavor production \
  --release \
  --split-per-abi \
  --target-platform=android-arm64 \
  --build-number="${build_number}" \
  --dart-define=EMAIL_PUBLIC_TOKEN="${email_public_token}" \
  "${flutter_dart_defines[@]}"

apk_path="${repo_root}/${output_path}"

if [[ ! -f "${apk_path}" ]]; then
  echo "Build finished without producing ${apk_path}" >&2
  exit 1
fi

echo "Built: ${apk_path}"
sha256sum "${apk_path}"
