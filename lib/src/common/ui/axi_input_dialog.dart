// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class AxiInputDialog extends StatelessWidget {
  const AxiInputDialog({
    super.key,
    required this.title,
    required this.content,
    required this.callbackText,
    this.leadingSection,
    this.callback,
    this.disabledReason,
    this.cancelLabel,
    this.loading = false,
    this.canPop = true,
    this.actions = const [],
    this.destructiveAction,
    this.showPrimaryButton = true,
    this.primaryButtonWidth = AxiButtonWidth.fit,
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
  final List<Widget> actions;
  final Widget? destructiveAction;
  final bool showPrimaryButton;
  final AxiButtonWidth primaryButtonWidth;
  final bool autofocusCancel;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final dialogInsets = EdgeInsets.symmetric(
      horizontal: context.spacing.l,
      vertical: context.spacing.l,
    );
    final primaryButton = showPrimaryButton
        ? AxiButton.primary(
            key: const ValueKey('input-dialog-primary'),
            widthBehavior: primaryButtonWidth,
            disabledReason: disabledReason,
            onPressed: loading || disabledReason != null ? null : callback,
            loading: loading,
            child: Text(callbackText),
          )
        : null;
    final secondaryActions = [
      AxiModalDismissRegion(
        enabled: canPop,
        child: AxiButton.secondary(
          key: const ValueKey('input-dialog-cancel'),
          widthBehavior: primaryButtonWidth == AxiButtonWidth.expand
              ? AxiButtonWidth.expand
              : AxiButtonWidth.fit,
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
    ];
    final Widget footer = primaryButtonWidth == AxiButtonWidth.expand
        ? AxiDialogActions(
            primaryAction: primaryButton ?? destructiveAction,
            children: [
              ...secondaryActions,
              if (showPrimaryButton) ?destructiveAction,
            ],
          )
        : AxiDialogActions(
            children: [
              if (showPrimaryButton && destructiveAction != null) ...[
                destructiveAction!,
                const Spacer(),
              ],
              ...secondaryActions,
              ?(primaryButton ?? destructiveAction),
            ],
          );
    final resolvedMaxWidth = maxWidth ?? context.sizing.dialogMaxWidth;
    final dialogChild = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
      child: AxiModalSurface(
        child: AxiDialogScaffold.sections(
          header: AxiDialogHeader(
            title: title,
            onClose: canPop ? () => Navigator.of(context).maybePop() : null,
          ),
          footer: footer,
          sections: [
            ?leadingSection,
            AxiModalSection.compact(child: content),
          ],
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
