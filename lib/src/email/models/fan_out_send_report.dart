// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/email/models/fan_out_recipient_status.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:equatable/equatable.dart';

class FanOutSendReport extends Equatable {
  FanOutSendReport({
    required this.shareId,
    required List<FanOutRecipientStatus> statuses,
    this.subjectToken,
    this.subject,
    this.attachmentWarning = false,
  }) : statuses = List.unmodifiable(statuses);

  final String shareId;
  final String? subjectToken;
  final String? subject;
  final bool attachmentWarning;
  final List<FanOutRecipientStatus> statuses;

  bool get hasLocalPersistenceFailures =>
      statuses.any((status) => status.localPersistenceFailed);

  bool get hasFailures => statuses.any((status) => status.isFailure);

  bool get allSubmitted =>
      statuses.isNotEmpty &&
      statuses.every((status) => status.state.isSubmitted);

  Map<ComposerRecipientKey, FanOutRecipientState> statusesByTargetKey(
    List<EmailRecipientIntent> targets,
  ) {
    final statusesByKey = <ComposerRecipientKey, FanOutRecipientState>{};
    for (final status in statuses) {
      final existing = statusesByKey[status.recipientKey];
      if (existing == FanOutRecipientState.unknown ||
          (existing == FanOutRecipientState.notSubmitted &&
              status.state != FanOutRecipientState.unknown)) {
        continue;
      }
      statusesByKey[status.recipientKey] = status.state;
    }
    for (final target in targets) {
      statusesByKey.putIfAbsent(
        target.recipientKey,
        () => FanOutRecipientState.notSubmitted,
      );
    }
    return statusesByKey;
  }

  @override
  List<Object?> get props => [
    shareId,
    subjectToken,
    subject,
    attachmentWarning,
    statuses,
  ];
}
