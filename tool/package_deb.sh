#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bundle_dir="${1:-${repo_root}/build/linux/x64/release/bundle}"
raw_version="${2:-}"
output_dir="${3:-${repo_root}/dist}"
architecture="${AXICHAT_DEB_ARCH:-amd64}"
package_name_display="Axichat"
package_summary="Open-source XMPP and email client with calendar"

append_linux_long_description() {
  cat <<'EOF'
 Axichat is a free open source SMTP (email) and XMPP (chat) client with cutting-edge UI.
 .
 You can self-host your own email and XMPP server for Axichat if you want extra privacy and control.
 .
 Feature highlights:
 - Unified inbox for chat + email
 - Sync across all your devices (mobile and desktop)
 - Easy drag-and-drop calendar
 .
 Axichat is still under active development, so things may break.
EOF
}

if [[ ! -d "${bundle_dir}" ]]; then
  echo "Missing Linux bundle directory: ${bundle_dir}" >&2
  exit 1
fi

if [[ -z "${raw_version}" ]]; then
  raw_version="$(awk '/^version:[[:space:]]*/ {print $2; exit}' "${repo_root}/pubspec.yaml")"
fi

version="${raw_version#v}"
dpkg --validate-version "$version"

package_name="axichat-linux-${architecture}"
binary_package_name="axichat"
workspace=$(mktemp -d)
trap 'rm -rf "$workspace"' EXIT
package_root="$workspace/debian/$binary_package_name"
install_root="${package_root}/opt/axichat"
desktop_file="${repo_root}/linux/im.axi.axichat.desktop"
icon_file="${repo_root}/assets/icons/generated/app_icon_linux_256.png"
package_file="${output_dir}/${package_name}.deb"
binary_control_file="${package_root}/DEBIAN/control"
source_control_file="$workspace/debian/control"

mkdir -p "${install_root}" "${package_root}/DEBIAN" "${output_dir}"

cp -a "${bundle_dir}/." "${install_root}/"
mkdir -p "${package_root}/usr/bin"
cat > "${package_root}/usr/bin/axichat" <<'EOF'
#!/usr/bin/env sh
set -eu
cd /opt/axichat
exec /opt/axichat/axichat "$@"
EOF
chmod 755 "${package_root}/usr/bin/axichat"
install -Dm644 "${desktop_file}" "${package_root}/usr/share/applications/im.axi.axichat.desktop"
install -Dm644 "${icon_file}" "${package_root}/usr/share/icons/hicolor/256x256/apps/im.axi.axichat.png"

cat > "${source_control_file}" <<EOF
Source: ${binary_package_name}
Section: net
Priority: optional
Maintainer: Axichat <support@axi.chat>
Standards-Version: 4.6.2

Package: ${binary_package_name}
Architecture: ${architecture}
Description: ${package_name_display}
EOF

command -v file >/dev/null
elf_targets=()
while IFS= read -r -d '' candidate; do
  if [[ $(file --brief "$candidate") == ELF*"dynamically linked"* ]]; then
    elf_targets+=("-e$candidate")
  fi
done < <(find "$install_root" -type f -print0)
[[ ${#elf_targets[@]} -gt 0 ]] || { echo "No dynamic ELF files found" >&2; exit 1; }
depends=$(
  cd "$workspace"
  dpkg-shlibdeps -O "-S$package_root" "-x$binary_package_name" \
    "-l/opt/axichat/usr/lib/axichat/lib" "-l/opt/axichat/usr/lib" "-l/opt/axichat/lib" \
    "${elf_targets[@]}" | sed -n 's/^shlibs:Depends=//p'
)
[[ -n $depends ]] || { echo 'No Debian dependencies generated' >&2; exit 1; }

cat > "${binary_control_file}" <<EOF
Package: ${binary_package_name}
Version: ${version}
Section: net
Priority: optional
Architecture: ${architecture}
Maintainer: Axichat <support@axi.chat>
Homepage: https://axi.chat
EOF

cat >> "$binary_control_file" <<EOF
Depends: $depends, bubblewrap, xdg-dbus-proxy, xdg-user-dirs, xdg-desktop-portal, xdg-desktop-portal-gtk | xdg-desktop-portal-gnome | xdg-desktop-portal-kde, ca-certificates, glib-networking, libgtk-3-common, default-dbus-session-bus | dbus-session-bus, gnome-keyring
Suggests: gstreamer1.0-plugins-base, gstreamer1.0-plugins-good
Installed-Size: $(du -sk "$package_root" | cut -f1)
EOF

cat >> "${binary_control_file}" <<EOF
Description: ${package_summary}
EOF

append_linux_long_description >> "${binary_control_file}"

dpkg-deb --build --root-owner-group "${package_root}" "${package_file}"
echo "Created ${package_file}"
