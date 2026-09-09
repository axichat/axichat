# Canonical branding

**Edit only `app_icon_source.svg` to change the mark.** It contains the approved
straight polygon geometry on a 1024-square canvas. The mark fills 76.29% of the
canvas width, leaving 11.86% at each side. All exported variants derive
from this source; do not edit generated logos independently.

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

## Outputs

- `app_icon_source.png`: generated square logo used inside Flutter.
- `generated/`: Linux runtime and 256px desktop-theme icons.
- Android `src/main/res`: adaptive vectors, foreground reused for monochrome,
  inverted artwork, density-specific legacy icons, and splash assets. All flavors
  inherit this set; there are no duplicate development icons.
- iOS/macOS: exactly the icons named by each `AppIcon` asset catalog.
- Windows: one ICO containing native 16/24/32/48/64/128/256px renders.
- `web/`: web-app icons, separately padded maskable icons, favicons, and splashes.
- `../images/axichat_banner.png`, `docs/readme-media/axichat_banner.png`, and store
  metadata images: generated branding for the app, README, and listings.
- `app_icon_foreground`, `app_icon_monochrome`, `app_icon_background`, and
  `app_icon_inverted`: canonical SVG/PNG color variants with stable filenames.
  Foreground and monochrome intentionally have the same white alpha mask.

The many native sizes required by platform bundles remain checked in. Obsolete
review masters, copied sources, unused Apple icons, and Android bitmap layers
superseded by vectors have been removed.

## Placement

| Export | Scale relative to the source mark |
| --- | --- |
| Main/iOS/store/ordinary web | 100% |
| macOS | 88%, inside the smaller macOS background mask |
| Windows/Linux | 100%, platform background mask |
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

References: [Android adaptive icons](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive),
[Android splash screens](https://developer.android.com/develop/ui/views/launch/splash-screen),
[web maskable icons](https://web.dev/articles/maskable-icon),
[Apple app icons](https://developer.apple.com/design/human-interface-guidelines/app-icons).
