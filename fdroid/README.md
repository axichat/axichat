# Axichat F-Droid Publication Runbook

This is the complete publication process for Axichat after its initial
inclusion in `fdroid/fdroiddata`. It covers source release, metadata update,
reference APK signing, CI retry, merge, and post-merge failure recovery.

Do not use `fdroid rewritemeta` on this metadata. Its formatting is intentional,
including the space after `Binaries:` and wrapped shell commands.

## Build Contract

- Package: `im.axi.axichat`
- Flavor: `production`
- ABI: `arm64-v8a` only
- Output: `build/app/outputs/flutter-apk/app-arm64-v8a-production-release.apk`
- App version: `versionName+buildNumber` in `pubspec.yaml`, with build numbers
  limited to `0` through `999`
- F-Droid version code: `2000 + buildNumber`
- Flutter: pinned by `.flutter-version`
- Rust: pinned in each F-Droid build block
- NDK: pinned in each F-Droid build block
- Email token: `EMAIL_PUBLIC_TOKEN=axichatpublictoken`
- Shorebird: disabled with `ENABLE_SHOREBIRD=false`
- Account website links: enabled with `ALLOW_EXTERNAL_ACCOUNT_LINKS=true` for
  version codes above `2017`. The recipe and Linux helper omit this argument for
  older releases to preserve their original compiler arguments.
- Only F-Droid and desktop builds may show donation requests. The metadata
  preparation script sets `AXICHAT_DISTRIBUTION=fdroid` for new F-Droid
  recipes. Keep this define out of Google Play builds. Published recipes
  remain unchanged.
- Reference filename: `app-arm64-v8a-production-release.apk`
- Signing: alignment-preserved APK Signature Scheme v2 only
- Android build-tools used for signing: `36.0.0`
- Signing certificate SHA-256:
  `92d96304e82efa324f6aab21d731b32f05dbb3c8d42fc5514ea6755f33498d2e`

The upstream APK must be a signed copy of the APK produced by F-Droid CI. A
local Flutter or Linux build is useful for diagnostics, but it is not the
reference artifact for reproducible publication.

## Prerequisites

- Axichat checkout and a sibling `fdroiddata` checkout.
- Push access to `https://gitlab.com/axichat/axichat.git`.
- Push access to the `axichat/fdroiddata` fork.
- The GitHub mirror must receive the release tag.
- Android SDK build-tools `36.0.0` with `apksigner` and `aapt2`.
- `android/key.properties` containing `storeFile`, `keyAlias`,
  `storePassword`, and `keyPassword`.
- The Axichat upload keystore referenced by `storeFile`.
- Git, Bash, Python 3, `unzip`, and `shasum`.

Never commit `android/key.properties`, the keystore, or passwords.

The examples below assume:

```bash
export AXICHAT=$HOME/StudioProjects/axichat
export FDROIDDATA=$HOME/StudioProjects/fdroiddata
```

## 1. Prepare the Source Release

Finish and commit all source changes first. Do not include unrelated dirty
files in release commits.

Bump both values in `pubspec.yaml`:

```yaml
version: VERSION_NAME+BUILD_NUMBER
```

Example: `0.9.0+18` maps to F-Droid version code `2018`.

Add release notes for the F-Droid version code in every supported locale before
tagging. For the example above:

```text
metadata/<locale>/changelogs/2018.txt
```

Use the actual F-Droid version code, not the raw pubspec build number.

Commit the version bump and tag that exact commit:

```bash
cd "$AXICHAT"
git add pubspec.yaml metadata/*/changelogs/VERSION_CODE.txt
git commit -m "Bump version to VERSION_NAME."
git tag vVERSION_NAME
git rev-parse vVERSION_NAME
```

The tag commit contains the app source. The F-Droid staging metadata is
committed afterward and must not be included in the release tag.

## 2. Start From Official fdroiddata Master

The fork's `master` can be thousands of commits behind. Always create the MR
branch from the official repository, not `origin/master` and not the previous
MR branch:

```bash
cd "$FDROIDDATA"
git fetch https://gitlab.com/fdroid/fdroiddata.git master
git switch -c im.axi.axichat-VERSION_CODE FETCH_HEAD
```

Use a new branch name if that branch already exists.

Copy the merged metadata into Axichat before editing it:

```bash
cp metadata/im.axi.axichat.yml \
  "$AXICHAT/fdroid/metadata/im.axi.axichat.yml"
```

This preserves maintainer edits made after the previous MR.

### Build-only updates to an existing version

Keep the original tag and APK. For example, for `0.9.0+19` following
`0.9.0+18`, tag the new source commit `v0.9.0+19` instead of `v0.9.0`.
Use that full tag when pushing the source, and verify the GitHub mirror
contains the new commit. Keep both builds in the metadata. The helper adds
a per-build `binary:` URL when it sees the earlier version name.

For step 5, use the existing editable GitHub release, not a new release.
Pass an explicit output filename and upload without `--clobber`:

```bash
./tool/sign_fdroid_reference_apk.sh fdroid/im.axi.axichat_2019.apk \
  fdroid/app-arm64-v8a-production-release-2019.apk
gh release upload v0.9.0 fdroid/app-arm64-v8a-production-release-2019.apk \
  --repo axichat/axichat
```

## 3. Append the New Build Block

Run the metadata preparation helper after creating the release tag:

```bash
cd "$AXICHAT"
python3 tool/prepare_fdroid_metadata.py
bash tool/check_fdroid_metadata_sync.sh
git diff -- fdroid/metadata/im.axi.axichat.yml
```

The helper:

- reads the version name and build number from `pubspec.yaml`;
- resolves the full `vVERSION_NAME` tag commit;
- calculates `2000 + BUILD_NUMBER`;
- copies the latest complete build recipe;
- removes `disable:` from the new copy;
- appends the new build block instead of replacing build history; and
- updates `CurrentVersion` and `CurrentVersionCode`.

Verify the diff manually. Existing failed build blocks can remain disabled,
but the new block must not contain `disable:`.

Commit and push the Axichat staging metadata:

```bash
git add fdroid/metadata/im.axi.axichat.yml
git commit -m "Update Axichat F-Droid metadata to VERSION_CODE."
git push origin master
git push origin vVERSION_NAME
```

## 4. Push the fdroiddata MR Branch

Copy the staged metadata onto the fresh fdroiddata branch:

```bash
cp "$AXICHAT/fdroid/metadata/im.axi.axichat.yml" \
  "$FDROIDDATA/metadata/im.axi.axichat.yml"
cd "$FDROIDDATA"
git diff -- metadata/im.axi.axichat.yml
git add metadata/im.axi.axichat.yml
git commit -m "Update Axichat to VERSION_NAME."
git push -u origin HEAD
```

Open a merge request targeting `fdroid/fdroiddata:master`. The title must begin
with the app name:

```text
Axichat: update to VERSION_NAME
```

The source branch must be public and unprotected so maintainers can rebase it.
Do not claim `fdroid build` passes until the reproducibility pipeline passes.

## 5. Bootstrap the Reference APK

Create the GitHub `vVERSION_NAME` release without the APK. The first MR
pipeline can build successfully and then fail because the `Binaries:` URL has
no reference APK yet. This is expected during bootstrap.

Download the generated unsigned APK from the MR job artifacts. Depending on
the fdroidserver version, it can be under `tmp/` or `unsigned/` and is normally
named:

```text
im.axi.axichat_VERSION_CODE.apk
```

Put it in `fdroid/`, then run:

```bash
cd "$AXICHAT"
./tool/sign_fdroid_reference_apk.sh \
  "fdroid/im.axi.axichat_VERSION_CODE.apk"
```

The script refuses an already signed input, validates package/version/ABI,
keeps the original CI artifact unchanged, passes signing passwords over
standard input, and signs a temporary copy with v2 only. It verifies the
configured certificate and signing schemes before atomically replacing:

```text
fdroid/app-arm64-v8a-production-release.apk
```

Do not run `zipalign`. Do not enable v1, v3, or v4 signing. Do not sign a local
Flutter build instead of the F-Droid CI artifact.

Upload the signed APK to the GitHub release. With GitHub CLI:

```bash
gh release upload vVERSION_NAME \
  fdroid/app-arm64-v8a-production-release.apk \
  --repo axichat/axichat \
  --clobber
```

## 6. Verify, Merge, and Monitor

Retry the MR pipeline after the GitHub asset is available. The pipeline must
copy the upstream signature onto its rebuild and verify successfully.

Before merging, confirm:

- the new build block is enabled;
- the version name, version code, and full commit hash are correct;
- metadata formatting checks pass;
- the reproducible APK comparison passes; and
- the MR branch is not protected.

After merge, monitor the official F-Droid build log. MR CI success is required,
but the official build is the final publication check.

## 7. Post-Merge Failure Recovery

A merged metadata MR cannot be edited. Fix it with a new upstream release and
a follow-up fdroiddata MR based on current official `master`.

If the official reproducible comparison reports payload differences:

1. Read only the `Unexpected diff output` section first.
2. Identify and remove the source of nondeterminism upstream.
3. Do not merely re-sign the existing APK.
4. Do not rewrite or force-move a tag that fdroiddata already references.
5. Release a new version with a higher build number/version code.
6. Preserve or disable the failed old block as official `master` has it.
7. Append a new enabled block and repeat this runbook.

For the `0.8.8` failure, Flutter emitted unused `2.0x` and `3.0x`
`flutter_logo.png` variants in different `AssetManifest.bin` orders. The fix
was to remove those unused assets and release `0.8.9` as version code `2017`.

If the log has no payload differences but signature copying still fails,
verify that the reference was created from a fresh CI artifact with
`--alignment-preserved`, v2 enabled, and v1/v3/v4 disabled.

## Diagnostic Local Build

`tool/build_fdroid_linux.sh` is available for Linux diagnostics. It reads the
latest metadata build block and pins Flutter, Rust, NDK, build number, and Dart
defines. It is not a substitute for the unsigned APK produced by F-Droid CI,
especially because the official recipe also builds PDFium through an srclib.

The metadata staging commit follows the tagged source commit, so run the local
diagnostic from the current branch with the explicit metadata-only override:

```bash
ALLOW_NON_METADATA_COMMIT=1 ./tool/build_fdroid_linux.sh
```

## Android Play/Shorebird Release

Google Play publication is separate from F-Droid. Use:

```bash
./tool/release_android.sh \
  --artifact apk \
  -- \
  --dart-define=EMAIL_PUBLIC_TOKEN=axichatpublictoken
```

The wrapper passes the required second `--`, uses the Flutter version in
`.flutter-version`, requests the extra APK, and Shorebird still creates the app
bundle used for Google Play.

## References

- [F-Droid reproducible builds](https://f-droid.org/docs/Reproducible_Builds/)
- [F-Droid metadata reference](https://f-droid.org/docs/Build_Metadata_Reference/)
- [Updating apps in fdroiddata](https://f-droid.org/docs/How_to_Help/#update-apps)
- [fdroiddata contribution guide](https://gitlab.com/fdroid/fdroiddata/-/blob/master/CONTRIBUTING.md)
