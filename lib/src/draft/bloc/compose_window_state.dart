// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'compose_window_cubit.dart';

enum ComposeWindowView { minimized, normal, expanded }

@immutable
class ComposeDraftSeed extends Equatable {
  const ComposeDraftSeed({
    this.id,
    this.causalToken,
    this.jids = const [''],
    this.body = '',
    this.subject = '',
    this.quoteTarget,
    this.attachmentMetadataIds = const <String>[],
    this.forwardedBlocks = const <DraftForwardedBlock>[],
    this.forwardedSourceAttachmentMetadataIds = const <String>[],
    this.recipientTransportOverrides = const <String, MessageTransport>{},
    this.resolvedRecipients = const <ResolvedDraftRecipient>[],
    this.autosaveEnabled = false,
  });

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
        .map((recipient) {
          final chat = recipient.chat;
          if (chat != null) {
            return chat.chatId;
          }
          return recipient.recipient.displayAddress;
        })
        .toList(growable: false);
    return ComposeDraftSeed(
      id: draft.id,
      causalToken: causalToken,
      jids: jids,
      body: draft.body ?? '',
      subject: draft.subject ?? '',
      quoteTarget: draft.quoteTarget,
      attachmentMetadataIds: draft.attachmentMetadataIds,
      forwardedBlocks: draft.forwardedBlocks,
      resolvedRecipients: resolved.recipients,
      autosaveEnabled: draft.autosaveEnabled,
    );
  }

  final int? id;
  final DraftCausalToken? causalToken;
  final List<String> jids;
  final String body;
  final String subject;
  final DraftQuoteTarget? quoteTarget;
  final List<String> attachmentMetadataIds;
  final List<DraftForwardedBlock> forwardedBlocks;
  final List<String> forwardedSourceAttachmentMetadataIds;
  final Map<String, MessageTransport> recipientTransportOverrides;
  final List<ResolvedDraftRecipient> resolvedRecipients;
  final bool autosaveEnabled;

  @override
  List<Object?> get props => [
    id,
    causalToken,
    jids,
    body,
    subject,
    quoteTarget,
    attachmentMetadataIds,
    forwardedBlocks,
    forwardedSourceAttachmentMetadataIds,
    recipientTransportOverrides,
    resolvedRecipients,
    autosaveEnabled,
  ];
}

@immutable
class ComposeWindowState extends Equatable {
  const ComposeWindowState({
    this.windows = const [],
    this.reopeningWindowIds = const <int>{},
  });

  final List<ComposeWindowEntry> windows;
  final Set<int> reopeningWindowIds;

  Set<int> get reopeningDraftIds => {
    for (final entry in windows)
      if (reopeningWindowIds.contains(entry.id))
        if (entry.seed.id case final int draftId) draftId,
  };

  ComposeWindowState copyWith({
    List<ComposeWindowEntry>? windows,
    Set<int>? reopeningWindowIds,
  }) {
    return ComposeWindowState(
      windows: windows ?? this.windows,
      reopeningWindowIds: reopeningWindowIds ?? this.reopeningWindowIds,
    );
  }

  @override
  List<Object?> get props => [windows, reopeningWindowIds];
}

@immutable
class ComposeWindowEntry extends Equatable {
  const ComposeWindowEntry({
    required this.id,
    required this.view,
    required this.seed,
    required this.session,
    this.offset,
  });

  final int id;
  final ComposeWindowView view;
  final ComposeDraftSeed seed;
  final int session;
  final Offset? offset;

  bool get isMinimized => view == ComposeWindowView.minimized;

  bool get isExpanded => view == ComposeWindowView.expanded;

  ComposeWindowEntry copyWith({
    ComposeWindowView? view,
    ComposeDraftSeed? seed,
    int? session,
    Offset? offset,
  }) {
    return ComposeWindowEntry(
      id: id,
      view: view ?? this.view,
      seed: seed ?? this.seed,
      session: session ?? this.session,
      offset: offset ?? this.offset,
    );
  }

  @override
  List<Object?> get props => [id, view, seed, session, offset];
}
