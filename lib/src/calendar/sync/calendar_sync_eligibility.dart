// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';

bool isPersonalCalendarSyncAccount(String? accountJid) {
  final account = normalizedAddressKey(accountJid);
  return account != null && addressDomainPart(account) != null;
}
