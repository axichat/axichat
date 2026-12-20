// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math';

String generateRandomString({int length = 32, int? seed}) {
  final random = seed != null ? Random(seed) : Random.secure();
  const field =
      'AaBbCcDdEeFfGgHhIiJjKkLlMmNnOoPpQqRrSsTtUuVvWwXxYyZz1234567890';
  const fieldSize = field.length;
  final buffer = StringBuffer();
  for (var i = 0; i < length; i++) {
    buffer.writeCharCode(field.codeUnitAt(random.nextInt(fieldSize)));
  }
  return buffer.toString();
}
