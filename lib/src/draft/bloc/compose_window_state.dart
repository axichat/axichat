// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'compose_window_cubit.dart';

enum ComposeWindowView { minimized, normal, expanded }

@immutable
class ComposeDraftSeed extends Equatable {
  const ComposeDraftSeed({
    this.id,
    this.jids = const [''],
    this.body = '',
    this.subject = '',
    this.quoteTarget,
    this.attachmentMetadataIds = const <String>[],
    this.calendarTaskIcsMessage,
    this.forwardedBlocks = const <DraftForwardedBlock>[],
    this.forwardedSourceAttachmentMetadataIds = const <String>[],
    this.recipientTransportOverrides = const <String, MessageTransport>{},
    this.autosaveEnabled = false,
  });

  factory ComposeDraftSeed.fromDraft(Draft draft) {
    final recipientTransportOverrides = <String, MessageTransport>{};
    for (final recipient in draft.recipients.resolvedStoredRecipients()) {
      final transport = recipient.transport;
      final key = contactDirectoryAddressKey(recipient.jid);
      if (transport != null && key.isNotEmpty) {
        recipientTransportOverrides[key] = transport;
      }
    }
    return ComposeDraftSeed(
      id: draft.id,
      jids: draft.jids,
      body: draft.body ?? '',
      subject: draft.subject ?? '',
      quoteTarget: draft.quoteTarget,
      attachmentMetadataIds: draft.attachmentMetadataIds,
      calendarTaskIcsMessage: draft.calendarTaskIcsMessage,
      forwardedBlocks: draft.forwardedBlocks,
      recipientTransportOverrides: Map.unmodifiable(
        recipientTransportOverrides,
      ),
      autosaveEnabled: draft.autosaveEnabled,
    );
  }

  final int? id;
  final List<String> jids;
  final String body;
  final String subject;
  final DraftQuoteTarget? quoteTarget;
  final List<String> attachmentMetadataIds;
  final CalendarTaskIcsMessage? calendarTaskIcsMessage;
  final List<DraftForwardedBlock> forwardedBlocks;
  final List<String> forwardedSourceAttachmentMetadataIds;
  final Map<String, MessageTransport> recipientTransportOverrides;
  final bool autosaveEnabled;

  ComposeDraftSeed copyWith({
    int? id,
    List<String>? jids,
    String? body,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<String>? attachmentMetadataIds,
    CalendarTaskIcsMessage? calendarTaskIcsMessage,
    List<DraftForwardedBlock>? forwardedBlocks,
    List<String>? forwardedSourceAttachmentMetadataIds,
    Map<String, MessageTransport>? recipientTransportOverrides,
    bool? autosaveEnabled,
  }) {
    return ComposeDraftSeed(
      id: id ?? this.id,
      jids: jids ?? this.jids,
      body: body ?? this.body,
      subject: subject ?? this.subject,
      quoteTarget: quoteTarget ?? this.quoteTarget,
      attachmentMetadataIds:
          attachmentMetadataIds ?? this.attachmentMetadataIds,
      calendarTaskIcsMessage:
          calendarTaskIcsMessage ?? this.calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks ?? this.forwardedBlocks,
      forwardedSourceAttachmentMetadataIds:
          forwardedSourceAttachmentMetadataIds ??
          this.forwardedSourceAttachmentMetadataIds,
      recipientTransportOverrides:
          recipientTransportOverrides ?? this.recipientTransportOverrides,
      autosaveEnabled: autosaveEnabled ?? this.autosaveEnabled,
    );
  }

  @override
  List<Object?> get props => [
    id,
    jids,
    body,
    subject,
    quoteTarget,
    attachmentMetadataIds,
    calendarTaskIcsMessage,
    forwardedBlocks,
    forwardedSourceAttachmentMetadataIds,
    recipientTransportOverrides,
    autosaveEnabled,
  ];
}

@immutable
class ComposeWindowState extends Equatable {
  const ComposeWindowState({this.windows = const []});

  final List<ComposeWindowEntry> windows;

  ComposeWindowState copyWith({List<ComposeWindowEntry>? windows}) {
    return ComposeWindowState(windows: windows ?? this.windows);
  }

  @override
  List<Object?> get props => [windows];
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
