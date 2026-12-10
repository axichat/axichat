// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';

class AxiInputDialog extends StatelessWidget {
  const AxiInputDialog({
    super.key,
    required this.title,
    required this.content,
    this.leadingSection,
    this.callback,
    this.disabledReason,
    required this.callbackText,
    this.cancelLabel,
    this.loading = false,
    this.canPop = true,
    this.showCloseButton = true,
    this.actions = const [],
    this.showPrimaryButton = true,
    this.autofocusCancel = false,
    this.maxWidth,
  });

  final Widget title;
  final Widget content;
  final AxiModalSection? leadingSection;
  final void Function()? callback;
  final String callbackText;
  final String? disabledReason;
  final String? cancelLabel;
  final bool loading;
  final bool canPop;
  final bool showCloseButton;
  final List<Widget> actions;
  final bool showPrimaryButton;
  final bool autofocusCancel;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets dialogInsets = EdgeInsets.symmetric(
      horizontal: context.spacing.l,
      vertical: context.spacing.l,
    );
    final List<Widget> actionButtons = <Widget>[
      AxiModalDismissRegion(
        enabled: canPop,
        child: AxiButton.outline(
          key: const ValueKey('input-dialog-cancel'),
          autofocus: autofocusCancel,
          onPressed: canPop
              ? () => closeSheetWithKeyboardDismiss(
                  context,
                  () => Navigator.of(context).maybePop(),
                )
              : null,
          child: Text(cancelLabel ?? context.l10n.commonCancel),
        ),
      ),
      ...actions,
      if (showPrimaryButton)
        AxiButton.primary(
          key: const ValueKey('input-dialog-primary'),
          disabledReason: disabledReason,
          onPressed: loading || disabledReason != null ? null : callback,
          loading: loading,
          child: Text(callbackText),
        ),
    ];
    final resolvedMaxWidth = maxWidth ?? context.sizing.dialogMaxWidth;
    final dialogChild = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
      child: AxiModalSurface(
        padding: EdgeInsets.zero,
        child: AxiDialogScaffold.sections(
          header: AxiDialogHeader(
            title: title,
            onClose: () => closeSheetWithKeyboardDismiss(
              context,
              () => Navigator.of(context).maybePop(),
            ),
            showCloseButton: showCloseButton && canPop,
          ),
          footer: AxiDialogActions(children: actionButtons),
          sections: [?leadingSection, AxiModalSection.compact(child: content)],
        ),
      ),
    );
    return PopScope(
      canPop: canPop,
      child: Dialog(
        insetPadding: dialogInsets,
        backgroundColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        child: dialogChild,
      ),
    );
  }
}
