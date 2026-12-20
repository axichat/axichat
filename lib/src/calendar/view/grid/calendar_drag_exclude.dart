// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/widgets.dart';

class CalendarDragExclude extends StatelessWidget {
  const CalendarDragExclude({super.key, required this.child});

  static final Object marker = Object();

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MetaData(metaData: marker, child: child);
}
