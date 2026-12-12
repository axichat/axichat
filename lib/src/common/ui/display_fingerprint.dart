// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/string_to_color.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hsluv/hsluv.dart';

class DisplayFingerprint extends StatelessWidget {
  const DisplayFingerprint({super.key, required this.fingerprint});

  static const blockLength = 8;
  static const _columns = 2;
  static const _colorSaturation = 100.0;
  static final _fingerprintPattern = RegExp(r'^(?:05)?[0-9a-f]{64}$');

  final String fingerprint;

  @override
  Widget build(BuildContext context) {
    final normalized = fingerprint.trim().toLowerCase();
    if (!_fingerprintPattern.hasMatch(normalized)) {
      return Text(
        context.l10n.profileFingerprintUnavailable,
        style: context.textTheme.small,
      );
    }

    final publicKeyHex = normalized.length == 66
        ? normalized.substring(2)
        : normalized;
    final chunks = <String>[];
    for (var i = 0; i < publicKeyHex.length; i += blockLength) {
      chunks.add(publicKeyHex.substring(i, i + blockLength));
    }

    final lightness = Hsluv.yToL(
      context.colorScheme.mutedForeground.computeLuminance(),
    );
    var measurementStyle = DefaultTextStyle.of(
      context,
    ).style.merge(context.textTheme.small);
    if (MediaQuery.boldTextOf(context)) {
      measurementStyle = measurementStyle.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    var chunkWidth = 0.0;
    for (final chunk in chunks) {
      painter
        ..text = TextSpan(text: chunk, style: measurementStyle)
        ..layout();
      chunkWidth = math.max(chunkWidth, painter.width.ceilToDouble());
    }
    painter.dispose();

    return SelectionArea(
      child: Align(
        alignment: Alignment.center,
        widthFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: chunkWidth * _columns + context.spacing.m,
          ),
          child: Wrap(
            textDirection: TextDirection.ltr,
            alignment: WrapAlignment.center,
            spacing: context.spacing.m,
            runSpacing: context.spacing.s,
            children: [
              for (final chunk in chunks)
                SizedBox(
                  width: chunkWidth,
                  child: Text(
                    chunk,
                    textDirection: TextDirection.ltr,
                    style: context.textTheme.small.copyWith(
                      color: stringToColor(
                        chunk,
                        saturation: _colorSaturation,
                        lightness: lightness,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
