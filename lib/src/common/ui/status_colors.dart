// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const axiGreen = Color(0xFF00C853);
const axiWarning = Color(0xFFFD7E14);
const axiYellow = Color(0xFFFBBF24);
const _axiAmberOnLight = Color(0xFFC88200);
const axiRed = Color(0xFFF43F5E);

extension AxiStatusColors on ShadColorScheme {
  Color get info => custom['axi.info'] ?? primary;

  Color get subtleBadgeBackground => muted.withValues(alpha: 0.16);

  Color feedbackTint(Color tone) => tone.withValues(alpha: 0.12);

  Color get green => axiGreen;

  Color get warning => axiWarning;

  Color get yellow => axiYellow;

  Color get warningIconOnCard =>
      card.computeLuminance() > 0.5 ? _axiAmberOnLight : axiYellow;

  Color get red => axiRed;
}
