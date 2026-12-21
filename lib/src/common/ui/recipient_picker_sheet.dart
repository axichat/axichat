// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_error_text.dart';
import 'package:axichat/src/common/ui/axi_sheet_scaffold.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/recipient_chips_bar.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

typedef RecipientPickerChatFilter = bool Function(Chat chat, String? selfJid);
typedef RecipientPickerAddressFilter =
    bool Function(String address, String? selfJid);
typedef RecipientPickerResolver =
    FutureOr<Contact?> Function(
      BuildContext context,
      Contact target,
      String? selfJid,
    );
typedef RecipientPickerSubmit =
    FutureOr<void> Function(
      BuildContext context,
      List<ComposerRecipient> recipients,
    );

class RecipientPickerSheet extends StatefulWidget {
  const RecipientPickerSheet({
    super.key,
    required this.title,
    required this.primaryLabel,
    required this.onClose,
    required this.onSubmit,
    this.primaryIconData,
    this.headerLabel,
    this.deliveryMode,
    this.dismissLabel,
    this.initialRecipients = const <ComposerRecipient>[],
    this.recipients,
    this.onRecipientsChanged,
    this.maxRecipients,
    this.loading = false,
    this.editingEnabled = true,
    this.allowOwnAddress = false,
    this.errorText,
    this.chatCandidates,
    this.suggestionScope = RecipientSuggestionScope.messaging,
    this.scopeSelector,
    this.databaseSuggestionAddresses,
    this.chatFilter,
    this.databaseSuggestionFilter,
    this.resolveRecipient,
    this.recipientKeyBuilder,
    this.recipientAddError,
    this.canSubmit,
  }) : assert(recipients == null || onRecipientsChanged != null);

  final Widget title;
  final String primaryLabel;
  final String? headerLabel;
  final RecipientDeliveryMode? deliveryMode;
  final String? dismissLabel;
  final IconData? primaryIconData;
  final VoidCallback onClose;
  final RecipientPickerSubmit onSubmit;
  final List<ComposerRecipient> initialRecipients;

  final List<ComposerRecipient>? recipients;
  final ValueChanged<List<ComposerRecipient>>? onRecipientsChanged;
  final int? maxRecipients;
  final bool loading;
  final bool editingEnabled;
  final bool allowOwnAddress;
  final String? errorText;
  final List<Chat>? chatCandidates;
  final RecipientSuggestionScope suggestionScope;
  final Widget? scopeSelector;
  final List<String>? databaseSuggestionAddresses;
  final RecipientPickerChatFilter? chatFilter;
  final RecipientPickerAddressFilter? databaseSuggestionFilter;
  final RecipientPickerResolver? resolveRecipient;
  final ComposerRecipientKey Function(Contact target)? recipientKeyBuilder;
  final String? Function(Contact target)? recipientAddError;
  final bool Function(List<ComposerRecipient> recipients)? canSubmit;

  @override
  State<RecipientPickerSheet> createState() => _RecipientPickerSheetState();
}

class _RecipientPickerSheetState extends State<RecipientPickerSheet> {
  late List<ComposerRecipient> _recipients;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocus = FocusNode(debugLabel: 'Recipient picker input');
  bool _showPendingInputError = false;
  final Object _recipientTextInputTapRegionGroup = Object();

  @override
  void initState() {
    super.initState();
    _recipients = widget.recipients ?? widget.initialRecipients;
    _inputController.addListener(_handleInputChanged);
  }

  @override
  void didUpdateWidget(RecipientPickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recipients case final recipients?) _recipients = recipients;
  }

  @override
  void dispose() {
    _inputController
      ..removeListener(_handleInputChanged)
      ..dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _handleInputChanged() {
    if (_showPendingInputError && _inputController.text.trim().isEmpty) {
      setState(() => _showPendingInputError = false);
    }
  }

  Future<void> _submit() async {
    if (widget.loading) return;
    if (_inputController.text.trim().isNotEmpty) {
      setState(() => _showPendingInputError = true);
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(_inputFocus);
      return;
    }
    if (_recipients.isEmpty || !(widget.canSubmit?.call(_recipients) ?? true)) {
      return;
    }
    await widget.onSubmit(
      context,
      List<ComposerRecipient>.unmodifiable(_recipients),
    );
  }

  void _updateRecipients(List<ComposerRecipient> recipients) {
    setState(() => _recipients = recipients);
    widget.onRecipientsChanged?.call(
      List<ComposerRecipient>.unmodifiable(recipients),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final rosterItems =
        context.watch<RosterCubit>().state.items ??
        (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final chatsState = context.watch<ChatsCubit>().state;
    final selfJid = context.watch<ChatsCubit>().selfJid;
    final chatCandidates =
        widget.chatCandidates ?? chatsState.items ?? const <Chat>[];
    final availableChats = widget.chatFilter == null
        ? chatCandidates
        : chatCandidates
              .where((chat) => widget.chatFilter!(chat, selfJid))
              .toList(growable: false);
    final databaseSuggestionAddresses =
        widget.databaseSuggestionAddresses ??
        chatsState.recipientAddressSuggestions;
    final suggestions = widget.databaseSuggestionFilter == null
        ? databaseSuggestionAddresses
        : databaseSuggestionAddresses
              .where((address) {
                return widget.databaseSuggestionFilter!(address, selfJid);
              })
              .toList(growable: false);
    final profile = context.watch<ProfileCubit>().state;
    final profileJid = profile.jid.trim();
    final selfIdentity = SelfAvatar(
      jid: profileJid.isEmpty ? null : profileJid,
      avatar: Avatar.tryParse(path: profile.avatarPath, hash: null),
      hydrating: profile.avatarHydrating,
    );
    final submitEnabled =
        !widget.loading &&
        _recipients.isNotEmpty &&
        (widget.canSubmit?.call(_recipients) ?? true);
    final primaryIconData = widget.primaryIconData;

    return AxiSheetScaffold.sections(
      header: AxiSheetHeader(
        title: widget.title,
        onClose: widget.loading ? null : widget.onClose,
      ),
      footer: AxiSheetActions(
        children: [
          AxiButton.secondary(
            onPressed: widget.loading
                ? null
                : () => closeSheetWithKeyboardDismiss(context, widget.onClose),
            child: Text(widget.dismissLabel ?? l10n.commonCancel),
          ),
          SizedBox(width: spacing.s),
          AxiButton.primary(
            loading: widget.loading,
            onPressed: submitEnabled ? _submit : null,
            leading: primaryIconData == null
                ? null
                : Icon(
                    primaryIconData,
                    size: context.sizing.iconButtonIconSize,
                  ),
            child: Text(widget.primaryLabel),
          ),
        ],
      ),
      sections: [
        AxiSheetSection.edge(
          child: AbsorbPointer(
            absorbing: widget.loading,
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              children: [
                RecipientChipsBar(
                  presentation: RecipientChipsBarPresentation.form,
                  suggestionScope: widget.suggestionScope,
                  headerLabel: widget.headerLabel,
                  deliveryMode: widget.deliveryMode,
                  autofocus: false,
                  inputController: _inputController,
                  inputFocusNode: _inputFocus,
                  inputError: _showPendingInputError
                      ? l10n.composerPendingRecipientRequired
                      : null,
                  editingEnabled: !widget.loading && widget.editingEnabled,
                  allowNewXmppAddresses: true,
                  maxRecipients: widget.maxRecipients,
                  recipients: _recipients,
                  availableChats: availableChats,
                  rosterItems: rosterItems,
                  databaseSuggestionAddresses: suggestions,
                  selfJid: widget.allowOwnAddress ? null : selfJid,
                  selfIdentity: selfIdentity,
                  latestStatuses: const {},
                  onRecipientAdded: _handleRecipientAdded,
                  onRecipientRemoved: _removeRecipient,
                  collapsedByDefault: false,
                  horizontalPadding: spacing.s,
                  tapRegionGroup: _recipientTextInputTapRegionGroup,
                  recipientAddError: widget.recipientAddError,
                ),
                ?widget.scopeSelector,
                if (widget.errorText != null) ...[
                  SizedBox(height: spacing.s),
                  Padding(
                    padding: .symmetric(horizontal: spacing.m),
                    child: Semantics(
                      liveRegion: true,
                      child: AxiErrorText(widget.errorText!),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<bool> _handleRecipientAdded(String address) async {
    final target = Contact.address(address: address);
    if (widget.loading || !widget.editingEnabled) return false;
    Contact? resolved = target;
    final resolveRecipient = widget.resolveRecipient;
    if (resolveRecipient != null) {
      resolved = await resolveRecipient(
        context,
        target,
        context.read<ChatsCubit>().selfJid,
      );
    }
    if (!mounted ||
        widget.loading ||
        !widget.editingEnabled ||
        resolved == null) {
      return false;
    }
    final recipientTarget = resolved;
    final candidate = ComposerRecipient(
      target: recipientTarget,
      recipientKey: widget.recipientKeyBuilder?.call(recipientTarget),
    );
    final maxRecipients = widget.maxRecipients;
    if (maxRecipients == 1) {
      _updateRecipients(<ComposerRecipient>[candidate]);
      return true;
    }
    final existingIndex = _recipients.indexWhere(
      (recipient) => recipient.key == candidate.key,
    );
    if (existingIndex >= 0) {
      final recipients = List<ComposerRecipient>.of(_recipients);
      recipients[existingIndex] = recipients[existingIndex].copyWith(
        target: recipientTarget,
        included: true,
      );
      _updateRecipients(recipients);
      return true;
    }
    if (maxRecipients != null && _recipients.length >= maxRecipients) {
      _updateRecipients(<ComposerRecipient>[
        ..._recipients.skip(_recipients.length - maxRecipients + 1),
        candidate,
      ]);
      return true;
    }
    _updateRecipients(<ComposerRecipient>[..._recipients, candidate]);
    return true;
  }

  void _removeRecipient(String key) {
    if (widget.loading) return;
    _updateRecipients(
      _recipients
          .where((recipient) => recipient.key != key)
          .toList(growable: false),
    );
  }
}
