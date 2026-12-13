// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

sealed class DraftOpenResult {
  const DraftOpenResult();
}

final class DraftReadyForEditing extends DraftOpenResult {
  const DraftReadyForEditing(this.draft);

  final ResolvedDraft draft;
}

enum DraftNotOpened implements DraftOpenResult {
  cancelled,
  deleted,
  unavailable,
}

Future<DraftOpenResult> prepareResolvedDraftForEditing(
  BuildContext context,
  int draftId, {
  String? expectedDraftSyncId,
  bool Function()? isCurrent,
}) async {
  final locate = context.read;
  bool current() => context.mounted && (isCurrent == null || isCurrent());
  while (current()) {
    final Draft? draft;
    try {
      draft = await locate<DraftCubit>().loadDraft(draftId);
    } on DraftMutationException catch (error) {
      if (error != DraftMutationException.sendInProgress) rethrow;
      if (context.mounted && current()) {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: context.l10n.draftSendInProgress));
      }
      return DraftNotOpened.cancelled;
    }
    if (!context.mounted || !current()) return DraftNotOpened.cancelled;
    if (draft == null) return DraftNotOpened.deleted;
    if (expectedDraftSyncId != null &&
        draft.draftSyncId != expectedDraftSyncId) {
      return DraftNotOpened.unavailable;
    }
    final conflict = await resolveDraftConflictForEditing(
      context,
      draft,
      isCurrent: current,
    );
    if (!context.mounted || !current() || !conflict.resolved) {
      return DraftNotOpened.cancelled;
    }
    if (conflict.draft == null) return DraftNotOpened.deleted;
    final ResolvedDraft? prepared;
    try {
      prepared = await locate<DraftCubit>().prepareDraftForEditing(draftId);
    } on DraftMutationException catch (error) {
      if (error == DraftMutationException.sendInProgress) {
        if (context.mounted && current()) {
          ShadToaster.maybeOf(context)?.show(
            FeedbackToast.error(message: context.l10n.draftSendInProgress),
          );
        }
        return DraftNotOpened.cancelled;
      }
      continue;
    } on ComposerAttachmentStagingException {
      return DraftNotOpened.unavailable;
    } on FileSystemException {
      return DraftNotOpened.unavailable;
    } on FormatException {
      return DraftNotOpened.unavailable;
    }
    if (!context.mounted || !current()) return DraftNotOpened.cancelled;
    if (prepared == null) {
      final latest = await locate<DraftCubit>().loadDraft(draftId);
      if (!context.mounted || !current()) return DraftNotOpened.cancelled;
      if (latest == null) return DraftNotOpened.deleted;
      if (latest.hasConflict) continue;
      return DraftNotOpened.unavailable;
    }
    if (prepared.draft.calendarTaskIcsMessage != null) {
      return DraftNotOpened.unavailable;
    }
    if (expectedDraftSyncId != null &&
        prepared.draft.draftSyncId != expectedDraftSyncId) {
      return DraftNotOpened.unavailable;
    }
    if (!prepared.draft.hasConflict) {
      return DraftReadyForEditing(prepared);
    }
  }
  return DraftNotOpened.cancelled;
}

Future<({bool resolved, Draft? draft})> resolveDraftConflictForEditing(
  BuildContext context,
  Draft draft, {
  bool Function()? isCurrent,
}) async {
  var current = draft;
  final locate = context.read;
  bool active() => context.mounted && (isCurrent == null || isCurrent());
  while (active() && current.hasConflict) {
    final heads = await locate<DraftCubit>().loadDraftConflictHeads(current.id);
    if (!context.mounted || !active()) {
      return (resolved: false, draft: null);
    }
    if (heads.length <= 1) {
      final latest = await locate<DraftCubit>().loadDraft(current.id);
      if (!context.mounted || !active()) {
        return (resolved: false, draft: null);
      }
      if (latest == null) {
        return (resolved: true, draft: null);
      }
      current = latest;
      continue;
    }
    final result = await showFadeScaleDialog<({bool resolved, Draft? draft})>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _DraftConflictDialog(
        heads: heads,
        onResolve: ({required selectedItemId, required expectedHeads}) async {
          if (!context.mounted || !active()) {
            return (resolved: false, draft: null);
          }
          return locate<DraftCubit>().resolveDraftConflict(
            id: current.id,
            selectedItemId: selectedItemId,
            expectedHeads: expectedHeads,
          );
        },
      ),
    );
    if (!context.mounted || !active() || result == null) {
      return (resolved: false, draft: null);
    }
    if (result.resolved) {
      return result;
    }
    final latest = await locate<DraftCubit>().loadDraft(current.id);
    if (!context.mounted || !active()) {
      return (resolved: false, draft: null);
    }
    if (latest == null) {
      return (resolved: true, draft: null);
    }
    current = latest;
  }
  return (resolved: active(), draft: active() ? current : null);
}

enum _DraftConflictDialogError { unavailable }

class _DraftConflictDialog extends StatefulWidget {
  const _DraftConflictDialog({required this.heads, required this.onResolve});

  final List<DraftReplicaValue> heads;
  final Future<({bool resolved, Draft? draft})> Function({
    required String selectedItemId,
    required Map<String, int> expectedHeads,
  })
  onResolve;

  @override
  State<_DraftConflictDialog> createState() => _DraftConflictDialogState();
}

class _DraftConflictDialogState extends State<_DraftConflictDialog> {
  bool _resolving = false;
  _DraftConflictDialogError? _error;
  DraftReplicaValue? _selectedVersion;

  Future<void> _resolve(DraftReplicaValue value) async {
    if (_resolving) {
      return;
    }
    final route = ModalRoute.of(context);
    setState(() {
      _resolving = true;
      _error = null;
    });
    try {
      final result = await widget.onResolve(
        selectedItemId: value.itemId,
        expectedHeads: <String, int>{
          for (final head in widget.heads) head.itemId: head.counter,
        },
      );
      if (!mounted) {
        return;
      }
      final navigator = route?.navigator;
      if (route == null || navigator == null || !route.isActive) return;
      if (route.isCurrent) {
        navigator.pop(result);
      } else {
        navigator.removeRoute(route, result);
      }
    } on XmppException {
      if (mounted) {
        setState(() => _error = _DraftConflictDialogError.unavailable);
      }
    } finally {
      if (mounted) {
        setState(() => _resolving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return AxiDialog(
      canPop: !_resolving,
      title: Text(
        context.l10n.draftConflictTitle,
        style: context.modalHeaderTextStyle,
      ),
      description: context.designMode.isRefined
          ? _error == null
                ? null
                : AxiErrorText(context.l10n.draftConflictUnavailable)
          : Text(context.l10n.draftConflictDescription),
      actions: [
        AxiModalDismissRegion(
          enabled: !_resolving,
          child: AxiButton.outline(
            onPressed: !_resolving
                ? () => closeSheetWithKeyboardDismiss(
                    context,
                    () => Navigator.of(context).maybePop(),
                  )
                : null,
            child: Text(context.l10n.commonCancel),
          ),
        ),
        if (context.designMode.isRefined)
          AxiButton.primary(
            loading: _resolving,
            onPressed: !_resolving && _selectedVersion != null
                ? () => _resolve(_selectedVersion!)
                : null,
            child: Text(context.l10n.draftConflictKeepVersion),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (context.designMode.isRefined) ...[
            Text(
              context.l10n.draftConflictDescription,
              style: context.textTheme.muted,
            ),
            SizedBox(height: spacing.m),
          ],
          for (final value in widget.heads) ...[
            AxiListButton(
              selected:
                  context.designMode.isRefined && _selectedVersion == value,
              onPressed: _resolving
                  ? null
                  : () {
                      if (context.designMode.isRefined) {
                        setState(() => _selectedVersion = value);
                      } else {
                        _resolve(value);
                      }
                    },
              semanticLabel: _DraftConflictValueContent.semanticLabel(
                context,
                value,
              ),
              trailing: Icon(
                context.designMode.isRefined && _selectedVersion != value
                    ? Icons.radio_button_unchecked
                    : Icons.check_rounded,
                size: context.sizing.menuItemIconSize,
              ),
              child: _DraftConflictValueContent(value: value),
            ),
            if (value != widget.heads.last) SizedBox(height: spacing.xs),
          ],
          if (_error != null && !context.designMode.isRefined) ...[
            SizedBox(height: spacing.s),
            AxiErrorText(switch (_error!) {
              _DraftConflictDialogError.unavailable =>
                context.l10n.draftConflictUnavailable,
            }),
          ],
        ],
      ),
    );
  }
}

class _DraftConflictValueContent extends StatelessWidget {
  const _DraftConflictValueContent({required this.value});

  final DraftReplicaValue value;

  static String title(BuildContext context, DraftReplicaValue value) {
    return switch (value.kind) {
      DraftReplicaKind.content =>
        value.document?.subject?.trim().isNotEmpty == true
            ? value.document!.subject!.trim()
            : context.l10n.draftNoSubject,
      DraftReplicaKind.discarded => context.l10n.draftConflictDiscardedVersion,
      DraftReplicaKind.sent => context.l10n.draftConflictSentVersion,
    };
  }

  static String semanticLabel(BuildContext context, DraftReplicaValue value) {
    final parts = <String>[
      context.l10n.draftConflictKeepVersion,
      title(context, value),
      ..._recipientLines(context, value.document),
    ];
    final preview = _bodyPreview(value.document);
    if (preview != null) {
      parts.add(preview);
    }
    return parts.join('. ');
  }

  static String? _bodyPreview(DraftDocument? document) {
    if (document == null) {
      return null;
    }
    final body = document.body?.trim();
    if (body?.isNotEmpty == true) {
      return body;
    }
    for (final block in document.forwardedBlocks) {
      final text = block.activePlainText.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
    return null;
  }

  static List<String> _recipientLines(
    BuildContext context,
    DraftDocument? document,
  ) {
    if (document == null) {
      return const <String>[];
    }
    return document.authoritativeRecipients
        .map((recipient) {
          final address = recipient.displayAddress.trim();
          return switch (recipient.kind) {
            DraftRecipientKind.xmpp => switch (recipient.accountJid) {
              final accountJid
                  when accountJid != null && accountJid.isNotEmpty =>
                '$address — ${context.l10n.linkedXmppAccountJidLabel}: '
                    '$accountJid',
              _ => throw StateError(
                'The XMPP draft recipient identity is incomplete.',
              ),
            },
            DraftRecipientKind.email => switch (recipient.accountAddress) {
              final accountAddress
                  when accountAddress != null && accountAddress.isNotEmpty =>
                '$address — ${context.l10n.settingsSectionAccount}: '
                    '$accountAddress',
              _ => throw StateError(
                'The email draft recipient identity is incomplete.',
              ),
            },
            DraftRecipientKind.address || DraftRecipientKind.legacy => address,
          };
        })
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final materialL10n = MaterialLocalizations.of(context);
    final localCreatedAt = context.displayTimeZone.display(value.createdAt);
    final timestamp =
        '${materialL10n.formatMediumDate(localCreatedAt)} '
        '${materialL10n.formatTimeOfDay(TimeOfDay.fromDateTime(localCreatedAt))}';
    final preview = _bodyPreview(value.document);
    final recipients = _recipientLines(context, value.document);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title(context, value),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.p,
        ),
        SizedBox(height: spacing.xxs),
        Text(timestamp, style: context.textTheme.muted),
        if (recipients.isNotEmpty) ...[
          SizedBox(height: spacing.xxs),
          Text(
            recipients.join('\n'),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.muted,
          ),
        ],
        if (preview != null) ...[
          SizedBox(height: spacing.xxs),
          Text(
            preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.muted,
          ),
        ],
      ],
    );
  }
}
