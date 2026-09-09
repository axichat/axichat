# Canonical branding

**Edit only `app_icon_source.svg` to change the mark.** It contains the approved
straight polygon geometry on a 1024-square canvas. The mark fills 76.29% of the
canvas width, leaving 11.86% at each side. All exported variants derive
from this source; do not edit generated logos independently.

The same command refreshes the marked geometry block in
`lib/src/avatar/view/app_icon_avatar.dart`. The visible chat/recipient avatars
paint this generated path directly, so they share the source geometry without
resizing a PNG. Edit the SVG and regenerate when changing the mark; keep normal
widget/painter code outside the generated block.

The other inputs are the approved `favicon-16.png` and `favicon-32.png`,
`masks/macos_mask.png`, and `../images/axichat_wordmark.png` (existing lettering).
The favicon bitmaps are intentional small-size exceptions and are copied exactly.

From the repository root, after `flutter pub get`:

```sh
dart --packages=.dart_tool/package_config.json tool/generate_icons.dart
```

An optional destination exports the same files for review without overwriting
active assets:

```sh
dart --packages=.dart_tool/package_config.json tool/generate_icons.dart /tmp/axichat-branding
```

Direct invocation avoids unrelated native Rust build hooks. This is the single
branding export command; the separate layer/sync scripts and launcher generator
configuration have been retired.

## Files used by each platform

Paths in this section are relative to the repository root. These are the files
selected by the current app manifests, asset catalogs, and packaging scripts.
`assets/icons/app_icon_source.svg` is the editable source; run the command above
to update these platform exports before building an app.

| Platform / use | Files included in the build | Where they are selected |
| --- | --- | --- |
| Android 8+ default launcher | [android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml](../../android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml), plus the layers below | [AndroidManifest.xml](../../android/app/src/main/AndroidManifest.xml): application and `LauncherWhiteOnBlack` use `@mipmap/ic_launcher` |
| Android 8+ inverted launcher | [android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_black_on_white.xml](../../android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_black_on_white.xml), plus the layers below | Same manifest: `LauncherBlackOnWhite` uses `@mipmap/ic_launcher_black_on_white` |
| Android before 8 | `android/app/src/main/res/mipmap-{density}/ic_launcher.png`; inverted files listed below | The same manifest resource names resolve to the legacy resources |
| iOS | `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-*.png` | [Contents.json](../../ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json) lists all 21 distinct PNGs; the [Xcode project](../../ios/Runner.xcodeproj/project.pbxproj) selects `AppIcon` |
| macOS | `macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png`, at 16, 32, 64, 128, 256, 512, and 1024px | [Contents.json](../../macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json), the [Xcode project](../../macos/Runner.xcodeproj/project.pbxproj), and [Info.plist](../../macos/Runner/Info.plist) select `AppIcon` |
| Windows app and installer | [windows/runner/resources/app_icon.ico](../../windows/runner/resources/app_icon.ico), containing 16, 24, 32, 48, 64, 128, and 256px images | [Runner.rc](../../windows/runner/Runner.rc) embeds `IDI_APP_ICON`; [axichat.iss](../../packaging/windows/axichat.iss) uses the same ICO for setup and the executable icon for shortcuts |
| Linux launcher / desktop entry | [assets/icons/generated/app_icon_linux_256.png](generated/app_icon_linux_256.png) | [CMakeLists.txt](../../linux/CMakeLists.txt), [package_deb.sh](../../tool/package_deb.sh), and [package_appimage.sh](../../tool/package_appimage.sh) install it as `share/icons/hicolor/256x256/apps/im.axi.axichat.png`; [Flatpak](../../packaging/flatpak/im.axi.axichat.yml) copies that bundle file |
| Linux window | [assets/icons/generated/app_icon_linux.png](generated/app_icon_linux.png), 1024px | [CMakeLists.txt](../../linux/CMakeLists.txt) installs it as `data/app_icon.png`; [my_application.cc](../../linux/runner/my_application.cc) loads that file first |
| Installed Flutter web app | `web/icons/Icon-192.png`, `Icon-512.png`, `Icon-maskable-192.png`, and `Icon-maskable-512.png`, all in `web/icons/` | [web/manifest.json](../../web/manifest.json) declares the ordinary and maskable pairs |
| Flutter web browser tab | [web/favicon-16.png](../../web/favicon-16.png) and [web/favicon-32.png](../../web/favicon-32.png) | [web/index.html](../../web/index.html) declares both sizes; `web/favicon.png` is a compatibility copy of the 32px file |
| Flutter web Apple touch icon | [web/icons/Icon-192.png](../../web/icons/Icon-192.png) | [web/index.html](../../web/index.html): `apple-touch-icon` |
| In-app welcome/announcement avatars | Generated path inside [lib/src/avatar/view/app_icon_avatar.dart](../../lib/src/avatar/view/app_icon_avatar.dart) | `AxichatAppIconAvatar` paints the path generated from the canonical SVG |

The 21 iOS PNGs describe this repository's existing catalog configuration. Apple
also supports generating iOS variations from a single 1024px image; 21 separate
files are not a platform requirement. See
[Apple's asset-catalog documentation](https://developer.apple.com/documentation/xcode/configuring-your-app-icon).

### Android layers and legacy sizes

All Android paths below are under `android/app/src/main/res/`. Development and
production inherit these resources; neither flavor overrides the icon artwork.

| Layer | File / resource |
| --- | --- |
| White foreground | [drawable-anydpi/ic_launcher_foreground.xml](../../android/app/src/main/res/drawable-anydpi/ic_launcher_foreground.xml) |
| Black background | [drawable-anydpi/ic_launcher_background.xml](../../android/app/src/main/res/drawable-anydpi/ic_launcher_background.xml) |
| Black foreground for the inverted icon | [drawable/app_icon_logo_black.xml](../../android/app/src/main/res/drawable/app_icon_logo_black.xml) |
| White background for the inverted icon | Android's `@android:color/white` resource |
| Themed monochrome icon | Both adaptive XMLs reuse `drawable-anydpi/ic_launcher_foreground.xml` in their `monochrome` element |
| Legacy inverted icon | [mipmap-anydpi/ic_launcher_black_on_white.xml](../../android/app/src/main/res/mipmap-anydpi/ic_launcher_black_on_white.xml) loads `drawable-{density}/ic_launcher_legacy_inverted.png` |

Both adaptive XMLs apply an 18% inset per side to the foreground and monochrome
layers. Each legacy PNG pair has these actual pixel dimensions:

| Density directory suffix | PNG size |
| --- | --- |
| `mdpi` | 48 × 48 |
| `hdpi` | 72 × 72 |
| `xhdpi` | 96 × 96 |
| `xxhdpi` | 144 × 144 |
| `xxxhdpi` | 192 × 192 |

The native Android launcher uses these XML/PNG resources. The similarly named
`assets/icons/app_icon_foreground.png`, `app_icon_background.png`, and
`app_icon_monochrome.png` are standalone branding exports.

## Other outputs

- `app_icon_source.png`: generated square logo available to Flutter through
  `lib/src/avatar/app_icon_provider.dart` and the asset entry in `pubspec.yaml`.
- Splash images live separately in Android drawable resources,
  `ios/Runner/Assets.xcassets/LaunchImage.imageset/`, and `web/splash/img/`.
- `assets/images/axichat_banner.png`, `docs/readme-media/axichat_banner.png`, and
  `metadata/en-US/images/icon.png` / `icon-512.png`: app/README banners and store
  listing exports. The README retains its existing remote banner URL.
- `app_icon_foreground`, `app_icon_monochrome`, `app_icon_background`, and
  `app_icon_inverted`: canonical SVG/PNG color variants with stable filenames.
  Foreground and monochrome intentionally have the same white alpha mask.

The platform sizes selected above remain checked in. Obsolete review masters,
copied sources, unused Apple icons, and Android bitmap layers superseded by
vectors have been removed.

## Small desktop icons

macOS 16/32px and Windows 16/24/32px exports receive an optical adjustment at their
actual pixel size. The V gains weight on its inner edge; the lower triangles gain
width along their short edges, with a minimum one-pixel geometric gap from the V.
The adjustment is strongest at 16px and decreases with size. All edges remain
straight and mirrored, and the short edges remain parallel to the V's outer
edges. Wing positions, outer tips, background masks, and platform padding stay
fixed. The approved favicon bitmaps serve as the readability reference and are
still copied byte-for-byte to the web exports.

## Placement

| Export | Scale relative to the source mark |
| --- | --- |
| Main/iOS/store/ordinary web | 100% |
| macOS | 88%, inside the smaller macOS background mask; optical adjustment at 16/32px |
| Windows/Linux | 100%, platform background mask; Windows optical adjustment at 16/24/32px |
| Android adaptive | Unmasked vector, 18% inset per side in XML |
| Android legacy | 90%, inside the background shape |
| Web maskable | 82%; tips within radius 35.78% of canvas width |
| Android 12 splash | 68%; tips within radius 29.67% of canvas width |

Raster exports integrate polygon coverage at each requested size. No logo PNG is
resized from the large master. Linux packaging copies the dedicated 256px icon.
Banners reuse the same geometry and the preserved wordmark. Background, normal,
inverted, and themed variants have matching placement within each platform.

The generator does not build or publish apps or deploy websites. If splash
configuration is regenerated with `flutter_native_splash`, restore the Android
12 vector reference and rerun the branding generator before shipping.

## Platform documentation

- [Android adaptive icons](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)
  documents the manifest reference, adaptive XML location, layers, and safe area.
- [Flutter Android launcher icons](https://docs.flutter.dev/deployment/android#add-a-launcher-icon)
  documents the density-qualified resources under `android/app/src/main/res/`.
- [Apple asset-catalog configuration](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
  documents selecting an app-icon set and supplying image variations.
- [Flutter Windows app icons](https://docs.flutter.dev/deployment/windows#add-app-icons)
  identifies `windows/runner/resources/app_icon.ico` and its `Runner.rc` reference.
- [Freedesktop Icon Theme Specification](https://specifications.freedesktop.org/icon-theme/latest/index.html)
  defines desktop icon lookup and installation under `share/icons/hicolor/`.
- MDN documents [web manifest icons](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/icons)
  and [favicon selection](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Attributes/rel#icon).
- [Android splash screens](https://developer.android.com/develop/ui/views/launch/splash-screen),
  [web maskable icons](https://web.dev/articles/maskable-icon), and
  [Apple app icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)
  provide the placement/design guidance used for those exports.
