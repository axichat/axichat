// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';

class DraftSyncStatus extends StatelessWidget {
  const DraftSyncStatus({super.key, required this.entry});

  final DraftSyncIssueEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final message = switch ((entry.value.kind, entry.issue)) {
      (DraftReplicaKind.sent, _) => l10n.draftSentStatusNotSynced,
      (DraftReplicaKind.content, DraftSyncIssue.protectedContent) => null,
      (DraftReplicaKind.content, DraftSyncIssue.payloadTooLarge) =>
        l10n.draftSyncPayloadTooLarge,
      (DraftReplicaKind.content, DraftSyncIssue.attachmentUnavailable) =>
        l10n.draftSyncAttachmentUnavailable,
      _ => l10n.draftSyncFailed,
    };
    if (message != null) return AxiErrorText(message);
    return Text(
      l10n.draftSyncProtectedContent,
      style: context.textTheme.supporting,
    );
  }
}
