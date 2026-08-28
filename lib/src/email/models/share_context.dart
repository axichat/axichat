// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';

class ShareContext extends Equatable {
  const ShareContext({
    required this.shareId,
    required this.participants,
    this.subject,
    this.originatorDeltaAccountId,
    this.originatorDeltaMsgId,
    this.participantCount,
  });

  final String shareId;
  final List<Chat> participants;
  final String? subject;
  final int? originatorDeltaAccountId;
  final int? originatorDeltaMsgId;
  final int? participantCount;

  bool isOriginator(Message message) {
    final originatorAccountId = originatorDeltaAccountId;
    final originatorMessageId = originatorDeltaMsgId;
    final messageAccountId = message.deltaAccountId;
    final messageId = message.deltaMsgId;
    if (originatorAccountId == null ||
        originatorMessageId == null ||
        messageAccountId == null ||
        messageId == null) {
      return false;
    }
    return originatorAccountId == messageAccountId &&
        originatorMessageId == messageId;
  }

  @override
  List<Object?> get props => [
    shareId,
    participants,
    subject,
    originatorDeltaAccountId,
    originatorDeltaMsgId,
    participantCount,
  ];
}
