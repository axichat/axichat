// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

enum FanOutRecipientState {
  queued,
  sending,
  submitted,
  notSubmitted,
  unknown;

  bool get isSubmitted => this == submitted;
}
