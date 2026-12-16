// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class ContactRenameDialog extends StatefulWidget {
  const ContactRenameDialog({
    required this.initialValue,
    this.onSave,
    required this.offlineReason,
    super.key,
  });

  final String initialValue;
  final String? Function(BuildContext context) offlineReason;
  final Future<bool> Function(String value)? onSave;

  @override
  State<ContactRenameDialog> createState() => _ContactRenameDialogState();
}

class _ContactRenameDialogState extends State<ContactRenameDialog> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  var _canSubmit = false;
  ({String value, Future<bool> completion})? _submission;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode();
    _controller.addListener(_handleChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_handleChanged)
      ..dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleChanged() {
    final value = _controller.text.trim();
    final enabled = value.isNotEmpty && value != widget.initialValue.trim();
    if (enabled == _canSubmit) return;
    setState(() {
      _canSubmit = enabled;
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    await _save(_controller.text.trim());
  }

  Future<void> _reset() => _save('');

  Future<void> _save(String value) async {
    if (_submission != null ||
        context.explainDisabledEdit(widget.offlineReason(context))) {
      return;
    }
    final onSave = widget.onSave;
    if (onSave == null) {
      Navigator.of(context).pop(value);
      return;
    }
    final completion = onSave(value);
    setState(() {
      _submission = (value: value, completion: completion);
      _failed = false;
    });
    try {
      final success = await completion;
      if (!mounted) return;
      if (success && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(value);
      } else if (!success) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final reason = widget.offlineReason(context);
    return AxiInputDialog(
      primaryButtonWidth: context.dialogSubmitWidth,
      disabledReason: reason,
      canPop: _submission == null,
      callback: _canSubmit && _submission == null ? _submit : null,
      callbackText: l10n.chatContactRenameSave,
      loading: _submission?.value.isNotEmpty == true,
      title: Text(
        l10n.chatContactRenameTitle,
        style: context.modalHeaderTextStyle,
      ),
      actions: [
        AxiButton.outline(
          widthBehavior: context.isMobilePlatform
              ? AxiButtonWidth.fit
              : AxiButtonWidth.fitWithProgress,
          disabledReason: reason,
          onPressed: _submission == null && reason == null ? _reset : null,
          loading: _submission?.value.isEmpty == true,
          child: Text(l10n.chatContactRenameReset),
        ),
      ],
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.chatContactRenameDescription),
          SizedBox(height: spacing.s),
          AxiTextFormField(
            controller: _controller,
            focusNode: _focusNode,
            autofocus: false,
            readOnly: _submission != null,
            label: l10n.chatContactRenamePlaceholder,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,

            onSubmitted: _submission == null ? (_) => _submit() : null,
          ),
          if (_failed) ...[
            SizedBox(height: spacing.s),
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.chatContactRenameFailure,
                style: context.textTheme.small,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<String?> showContactRenameDialog({
  required BuildContext context,
  required String initialValue,
  required String? Function(BuildContext context) offlineReason,
  Future<bool> Function(String value)? onSave,
}) {
  return showFadeScaleDialog<String>(
    context: context,
    builder: (dialogContext) => ContactRenameDialog(
      initialValue: initialValue,
      onSave: onSave,
      offlineReason: offlineReason,
    ),
  );
}
