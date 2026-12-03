// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'compose_window_cubit.dart';

enum ComposeWindowView { minimized, normal, expanded }

@immutable
class ComposeDraftSeed extends Equatable {
  const ComposeDraftSeed({
    this.id,
    this.causalToken,
    this.modifiedAt,
    this.jids = const [''],
    this.body = '',
    this.subject = '',
    this.quoteTarget,
    this.attachmentMetadataIds = const <String>[],
    this.forwardedBlocks = const <DraftForwardedBlock>[],
    this.forwardedSourceAttachmentMetadataIds = const <String>[],
    this.resolvedRecipients = const <ResolvedDraftRecipient>[],
    bool? autosaveEnabled,
    this.mayHaveBeenSent = false,
  }) : autosaveEnabled = autosaveEnabled ?? (id == null);

  factory ComposeDraftSeed.fromResolvedDraft(
    ResolvedDraft resolved, {
    required DraftCausalToken? causalToken,
  }) {
    final draft = resolved.draft;
    if (draft.calendarTaskIcsMessage != null) {
      throw StateError(
        'A legacy calendar draft must be prepared before composition.',
      );
    }
    final jids = resolved.recipients
        .map((recipient) => recipient.recipient.displayAddress)
        .toList(growable: false);
    return ComposeDraftSeed(
      id: draft.id,
      causalToken: causalToken,
      modifiedAt: draft.draftUpdatedAt,
      jids: jids,
      body: draft.body ?? '',
      subject: draft.subject ?? '',
      quoteTarget: draft.quoteTarget,
      attachmentMetadataIds: draft.attachmentMetadataIds,
      forwardedBlocks: draft.forwardedBlocks,
      resolvedRecipients: resolved.recipients,
      autosaveEnabled: draft.autosaveEnabled,
      mayHaveBeenSent: draft.mayHaveBeenSent,
    );
  }

  final int? id;
  final DraftCausalToken? causalToken;
  final DateTime? modifiedAt;
  final List<String> jids;
  final String body;
  final String subject;
  final DraftQuoteTarget? quoteTarget;
  final List<String> attachmentMetadataIds;
  final List<DraftForwardedBlock> forwardedBlocks;
  final List<String> forwardedSourceAttachmentMetadataIds;
  final List<ResolvedDraftRecipient> resolvedRecipients;
  final bool autosaveEnabled;
  final bool mayHaveBeenSent;

  bool matchesReplyRecipients(Chat chat, List<ComposerRecipient> visible) {
    final source = quoteTarget?.snapshot;
    if (source == null ||
        !source.isFromChat(chat) ||
        visible.isEmpty ||
        visible.length != resolvedRecipients.length) {
      return false;
    }
    final destinations = {
      for (final item in resolvedRecipients)
        if (item.isAvailable)
          (
            item.recipient.transport,
            normalizedAddressValue(item.recipient.address),
          ),
    };
    if (destinations.length != visible.length) return false;
    for (final chip in visible) {
      final address = chip.target.composeAddress;
      if ((chip.target.chat != null &&
              !sameNormalizedAddressValue(
                chip.target.chat!.accountJid,
                chat.accountJid,
              )) ||
          !chip.included ||
          !chip.available ||
          address == null ||
          !destinations.remove((
            chip.target.configuredTransport,
            normalizedAddressValue(address),
          ))) {
        return false;
      }
    }
    return destinations.isEmpty;
  }

  @override
  List<Object?> get props => [
    id,
    causalToken,
    modifiedAt,
    jids,
    body,
    subject,
    quoteTarget,
    attachmentMetadataIds,
    forwardedBlocks,
    forwardedSourceAttachmentMetadataIds,
    resolvedRecipients,
    autosaveEnabled,
    mayHaveBeenSent,
  ];
}

@immutable
class ComposeWindowState extends Equatable {
  const ComposeWindowState({this.windows = const []});

  final List<ComposeWindowEntry> windows;

  @override
  List<Object?> get props => [windows];
}

@immutable
class ComposeWindowEntry extends Equatable {
  const ComposeWindowEntry({
    required this.id,
    required this.view,
    required this.seed,
    required this.draftId,
    required this.session,
    this.offset,
    this.lastSavedAt,
  });

  final int id;
  final ComposeWindowView view;
  final ComposeDraftSeed seed;
  final int? draftId;
  final int session;
  final Offset? offset;
  final DateTime? lastSavedAt;

  DateTime? get modifiedAt => lastSavedAt ?? seed.modifiedAt;

  bool get isMinimized => view == ComposeWindowView.minimized;

  bool get isExpanded => view == ComposeWindowView.expanded;

  ComposeWindowEntry copyWith({
    ComposeWindowView? view,
    ComposeDraftSeed? seed,
    int? draftId,
    int? session,
    Offset? offset,
    DateTime? lastSavedAt,
  }) {
    return ComposeWindowEntry(
      id: id,
      view: view ?? this.view,
      seed: seed ?? this.seed,
      draftId: switch (draftId) {
        final int updatedId => updatedId,
        null => this.draftId,
      },
      session: session ?? this.session,
      offset: offset ?? this.offset,
      lastSavedAt: seed == null ? lastSavedAt ?? this.lastSavedAt : null,
    );
  }

  @override
  List<Object?> get props => [
    id,
    view,
    seed,
    draftId,
    session,
    offset,
    lastSavedAt,
  ];
}
