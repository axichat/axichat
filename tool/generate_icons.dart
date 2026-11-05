import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

void main(List<String> args) {
  if (args.length > 1) {
    throw ArgumentError(
      'Usage: dart --packages=.dart_tool/package_config.json '
      'tool/generate_icons.dart [destination]',
    );
  }
  final destination = args.isEmpty ? '.' : args.single;
  final artwork = _Artwork(
    XmlDocument.parse(
      File('assets/icons/app_icon_source.svg').readAsStringSync(),
    ),
  );
  final macosMask = _readImage('assets/icons/masks/macos_mask.png');
  final wordmark = _readImage('assets/images/axichat_wordmark.png');
  void bytes(String path, List<int> data) {
    File('$destination/$path')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data);
  }

  void png(String path, img.Image image) => bytes(path, img.encodePng(image));
  void text(String path, String value) => bytes(
    path,
    utf8.encode(value.replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')),
  );
  img.Image desktop(int size, double exponent, double inset) => _mask(
    artwork.render(size, pixelWeight: size <= 32 ? 8 / size : 0),
    exponent: exponent,
    inset: inset,
  );
  img.Image macos(int size) => _mask(
    artwork.render(size, scale: 0.88, pixelWeight: size <= 32 ? 8 / size : 0),
    imageMask: macosMask,
  );
  img.Image legacy(int size, {bool inverted = false}) => _mask(
    artwork.render(
      size,
      scale: 0.9,
      background: inverted ? 255 : 0,
      ink: inverted ? 0 : 255,
    ),
    exponent: 2.6,
    inset: 0.12,
  );

  final painter = File(
    'lib/src/avatar/view/app_icon_avatar.dart',
  ).readAsStringSync();
  final geometryBlock = RegExp(
    r'^  // BEGIN GENERATED AXICHAT MARK$[\s\S]*?^  // END GENERATED AXICHAT MARK$',
    multiLine: true,
  ).allMatches(painter).toList();
  if (geometryBlock.length != 1) {
    throw const FormatException(
      'Expected one generated app icon geometry block.',
    );
  }
  text(
    'lib/src/avatar/view/app_icon_avatar.dart',
    painter.replaceRange(
      geometryBlock.single.start,
      geometryBlock.single.end,
      artwork.flutterGeometry,
    ),
  );

  for (final name in ['foreground', 'monochrome']) {
    png(
      'assets/icons/app_icon_$name.png',
      artwork.render(1024, background: null),
    );
    text('assets/icons/app_icon_$name.svg', artwork.svg(background: null));
  }
  png(
    'assets/icons/app_icon_background.png',
    img.Image(width: 1024, height: 1024, numChannels: 3),
  );
  text('assets/icons/app_icon_background.svg', artwork.svg(includeMark: false));
  png(
    'assets/icons/app_icon_inverted.png',
    artwork.render(1024, background: 255, ink: 0),
  );
  text(
    'assets/icons/app_icon_inverted.svg',
    artwork.svg(background: 255, ink: 0),
  );
  png('assets/icons/app_icon_source.png', artwork.render(1024));
  png('assets/icons/generated/app_icon_linux.png', desktop(1024, 3.4, 0.1));
  png('assets/icons/generated/app_icon_linux_256.png', desktop(256, 3.4, 0.1));

  for (final size in [16, 32]) {
    final favicon = img.encodePng(artwork.render(size, pixelWeight: 8 / size));
    bytes('assets/icons/favicon-$size.png', favicon);
    bytes('web/favicon-$size.png', favicon);
    if (size == 32) bytes('web/favicon.png', favicon);
  }
  for (final size in [192, 512]) {
    png('web/icons/Icon-$size.png', artwork.render(size));
    png('web/icons/Icon-maskable-$size.png', artwork.render(size, scale: 0.82));
  }
  png('metadata/en-US/images/icon.png', artwork.render(1024));
  png('metadata/en-US/images/icon-512.png', artwork.render(512));
  for (final platform in ['ios', 'macos']) {
    final directory = '$platform/Runner/Assets.xcassets/AppIcon.appiconset';
    final catalog =
        jsonDecode(File('$directory/Contents.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final entry
        in (catalog['images'] as List).cast<Map<String, dynamic>>()) {
      final filename = entry['filename'] as String?;
      if (filename == null) continue;
      final size =
          (double.parse((entry['size'] as String).split('x').first) *
                  double.parse((entry['scale'] as String).replaceAll('x', '')))
              .round();
      png(
        '$directory/$filename',
        platform == 'ios' ? artwork.render(size) : macos(size),
      );
    }
  }
  bytes(
    'windows/runner/resources/app_icon.ico',
    img.IcoEncoder().encodeImages([
      for (final size in [16, 24, 32, 48, 64, 128, 256])
        desktop(size, 4.2, 0.02),
    ]),
  );

  final densities = {
    'mdpi': 1.0,
    'hdpi': 1.5,
    'xhdpi': 2.0,
    'xxhdpi': 3.0,
    'xxxhdpi': 4.0,
  };
  {
    final res = 'android/app/src/main/res';
    for (final density in densities.entries) {
      final size = (48 * density.value).round();
      png('$res/mipmap-${density.key}/ic_launcher.png', legacy(size));
      png(
        '$res/drawable-${density.key}/ic_launcher_legacy_inverted.png',
        legacy(size, inverted: true),
      );
    }
    text(
      '$res/drawable-anydpi/ic_launcher_foreground.xml',
      artwork.androidVector(),
    );
    text(
      '$res/drawable-anydpi/ic_launcher_background.xml',
      '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#FF000000" />
</shape>
''',
    );
    text(
      '$res/mipmap-anydpi/ic_launcher_black_on_white.xml',
      '''<?xml version="1.0" encoding="utf-8"?>
<bitmap xmlns:android="http://schemas.android.com/apk/res/android"
    android:src="@drawable/ic_launcher_legacy_inverted" android:gravity="fill" android:filter="true" />
''',
    );
    for (final inverted in [false, true]) {
      final name = inverted ? 'ic_launcher_black_on_white' : 'ic_launcher';
      text(
        '$res/mipmap-anydpi-v26/$name.xml',
        '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="${inverted ? '@android:color/white' : '@drawable/ic_launcher_background'}" />
    <foreground>
        <inset android:drawable="${inverted ? '@drawable/app_icon_logo_black' : '@drawable/ic_launcher_foreground'}" android:inset="18%" />
    </foreground>
    <monochrome>
        <inset android:drawable="@drawable/ic_launcher_foreground" android:inset="18%" />
    </monochrome>
</adaptive-icon>
''',
      );
    }
  }
  text(
    'android/app/src/main/res/drawable/app_icon_logo_black.xml',
    artwork.androidVector(ink: 0),
  );
  text(
    'android/app/src/main/res/drawable/android12splash_vector.xml',
    artwork.androidVector(size: 288, scale: 0.68),
  );
  png(
    'assets/icons/android12_splash_icon.png',
    artwork.render(1152, scale: 0.68, background: null),
  );
  final banners = <int, img.Image>{};
  img.Image banner(int width) => banners.putIfAbsent(width, () {
    final height = width ~/ 3;
    final result = img.Image(width: width, height: height, numChannels: 3);
    img.compositeImage(
      result,
      img.copyResize(
        wordmark,
        width: (640 * width / 1200).round(),
        height: height,
        interpolation: img.Interpolation.average,
      ),
      dstX: (560 * width / 1200).round(),
    );
    img.compositeImage(
      result,
      artwork.render(height, background: null),
      dstX: (193 * width / 1200).round(),
    );
    return result;
  });
  png('assets/images/axichat_banner.png', banner(1200));
  png('docs/readme-media/axichat_banner.png', banner(1200));
  for (final file in Directory(
    'android/app/src/main/res',
  ).listSync(recursive: true).whereType<File>()) {
    final filename = file.uri.pathSegments.last;
    if (filename == 'splash.png') {
      png(file.path, banner(_readImage(file.path).width));
    }
  }
  for (final directory in [
    'web/splash/img',
    'ios/Runner/Assets.xcassets/LaunchImage.imageset',
  ]) {
    for (final file in Directory(
      directory,
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
      png(file.path, banner(_readImage(file.path).width));
    }
  }
  stdout.writeln(
    'Generated launcher, branding, splash, and web assets in $destination',
  );
}

img.Image _readImage(String path) {
  final image = img.decodeImage(File(path).readAsBytesSync());
  if (image == null) throw FormatException('Cannot decode $path');
  return image;
}

class _Artwork {
  _Artwork(XmlDocument document) {
    final root = document.rootElement;
    if (root.getAttribute('viewBox') != '0 0 1024 1024') {
      throw const FormatException(
        'The icon master must use a 1024-square viewBox.',
      );
    }
    for (final element in root.childElements) {
      if (['title', 'desc', 'rect'].contains(element.name.local)) continue;
      if (element.name.local != 'polygon' ||
          element.getAttribute('transform') != null) {
        throw const FormatException(
          'The icon master supports only untransformed straight polygons.',
        );
      }
      final coordinates = element.getAttribute('points');
      if (coordinates == null) {
        throw const FormatException('Missing polygon coordinates.');
      }
      final values = coordinates
          .trim()
          .split(RegExp(r'[\s,]+'))
          .map(double.parse)
          .toList();
      if (values.length < 6 ||
          values.length.isOdd ||
          values.any((v) => !v.isFinite)) {
        throw const FormatException('Invalid polygon coordinates.');
      }
      polygons.add([
        for (var i = 0; i < values.length; i += 2)
          Point(values[i], values[i + 1]),
      ]);
    }
    if (polygons.length != 3) {
      throw const FormatException('Expected the V and two lower pieces.');
    }
    for (final polygon in polygons) {
      if (!polygons.any(
        (candidate) =>
            candidate.length == polygon.length &&
            candidate.every(
              (vertex) => polygon.any(
                (original) =>
                    (original.x + vertex.x - 1024).abs() < 1e-9 &&
                    (original.y - vertex.y).abs() < 1e-9,
              ),
            ),
      )) {
        throw const FormatException(
          'The icon polygons must be reflection symmetric.',
        );
      }
      for (final point in polygon) {
        if (point.x < 0 || point.x > 1024 || point.y < 0 || point.y > 1024) {
          throw const FormatException(
            'Icon geometry extends beyond the canvas.',
          );
        }
      }
    }
  }
  final polygons = <List<Point<double>>>[];
  final _renders = <(int, double, int?, int, double), img.Image>{};

  img.Image render(
    int size, {
    double scale = 1,
    int? background = 0,
    int ink = 255,
    double pixelWeight = 0,
  }) => _renders.putIfAbsent((size, scale, background, ink, pixelWeight), () {
    final coverage = Float64List(size * size);
    final samples = size <= 64 ? 64 : 16;
    final projected = [
      for (final polygon in polygons)
        polygon
            .map(
              (p) => Point(
                size / 2 + (p.x - 512) * size / 1024 * scale,
                size / 2 + (p.y - 512) * size / 1024 * scale,
              ),
            )
            .toList(),
    ];
    if (pixelWeight > 0) {
      final v = projected.singleWhere((polygon) => polygon.length == 4);
      final center = v.where((p) => p.x == size / 2).toList()
        ..sort((a, b) => a.y.compareTo(b.y));
      if (center.length != 2) {
        throw const FormatException('Expected two points on the V centerline.');
      }
      final inner = v.indexOf(center.first);
      final outer = center.last;
      v[inner] = Point(v[inner].x, v[inner].y - pixelWeight);
      for (final triangle in projected.where(
        (polygon) => polygon.length == 3,
      )) {
        final edges = [0, 1, 2]
          ..sort(
            (a, b) => triangle[a]
                .distanceTo(triangle[(a + 1) % 3])
                .compareTo(triangle[b].distanceTo(triangle[(b + 1) % 3])),
          );
        final first = edges.first;
        final second = (first + 1) % 3;
        final edge = triangle[second] - triangle[first];
        final tangent = edge * (1 / edge.distanceTo(const Point(0, 0)));
        var normal = Point(-tangent.y, tangent.x);
        if (normal.y < 0) normal = normal * -1;
        final distance =
            (triangle[first].x - outer.x) * normal.x +
            (triangle[first].y - outer.y) * normal.y;
        final offset = normal * max(0, 1 - distance);
        triangle[first] =
            triangle[first] + offset - tangent * (pixelWeight / 2);
        triangle[second] =
            triangle[second] + offset + tangent * (pixelWeight / 2);
      }
    }
    for (final points in projected) {
      final firstRow = max(
        0,
        (points.map((p) => p.y).reduce(min) * samples).floor(),
      );
      final lastRow = min(
        size * samples,
        (points.map((p) => p.y).reduce(max) * samples).ceil(),
      );
      for (var row = firstRow; row < lastRow; row++) {
        final y = (row + 0.5) / samples;
        final crossings = <double>[];
        for (var edge = 0; edge < points.length; edge++) {
          final a = points[edge], b = points[(edge + 1) % points.length];
          if ((a.y <= y && b.y > y) || (b.y <= y && a.y > y)) {
            crossings.add(a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y));
          }
        }
        crossings.sort();
        for (var span = 0; span < crossings.length; span += 2) {
          final left = crossings[span].clamp(0.0, size.toDouble());
          final right = crossings[span + 1].clamp(0.0, size.toDouble());
          for (var x = left.floor(); x < right.ceil(); x++) {
            coverage[(row ~/ samples) * size + x] +=
                (min(right, x + 1) - max(left, x)) / samples;
          }
        }
      }
    }
    final image = img.Image(
      width: size,
      height: size,
      numChannels: background == null ? 4 : 3,
    );
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final alpha =
            ((coverage[y * size + x] + coverage[y * size + size - 1 - x]) / 2)
                .clamp(0.0, 1.0);
        if (background == null) {
          image.setPixelRgba(x, y, ink, ink, ink, (alpha * 255).round());
        } else {
          final value = (background + (ink - background) * alpha).round();
          image.setPixelRgb(x, y, value, value, value);
        }
      }
    }
    return image;
  });

  String get flutterGeometry =>
      '''  // BEGIN GENERATED AXICHAT MARK
  // Regenerated from assets/icons/app_icon_source.svg by tool/generate_icons.dart.
  static const double _sourceExtent = 1024.0;
  static Path get _markPath => Path()
${polygons.map((polygon) => '    ..moveTo(${polygon.first.x}, ${polygon.first.y})\n${polygon.skip(1).map((p) => '    ..lineTo(${p.x}, ${p.y})').join('\n')}\n    ..close()').join('\n')};
  // END GENERATED AXICHAT MARK''';

  String svg({int? background = 0, int ink = 255, bool includeMark = true}) =>
      '''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <title>Axichat</title>
  ${background == null ? '' : '<rect width="1024" height="1024" fill="${background == 0 ? '#000000' : '#ffffff'}"/>'}
  ${includeMark ? polygons.map((polygon) => '<polygon fill="${ink == 0 ? '#000000' : '#ffffff'}" points="${polygon.map((p) => '${p.x},${p.y}').join(' ')}"/>').join('\n  ') : ''}
</svg>
''';

  String androidVector({int size = 108, double scale = 1, int ink = 255}) =>
      '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="${size}dp" android:height="${size}dp"
    android:viewportWidth="1024" android:viewportHeight="1024">
    <group android:pivotX="512" android:pivotY="512" android:scaleX="$scale" android:scaleY="$scale">
        ${polygons.map((polygon) => '<path android:fillColor="${ink == 0 ? '#FF000000' : '#FFFFFFFF'}" android:pathData="M${polygon.map((p) => '${p.x},${p.y}').join(' L')} Z" />').join('\n        ')}
    </group>
</vector>
''';
}

img.Image _mask(
  img.Image source, {
  double? exponent,
  double? inset,
  img.Image? imageMask,
}) {
  final result = source.convert(numChannels: 4);
  final size = source.width;
  if (imageMask != null) {
    final mask = img.copyResize(
      imageMask,
      width: size,
      height: size,
      interpolation: img.Interpolation.average,
    );
    for (final pixel in result) {
      pixel.a =
          ((mask.getPixel(pixel.x, pixel.y).a +
                      mask.getPixel(size - 1 - pixel.x, pixel.y).a) /
                  2)
              .round();
    }
    return result;
  }
  if (exponent == null || inset == null) {
    throw ArgumentError('Missing mask geometry.');
  }
  final radius = size * (1 - inset) / 2;
  for (final pixel in result) {
    var inside = 0;
    for (var dy = 0; dy < 4; dy++) {
      for (var dx = 0; dx < 4; dx++) {
        final x = (pixel.x + (dx + 0.5) / 4 - size / 2).abs() / radius;
        final y = (pixel.y + (dy + 0.5) / 4 - size / 2).abs() / radius;
        if (pow(x, exponent) + pow(y, exponent) <= 1) inside++;
      }
    }
    pixel.a = (255 * inside / 16).round();
  }
  return result;
}
