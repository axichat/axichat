// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DraftSyncStatus extends StatelessWidget {
  const DraftSyncStatus({
    super.key,
    required this.entry,
    required this.retrying,
    this.enabled = true,
    this.title,
  });

  final DraftSyncIssueEntry entry;
  final bool retrying;
  final bool enabled;
  final String? title;

  Future<void> _retry(BuildContext context) async {
    try {
      if (await context.read<DraftCubit>().retryDraftReplicaSync(entry)) return;
    } on DraftSyncEditorOpenException {
      if (context.mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.info(message: context.l10n.draftSyncCloseBeforeRetry),
        );
      }
      return;
    } on XmppException {
    }
    if (context.mounted) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.draftSyncRetryFailed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final message = switch ((entry.value.kind, entry.issue)) {
      (DraftReplicaKind.sent, _) => l10n.draftSentStatusNotSynced,
      (DraftReplicaKind.content, DraftSyncIssue.protectedContent) =>
        l10n.draftSyncProtectedContent,
      (DraftReplicaKind.content, DraftSyncIssue.payloadTooLarge) =>
        l10n.draftSyncPayloadTooLarge,
      (DraftReplicaKind.content, DraftSyncIssue.attachmentUnavailable) =>
        l10n.draftSyncAttachmentUnavailable,
      _ => l10n.draftSyncFailed,
    };
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: context.spacing.s,
      runSpacing: context.spacing.xxs,
      children: [
        if (title case final title?)
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.chatTitle,
          ),
        AxiErrorText(message),
        if (retrying || entry.issue.canRetry)
          AxiButton.ghost(
            size: AxiButtonSize.toolbar,
            onPressed: enabled && !retrying ? () => _retry(context) : null,
            loading: retrying,
            child: Text(l10n.commonRetry),
          ),
      ],
    );
  }
}
