// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/share_position.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:share_plus/share_plus.dart';

Future<ShareResult> shareMessageText(BuildContext context, String text) =>
    SharePlus.instance.share(
      shareParamsForContext(
        context,
        text: text,
        subject: context.l10n.chatShareFallbackSubject,
      ),
    );

List<AxiMenuAction> messageActions(
  BuildContext context, {
  required Message message,
  required Object detailId,
  required bool self,
  required void Function({required bool spam}) onSpamRequested,
  required VoidCallback? onCopy,
  required VoidCallback? onShare,
  required VoidCallback onDetails,
  VoidCallback? onCopySubject,
  bool copyEnabled = true,
  VoidCallback? onReply,
  VoidCallback? onReplyAll,
  VoidCallback? onForward,
  VoidCallback? onDelete,
  VoidCallback? onResend,
  VoidCallback? onEdit,
  VoidCallback? onAddToFolder,
  VoidCallback? onPinToggle,
  VoidCallback? onRevokeInvite,
  VoidCallback? onAddToCalendar,
  bool readOnly = false,
  bool reader = false,
  bool canDelete = true,
  Stream<bool> Function()? watchMailboxDeletion,
  bool providerSpamUpdating = false,
  bool providerSpamFailed = false,
  bool deletionPending = false,
  bool replyLoading = false,
  bool replyEnabled = true,
  bool resendLoading = false,
  bool resendUsesSendAgainLabel = false,
  bool pinLoading = false,
  bool pinDisabled = false,
  bool isPinActionActive = false,
  bool shareLoading = false,
}) {
  final l10n = context.l10n;
  return <AxiMenuAction>[
    if (onReply != null || replyLoading)
      AxiMenuAction(
        key: (detailId, 'reply'),
        primary: true,
        loading: replyLoading,
        label: l10n.chatActionReply,
        icon: LucideIcons.reply,
        enabled: replyEnabled && !replyLoading && onReply != null,
        leading: replyLoading ? const AxiProgressIndicator() : null,
        onPressed: replyEnabled && !replyLoading ? onReply : null,
      ),
    if (message.isEmailBacked && (onReplyAll != null || replyLoading))
      AxiMenuAction(
        key: (detailId, 'reply-all'),
        label: l10n.chatActionReplyAll,
        loading: replyLoading,
        icon: LucideIcons.replyAll,
        enabled: !replyLoading,
        onPressed: replyLoading ? null : onReplyAll,
      ),
    if (onForward != null)
      AxiMenuAction(
        key: (detailId, 'forward'),
        label: l10n.chatActionForward,
        icon: LucideIcons.forward,
        onPressed: onForward,
      ),
    if (onResend != null)
      AxiMenuAction(
        key: (detailId, 'resend'),
        primary: true,
        loading: resendLoading,
        label: resendUsesSendAgainLabel
            ? l10n.chatActionSendAgain
            : l10n.chatActionResend,
        icon: LucideIcons.repeat,
        enabled: !resendLoading,
        leading: resendLoading ? const AxiProgressIndicator() : null,
        onPressed: resendLoading ? null : onResend,
      ),
    if (onEdit != null)
      AxiMenuAction(
        key: (detailId, 'edit'),
        label: l10n.chatActionEdit,
        icon: LucideIcons.pencilLine,
        onPressed: onEdit,
      ),
    if (onAddToFolder != null)
      AxiMenuAction(
        key: (detailId, 'add-to-folder'),
        label: l10n.chatAddMessageToFolder,
        icon: LucideIcons.folderPlus,
        onPressed: onAddToFolder,
      ),
    if (onPinToggle != null || pinLoading || pinDisabled)
      AxiMenuAction(
        key: (detailId, 'toggle-pin'),
        loading: pinLoading,
        label: isPinActionActive ? l10n.chatUnpinMessage : l10n.chatPinMessage,
        icon: isPinActionActive ? LucideIcons.pinOff : LucideIcons.pin,
        enabled: !pinLoading && !pinDisabled && onPinToggle != null,
        disabledReason: pinLoading ? null : l10n.chatPinMessageUnavailable,
        leading: pinLoading ? const AxiProgressIndicator() : null,
        onPressed: pinLoading || pinDisabled ? null : onPinToggle,
      ),
    AxiMenuAction(
      key: (detailId, 'copy'),
      label: l10n.chatActionCopy,
      icon: LucideIcons.copy,
      enabled: copyEnabled && onCopy != null,
      disabledReason: copyEnabled ? l10n.chatCopyNoText : null,
      onPressed: copyEnabled ? onCopy : null,
    ),
    if (message.displaySubject?.isNotEmpty == true)
      AxiMenuAction(
        key: (detailId, 'copy-subject'),
        label: l10n.chatActionCopySubject,
        icon: LucideIcons.copy,
        enabled: copyEnabled && onCopySubject != null,
        onPressed: copyEnabled ? onCopySubject : null,
      ),
    AxiMenuAction(
      key: (detailId, 'share'),
      loading: shareLoading,
      label: l10n.chatActionShare,
      icon: LucideIcons.share2,
      enabled: !shareLoading && onShare != null,
      disabledReason: shareLoading ? null : l10n.chatShareNoText,
      leading: shareLoading ? const AxiProgressIndicator() : null,
      onPressed: shareLoading ? null : onShare,
    ),
    if (onAddToCalendar != null)
      AxiMenuAction(
        key: (detailId, 'add-to-calendar'),
        label: l10n.chatActionAddToCalendar,
        icon: LucideIcons.calendarPlus,
        onPressed: onAddToCalendar,
      ),
    AxiMenuAction(
      key: (detailId, 'details'),
      label: l10n.chatActionDetails,
      icon: LucideIcons.info,
      onPressed: onDetails,
    ),
    if (onRevokeInvite != null)
      AxiMenuAction(
        key: (detailId, 'revoke-invite'),
        label: l10n.chatActionRevoke,
        icon: LucideIcons.ban,
        destructive: true,
        onPressed: onRevokeInvite,
      ),
    if (!readOnly && !self && message.isEmailBacked)
      AxiMenuAction(
        key: (detailId, 'provider-spam'),
        primary: !reader || message.providerSpam,
        description: providerSpamFailed || message.providerSpamMoveFailed
            ? l10n.chatSpamUpdateFailed
            : null,
        label:
            (message.providerSpamMoveTarget == true ||
                (message.providerSpamMoveTarget == null &&
                    !message.providerSpam))
            ? l10n.providerSpamMoveToSpam
            : l10n.providerSpamNotSpam,
        disabledReason:
            message.providerSpamMoveTarget != null &&
                !message.providerSpamMoveFailed
            ? l10n.providerSpamMoveQueued
            : !message.providerSpamCanMove
            ? l10n.providerSpamMoveUnavailable
            : null,
        icon: LucideIcons.shieldAlert,
        loading: providerSpamUpdating,
        enabled:
            !providerSpamUpdating &&
            message.providerSpamCanMove &&
            (message.providerSpamMoveTarget == null ||
                message.providerSpamMoveFailed),
        onPressed:
            providerSpamUpdating ||
                !message.providerSpamCanMove ||
                (message.providerSpamMoveTarget != null &&
                    !message.providerSpamMoveFailed)
            ? null
            : () => onSpamRequested(
                spam: message.providerSpamMoveTarget ?? !message.providerSpam,
              ),
      ),
    if (canDelete)
      AxiMenuAction(
        key: (
          detailId,
          'delete-for-me',
          message.chatId,
          message.stanzaID,
          message.deltaAccountId,
          message.deltaChatId,
          message.deltaMsgId,
        ),
        label: l10n.commonDelete,
        icon: LucideIcons.trash2,
        destructive: true,
        enabled:
            !deletionPending &&
            onDelete != null &&
            (watchMailboxDeletion == null || message.deltaMsgId != null),
        watchEnabled: message.deltaMsgId == null ? null : watchMailboxDeletion,
        disabledReason: !deletionPending && watchMailboxDeletion != null
            ? l10n.chatMailboxDeletionUnavailable
            : null,
        onPressed: deletionPending ? null : onDelete,
      ),
  ];
}
