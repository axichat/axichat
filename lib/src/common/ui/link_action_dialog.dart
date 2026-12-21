// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_dialog.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';
import 'package:axichat/src/common/ui/axi_checkbox_form_field.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

enum LinkAction { open, copy }

Future<LinkAction?> chooseLinkAction(
  BuildContext context,
  LinkSafetyReport report, {
  bool forceDialog = false,
}) async {
  if (!report.isSafe) return null;
  final l10n = context.l10n;
  final state = context.read<SettingsCubit?>()?.state;
  const prompt = ConfirmationPrompt.openLink;
  final canSkip = !forceDialog && !report.needsWarning && state != null;
  if (canSkip && state.skippedConfirmations.contains(prompt)) {
    return LinkAction.open;
  }
  final hostLabel = formatLinkSchemeHostLabel(report);
  final baseMessage = report.needsWarning
      ? l10n.chatOpenLinkWarningMessage(report.displayUri, hostLabel)
      : l10n.chatOpenLinkMessage(report.displayUri, hostLabel);
  final warningBlock = formatLinkWarningText(report.warnings);
  var skip = false;
  final action = await showLinkActionDialog(
    context,
    title: l10n.chatOpenLinkTitle,
    message: '$baseMessage$warningBlock',
    openLabel: l10n.chatOpenLinkConfirm,
    copyLabel: l10n.chatActionCopy,
    cancelLabel: l10n.commonCancel,
    onSkipChanged: canSkip ? (value) => skip = value : null,
  );
  if (!context.mounted) return null;
  if (action == LinkAction.open && skip) {
    await context.read<SettingsCubit>().setConfirmationEnabled(prompt, false);
  }
  return context.mounted ? action : null;
}

Future<LinkAction?> showLinkActionDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String openLabel,
  required String copyLabel,
  required String cancelLabel,
  ValueChanged<bool>? onSkipChanged,
}) {
  final skipLabel = context.l10n.emailSendConfirmDontShowAgain;
  return showFadeScaleDialog<LinkAction>(
    context: context,
    builder: (dialogContext) {
      final pop = Navigator.of(dialogContext).pop;
      return AxiDialog(
        mobileActionDirection: VerticalDirection.up,
        constraints: BoxConstraints(
          maxWidth: dialogContext.sizing.dialogMaxWidth,
        ),
        title: Text(title, style: context.modalHeaderTextStyle),
        actions: [
          AxiButton.secondary(
            onPressed: () => pop(null),
            child: Text(cancelLabel),
          ),
          AxiButton.outline(
            onPressed: () => pop(LinkAction.copy),
            child: Text(copyLabel),
          ),
          AxiButton.primary(
            onPressed: () => pop(LinkAction.open),
            child: Text(openLabel),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: dialogContext.spacing.s,
          children: [
            SelectableText(
              message,
              style: context.textTheme.small,
              textAlign: .start,
            ),
            if (onSkipChanged != null)
              AxiCheckboxFormField(
                inputLabel: Text(skipLabel),
                onChanged: onSkipChanged,
              ),
          ],
        ),
      );
    },
  );
}
