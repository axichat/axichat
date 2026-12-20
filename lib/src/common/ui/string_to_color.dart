// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hsluv/extensions.dart';

const double fingerprintColorSaturation = 100.0;

Color stringToColor(String string, {double? saturation, double? lightness}) {
  final bytes = sha1.convert(utf8.encode(string)).bytes;
  const minSaturation = 60.0;
  const maxSaturation = 80.0;
  const minLightness = 55.0;
  const maxLightness = 75.0;
  final angle = ((bytes[1] << 8) + bytes[0]) / 65536 * 360;
  saturation ??=
      minSaturation + (bytes[2] / 255) * (maxSaturation - minSaturation);
  lightness ??= minLightness + (bytes[3] / 255) * (maxLightness - minLightness);
  return hsluvToRGBColor([angle, saturation, lightness]);
}
