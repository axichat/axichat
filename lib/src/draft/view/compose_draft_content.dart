// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ComposeDraftContent extends StatefulWidget {
  const ComposeDraftContent({
    super.key,
    required this.seed,
    this.draftFormKey,
    this.recipientCountAdjustment = 0,
    this.subjectTrailing,
    this.onClosed,
    this.onDiscarded,
    this.onDraftSaved,
    this.onWindowTitleChanged,
    this.minimumContentHeight,
  });

  final ComposeDraftSeed seed;
  final GlobalKey<DraftFormState>? draftFormKey;
  final int recipientCountAdjustment;
  final Widget? subjectTrailing;
  final VoidCallback? onClosed;
  final VoidCallback? onDiscarded;
  final FutureOr<void> Function(Draft)? onDraftSaved;
  final ValueChanged<String>? onWindowTitleChanged;
  final double? minimumContentHeight;

  @override
  State<ComposeDraftContent> createState() => _ComposeDraftContentState();
}

class _ComposeDraftContentState extends State<ComposeDraftContent> {
  DraftQuoteTarget? _quoteTarget;
  StreamSubscription<DraftQuoteTarget>? _quoteSubscription;

  @override
  void initState() {
    super.initState();
    _quoteTarget = widget.seed.quoteTarget;
    _watchQuote();
  }

  void _watchQuote() {
    final target = _quoteTarget;
    if (target == null || target.snapshot?.retracted == true) return;
    final sourceChatId = widget.seed.resolvedRecipients.length == 1
        ? widget.seed.resolvedRecipients.single.chat?.chatId
        : null;
    if (target.snapshot == null &&
        target.emailMessageId == null &&
        sourceChatId == null) {
      return;
    }
    _quoteSubscription = context
        .read<DraftCubit>()
        .watchDraftQuoteTarget(
          target,
          chatId: target.snapshot == null && target.emailMessageId == null
              ? sourceChatId
              : null,
        )
        .listen((loaded) {
          if (_quoteTarget != null && loaded != _quoteTarget) {
            setState(() => _quoteTarget = loaded);
          }
        });
  }

  @override
  void dispose() {
    unawaited(_quoteSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = context.watch<SettingsCubit>().state;
    final profileState = context.watch<ProfileCubit>().state;
    final profileJid = profileState.jid.trim();
    final String? myJid = profileJid.isEmpty ? null : profileJid;
    final suggestionAddresses = <String>{if (myJid?.isNotEmpty == true) myJid!};
    final suggestionDomains = <String>{
      EndpointConfig.defaultDomain,
      ...suggestionAddresses.map(_domainFromAddress).whereType<String>(),
    };
    final quoteTarget = _quoteTarget;
    final initial = widget.seed.resolvedRecipients.isEmpty
        ? (
            recipients: _initialRecipients(
              jids: widget.seed.jids,
              shareSignatureEnabled: settingsState.shareTokenSignatureEnabled,
            ),
            draftRecipients: const <ComposerRecipientKey, DraftRecipientData>{},
          )
        : _initialResolvedRecipients(
            recipients: widget.seed.resolvedRecipients,
            shareSignatureEnabled: settingsState.shareTokenSignatureEnabled,
          );
    return DraftForm(
      key: widget.draftFormKey,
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
      mayHaveBeenSent: widget.seed.mayHaveBeenSent,
      suggestionAddresses: suggestionAddresses,
      suggestionDomains: suggestionDomains,
      recipientCountAdjustment: widget.recipientCountAdjustment,
      subjectTrailing: widget.subjectTrailing,
      banner: quoteTarget == null
          ? null
          : _DraftQuoteBanner(
              target: quoteTarget,
              onClear: _handleQuoteCleared,
            ),
      onClosed: widget.onClosed,
      onDiscarded: widget.onDiscarded,
      onDraftSaved: widget.onDraftSaved,
      onWindowTitleChanged: widget.onWindowTitleChanged,
      minimumContentHeight: widget.minimumContentHeight,
    );
  }

  void _handleQuoteCleared() {
    unawaited(_quoteSubscription?.cancel());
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
  required bool shareSignatureEnabled,
}) => [
  for (final address in jids)
    if (address.trim().isNotEmpty && !isAxiImServerAnnouncementJid(address))
      ComposerRecipient(
        target: Contact.address(
          address: address,
          shareSignatureEnabled: shareSignatureEnabled,
        ),
      ),
];

String? _domainFromAddress(String? value) {
  final domain = addressDomainPart(value)?.toLowerCase();
  if (domain == null || domain.isEmpty) {
    return null;
  }
  return domain;
}

class _DraftQuoteBanner extends StatelessWidget {
  const _DraftQuoteBanner({required this.target, required this.onClear});

  final DraftQuoteTarget target;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final snapshot = target.snapshot;
    final senderJid = snapshot?.senderJid.trim();
    final isSelf =
        snapshot != null &&
        (target.emailMessageId != null
            ? sameNormalizedAddressValue(senderJid, snapshot.sourceAccountJid)
            : sameBareAddress(senderJid, snapshot.sourceAccountJid));
    final senderLabel = senderJid == null || senderJid.isEmpty
        ? null
        : isSelf
        ? context.l10n.chatSenderYou
        : target.emailMessageId != null
        ? sanitizeUnicodeControls(senderJid).value
        : displaySafeAddress(
            senderJid,
            includeResource: target.mucStanzaId != null,
          );
    return ComposerQuoteBanner(
      senderLabel: senderLabel,
      previewText: _previewText(context),
      isSelf: isSelf,
      onClear: onClear,
    );
  }

  String _previewText(BuildContext context) {
    final message = target.snapshot;
    if (message == null) {
      return context.l10n.chatQuotedNoContent;
    }
    if (message.retracted) return context.l10n.chatMessageRetracted;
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
