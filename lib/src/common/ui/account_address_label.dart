// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/axi_avatar.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AccountAddressLabel extends StatelessWidget {
  const AccountAddressLabel({
    super.key,
    required this.address,
    this.textAlign = TextAlign.start,
    this.triggerMode,
  });

  final String address;
  final TextAlign textAlign;
  final TooltipTriggerMode? triggerMode;

  @override
  Widget build(BuildContext context) => AxiTooltip(
    triggerMode: triggerMode,
    builder: (context) => Text(context.l10n.chatsAccountLabel(address)),
    child: AxiSelectionArea(
      child: Text(
        context.designMode.isRefined
            ? address
            : context.l10n.chatsAccountLabel(address),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: context.textTheme.metadata,
      ),
    ),
  );
}

abstract interface class ConversationAccountPicker {
  Future<String?> pick({
    required List<ConversationAccountChoice> accounts,
    String? selectedAccount,
    MessageTransport? transport,
  });
}

class ConversationAccountButton extends StatefulWidget {
  const ConversationAccountButton({
    super.key,
    required this.address,
    this.onPressed,
    this.onSelectAccount,
    this.singleLine = false,
  });

  final String address;
  final VoidCallback? onPressed;
  final ValueChanged<ConversationAccountPicker>? onSelectAccount;
  final bool singleLine;

  @override
  State<ConversationAccountButton> createState() =>
      _ConversationAccountButtonState();
}

class _ConversationAccountButtonState extends State<ConversationAccountButton>
    implements ConversationAccountPicker {
  late final AxiPopoverController _controller = AxiPopoverController()
    ..addListener(_handleVisibilityChanged);
  Completer<String?>? _selection;
  List<ConversationAccountChoice> _accounts = const [];
  String? _selectedAccount;
  MessageTransport? _transport;

  void _handleVisibilityChanged() {
    if (!_controller.isOpen && _selection != null) _finish(null);
  }

  void _finish(String? address) {
    final selection = _selection;
    if (selection == null) return;
    setState(() => _selection = null);
    _controller.hide();
    selection.complete(address);
  }

  @override
  Future<String?> pick({
    required List<ConversationAccountChoice> accounts,
    String? selectedAccount,
    MessageTransport? transport,
  }) {
    if (!mounted) return Future<String?>.value();
    final pending = _selection;
    if (pending != null) return pending.future;
    final selection = Completer<String?>();
    setState(() {
      _selection = selection;
      _accounts = accounts;
      _selectedAccount = selectedAccount;
      _transport = transport;
    });
    _controller.show();
    return selection.future;
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_handleVisibilityChanged)
      ..dispose();
    _selection?.complete(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    return AxiPopover(
      controller: _controller,
      padding: EdgeInsets.zero,
      decoration: const ShadDecoration(),
      shadows: const [],
      preserveTextInputFocus: true,
      semanticsLabel: context.l10n.conversationSendingAccount,
      anchor: ShadAnchorAuto(
        targetAnchor: Alignment.topRight,
        followerAnchor: Alignment.topLeft,
        offset: Offset(0, -context.spacing.xs),
        fallback: ShadAnchorAuto(
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.bottomLeft,
          offset: Offset(0, context.spacing.xs),
        ),
      ),
      popover: (context) => BlocProvider<ProfileCubit>.value(
        value: locate<ProfileCubit>(),
        child: AxiMenuDismissScope(
          autofocus: AxiMenuDismissScope.maybeOf(context)?.autofocus ?? true,
          requestFocus:
              AxiMenuDismissScope.maybeOf(context)?.requestFocus ?? true,
          dismiss: () => _finish(null),
          onTraverseOutside: _controller.traverseOutside,
          child: AxiMenu(
            maxWidth: (MediaQuery.sizeOf(context).width - context.spacing.m * 2)
                .clamp(
                  context.sizing.menuMinWidth,
                  context.sizing.accountMenuMaxWidth,
                ),
            maxHeight: context.sizing.popupMenuMaxHeight,
            initialItemKey:
                _accounts.any(
                  (account) =>
                      account.address == _selectedAccount &&
                      account.isAvailable,
                )
                ? _selectedAccount
                : null,
            actions: [
              if (_accounts.isEmpty)
                AxiMenuAction(
                  key: 'no-accounts',
                  label: context.l10n.conversationAccountUnavailable,
                  enabled: false,
                  dimWhenDisabled: false,
                ),
              for (final account in _accounts)
                AxiMenuAction(
                  key: account.address,
                  label: account.address,
                  sectionLabel: identical(account, _accounts.first)
                      ? context.l10n.conversationSendingAccount
                      : null,
                  description:
                      account.unavailableReason?.resolve(context.l10n) ??
                      _transport?.menuLabel(context.l10n),
                  leading: AccountAxiAvatar(
                    accountJid: account.address,
                    size: context.sizing.iconButtonSize,
                  ),
                  selected: account.address == _selectedAccount,
                  trailing: account.isAvailable
                      ? account.address == _selectedAccount
                            ? const Icon(LucideIcons.check)
                            : null
                      : const Icon(LucideIcons.lock),
                  enabled: account.isAvailable,
                  dismissOnPressed: false,
                  dimWhenDisabled: false,
                  onPressed: account.isAvailable
                      ? () => _finish(account.address)
                      : null,
                ),
            ],
          ),
        ),
      ),
      child: AxiButton.ghost(
        size: AxiButtonSize.toolbar,
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.s,
          vertical: context.spacing.xs,
        ),
        onPressed: widget.onSelectAccount == null
            ? widget.onPressed
            : () => widget.onSelectAccount!(this),
        semanticLabel: context.l10n.chatComposerFromHint(widget.address),
        tooltip: context.l10n.chatComposerFromHint(widget.address),
        leading: AccountAxiAvatar(
          accountJid: widget.address,
          size: context.sizing.iconButtonIconSize,
        ),
        trailing: Icon(
          LucideIcons.chevronDown,
          size: context.sizing.menuItemIconSize,
        ),
        child: Text(
          widget.address,
          style: context.textTheme.accountLabel,
          maxLines: widget.singleLine ? 1 : null,
          overflow: widget.singleLine
              ? TextOverflow.ellipsis
              : TextOverflow.clip,
        ),
      ),
    );
  }
}
