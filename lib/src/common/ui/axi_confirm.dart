// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/account_address_label.dart';
import 'package:axichat/src/common/ui/axi_badge.dart';
import 'package:axichat/src/common/ui/axi_checkbox_form_field.dart';
import 'package:axichat/src/common/ui/axi_dialog.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<bool> confirmChatExport(BuildContext context) => confirmRoutineAction(
  context,
  prompt: ConfirmationPrompt.exportChat,
  title: context.l10n.chatExportWarningTitle,
  message: context.l10n.chatExportWarningMessage,
  confirmLabel: context.l10n.commonExport,
);

Future<bool> confirmRoutineAction(
  BuildContext context, {
  required ConfirmationPrompt prompt,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '',
}) async {
  final state = context.read<SettingsCubit?>()?.state;
  if (state != null && state.skippedConfirmations.contains(prompt)) return true;
  var skip = false;
  final approved = await confirm(
    context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    destructiveConfirm: false,
    checkboxLabel: state == null
        ? null
        : context.l10n.emailSendConfirmDontShowAgain,
    onCheckboxChanged: (value) => skip = value,
  );
  if (approved != true || !context.mounted) return false;
  if (skip) {
    await context.read<SettingsCubit>().setConfirmationEnabled(prompt, false);
  }
  return context.mounted;
}

Future<bool?> confirm(
  BuildContext context, {
  required String confirmLabel,
  String title = '',
  String? message,
  String? text,
  String cancelLabel = '',
  String? titleChipLabel,
  AxiStatusChipTone titleChipTone = AxiStatusChipTone.neutral,
  bool destructiveConfirm = true,
  bool barrierDismissible = true,
  void Function(Route<bool>)? onRouteCreated,
  TextAlign messageAlign = TextAlign.start,
  String? checkboxLabel,
  String? checkedMessage,
  ValueChanged<bool>? onCheckboxChanged,
}) {
  final resolvedTitle = title.isEmpty ? context.l10n.commonConfirm : title;
  final resolvedMessage = message ?? text ?? context.l10n.commonAreYouSure;
  final resolvedCancelLabel = cancelLabel.isEmpty
      ? destructiveConfirm
            ? context.l10n.commonGoBack
            : context.l10n.commonCancel
      : cancelLabel;
  final Widget? dialogBody = checkboxLabel != null
      ? _ConfirmCheckboxContent(
          message: resolvedMessage,
          checkedMessage: checkedMessage,
          messageAlign: messageAlign,
          label: checkboxLabel,
          onChanged: onCheckboxChanged,
        )
      : resolvedMessage.isEmpty
      ? null
      : AxiSelectionArea(
          child: Text(
            resolvedMessage,
            style: context.textTheme.small,
            textAlign: messageAlign,
          ),
        );
  return showFadeScaleDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    onRouteCreated: onRouteCreated,
    builder: (dialogContext) {
      final pop = Navigator.of(dialogContext).pop;
      final confirmButton = AxiButton(
        variant: destructiveConfirm
            ? AxiButtonVariant.destructive
            : AxiButtonVariant.primary,
        onPressed: () => pop(true),
        child: Text(confirmLabel),
      );
      return AxiDialog(
        mobileActionDirection: destructiveConfirm ? null : VerticalDirection.up,
        constraints: BoxConstraints(
          maxWidth: dialogContext.sizing.dialogMaxWidth,
        ),
        title: titleChipLabel == null
            ? Text(resolvedTitle, style: context.modalHeaderTextStyle)
            : _ConfirmTitle(
                title: resolvedTitle,
                titleChipLabel: titleChipLabel,
                titleChipTone: titleChipTone,
              ),
        actions: [
          if (destructiveConfirm) confirmButton,
          if (destructiveConfirm) const Spacer(),
          AxiButton.secondary(
            onPressed: () => pop(false),
            child: Text(resolvedCancelLabel),
          ),
          if (!destructiveConfirm) confirmButton,
        ],
        child: dialogBody,
      );
    },
  );
}

class _ConfirmCheckboxContent extends StatefulWidget {
  const _ConfirmCheckboxContent({
    required this.message,
    required this.checkedMessage,
    required this.messageAlign,
    required this.label,
    required this.onChanged,
  });

  final String message;
  final String? checkedMessage;
  final TextAlign messageAlign;
  final String label;
  final ValueChanged<bool>? onChanged;

  @override
  State<_ConfirmCheckboxContent> createState() =>
      _ConfirmCheckboxContentState();
}

class _ConfirmCheckboxContentState extends State<_ConfirmCheckboxContent> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: .min,
    crossAxisAlignment: .stretch,
    spacing: context.spacing.s,
    children: [
      AxiSelectionArea(
        child: Text(
          _checked && widget.checkedMessage != null
              ? widget.checkedMessage!
              : widget.message,
          style: context.textTheme.small,
          textAlign: widget.messageAlign,
        ),
      ),
      AxiCheckboxFormField(
        initialValue: false,
        inputLabel: Text(widget.label),
        onChanged: (value) {
          setState(() => _checked = value);
          widget.onChanged?.call(value);
        },
      ),
    ],
  );
}

class _ConfirmTitle extends StatelessWidget {
  const _ConfirmTitle({
    required this.title,
    required this.titleChipLabel,
    required this.titleChipTone,
  });

  final String title;
  final String titleChipLabel;
  final AxiStatusChipTone titleChipTone;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: .min,
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.modalHeaderTextStyle,
          ),
        ),
        SizedBox(width: context.spacing.s),
        AxiStatusChip(label: titleChipLabel, tone: titleChipTone),
      ],
    );
  }
}

final class EmailSendConfirmationDecision {
  const EmailSendConfirmationDecision({
    required this.confirmed,
    required this.dontShowAgain,
  });

  final bool confirmed;
  final bool dontShowAgain;
}

Future<EmailSendConfirmationDecision?> confirmEmailSend(
  BuildContext context, {
  required List<String> recipients,
  required String body,
  required List<String> attachmentNames,
  bool? requestFocus,
  String? notice,
  String? senderAddress,
}) {
  final sender = senderAddress == null
      ? null
      : withConversationAccountProviders(
          locate: context.read,
          child: EmailSenderSummary(address: senderAddress),
        );
  return showFadeScaleDialog<EmailSendConfirmationDecision>(
    context: context,
    requestFocus: requestFocus,
    builder: (_) => _EmailSendConfirmationDialog(
      recipients: recipients,
      body: body,
      attachmentNames: attachmentNames,
      notice: notice,
      sender: sender,
    ),
  );
}

class _EmailSendConfirmationDialog extends StatefulWidget {
  const _EmailSendConfirmationDialog({
    required this.recipients,
    required this.body,
    required this.attachmentNames,
    this.notice,
    required this.sender,
  });

  final List<String> recipients;
  final String body;
  final List<String> attachmentNames;
  final String? notice;
  final Widget? sender;

  @override
  State<_EmailSendConfirmationDialog> createState() =>
      _EmailSendConfirmationDialogState();
}

class _EmailSendConfirmationDialogState
    extends State<_EmailSendConfirmationDialog> {
  var _dontShowAgain = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final pop = Navigator.of(context).pop;
    return AxiDialog(
      constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
      title: Text(
        l10n.emailSendConfirmTitle,
        style: context.modalHeaderTextStyle,
      ),
      actions: [
        AxiButton.secondary(
          onPressed: () => pop(
            const EmailSendConfirmationDecision(
              confirmed: false,
              dontShowAgain: false,
            ),
          ),
          child: Text(l10n.commonGoBack),
        ),
        AxiButton.primary(
          leading: Icon(
            LucideIcons.send,
            size: context.sizing.menuItemIconSize,
          ),
          onPressed: () => pop(
            EmailSendConfirmationDecision(
              confirmed: true,
              dontShowAgain: _dontShowAgain,
            ),
          ),
          child: Text(l10n.commonSend),
        ),
      ],
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        spacing: spacing.s,
        children: [
          ?widget.sender,
          Text(l10n.emailSendConfirmMessage, style: context.textTheme.small),
          if (widget.notice case final notice?)
            Text(notice, style: context.textTheme.small),
          EmailSendReviewContent(
            recipients: widget.recipients,
            body: widget.body,
            attachmentNames: widget.attachmentNames,
            onDontShowAgainChanged: widget.notice == null
                ? (value) => _dontShowAgain = value
                : null,
          ),
        ],
      ),
    );
  }
}

class EmailSendReviewContent extends StatelessWidget {
  const EmailSendReviewContent({
    super.key,
    required this.recipients,
    required this.body,
    required this.attachmentNames,
    this.onDontShowAgainChanged,
  });

  final List<String> recipients;
  final String body;
  final List<String> attachmentNames;
  final ValueChanged<bool>? onDontShowAgainChanged;

  static String _previewLines(List<String> values) => values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .join('\n');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final maxPreviewHeight = context.sizing.emailSendPreviewMaxHeight;
    final attachmentsText = _previewLines(attachmentNames);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      spacing: context.spacing.s,
      children: [
        _EmailSendPreview(
          label: l10n.emailSendConfirmRecipientsLabel,
          value: _previewLines(recipients),
          maxHeight: maxPreviewHeight,
        ),
        _EmailSendPreview(
          label: l10n.emailSendConfirmBodyLabel,
          value: body.trim().isEmpty ? l10n.emailSendConfirmEmptyBody : body,
          maxHeight: maxPreviewHeight,
        ),
        _EmailSendPreview(
          label: l10n.draftAttachmentsLabel,
          value: attachmentsText.isEmpty
              ? l10n.draftNoAttachments
              : attachmentsText,
          maxHeight: maxPreviewHeight,
        ),
        if (onDontShowAgainChanged case final onChanged?)
          AxiCheckboxFormField(
            inputLabel: Text(l10n.emailSendConfirmDontShowAgain),
            onChanged: onChanged,
          ),
      ],
    );
  }
}

class _EmailSendPreview extends StatelessWidget {
  const _EmailSendPreview({
    required this.label,
    required this.value,
    required this.maxHeight,
  });

  final String label;
  final String value;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: .stretch,
      spacing: spacing.xs,
      children: [
        Text(
          label,
          style: context.textTheme.small.copyWith(fontWeight: FontWeight.w600),
        ),
        Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            color: context.colorScheme.card,
            borderRadius: BorderRadius.circular(context.radii.container),
            border: Border.all(
              color: context.borderSide.color,
              width: context.borderSide.width,
            ),
          ),
          padding: .all(spacing.s),
          child: SingleChildScrollView(
            child: SelectableText(value, style: context.textTheme.small),
          ),
        ),
      ],
    );
  }
}
