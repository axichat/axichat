// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/synced_edit_control.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/view/external_email_accounts.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/settings/view/settings_controls.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_adaptive_row.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/axi_avatar.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AccountTileHeading extends StatelessWidget {
  const AccountTileHeading({
    super.key,
    required this.title,
    required this.accountJid,
    this.accountTooltipTrigger = TooltipTriggerMode.manual,
  });

  final Widget title;
  final String? accountJid;
  final TooltipTriggerMode accountTooltipTrigger;

  @override
  Widget build(BuildContext context) {
    final address = accountJid;
    if (address == null) return title;

    final label = AccountAddressLabel(
      address: address,
      showLinkIcon: true,
      triggerMode: accountTooltipTrigger,
    );
    if (EnvScope.maybeOf(context)?.isDesktopPlatform == true) {
      return Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        children: [title, label],
      );
    }
    return AxiAdaptiveRow(
      wrapWhenBothLong: true,
      leading: title,
      trailing: label,
    );
  }
}

class LinkedAccountLabel extends StatelessWidget {
  const LinkedAccountLabel({super.key, required this.child});

  final Widget child;

  static double leadingWidth(BuildContext context) =>
      context.sizing.statusDotIconSize + context.spacing.xs;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final fontSize = textTheme.metadata.fontSize;
    final lineHeight = textTheme.metadata.height;
    final leading = fontSize == null || lineHeight == null
        ? 0.0
        : MediaQuery.textScalerOf(context).scale(fontSize) * (lineHeight - 1);
    final offset = EnvScope.maybeOf(context)?.platform.isApple == true
        ? leading / 2
        : leading / 4;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: spacing.xs,
      children: [
        Transform.translate(
          offset: Offset(0, offset),
          child: Icon(
            LucideIcons.link,
            size: context.sizing.statusDotIconSize,
            color: context.colorScheme.mutedForeground,
          ),
        ),
        Flexible(child: child),
      ],
    );
  }
}

class AccountAddressLabel extends StatelessWidget {
  const AccountAddressLabel({
    super.key,
    required this.address,
    this.showLinkIcon = false,
    this.textAlign = TextAlign.start,
    this.triggerMode = TooltipTriggerMode.manual,
  });

  final String address;
  final bool showLinkIcon;
  final TextAlign textAlign;
  final TooltipTriggerMode triggerMode;

  @override
  Widget build(BuildContext context) {
    final label = AxiSelectionArea(
      child: AxiTooltip(
        triggerMode: triggerMode,
        builder: (context) => Text(
          showLinkIcon ? address : context.l10n.chatsAccountLabel(address),
        ),
        child: Text(
          address,
          semanticsLabel: showLinkIcon
              ? context.l10n.chatsLinkedThrough(address)
              : null,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: context.textTheme.metadata,
        ),
      ),
    );
    return showLinkIcon ? LinkedAccountLabel(child: label) : label;
  }
}

class ConversationAccountChoiceAvatar extends StatelessWidget {
  const ConversationAccountChoiceAvatar({super.key, required this.account});

  final ConversationAccountChoice account;

  @override
  Widget build(BuildContext context) {
    final avatar = AccountAxiAvatar(
      accountJid: account.address,
      size: context.sizing.iconButtonSize,
    );
    if (account.isAvailable) return avatar;
    return Opacity(
      opacity: ShadTheme.of(context).disabledOpacity,
      child: avatar,
    );
  }
}

Widget withConversationAccountProviders({
  required T Function<T>() locate,
  required Widget child,
}) => MultiBlocProvider(
  providers: [
    if (locate<ProfileCubit?>() case final profile?)
      BlocProvider.value(value: profile),
    if (locate<SettingsCubit?>() case final settings?)
      BlocProvider.value(value: settings),
    if (locate<ConnectivityCubit?>() case final connectivity?)
      BlocProvider.value(value: connectivity),
    if (locate<AuthenticationCubit?>() case final auth?)
      BlocProvider.value(value: auth),
  ],
  child: child,
);

class EmailSenderSummary extends StatelessWidget {
  const EmailSenderSummary({super.key, required this.address});
  final String address;

  @override
  Widget build(BuildContext context) => _EmailSender(
    address: address,
    builder: (name, _, _) => Text(
      context.l10n.chatSendingFromLabel(
        name == null ? address : '$name <$address>',
      ),
      style: context.textTheme.small,
    ),
  );
}

class _EmailSender extends StatelessWidget {
  const _EmailSender({required this.address, required this.builder});

  final String address;
  final Widget Function(
    String? name,
    Future<void> Function(BuildContext)? edit,
    String? disabledReason,
  )
  builder;

  @override
  Widget build(BuildContext context) {
    final principal = context.select<ProfileCubit?, String?>(
      (c) => c?.state.jid,
    );
    if (principal == null) return builder(null, null, null);
    if (sameNormalizedAddressValue(principal, address)) {
      final session = context
          .select<ConnectivityCubit?, ({String? defaultName, bool active})?>((
            c,
          ) {
            if (c == null ||
                !sameNormalizedAddressValue(c.activeEmailAddress, address)) {
              return null;
            }
            return (
              defaultName: c.defaultEmailSenderDisplayName,
              active: c.state.hasActiveEmailSession,
            );
          });
      if (session == null) return builder(null, null, null);
      final name = context.select<SettingsCubit, String?>((c) {
        const setting = GlobalSettingId.emailSenderDisplayName;
        if (!c.state.emailSenderDisplayNameApplicationStatus.isSuccess ||
            c.state.isGlobalSettingLoading(setting) ||
            c.state.isGlobalSettingNotSynced(setting)) {
          return null;
        }
        return c.state.emailSenderDisplayName ?? session.defaultName;
      });
      return builder(
        name,
        session.active
            ? (context) => showEmailSenderNameDialog(context, address: address)
            : null,
        context.settingOfflineReason,
      );
    }
    final management = context
        .select<AuthenticationCubit?, ExternalEmailAccountManagementState?>(
          (c) => switch (c?.state) {
            AuthenticationComplete(:final externalEmailAccounts) =>
              externalEmailAccounts,
            _ => null,
          },
        );
    if (management == null || management.accounts.accountFor(address) == null) {
      return builder(null, null, null);
    }

    return _LinkedSenderLabel(
      key: ValueKey(address),
      address: address,
      builder: (name) => builder(
        name,
        management.action == ExternalEmailAccountAction.idle
            ? (context) => showLinkedEmailSenderNameDialog(context, address)
            : null,
        null,
      ),
    );
  }
}

class _LinkedSenderLabel extends StatefulWidget {
  const _LinkedSenderLabel({
    super.key,
    required this.address,
    required this.builder,
  });
  final String address;
  final Widget Function(String?) builder;
  @override
  State<_LinkedSenderLabel> createState() => _LinkedSenderLabelState();
}

class _LinkedSenderLabelState extends State<_LinkedSenderLabel> {
  String? _name;
  int _read = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_readName());
  }

  Future<void> _readName() async {
    final read = ++_read;
    try {
      final name = await context
          .read<AuthenticationCubit>()
          .readExternalEmailSenderName(widget.address);
      if (mounted && read == _read) setState(() => _name = name);
    } on ExternalEmailAccountFailure {
      if (mounted && read == _read) setState(() => _name = null);
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocListener<AuthenticationCubit, AuthenticationState>(
        listenWhen: (previous, current) =>
            previous is AuthenticationComplete &&
            previous.externalEmailAccounts.action ==
                ExternalEmailAccountAction.updatingSenderName &&
            sameNormalizedAddressValue(
              previous.externalEmailAccounts.actionAddress,
              widget.address,
            ) &&
            current is AuthenticationComplete &&
            current.externalEmailAccounts.action ==
                ExternalEmailAccountAction.idle,
        listener: (_, _) {
          setState(() => _name = null);
          unawaited(_readName());
        },
        child: widget.builder(_name),
      );
}

class ConversationAccountChoiceAddress extends StatelessWidget {
  const ConversationAccountChoiceAddress({
    super.key,
    required this.account,
    this.onEdit,
  });

  final void Function(Future<void> Function(BuildContext))? onEdit;

  final ConversationAccountChoice account;

  @override
  Widget build(BuildContext context) {
    final open = onEdit;
    if (open != null && account.isAvailable) {
      return _EmailSender(
        address: account.address,
        builder: (name, edit, disabledReason) => Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            Row(
              children: [
                Flexible(
                  child: name == null
                      ? Text(account.address, softWrap: true)
                      : Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                if (edit != null)
                  AxiIconButton.ghost(
                    iconData: LucideIcons.pencil,
                    iconSize:
                        context.sizing.inputSuffixIconSize -
                        context.spacing.xxs,
                    buttonSize: context.sizing.inputSuffixButtonSize,
                    tapTargetSize: context.sizing.inputSuffixButtonSize,
                    color: context.colorScheme.mutedForeground,
                    disabledReason: disabledReason,
                    tooltip: context.l10n.editEmailSenderName,
                    semanticLabel:
                        '${context.l10n.editEmailSenderName}, ${account.address}',
                    onPressed: disabledReason == null ? () => open(edit) : null,
                  ),
              ],
            ),
            if (name != null)
              Text(account.address, style: context.textTheme.metadata),
          ],
        ),
      );
    }
    return Text(
      account.address,
      style: account.isAvailable
          ? null
          : context.textTheme.menuLabel.copyWith(
              color: context.colorScheme.mutedForeground,
            ),
      softWrap: true,
      overflow: TextOverflow.clip,
    );
  }
}

class ConversationAccountChoiceDetails extends StatelessWidget {
  const ConversationAccountChoiceDetails({
    super.key,
    required this.account,
    this.transport,
    this.current = false,
  });

  final ConversationAccountChoice account;
  final MessageTransport? transport;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final transportLabel = transport?.menuLabel(l10n);
    final detail = current
        ? [l10n.conversationAccountCurrent, ?transportLabel].join(' · ')
        : account.isAvailable
        ? transportLabel
        : null;
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      spacing: context.spacing.xxs,
      children: [
        if (detail != null) Text(detail, style: context.textTheme.metadata),
        if (account.unavailableReason case final reason?)
          Text(reason.resolve(l10n), style: context.textTheme.metadata),
      ],
    );
  }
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
    this.email = false,
  });

  final String address;
  final VoidCallback? onPressed;
  final ValueChanged<ConversationAccountPicker>? onSelectAccount;
  final bool singleLine;
  final bool email;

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
      padding: .zero,
      decoration: const ShadDecoration(),
      shadows: const [],
      preserveTextInputFocus: true,
      semanticsLabel: context.l10n.chatForwardedFromLabel,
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
      popover: (context) => withConversationAccountProviders(
        locate: locate,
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
                      ? context.l10n.chatForwardedFromLabel
                      : null,
                  hasInteractiveChild:
                      _transport == MessageTransport.email &&
                      account.isAvailable,
                  child: ConversationAccountChoiceAddress(
                    account: account,
                    onEdit: _transport == MessageTransport.email
                        ? (edit) {
                            _finish(null);
                            unawaited(edit(this.context));
                          }
                        : null,
                  ),
                  descriptionChild:
                      account.address == _selectedAccount ||
                          !account.isAvailable ||
                          _transport != null
                      ? ConversationAccountChoiceDetails(
                          account: account,
                          transport: _transport,
                          current: account.address == _selectedAccount,
                        )
                      : null,
                  leading: ConversationAccountChoiceAvatar(account: account),
                  selected: account.address == _selectedAccount,
                  trailing:
                      account.unavailableReason ==
                          ConversationAccountUnavailableReason.sendingDenied
                      ? Icon(
                          LucideIcons.lock,
                          color: context.colorScheme.mutedForeground,
                        )
                      : null,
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
      child: widget.email
          ? _EmailSender(
              address: widget.address,
              builder: (name, _, _) =>
                  _AccountDropdown(button: widget, name: name, picker: this),
            )
          : _AccountDropdown(button: widget, picker: this),
    );
  }
}

class _AccountDropdown extends StatelessWidget {
  const _AccountDropdown({
    required this.button,
    required this.picker,
    this.name,
  });
  final ConversationAccountButton button;
  final ConversationAccountPicker picker;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final full = name == null ? button.address : '$name <${button.address}>';
    return AxiButton.ghost(
      size: AxiButtonSize.toolbar,
      padding: .symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xs,
      ),
      onPressed: button.onSelectAccount == null
          ? button.onPressed
          : () => button.onSelectAccount!(picker),
      semanticLabel: context.l10n.chatComposerFromHint(full),
      tooltip: context.l10n.chatComposerFromHint(full),
      leading: AccountAxiAvatar(
        accountJid: button.address,
        size: context.sizing.iconButtonIconSize,
      ),
      trailing: Icon(
        LucideIcons.chevronDown,
        size: context.sizing.menuItemIconSize,
      ),
      child: name == null
          ? Text(
              button.address,
              style: context.textTheme.accountLabel,
              maxLines: button.singleLine ? 1 : null,
              overflow: button.singleLine
                  ? TextOverflow.ellipsis
                  : TextOverflow.clip,
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final width = TextPainter.computeWidth(
                  text: TextSpan(
                    text: full,
                    style: context.textTheme.accountLabel,
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                );
                return Text(
                  width <= constraints.maxWidth ? full : button.address,
                  style: context.textTheme.accountLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
              },
            ),
    );
  }
}
