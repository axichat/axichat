// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

enum FanOutRecipientState {
  queued,
  sending,
  sent,

  failed,

  notSubmitted;

  bool get isSubmitted => this == sent || this == failed;
}
