#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
metadata_path="${repo_root}/fdroid/metadata/im.axi.axichat.yml"
key_properties_path="${repo_root}/android/key.properties"
input_path="${1:-}"
output_path="${2:-${repo_root}/fdroid/app-arm64-v8a-production-release.apk}"

usage() {
  cat <<'EOF'
Usage: ./tool/sign_fdroid_reference_apk.sh INPUT_APK [OUTPUT_APK]

Validates the current F-Droid CI artifact, copies it to the standard upstream
release filename, signs it with alignment-preserved APK Signature Scheme v2,
and verifies the configured AllowedAPKSigningKeys certificate.

Environment overrides:
  APKSIGNER       Path to apksigner.
  AAPT2           Path to aapt2 from the same Android build-tools directory.
  ANDROID_BUILD_TOOLS_VERSION
                  Build-tools version when APKSIGNER is unset. Default: 36.0.0.
  KEY_PROPERTIES  Path to key.properties. Defaults to android/key.properties.
EOF
}

if [[ -z "${input_path}" || "${input_path}" == "-h" || "${input_path}" == "--help" ]]; then
  usage
  [[ -n "${input_path}" ]] && exit 0
  exit 1
fi

if [[ ! -f "${input_path}" ]]; then
  echo "Input APK not found: ${input_path}" >&2
  exit 1
fi

key_properties_path="${KEY_PROPERTIES:-${key_properties_path}}"
if [[ ! -f "${key_properties_path}" ]]; then
  echo "Signing properties not found: ${key_properties_path}" >&2
  exit 1
fi

android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-${HOME}/Library/Android/sdk}}"
apksigner="${APKSIGNER:-}"
if [[ -z "${apksigner}" ]]; then
  build_tools_version="${ANDROID_BUILD_TOOLS_VERSION:-36.0.0}"
  apksigner="${android_sdk}/build-tools/${build_tools_version}/apksigner"
fi
if [[ -z "${apksigner}" || ! -x "${apksigner}" ]]; then
  echo "Unable to locate apksigner. Set APKSIGNER explicitly." >&2
  exit 1
fi

build_tools_dir="$(dirname "${apksigner}")"
aapt2="${AAPT2:-${build_tools_dir}/aapt2}"
if [[ ! -x "${aapt2}" ]]; then
  echo "Unable to locate aapt2. Set AAPT2 explicitly." >&2
  exit 1
fi

latest_build_path="$(mktemp)"
signed_output_path=""
cleanup() {
  rm -f "${latest_build_path}"
  if [[ -n "${signed_output_path}" ]]; then
    rm -f "${signed_output_path}"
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

expected_version_name="$(awk '/^[[:space:]]+- versionName:/ {print $3; exit}' "${latest_build_path}")"
expected_version_code="$(awk '/^[[:space:]]+versionCode:/ {print $2; exit}' "${latest_build_path}")"
expected_certificate="$(awk -F': ' '/^AllowedAPKSigningKeys:/ {print tolower($2); exit}' "${metadata_path}")"

badging="$("${aapt2}" dump badging "${input_path}")"
badging="${badging%%$'\n'*}"
package_name="$(sed -n "s/.*package: name='\([^']*\)'.*/\1/p" <<<"${badging}")"
version_code="$(sed -n "s/.*versionCode='\([^']*\)'.*/\1/p" <<<"${badging}")"
version_name="$(sed -n "s/.*versionName='\([^']*\)'.*/\1/p" <<<"${badging}")"

if [[ "${package_name}" != "im.axi.axichat" ]]; then
  echo "Unexpected package name: ${package_name}" >&2
  exit 1
fi
if [[ "${version_name}" != "${expected_version_name}" || "${version_code}" != "${expected_version_code}" ]]; then
  echo "APK is ${version_name} (${version_code}); metadata expects" \
    "${expected_version_name} (${expected_version_code})." >&2
  exit 1
fi
if "${apksigner}" verify "${input_path}" >/dev/null 2>&1; then
  echo "Input APK is already signed; use a fresh F-Droid CI artifact." >&2
  exit 1
fi

native_abis="$(
  unzip -Z1 "${input_path}" \
    | sed -n 's|^lib/\([^/]*\)/.*|\1|p' \
    | sort -u \
    | tr '\n' ' ' \
    | sed 's/[[:space:]]*$//'
)"
if [[ "${native_abis}" != "arm64-v8a" ]]; then
  echo "Expected only arm64-v8a native libraries; found: ${native_abis:-none}" >&2
  exit 1
fi

property() {
  sed -n "s/^$1=//p" "${key_properties_path}"
}

store_file="$(property storeFile)"
key_alias="$(property keyAlias)"
store_password="$(property storePassword)"
key_password="$(property keyPassword)"
if [[ -z "${store_file}" || -z "${key_alias}" || -z "${store_password}" || -z "${key_password}" ]]; then
  echo "key.properties must define storeFile, keyAlias, storePassword, and keyPassword." >&2
  exit 1
fi
if [[ "${store_file}" != /* ]]; then
  store_file="${repo_root}/android/app/${store_file}"
fi
if [[ ! -f "${store_file}" ]]; then
  echo "Keystore not found: ${store_file}" >&2
  exit 1
fi

output_directory="$(dirname "${output_path}")"
mkdir -p "${output_directory}"
signed_output_path="$(
  mktemp "${output_directory}/.$(basename "${output_path}").XXXXXX"
)"
cp "${input_path}" "${signed_output_path}"
printf '%s\n%s\n' "${store_password}" "${key_password}" |
  "${apksigner}" sign \
  --alignment-preserved \
  --ks "${store_file}" \
  --ks-key-alias "${key_alias}" \
  --ks-pass stdin \
  --key-pass stdin \
  --v1-signing-enabled false \
  --v2-signing-enabled true \
  --v3-signing-enabled false \
  --v4-signing-enabled false \
  "${signed_output_path}"

verification="$("${apksigner}" verify --verbose --print-certs "${signed_output_path}")"
printf '%s\n' "${verification}"
actual_certificate="$(
  sed -n 's/^Signer #1 certificate SHA-256 digest: //p' <<<"${verification}" \
    | tr '[:upper:]' '[:lower:]'
)"
if [[ "${actual_certificate}" != "${expected_certificate}" ]]; then
  echo "Signing certificate ${actual_certificate} does not match ${expected_certificate}." >&2
  exit 1
fi
if ! grep -q '^Verified using v2 scheme (APK Signature Scheme v2): true$' <<<"${verification}"; then
  echo "APK Signature Scheme v2 verification failed." >&2
  exit 1
fi
if grep -Eq '^Verified using v(1|3|3\.1|4) scheme .*: true$' <<<"${verification}"; then
  echo "An unsupported signing scheme was enabled." >&2
  exit 1
fi

mv -f "${signed_output_path}" "${output_path}"
signed_output_path=""

echo
shasum -a 256 "${input_path}" "${output_path}"
echo "Signed reference APK: ${output_path}"
