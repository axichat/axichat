// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'share_intent_cubit.dart';

class ShareIntentState {
  const ShareIntentState._({this.source, this.payload, this.failure});

  const ShareIntentState.idle() : this._();

  const ShareIntentState.ready(SharedMedia source, SharePayload payload)
    : this._(source: source, payload: payload);

  const ShareIntentState.rejected(
    SharedMedia source,
    ShareIntentFailure failure,
  ) : this._(source: source, failure: failure);

  final SharedMedia? source;
  final SharePayload? payload;
  final ShareIntentFailure? failure;

  bool get hasPayload => payload != null;

  bool get hasPending => source != null;
}
