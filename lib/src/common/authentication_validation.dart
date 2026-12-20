// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';

const int passwordMaxLength = 64;
const int recoveryCodeLength = 6;

final _loginUsername = RegExp(r'^\+?[A-Za-z0-9._-]+$');
final _signupUsername = RegExp(r'^[a-z][a-z0-9._-]{3,19}$');
final _recoveryDigits = RegExp(r'^[0-9]+$');

bool loginUsernameIsValid(String username) {
  final match = _loginUsername.firstMatch(username);
  return match != null && match.end == username.length;
}

bool signupUsernameIsValid(String username) {
  final match = _signupUsername.firstMatch(username);
  return match != null && match.end == username.length;
}

bool newPasswordIsValid(String password) =>
    password.isNotEmpty && password.length <= passwordMaxLength;

bool mailboxPasswordIsBlank(String password) => password.trim().isEmpty;

bool recoveryCodeIsValid(String code, {int length = recoveryCodeLength}) {
  final value = code.trim();
  return value.length == length && _recoveryDigits.hasMatch(value);
}

bool storedLoginCredentialsAreUsable({
  required String? jid,
  required String? password,
  required bool? passwordPreHashed,
}) =>
    jid != null &&
    validatedAccountAddress(jid) == jid &&
    password != null &&
    password.isNotEmpty &&
    passwordPreHashed != null;
