// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ComposeDraftContent extends StatelessWidget {
  const ComposeDraftContent({
    super.key,
    required this.seed,
    this.reopening = false,
    this.onReopened,
    this.draftFormKey,
    this.recipientCountAdjustment = 0,
    this.subjectTrailing,
    this.onClosed,
    this.onDiscarded,
    this.onDraftSaved,
    this.minimumContentHeight,
  });

  final ComposeDraftSeed seed;
  final bool reopening;
  final ValueChanged<ResolvedDraft?>? onReopened;
  final GlobalKey<DraftFormState>? draftFormKey;
  final int recipientCountAdjustment;
  final Widget? subjectTrailing;
  final VoidCallback? onClosed;
  final VoidCallback? onDiscarded;
  final FutureOr<void> Function(Draft)? onDraftSaved;
  final double? minimumContentHeight;

  @override
  Widget build(BuildContext context) {
    return _ComposeDraftFormContent(
      seed: seed,
      reopening: reopening,
      onReopened: onReopened,
      draftFormKey: draftFormKey,
      recipientCountAdjustment: recipientCountAdjustment,
      subjectTrailing: subjectTrailing,
      onClosed: onClosed,
      onDiscarded: onDiscarded,
      onDraftSaved: onDraftSaved,
      minimumContentHeight: minimumContentHeight,
      showQuoteBanner: true,
    );
  }
}

class _ComposeDraftFormContent extends StatefulWidget {
  const _ComposeDraftFormContent({
    required this.seed,
    required this.reopening,
    required this.onReopened,
    required this.showQuoteBanner,
    this.draftFormKey,
    this.recipientCountAdjustment = 0,
    this.subjectTrailing,
    this.onClosed,
    this.onDiscarded,
    this.onDraftSaved,
    this.minimumContentHeight,
  });

  final ComposeDraftSeed seed;
  final bool reopening;
  final ValueChanged<ResolvedDraft?>? onReopened;
  final bool showQuoteBanner;
  final GlobalKey<DraftFormState>? draftFormKey;
  final int recipientCountAdjustment;
  final Widget? subjectTrailing;
  final VoidCallback? onClosed;
  final VoidCallback? onDiscarded;
  final FutureOr<void> Function(Draft)? onDraftSaved;
  final double? minimumContentHeight;

  @override
  State<_ComposeDraftFormContent> createState() =>
      _ComposeDraftFormContentState();
}

class _ComposeDraftFormContentState extends State<_ComposeDraftFormContent> {
  bool _quoteDismissed = false;
  late List<String> _recipientKeys;
  String? _selectedQuoteChatId;
  DraftQuoteTarget? _quotedMessageLookupTarget;
  String? _quotedMessageLookupChatId;
  Message? _quotedMessage;

  @override
  void initState() {
    super.initState();
    _recipientKeys = _seedRecipientKeys(widget.seed);
    _selectedQuoteChatId = _seedQuoteLookupChatId(widget.seed);
    _quotedMessageLookupTarget = _effectiveQuoteTarget;
    _quotedMessageLookupChatId = _selectedQuoteChatId;
    final lookupId = _quotedMessageLookupTarget;
    final lookupChatId = _quotedMessageLookupChatId;
    if (lookupId != null &&
        (lookupId.emailMessageId != null ||
            (lookupChatId != null && lookupChatId.isNotEmpty))) {
      unawaited(_loadQuotedMessage(target: lookupId, chatId: lookupChatId));
    }
  }

  @override
  void didUpdateWidget(covariant _ComposeDraftFormContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seed.id == widget.seed.id &&
        oldWidget.seed.quoteTarget == widget.seed.quoteTarget &&
        listEquals(oldWidget.seed.jids, widget.seed.jids) &&
        mapEquals(
          oldWidget.seed.recipientTransportOverrides,
          widget.seed.recipientTransportOverrides,
        ) &&
        listEquals(
          oldWidget.seed.resolvedRecipients,
          widget.seed.resolvedRecipients,
        )) {
      return;
    }
    _quoteDismissed = false;
    _recipientKeys = _seedRecipientKeys(widget.seed);
    _selectedQuoteChatId = _seedQuoteLookupChatId(widget.seed);
    _quotedMessageLookupTarget = null;
    _quotedMessageLookupChatId = null;
    _quotedMessage = null;
    _syncQuotedMessagePreview();
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = context.watch<SettingsCubit>().state;
    final profileState = context.watch<ProfileCubit>().state;
    final chatsState = context.watch<ChatsCubit>().state;
    final profileJid = profileState.jid.trim();
    final String? myJid = profileJid.isEmpty ? null : profileJid;
    final suggestionAddresses = <String>{if (myJid?.isNotEmpty == true) myJid!};
    final suggestionDomains = <String>{
      EndpointConfig.defaultDomain,
      ...suggestionAddresses.map(_domainFromAddress).whereType<String>(),
    };
    final quoteTarget = widget.showQuoteBanner ? _effectiveQuoteTarget : null;
    final initial = widget.seed.resolvedRecipients.isEmpty
        ? (
            recipients: _initialRecipients(
              jids: widget.seed.jids,
              chats: chatsState.items ?? const <Chat>[],
              shareSignatureEnabled: settingsState.shareTokenSignatureEnabled,
              recipientTransportOverrides:
                  widget.seed.recipientTransportOverrides,
            ),
            draftRecipients: const <ComposerRecipientKey, DraftRecipientData>{},
          )
        : _initialResolvedRecipients(
            recipients: widget.seed.resolvedRecipients,
            shareSignatureEnabled: settingsState.shareTokenSignatureEnabled,
          );
    return DraftForm(
      key: widget.draftFormKey,
      reopening: widget.reopening,
      onReopened: widget.onReopened,
      id: widget.seed.id,
      causalToken: widget.seed.causalToken,
      initialRecipients: initial.recipients,
      initialDraftRecipients: initial.draftRecipients,
      body: widget.seed.body,
      subject: widget.seed.subject,
      quoteTarget: _effectiveQuoteTarget,
      attachmentMetadataIds: widget.seed.attachmentMetadataIds,
      forwardedBlocks: widget.seed.forwardedBlocks,
      forwardedSourceAttachmentMetadataIds:
          widget.seed.forwardedSourceAttachmentMetadataIds,
      autosaveEnabled: widget.seed.autosaveEnabled,
      suggestionAddresses: suggestionAddresses,
      suggestionDomains: suggestionDomains,
      recipientCountAdjustment: widget.recipientCountAdjustment,
      subjectTrailing: widget.subjectTrailing,
      banner: quoteTarget == null
          ? null
          : _DraftQuoteBanner(
              enabled: !widget.reopening,
              quotedMessage: _quotedMessage,
              selfJid: myJid,
              onClear: _handleQuoteCleared,
            ),
      onRecipientSelectionChanged: _handleRecipientSelectionChanged,
      onClosed: widget.onClosed,
      onDiscarded: widget.onDiscarded,
      onDraftSaved: widget.onDraftSaved,
      minimumContentHeight: widget.minimumContentHeight,
    );
  }

  void _handleQuoteCleared() {
    setState(() {
      _quoteDismissed = true;
      _quotedMessageLookupTarget = null;
      _quotedMessageLookupChatId = null;
      _quotedMessage = null;
    });
  }

  void _handleRecipientSelectionChanged(
    ({String? chatId, List<String> recipientKeys}) selection,
  ) {
    final recipientKeys = _normalizeRecipientKeys(selection.recipientKeys);
    if (listEquals(recipientKeys, _recipientKeys) &&
        selection.chatId == _selectedQuoteChatId) {
      return;
    }
    setState(() {
      _recipientKeys = recipientKeys;
      _selectedQuoteChatId = selection.chatId;
    });
    _syncQuotedMessagePreview();
  }

  void _syncQuotedMessagePreview() {
    final lookupId = _effectiveQuoteTarget;
    final lookupChatId = _selectedQuoteChatId;
    if (_quotedMessageLookupTarget == lookupId &&
        _quotedMessageLookupChatId == lookupChatId) {
      return;
    }
    setState(() {
      _quotedMessageLookupTarget = lookupId;
      _quotedMessageLookupChatId = lookupChatId;
      _quotedMessage = null;
    });
    if (lookupId == null ||
        (lookupId.emailMessageId == null &&
            (lookupChatId == null || lookupChatId.isEmpty))) {
      return;
    }
    unawaited(_loadQuotedMessage(target: lookupId, chatId: lookupChatId));
  }

  Future<void> _loadQuotedMessage({
    required DraftQuoteTarget target,
    required String? chatId,
  }) async {
    final message = await context
        .read<DraftCubit>()
        .loadMessageByDraftQuoteTarget(
          target,
          chatId: target.emailMessageId == null ? chatId : null,
        );
    if (!mounted ||
        _quotedMessageLookupTarget != target ||
        _quotedMessageLookupChatId != chatId) {
      return;
    }
    setState(() {
      _quotedMessage = message;
    });
  }

  DraftQuoteTarget? get _effectiveQuoteTarget {
    if (_quoteDismissed) {
      return null;
    }
    final quoteTarget = widget.seed.quoteTarget;
    if (quoteTarget == null) {
      return null;
    }
    final initialRecipients = _seedRecipientKeys(widget.seed).toSet();
    final currentRecipients = _recipientKeys.toSet();
    if (initialRecipients.length != currentRecipients.length) {
      return null;
    }
    if (!initialRecipients.containsAll(currentRecipients)) {
      return null;
    }
    return quoteTarget;
  }

  static List<String> _normalizeRecipientKeys(Iterable<String> values) {
    return values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  static List<String> _seedRecipientKeys(ComposeDraftSeed seed) {
    if (seed.resolvedRecipients.isNotEmpty) {
      return _normalizeRecipientKeys(
        seed.resolvedRecipients.map(
          (resolved) => resolved.composerRecipientKey.value,
        ),
      );
    }
    return _normalizeRecipientKeys(seed.jids);
  }

  static String? _seedQuoteLookupChatId(ComposeDraftSeed seed) {
    if (seed.resolvedRecipients.length != 1) {
      return null;
    }
    final chatId = seed.resolvedRecipients.single.chat?.chatId.trim();
    if (chatId == null || chatId.isEmpty) {
      return null;
    }
    return chatId;
  }
}

({
  List<ComposerRecipient> recipients,
  Map<ComposerRecipientKey, DraftRecipientData> draftRecipients,
})
_initialResolvedRecipients({
  required Iterable<ResolvedDraftRecipient> recipients,
  required bool shareSignatureEnabled,
}) => recipients.toComposerRecipientSnapshot(
  shareSignatureEnabled: shareSignatureEnabled,
);

List<ComposerRecipient> _initialRecipients({
  required Iterable<String> jids,
  required List<Chat> chats,
  required bool shareSignatureEnabled,
  required Map<String, MessageTransport> recipientTransportOverrides,
}) {
  final recipients = <ComposerRecipient>[];
  for (final value in jids) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) continue;
    if (isAxiImServerAnnouncementJid(trimmed)) continue;
    final transportOverride =
        recipientTransportOverrides[contactDirectoryAddressKey(trimmed)];
    Chat? match;
    for (final chat in chats) {
      if (chat.chatId == trimmed) {
        match = chat;
        break;
      }
    }
    if (transportOverride != null &&
        transportOverride != match?.defaultTransport) {
      recipients.add(
        ComposerRecipient(
          target: Contact.address(
            address: trimmed,
            displayName: match?.displayName,
            shareSignatureEnabled: shareSignatureEnabled,
            transport: transportOverride,
          ),
        ),
      );
      continue;
    }
    if (match != null) {
      recipients.add(
        ComposerRecipient(
          target: Contact.chat(
            chat: match,
            shareSignatureEnabled:
                match.shareSignatureEnabled ?? shareSignatureEnabled,
          ),
        ),
      );
    } else {
      recipients.add(
        ComposerRecipient(
          target: Contact.address(
            address: trimmed,
            shareSignatureEnabled: shareSignatureEnabled,
          ),
        ),
      );
    }
  }
  return recipients;
}

String? _domainFromAddress(String? value) {
  final domain = addressDomainPart(value)?.toLowerCase();
  if (domain == null || domain.isEmpty) {
    return null;
  }
  return domain;
}

class _DraftQuoteBanner extends StatelessWidget {
  const _DraftQuoteBanner({
    required this.enabled,
    required this.quotedMessage,
    required this.selfJid,
    required this.onClear,
  });

  final bool enabled;
  final Message? quotedMessage;
  final String? selfJid;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final senderJid = quotedMessage?.senderJid.trim();
    final normalizedSelfJid = selfJid?.normalizedJidKey;
    final senderLabel = senderJid == null || senderJid.isEmpty
        ? null
        : senderJid.normalizedJidKey == normalizedSelfJid
        ? context.l10n.chatSenderYou
        : displaySafeAddress(senderJid);
    return ComposerQuoteBanner(
      enabled: enabled,
      senderLabel: senderLabel,
      previewText: _previewText(context),
      isSelf: senderJid?.normalizedJidKey == normalizedSelfJid,
      onClear: onClear,
    );
  }

  String _previewText(BuildContext context) {
    final message = quotedMessage;
    if (message == null) {
      return context.l10n.chatQuotedNoContent;
    }
    final body = message.body?.trim();
    if (body != null && body.isNotEmpty) {
      return body;
    }
    final subject = message.subject?.trim();
    if (subject != null && subject.isNotEmpty) {
      return subject;
    }
    return context.l10n.chatQuotedNoContent;
  }
}
