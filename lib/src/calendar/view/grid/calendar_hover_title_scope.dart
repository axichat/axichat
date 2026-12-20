// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/widgets.dart';

class CalendarHoverTitleController extends ChangeNotifier {
  bool _isInteracting = false;
  String? _title;

  String? get title => _title;

  void beginInteraction() {
    _isInteracting = true;
    clear();
  }

  void endInteraction() {
    _isInteracting = false;
  }

  void hover(String title) {
    final String trimmed = title.trim();
    if (_isInteracting || trimmed.isEmpty || trimmed == _title) {
      return;
    }
    _title = trimmed;
    notifyListeners();
  }

  void clear() {
    if (_title == null) {
      return;
    }
    _title = null;
    notifyListeners();
  }
}

class CalendarHoverTitleScope
    extends InheritedNotifier<CalendarHoverTitleController> {
  const CalendarHoverTitleScope({
    super.key,
    required CalendarHoverTitleController controller,
    required super.child,
  }) : super(notifier: controller);

  static CalendarHoverTitleController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CalendarHoverTitleScope>()
      ?.notifier;
}
