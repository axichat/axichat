#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -lt 1 || $# -gt 2 || ! $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]]; then
  echo "Usage: bash tool/prepare_desktop_release.sh VERSION+BUILD [COMMIT]" >&2
  exit 2
fi
version=$1
commit=$(git rev-parse --verify --end-of-options "${2:-HEAD}^{commit}")
dest="dist/desktop-$version-${commit:0:12}"
[[ ! -e "$dest" ]] || { echo "$dest already exists. It was left unchanged." >&2; exit 1; }
mkdir -p dist
kit=$(mktemp -d dist/.desktop.XXXXXXXX)
trap 'rm -rf "$kit"' EXIT
mkdir "$kit/tree"
git archive "$commit" | tar -xf - -C "$kit/tree"
sed "s/^version:.*/version: $version/" "$kit/tree/pubspec.yaml" > "$kit/pubspec.yaml"
grep -Fxq "version: $version" "$kit/pubspec.yaml"
mv "$kit/pubspec.yaml" "$kit/tree/pubspec.yaml"
COPYFILE_DISABLE=1 tar -czf "$kit/source.tar.gz" -C "$kit/tree" .
rm -rf "$kit/tree"
for path in tool/release_windows.ps1 tool/release_linux.sh tool/check_linux_desktops.sh packaging/windows/release.cmd packaging/linux/Dockerfile; do
  git show "$commit:$path" > "$kit/${path##*/}"
done
mv "$kit/release_linux.sh" "$kit/release-linux.sh"
flutter=$(git show "$commit:.flutter-version")
shorebird_flutter=$(git show "$commit:shorebird.yaml" | awk '/^flutter_version:/ {print $2}')
app=$(git show "$commit:shorebird.yaml" | awk '$1=="app_id:" {print $2}')
semver='^[0-9]+\.[0-9]+\.[0-9]+$'
[[ $flutter =~ $semver && $shorebird_flutter =~ $semver && -n $app ]] || {
  echo 'Check .flutter-version and the app_id and flutter_version in shorebird.yaml.' >&2
  exit 1
}
bash tool/write_sha256_files.sh "$kit/source.tar.gz"
cat > "$kit/release.properties" <<PROPERTIES
commit=$commit
epoch=$(git show -s --format=%ct "$commit")
version=$version
app=$app
flutter=$flutter
shorebird_flutter=$shorebird_flutter
shorebird=1.6.156
source=$(cut -d' ' -f1 "$kit/source.tar.gz.sha256")
PROPERTIES
mv "$kit" "$dest"
echo "Prepared $dest from $commit (uncommitted edits excluded)."
printf '%s\n' 'Copy this entire folder to each builder. Run .\release.cmd setup or bash release-linux.sh setup.'
