// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:lucide_icons_flutter/lucide_icons_600.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

extension BoolTool on bool {
  int get toSign => this ? 1 : -1;

  int get toBinary => this ? 1 : 0;

  IconData get toIcon => this ? LucideIcons600.check : LucideIcons600.x;

  IconData get toShieldIcon =>
      this ? LucideIcons.shieldHalf : LucideIcons.shieldX;

  Color get toColor => this ? axiGreen : Colors.red;
}
