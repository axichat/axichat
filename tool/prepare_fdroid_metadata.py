#!/usr/bin/env python3

"""Append the current Axichat release to its F-Droid metadata."""

from __future__ import annotations

import argparse
import re
import subprocess
from pathlib import Path


def parse_args() -> argparse.Namespace:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(
        description=(
            "Copy the latest F-Droid build recipe into a new enabled build "
            "block for the version in pubspec.yaml."
        )
    )
    parser.add_argument(
        "--metadata",
        type=Path,
        default=repo_root / "fdroid/metadata/im.axi.axichat.yml",
        help="Metadata file to update.",
    )
    parser.add_argument(
        "--pubspec",
        type=Path,
        default=repo_root / "pubspec.yaml",
        help="pubspec.yaml containing version name and build number.",
    )
    parser.add_argument(
        "--commit",
        help="Release commit SHA. Defaults to the release tag (including +build for rebuilds).",
    )
    return parser.parse_args()


def parse_pubspec_version(contents: str, source: str) -> tuple[str, int]:
    match = re.search(
        r"^version:\s*([^+\s]+)\+(\d+)\s*$",
        contents,
        flags=re.MULTILINE,
    )
    if match is None:
        raise SystemExit(f"Unable to parse version from {source}.")
    build_number = int(match.group(2))
    if build_number > 999:
        raise SystemExit(
            f"Build number {build_number} from {source} exceeds the supported "
            "0-999 F-Droid ABI-offset range."
        )
    return match.group(1), build_number


def pubspec_version(pubspec_path: Path) -> tuple[str, int]:
    return parse_pubspec_version(
        pubspec_path.read_text(encoding="utf-8"),
        str(pubspec_path),
    )


def tag_commit(repo_root: Path, tag: str) -> str:
    try:
        return subprocess.check_output(
            ["git", "rev-list", "-n", "1", tag],
            cwd=repo_root,
            text=True,
        ).strip()
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"Missing release tag {tag}.") from error


def replace_field(block: str, field: str, value: str) -> str:
    list_marker = r"-\s+" if field == "versionName" else ""
    pattern = rf"^(\s+{list_marker}{re.escape(field)}:)\s*.*$"
    updated, count = re.subn(
        pattern,
        rf"\1 {value}",
        block,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise SystemExit(f"Latest build block has no {field} field.")
    return updated


def update_native_recipe(block: str) -> str:
    if "pdfium-binaries@chromium/7520" not in block:
        return block

    # pdfrx 3 declares its WASM assets for web only. The Android build
    # now uses pdfium_dart's hook instead of pdfium_flutter's CMake project.
    start = block.index("      - $$flutter$$/bin/dart run pdfrx:remove_wasm_modules")
    end = block.index("    scandelete:", start)
    commands = [line for line in block[start:end].splitlines() if line.startswith("      - ")]
    if (
        len(commands) != 3
        or "PDFIUM_RELEASE chromium%2F7520" not in commands[1]
        or "file(DOWNLOAD" not in commands[2]
    ):
        raise SystemExit("Review upstream prebuild commands before migrating PDFium.")
    block = (block[:start] + block[end:]).replace(
        "      - $$flutter$$/bin/flutter pub get --enforce-lockfile\n",
        "      - $$flutter$$/bin/flutter pub get --enforce-lockfile\n"
        '      - python3 tool/patch_fdroid_native.py "$$pdfium-binaries$$"\n'
        "      - $$flutter$$/bin/flutter pub get --offline --enforce-lockfile\n",
    )
    block = block.replace("chromium/7520", "chromium/8125").replace(
        "144.0.7520.0", "158.0.8125.0"
    )
    block = re.sub(r"^      - cp pdfium-android-arm64\.tgz .*\n", "", block, flags=re.M)
    block = block.replace(
        "        --dart-define=ENABLE_SHOREBIRD=false\n"
        "        $(if [ $$VERCODE$$ -gt 2017 ]; then printf '%s' --dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true; fi)",
        "        --dart-define=ENABLE_SHOREBIRD=false",
    )
    return block.replace(
        "      - pushd $$pdfium-binaries$$",
        '      - bash tool/build_fdroid_sqlcipher.sh "$$NDK$$/toolchains/llvm/prebuilt/linux-x86_64/bin"\n'
        '      - pushd $$pdfium-binaries$$',
    )


def main() -> None:
    args = parse_args()
    repo_root = Path(__file__).resolve().parent.parent
    version_name, build_number = pubspec_version(args.pubspec)
    version_code = 2000 + build_number
    metadata = args.metadata.read_text(encoding="utf-8")
    rebuild = any(
        name == version_name and int(code) < version_code
        for name, code in re.findall(
            r"^  - versionName: (\S+)\n    versionCode: (\d+)$", metadata, re.MULTILINE
        )
    )
    tag = f"v{version_name}+{build_number}" if rebuild else f"v{version_name}"
    commit = args.commit or tag_commit(repo_root, tag)

    if re.fullmatch(r"[0-9a-f]{40}", commit) is None:
        raise SystemExit(f"Release commit must be a full SHA-1, got {commit!r}.")

    try:
        tagged_pubspec = subprocess.check_output(
            ["git", "show", f"{commit}:pubspec.yaml"],
            cwd=repo_root,
            text=True,
        )
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"Unable to read pubspec.yaml from {commit}.") from error
    tagged_version = parse_pubspec_version(tagged_pubspec, f"{commit}:pubspec.yaml")
    if tagged_version != (version_name, build_number):
        raise SystemExit(
            f"Release commit contains {tagged_version[0]}+{tagged_version[1]}, "
            f"but the working pubspec contains {version_name}+{build_number}."
        )

    if version_code >= 2018:
        for helper in ("tool/patch_fdroid_native.py", "tool/build_fdroid_sqlcipher.sh"):
            if subprocess.run(
                ["git", "cat-file", "-e", f"{commit}:{helper}"], cwd=repo_root
            ).returncode:
                raise SystemExit(f"Missing {helper} in release commit {commit}.")

    build_starts = list(re.finditer(r"^  - versionName:\s*.*$", metadata, re.MULTILINE))
    allowed_key = re.search(r"^AllowedAPKSigningKeys:", metadata, re.MULTILINE)
    if not build_starts or allowed_key is None:
        raise SystemExit("Unable to locate F-Droid build blocks.")

    latest_start = build_starts[-1].start()
    latest_block = metadata[latest_start : allowed_key.start()].rstrip()
    latest_code_match = re.search(
        r"^\s+versionCode:\s*(\d+)\s*$",
        latest_block,
        re.MULTILINE,
    )
    if latest_code_match is None:
        raise SystemExit("Unable to parse the latest F-Droid version code.")
    latest_version_code = int(latest_code_match.group(1))

    build_section = metadata[build_starts[0].start() : allowed_key.start()]
    existing_build = re.search(
        rf"^  - versionName:\s*([^\s]+)\s*$"
        rf"(?:(?!^  - versionName:|^AllowedAPKSigningKeys:).)*?"
        rf"^\s+versionCode:\s*{version_code}\s*$"
        rf"(?:(?!^  - versionName:|^AllowedAPKSigningKeys:).)*",
        build_section,
        flags=re.MULTILINE | re.DOTALL,
    )
    if existing_build is not None:
        existing_block = existing_build.group(0)
        existing_commit = re.search(
            r"^\s+commit:\s*([0-9a-f]{40})\s*$",
            existing_block,
            re.MULTILINE,
        )
        current_version = re.search(
            r"^CurrentVersion:\s*([^\s]+)\s*$",
            metadata,
            re.MULTILINE,
        )
        current_code = re.search(
            r"^CurrentVersionCode:\s*(\d+)\s*$",
            metadata,
            re.MULTILINE,
        )
        valid_existing_build = (
            existing_build.group(1) == version_name
            and existing_commit is not None
            and existing_commit.group(1) == commit
            and re.search(r"^\s+disable:", existing_block, re.MULTILINE) is None
            and current_version is not None
            and current_version.group(1) == version_name
            and current_code is not None
            and int(current_code.group(1)) == version_code
        )
        if not valid_existing_build:
            raise SystemExit(
                f"F-Droid build code {version_code} already exists but does not "
                "match the enabled release metadata."
            )
        print(
            f"F-Droid build {version_name} ({version_code}) already exists "
            "and is valid."
        )
        return

    if version_code <= latest_version_code:
        raise SystemExit(
            f"New version code {version_code} must exceed latest code "
            f"{latest_version_code}."
        )

    latest_block = re.sub(
        r"^\s+disable:.*\n?",
        "",
        latest_block,
        flags=re.MULTILINE,
    )
    latest_block = replace_field(latest_block, "versionName", version_name)
    latest_block = replace_field(latest_block, "versionCode", str(version_code))
    latest_block = replace_field(latest_block, "commit", commit)
    # Never reuse a previous build's reference APK for a different release.
    latest_block = re.sub(
        r"^    binary:.*(?:\n      \S.*)*\n", "", latest_block, flags=re.MULTILINE
    )
    if rebuild:
        latest_block, count = re.subn(
            r"^    output: .+$",
            r"\g<0>" + "\n    binary: \n      https://github.com/axichat/axichat/releases/download/v%v/"
            "app-arm64-v8a-production-release-%c.apk",
            latest_block,
            flags=re.MULTILINE,
        )
        if count != 1:
            raise SystemExit("Expected a single APK output in the latest recipe.")
    latest_block = update_native_recipe(latest_block)
    if "--dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true" not in latest_block:
        latest_block, flag_count = re.subn(
            r"(--dart-define=ENABLE_SHOREBIRD=false)",
            r"\1 --dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true",
            latest_block,
            count=1,
        )
        if flag_count != 1:
            raise SystemExit("Latest build block has no Shorebird build flag.")

    if "      - $$flutter$$/bin/flutter build apk " not in latest_block:
        raise SystemExit("Missing F-Droid Flutter build command.")
    old_script = "packages/delta_ffi/tool/prepare_native.dart"
    latest_block = re.sub(
        r"^      - .*(?:\n        .*)*\n?",
        lambda item: "" if old_script in item[0] else item[0],
        latest_block,
        flags=re.MULTILINE,
    )
    if "--dart-define=AXICHAT_DISTRIBUTION=" not in latest_block:
        latest_block = latest_block.replace(
            "--dart-define=ENABLE_SHOREBIRD=false",
            "--dart-define=ENABLE_SHOREBIRD=false --dart-define=AXICHAT_DISTRIBUTION=fdroid",
        )
    latest_block = re.sub(
        r"(?<=\S) (--dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true)",
        r"\n        \1",
        latest_block,
    )
    for required in (
        "pdfium-binaries@chromium/8125",
        "tool/patch_fdroid_native.py",
        "tool/build_fdroid_sqlcipher.sh",
        "--dart-define=AXICHAT_DISTRIBUTION=fdroid",
        "--dart-define=ALLOW_EXTERNAL_ACCOUNT_LINKS=true",
        "--dart-define=ENABLE_SHOREBIRD=false",
    ):
        if latest_block.count(required) != 1:
            raise SystemExit(f"Review F-Droid recipe for {required}.")

    metadata = (
        metadata[: allowed_key.start()].rstrip()
        + "\n\n"
        + latest_block
        + "\n\n"
        + metadata[allowed_key.start() :]
    )
    metadata, current_name_count = re.subn(
        r"^CurrentVersion:\s*.*$",
        f"CurrentVersion: {version_name}",
        metadata,
        count=1,
        flags=re.MULTILINE,
    )
    metadata, current_code_count = re.subn(
        r"^CurrentVersionCode:\s*.*$",
        f"CurrentVersionCode: {version_code}",
        metadata,
        count=1,
        flags=re.MULTILINE,
    )
    if current_name_count != 1 or current_code_count != 1:
        raise SystemExit("Unable to update CurrentVersion fields.")

    args.metadata.write_text(metadata, encoding="utf-8")
    print(
        f"Appended enabled F-Droid build {version_name} ({version_code}) "
        f"at {commit}."
    )


if __name__ == "__main__":
    main()
