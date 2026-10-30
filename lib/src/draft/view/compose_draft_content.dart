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
  DraftQuoteTarget? _quoteTarget;

  @override
  void initState() {
    super.initState();
    _quoteTarget = widget.seed.quoteTarget;
    unawaited(_loadLegacyQuote());
  }

  @override
  void didUpdateWidget(covariant _ComposeDraftFormContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seed.id == widget.seed.id &&
        oldWidget.seed.quoteTarget == widget.seed.quoteTarget) {
      return;
    }
    _quoteTarget = widget.seed.quoteTarget;
    unawaited(_loadLegacyQuote());
  }

  Future<void> _loadLegacyQuote() async {
    final target = _quoteTarget;
    if (target == null || target.snapshot != null) return;
    final draftId = widget.seed.id;
    final sourceChatId = widget.seed.resolvedRecipients.length == 1
        ? widget.seed.resolvedRecipients.single.chat?.chatId
        : null;
    if (target.emailMessageId == null && sourceChatId == null) return;
    final loaded = await context.read<DraftCubit>().loadDraftQuoteTarget(
      target,
      chatId: target.emailMessageId == null ? sourceChatId : null,
    );
    if (!mounted ||
        widget.seed.id != draftId ||
        _quoteTarget != target ||
        loaded == null) {
      return;
    }
    setState(() {
      _quoteTarget = loaded;
    });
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
    final quoteTarget = widget.showQuoteBanner ? _quoteTarget : null;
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
      quoteTarget: _quoteTarget,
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
              snapshot: quoteTarget.snapshot,
              onClear: _handleQuoteCleared,
            ),
      onClosed: widget.onClosed,
      onDiscarded: widget.onDiscarded,
      onDraftSaved: widget.onDraftSaved,
      minimumContentHeight: widget.minimumContentHeight,
    );
  }

  void _handleQuoteCleared() {
    setState(() {
      _quoteTarget = null;
    });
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
    required this.snapshot,
    required this.onClear,
  });

  final bool enabled;
  final DraftQuoteSnapshot? snapshot;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final senderJid = snapshot?.senderJid.trim();
    final isSelf =
        snapshot != null &&
        sameBareAddress(senderJid, snapshot!.sourceAccountJid);
    final senderLabel = senderJid == null || senderJid.isEmpty
        ? null
        : isSelf
        ? context.l10n.chatSenderYou
        : displaySafeAddress(senderJid);
    return ComposerQuoteBanner(
      enabled: enabled,
      senderLabel: senderLabel,
      previewText: _previewText(context),
      isSelf: isSelf,
      onClear: onClear,
    );
  }

  String _previewText(BuildContext context) {
    final message = snapshot;
    if (message == null) {
      return context.l10n.chatQuotedNoContent;
    }
    final body = message.body.trim();
    if (body.isNotEmpty) {
      return body;
    }
    final subject = message.subject?.trim();
    if (subject != null && subject.isNotEmpty) {
      return subject;
    }
    return context.l10n.chatQuotedNoContent;
  }
}
