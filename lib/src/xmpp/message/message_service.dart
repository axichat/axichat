// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class DraftSyncEditorOpenException extends XmppMessageException {}

final class XmppReactionLimitException extends XmppMessageException {}

final class DraftSendCheckpoint {
  const DraftSendCheckpoint.savedContents(this.draft) : recipientsSaved = true;

  const DraftSendCheckpoint.withoutRecipients(this.draft)
    : recipientsSaved = false;

  final Draft draft;
  final bool recipientsSaved;
}

enum DraftHistoryLoadResult { more, exhausted, cancelled, failed }

enum FolderHistoryRequest { recent, older, resumeImport }

enum DraftRefreshResult { refreshed, incomplete, unavailable, offline, failed }

final class _DraftSnapshotResult {
  const _DraftSnapshotResult(
    this.refresh, {
    this.history = DraftHistoryLoadResult.failed,
  });

  final DraftRefreshResult refresh;
  final DraftHistoryLoadResult history;

  bool get synced =>
      refresh == DraftRefreshResult.refreshed ||
      refresh == DraftRefreshResult.unavailable;
}

enum _DraftMutationPhase { queued, executing, settled }

class DraftMutationOperation {
  DraftMutationOperation._(
    this._epoch,
    this._sending,
    this._draftId,
    this._owner,
  );

  final int _epoch;
  final bool _sending;
  final Object? _owner;
  int? _draftId;
  final Completer<void> _completion = Completer<void>();
  _DraftMutationPhase _phase = _DraftMutationPhase.queued;
}

enum LinkedXmppMessageDelivery {
  historical,
  catchUp,
  live;

  bool get marksImportedRead => this == historical;
}

enum LinkedXmppIngestionOutcome {
  insertedMessage,
  durableMessage,
  durableMutation,
  skipped,
  protocolOnly,
}

abstract interface class LinkedXmppConnectionProvider {
  XmppConnection? connectionForAccount(String accountJid);
}

enum _RetractionTarget { unresolved, wrongAuthor, authorized }

enum _InboundMutationDisposition {
  notMutation,
  unresolved,
  applied,
  durablyQueued,
  permanentlyRejected;

  bool get consumesEvent => switch (this) {
    applied || durablyQueued || permanentlyRejected => true,
    notMutation || unresolved => false,
  };
}

class XmppTransportChatMarkerEvent extends mox.XmppEvent {
  XmppTransportChatMarkerEvent({
    required this.from,
    required this.to,
    required this.type,
    required this.id,
    required this.isCarbon,
    required this.isFromMAM,
    required this.messageType,
    this.isDelayed = false,
    this.thread,
  });

  final mox.JID from;
  final mox.JID to;
  final mox.ChatMarker type;
  final String id;
  final bool isCarbon;
  final bool isFromMAM;
  final bool isDelayed;
  final String? messageType;
  final String? thread;

  bool get isArchived => isFromMAM || isDelayed;
}

final class _ArchivedMessageStatus implements mox.StanzaHandlerExtension {
  mox.DeliveryReceiptReceivedEvent? receipt;
  XmppTransportChatMarkerEvent? marker;
  bool standalone = false;

  static _ArchivedMessageStatus consume(
    mox.StanzaHandlerData state,
    mox.XMLNode element,
  ) {
    final status =
        state.extensions.get<_ArchivedMessageStatus>() ??
        _ArchivedMessageStatus();
    final remaining = state.stanza.children
        .where((node) => !identical(node, element))
        .toList();
    status.standalone = remaining.every(
      (node) =>
          node.xmlns == mox.stableIdXmlns ||
          node.xmlns == mox.delayedDeliveryXmlns ||
          node.xmlns == mox.messageProcessingHintsXmlns ||
          node.tag == 'thread' ||
          (node.tag == 'markable' && node.xmlns == mox.chatMarkersXmlns),
    );
    state.stanza = state.stanza.copyWith(children: remaining);
    state.extensions.set(status);
    return status;
  }
}

class TransportChatMarkerManager extends mox.XmppManagerBase {
  TransportChatMarkerManager() : super('axi.transport.chat_markers');

  String? _recipientForMarkerStanza(mox.Stanza stanza) {
    final toAttr = stanza.attributes['to'];
    if (toAttr == null) {
      return getAttributes().getConnectionSettings().jid.toString();
    }
    if (toAttr is! String || !mox.JID.isValidJID(toAttr)) {
      return null;
    }
    return toAttr;
  }

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagName: 'received',
      tagXmlns: mox.deliveryXmlns,
      callback: _onArchivedReceipt,
      priority: -98,
    ),
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagXmlns: mox.chatMarkersXmlns,
      callback: _onMessage,
      priority: -98,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  Future<mox.StanzaHandlerData> _onArchivedReceipt(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final archive = state.extensions.get<mox.MAMContextData>();
    if (archive == null || !archive.isFromMAM) return state;
    final from = stanza.from;
    if (from == null || !mox.JID.isValidJID(from)) return state..done = true;
    final element = stanza.firstTag('received', xmlns: mox.deliveryXmlns)!;
    final id = element.attributes['id'];
    final status = _ArchivedMessageStatus.consume(state, element);
    if (id is! String || id.trim().isEmpty) {
      return state;
    }
    status.receipt = mox.DeliveryReceiptReceivedEvent(
      from: mox.JID.fromString(from),
      id: id,
    );
    return state;
  }

  Future<mox.StanzaHandlerData> _onMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final element = stanza.firstTagByXmlns(mox.chatMarkersXmlns);
    if (element == null || element.tag == 'markable') {
      return state;
    }

    final fromAttr = stanza.attributes['from'] as String?;
    if (fromAttr == null) {
      return state;
    }
    final toAttr = _recipientForMarkerStanza(stanza);
    final idAttr = element.attributes['id'] as String?;
    if (toAttr == null || idAttr == null || idAttr.trim().isEmpty) {
      return state;
    }
    final marker = switch (element.tag) {
      'received' => mox.ChatMarker.received,
      'displayed' => mox.ChatMarker.displayed,
      'acknowledged' => mox.ChatMarker.acknowledged,
      _ => null,
    };
    if (marker == null ||
        !mox.JID.isValidJID(fromAttr) ||
        !mox.JID.isValidJID(toAttr)) {
      return state;
    }
    final from = mox.JID.fromString(fromAttr);
    final to = mox.JID.fromString(toAttr);
    final isCarbon = state.extensions.get<mox.CarbonsData>()?.isCarbon ?? false;
    final archive = state.extensions.get<mox.MAMContextData>();
    final isFromMam = archive?.isFromMAM == true;
    final isDelayed = state.extensions.get<mox.DelayedDeliveryData>() != null;
    final accountJid = getAttributes().getConnectionSettings().jid;
    if (!isCarbon &&
        !isFromMam &&
        !isDelayed &&
        from.toBare() != accountJid.toBare()) {
      return state;
    }
    final threadText = stanza.firstTag('thread')?.innerText().trim();
    final event = XmppTransportChatMarkerEvent(
      from: from,
      to: to,
      type: marker,
      id: idAttr,
      isCarbon: isCarbon,
      isFromMAM: isFromMam,
      isDelayed: isDelayed,
      messageType: stanza.attributes['type'] as String?,
      thread: threadText == null || threadText.isEmpty ? null : threadText,
    );
    if (isFromMam) {
      _ArchivedMessageStatus.consume(state, element).marker = event;
      return state;
    }
    getAttributes().sendEvent(event);
    return state..done = true;
  }
}

final class _PendingOutboundMessageStatus {
  const _PendingOutboundMessageStatus({
    this.acked = false,
    this.received = false,
    this.displayed = false,
    this.applyThrough = false,
  });

  final bool acked;
  final bool received;
  final bool displayed;
  final bool applyThrough;

  _PendingOutboundMessageStatus merge({
    bool acked = false,
    bool received = false,
    bool displayed = false,
    bool applyThrough = false,
  }) {
    return _PendingOutboundMessageStatus(
      acked: this.acked || acked,
      received: this.received || received,
      displayed: this.displayed || displayed,
      applyThrough: this.applyThrough || applyThrough,
    );
  }
}

final class _PendingReadMarker {
  const _PendingReadMarker({required this.chatId, required this.stanzaId});

  final String chatId;
  final String stanzaId;
}

enum XmppReadMarkerSyncStatus { notRequested, skipped, sent, queued }

enum XmppDisplayedMarkerPolicy { defer, localOnly, sendOrQueue }

final class XmppDisplayedThroughResult {
  const XmppDisplayedThroughResult({
    required this.anchorId,
    required this.updatedRows,
    required this.markerStatus,
  });

  final String? anchorId;
  final int updatedRows;
  final XmppReadMarkerSyncStatus markerStatus;
}

final class _PendingInboundAcknowledgement {
  const _PendingInboundAcknowledgement({
    required this.accountJid,
    required this.target,
    required this.chatId,
    required this.stanzaId,
    this.chatMarker = false,
    this.deliveryReceipt = false,
  });

  final String accountJid;
  final String target;
  final String? chatId;
  final String stanzaId;
  final bool chatMarker;
  final bool deliveryReceipt;

  bool get hasWork => chatMarker || deliveryReceipt;

  _PendingInboundAcknowledgement copyWith({
    bool? chatMarker,
    bool? deliveryReceipt,
  }) {
    return _PendingInboundAcknowledgement(
      accountJid: accountJid,
      target: target,
      chatId: chatId,
      stanzaId: stanzaId,
      chatMarker: chatMarker ?? this.chatMarker,
      deliveryReceipt: deliveryReceipt ?? this.deliveryReceipt,
    );
  }

  _PendingInboundAcknowledgement merge(_PendingInboundAcknowledgement pending) {
    final mergedChatId = _mergedChatId(pending.chatId);
    return _PendingInboundAcknowledgement(
      accountJid: accountJid,
      target: target,
      chatId: mergedChatId,
      stanzaId: stanzaId,
      chatMarker: chatMarker || pending.chatMarker,
      deliveryReceipt: deliveryReceipt || pending.deliveryReceipt,
    );
  }

  String? _mergedChatId(String? otherChatId) {
    final currentChatId = chatId?.trim();
    final pendingChatId = otherChatId?.trim();
    if (currentChatId != null && currentChatId.isEmpty ||
        pendingChatId != null && pendingChatId.isEmpty) {
      throw StateError('Pending acknowledgement contains an empty chat ID.');
    }
    if (currentChatId != null &&
        pendingChatId != null &&
        currentChatId != pendingChatId) {
      throw StateError('Pending acknowledgement chat IDs disagree.');
    }
    if (currentChatId != null) {
      return currentChatId;
    }
    return pendingChatId;
  }
}

const String _calendarSyncAckFailedLog =
    'Failed to acknowledge calendar sync message.';
const String _pinMutationAckFailedLog = 'Failed to acknowledge pin mutation.';
const String _pinArchiveBootstrapFailedLog =
    'Failed to bootstrap shared pinned messages from archive.';
const String _pinArchiveBootstrapAbortedLog =
    'Shared pinned message bootstrap aborted.';
const String _attachmentUploadStartLog =
    'Uploading attachment to HTTP upload slot.';
const String _attachmentUploadCompleteLog = 'Upload complete for attachment.';
const String _attachmentUploadFailedLog = 'Failed to upload attachment.';
const String _pinSyncFlushOperationName =
    'MessageService.flushPendingPinSyncOnNegotiations';
const String _mamGlobalBootstrapOperationName =
    'MessageService.bootstrapGlobalMamOnNegotiations';
const String _uploadSlotRequestLog = 'Requesting HTTP upload slot.';
const String _uploadSlotRequestFailedLog = 'Failed to request upload slot.';
const String _carbonOriginRejectedLog =
    'Rejected carbon message with unexpected sender.';
const String _mamOriginRejectedLog =
    'Rejected archive message without local account routing.';
const String _serverAnnouncementOriginRejectedLog =
    'Rejected server announcement with unexpected origin.';
const String _mamGlobalNoProgressLog =
    'Global MAM sync stalled; stopping to avoid churn.';
const String _mamQueryHardTimeoutLog =
    'MAM query exceeded the hard timeout fallback.';

List<mox.XMLNode> messageDeliveryReceiptRequestSendingCallback(
  mox.TypedMap<mox.StanzaHandlerExtension> extensions,
) {
  final request = extensions.get<mox.MessageDeliveryReceiptData>();
  if (request?.receiptRequested != true) {
    return const <mox.XMLNode>[];
  }
  return <mox.XMLNode>[request!.toXML()];
}

final XmppOperationEvent _mamMucStartEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamMucSync,
  stage: XmppOperationStage.start,
);
final XmppOperationEvent _mamMucSuccessEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamMucSync,
  stage: XmppOperationStage.end,
);
final XmppOperationEvent _mamMucFailureEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamMucSync,
  stage: XmppOperationStage.end,
  isSuccess: false,
);
final XmppOperationEvent _mamFetchStartEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamFetch,
  stage: XmppOperationStage.start,
);
final XmppOperationEvent _mamFetchSuccessEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamFetch,
  stage: XmppOperationStage.end,
);
final XmppOperationEvent _mamFetchFailureEvent = XmppOperationEvent(
  kind: XmppOperationKind.mamFetch,
  stage: XmppOperationStage.end,
  isSuccess: false,
);
final XmppOperationEvent _draftSaveStartEvent = XmppOperationEvent(
  kind: XmppOperationKind.draftSave,
  stage: XmppOperationStage.start,
);
final XmppOperationEvent _draftSaveSuccessEvent = XmppOperationEvent(
  kind: XmppOperationKind.draftSave,
  stage: XmppOperationStage.end,
);
final XmppOperationEvent _draftSaveFailureEvent = XmppOperationEvent(
  kind: XmppOperationKind.draftSave,
  stage: XmppOperationStage.end,
  isSuccess: false,
);
const String _mucMutationRejectedLog =
    'Rejected group chat mutation from unknown occupant.';
const int _outboundSummaryLimit = 80;
const String _outboundMessageRejectedLog = 'Outbound message rejected';
const String _outboundMessageRejectedMissingSummaryLog =
    'Outbound message rejected without summary';
const String _outboundSummaryUnknownType = 'unknown';
const String _outboundSummaryPrefixSeparator = ': ';
const String _outboundSummarySeparator = '; ';
const String _outboundSummaryPairSeparator = '=';
const String _outboundSummaryFlagSeparator = ',';
const String _outboundSummaryKindLabel = 'kind';
const String _outboundSummaryChatTypeLabel = 'chat_type';
const String _outboundSummaryMessageTypeLabel = 'message_type';
const String _outboundSummaryHasBodyLabel = 'has_body';
const String _outboundSummaryHasHtmlLabel = 'has_html';
const String _outboundSummaryFlagsLabel = 'flags';
const String _outboundSummaryErrorLabel = 'error';
const String _outboundSummaryKindMessage = 'message';
const String _outboundSummaryKindAttachment = 'attachment';
const String _outboundSummaryChatTypeChat = 'chat';
const String _outboundSummaryChatTypeGroup = 'group';
const String _outboundSummaryChatTypeNote = 'note';
const String _outboundSummaryFlagChatState = 'chat_state';
const String _outboundSummaryFlagMarkable = 'markable';
const String _outboundSummaryFlagReceipt = 'receipt';
const String _outboundSummaryFlagMarker = 'marker';
const String _outboundSummaryFlagProcessingHints = 'processing_hints';
const String _outboundSummaryFlagReply = 'reply';
const String _outboundSummaryFlagRetraction = 'retraction';
const String _outboundSummaryFlagCorrection = 'correction';
const String _outboundSummaryFlagOmemo = 'omemo';
const String _outboundSummaryFlagOob = 'oob';
const String _outboundSummaryFlagSfs = 'sfs';
const String _outboundSummaryFlagUploadNotification = 'upload_notification';
const String _outboundSummaryFlagXhtml = 'xhtml';
const String _outboundSummaryFlagPinMutation = 'pin_mutation';
const String _pinPendingPublishesKeyName = 'pin_sync_pending_publishes';
const String _pinPendingRetractionsKeyName = 'pin_sync_pending_retractions';
const String _pinPendingClearAllRetractionsKeyName =
    'pin_sync_pending_clear_all_retractions';
const String _pinLegacyPinnerMigrationKeyName =
    'pin_sync_legacy_pinner_migration';
const String _pinArchiveBootstrapKeyPrefix = 'pin_sync_archive_bootstrap_';
const String _pinBannerLastSeenKeyPrefix = 'pin_banner_last_seen_';
const Duration _mamQueryTimeout = Duration(seconds: 90);
const Duration _mamQueryFallbackTimeout = Duration(seconds: 15);
final _pinPendingPublishesKey = XmppStateStore.registerKey(
  _pinPendingPublishesKeyName,
);
final _pinPendingRetractionsKey = XmppStateStore.registerKey(
  _pinPendingRetractionsKeyName,
);
final _pinPendingClearAllRetractionsKey = XmppStateStore.registerKey(
  _pinPendingClearAllRetractionsKeyName,
);
final _pinLegacyPinnerMigrationKey = XmppStateStore.registerKey(
  _pinLegacyPinnerMigrationKeyName,
);
final _draftSyncSourceKey = XmppStateStore.registerKey(_draftSyncSourceKeyName);
final _draftSyncPendingPublishesKey = XmppStateStore.registerKey(
  _draftSyncPendingPublishesKeyName,
);
final _draftSyncPendingRetractionsKey = XmppStateStore.registerKey(
  _draftSyncPendingRetractionsKeyName,
);

const int _tlsRequirementNegotiatorPriority = 95;
const bool _tlsRequirementSendStreamHeader = false;
const bool _tlsRequirementErrorRecoverable = false;
const bool _tlsRequirementMatchesAllFeatures = true;
const bool _tlsRequirementNonFeatureDefault = true;
const String _tlsRequirementNegotiatorId = 'axi.im.tls.required';
const String _tlsRequirementNegotiatorXmlns = 'axi.im.tls.required';
const String _tlsRequirementErrorMessage =
    'TLS is required before authentication.';
const String _streamFeaturesTag = 'stream:features';
const String _draftSyncSourceKeyName = 'draft_sync_source_id';
const String _draftSyncPendingPublishesKeyName = 'draft_sync_pending_publishes';
const String _draftSyncPendingRetractionsKeyName =
    'draft_sync_pending_retractions';

const String _draftSyncSnapshotBootstrapOperationName =
    'MessageService.bootstrapDraftSnapshotOnNegotiations';
const Duration _draftCatchUpBudget = Duration(seconds: 8);

final class OutboundMessageErrorEvent extends mox.XmppEvent {
  OutboundMessageErrorEvent({
    required this.stanzaEvent,
    required this.stanzaId,
    required this.summaryChatType,
    required this.summaryChatId,
    required this.shouldPersistError,
    required this.errorCondition,
  });

  final mox.MessageEvent stanzaEvent;
  final String stanzaId;
  final ChatType? summaryChatType;
  final String? summaryChatId;
  final bool shouldPersistError;
  final StanzaErrorConditionData? errorCondition;
}

final class OutboundGroupchatStanzaRejectedEvent extends mox.XmppEvent {
  OutboundGroupchatStanzaRejectedEvent({required this.stanzaId});

  final String stanzaId;
}

const _chatStatePlaceholderBody = '';
const List<mox.MessageProcessingHint> _chatStateProcessingHints = [
  mox.MessageProcessingHint.noStore,
];

enum _InboundMessageWrite { inserted, roomReplay }

enum _OutboundMessageKind { message, attachment }

extension _OutboundMessageKindView on _OutboundMessageKind {
  String get label => switch (this) {
    _OutboundMessageKind.message => _outboundSummaryKindMessage,
    _OutboundMessageKind.attachment => _outboundSummaryKindAttachment,
  };
}

enum _OutboundMessageFlag {
  chatState,
  markable,
  receipt,
  marker,
  processingHints,
  reply,
  retraction,
  correction,
  omemo,
  oob,
  sfs,
  uploadNotification,
  xhtml,
  pinMutation,
}

extension _OutboundMessageFlagView on _OutboundMessageFlag {
  String get label => switch (this) {
    _OutboundMessageFlag.chatState => _outboundSummaryFlagChatState,
    _OutboundMessageFlag.markable => _outboundSummaryFlagMarkable,
    _OutboundMessageFlag.receipt => _outboundSummaryFlagReceipt,
    _OutboundMessageFlag.marker => _outboundSummaryFlagMarker,
    _OutboundMessageFlag.processingHints => _outboundSummaryFlagProcessingHints,
    _OutboundMessageFlag.reply => _outboundSummaryFlagReply,
    _OutboundMessageFlag.retraction => _outboundSummaryFlagRetraction,
    _OutboundMessageFlag.correction => _outboundSummaryFlagCorrection,
    _OutboundMessageFlag.omemo => _outboundSummaryFlagOmemo,
    _OutboundMessageFlag.oob => _outboundSummaryFlagOob,
    _OutboundMessageFlag.sfs => _outboundSummaryFlagSfs,
    _OutboundMessageFlag.uploadNotification =>
      _outboundSummaryFlagUploadNotification,
    _OutboundMessageFlag.xhtml => _outboundSummaryFlagXhtml,
    _OutboundMessageFlag.pinMutation => _outboundSummaryFlagPinMutation,
  };
}

extension _ChatTypeLogView on ChatType {
  String get logLabel => switch (this) {
    ChatType.chat => _outboundSummaryChatTypeChat,
    ChatType.groupChat => _outboundSummaryChatTypeGroup,
    ChatType.note => _outboundSummaryChatTypeNote,
  };
}

final class _OutboundMessageSummary {
  const _OutboundMessageSummary({
    required this.accountJid,
    required this.kind,
    required this.chatType,
    required this.messageType,
    required this.hasBody,
    required this.hasHtml,
    required this.flags,
    required this.chatId,
  });

  final String accountJid;
  final _OutboundMessageKind kind;
  final ChatType chatType;
  final String messageType;
  final bool hasBody;
  final bool hasHtml;
  final List<_OutboundMessageFlag> flags;
  final String? chatId;

  String toLogPayload({String? errorName}) {
    final List<String> parts = <String>[
      _pair(_outboundSummaryKindLabel, kind.label),
      _pair(_outboundSummaryChatTypeLabel, chatType.logLabel),
      _pair(_outboundSummaryMessageTypeLabel, messageType),
      _pair(_outboundSummaryHasBodyLabel, hasBody),
      _pair(_outboundSummaryHasHtmlLabel, hasHtml),
    ];
    if (flags.isNotEmpty) {
      final String joinedFlags = flags
          .map((flag) => flag.label)
          .join(_outboundSummaryFlagSeparator);
      parts.add(_pair(_outboundSummaryFlagsLabel, joinedFlags));
    }
    if (errorName != null && errorName.isNotEmpty) {
      parts.add(_pair(_outboundSummaryErrorLabel, errorName));
    }
    return parts.join(_outboundSummarySeparator);
  }

  String _pair(String label, Object value) {
    return '$label$_outboundSummaryPairSeparator$value';
  }
}

final class _OutboundPinMutation {
  const _OutboundPinMutation({
    required this.chatId,
    required this.messageStanzaId,
    required this.pinned,
    required this.scope,
  });

  final String chatId;
  final String messageStanzaId;
  final bool pinned;
  final PinMessageMutationScope scope;
}

final class _OutboundReactionMutation {
  const _OutboundReactionMutation({
    required this.chatId,
    required this.messageId,
    required this.senderJid,
    required this.previousEmojis,
  });

  final String chatId;
  final String messageId;
  final String senderJid;
  final List<String> previousEmojis;
}

extension MessageEvent on mox.MessageEvent {
  String get text {
    final reply = get<mox.ReplyData>();
    final replyBody = reply?.body;
    if (replyBody != null) {
      final start = reply?.start;
      final end = reply?.end;
      final codePoints = replyBody.runes.toList(growable: false);
      if (start != null &&
          end != null &&
          start >= 0 &&
          start <= end &&
          end <= codePoints.length) {
        return String.fromCharCodes(<int>[
          ...codePoints.sublist(0, start),
          ...codePoints.sublist(end),
        ]);
      }
      return replyBody;
    }
    final body = get<mox.MessageBodyData>()?.body;
    if (body != null && body.isNotEmpty) return body;
    final htmlPlain = get<XhtmlImData>()?.plainText;
    if (htmlPlain != null && htmlPlain.isNotEmpty) {
      return htmlPlain;
    }
    return '';
  }

  bool get isCarbon => get<mox.CarbonsData>()?.isCarbon ?? false;

  bool get displayable {
    final hasBody = get<mox.MessageBodyData>()?.body?.isNotEmpty ?? false;
    final htmlData = get<XhtmlImData>();
    final hasHtml = htmlData != null && htmlData.xhtmlBody.isNotEmpty;
    final hasSfs = get<mox.StatelessFileSharingData>() != null;
    final hasFun = get<mox.FileUploadNotificationData>() != null;
    final hasOob = get<mox.OOBData>() != null;
    return hasBody ||
        hasHtml ||
        hasSfs ||
        hasFun ||
        hasOob ||
        (get<MessageSubjectData>()?.subject.isNotEmpty ?? false);
  }
}

bool _hasOversizedMessageBody(mox.MessageEvent event, Logger log) {
  final body = event.extensions.get<mox.MessageBodyData>()?.body;
  if (body != null && !isMessageTextWithinLimit(body)) {
    if (!isWithinUtf8ByteLimit(body, maxBytes: maxMessageTextBytes)) {
      final sizeBytes = utf8ByteLength(body);
      log.warning('Dropped message with oversized text payload ($sizeBytes)');
      return true;
    }
  }
  return false;
}

bool _hasOversizedMessageHtml(mox.MessageEvent event, Logger log) {
  final htmlBody = event.extensions.get<XhtmlImData>()?.xhtmlBody;
  if (htmlBody != null && !isMessageHtmlWithinLimit(htmlBody)) {
    final sizeBytes = utf8ByteLength(htmlBody);
    log.warning('Dropped message with oversized HTML payload ($sizeBytes)');
    return true;
  }
  return false;
}

String? _normalizeMucRoomJidCandidate(String? jid) {
  final normalized = normalizedBareAddressValue(jid);
  if (normalized == null) return null;
  try {
    final parsed = mox.JID.fromString(normalized);
    if (parsed.local.isEmpty) return null;
    return parsed.toBare().toString();
  } on Exception {
    return null;
  }
}

String? _validatedNormalizedBareJid(String? jid) {
  final bareJid = validatedBareAddress(jid);
  if (bareJid == null) {
    return null;
  }
  return normalizedBareAddressValue(bareJid);
}

bool _hasInvalidArchiveOrigin(mox.MessageEvent event, String? accountJid) {
  final normalizedAccount = normalizedBareAddressValue(accountJid);
  if (normalizedAccount == null) return false;
  if (event.isCarbon) {
    final fromBare = normalizedBareAddressValue(event.from.toBare().toString());
    final toBare = normalizedBareAddressValue(event.to.toBare().toString());
    if (fromBare != normalizedAccount && toBare != normalizedAccount) {
      return true;
    }
  }
  if (!event.isFromMAM) return false;
  final fromBare = normalizedBareAddressValue(event.from.toBare().toString());
  final toBare = normalizedBareAddressValue(event.to.toBare().toString());
  final bool isGroupChat = event.type == _messageTypeGroupchat;
  if (isGroupChat) {
    return toBare == null || toBare != normalizedAccount;
  }
  if (fromBare == null && toBare == null) return true;
  return fromBare != normalizedAccount && toBare != normalizedAccount;
}

bool _hasInvalidAxiImServerAnnouncementOrigin(
  mox.MessageEvent event,
  String? accountJid,
) {
  if (!isAxiImServerAnnouncementJid(event.from.toBare().toString())) {
    return false;
  }
  if (event.type == _messageTypeGroupchat) {
    return true;
  }
  if (event.from.resource.trim().isNotEmpty) {
    return true;
  }
  if (addressDomainPart(accountJid)?.toLowerCase() !=
      EndpointConfig.axiImDomain) {
    return true;
  }
  return !sameBareAddress(event.to.toBare().toString(), accountJid);
}

bool _isArchivedOrOfflineMessage(mox.MessageEvent event) {
  return event.isFromMAM ||
      event.extensions.get<mox.DelayedDeliveryData>() != null;
}

Message _normalizeDefaultDomainSystemMessage(Message message) {
  if (!isAxiImServerAnnouncementJid(message.senderJid)) return message;
  final trimmedBody = message.body?.trim();
  final normalizedBody = trimmedBody == null || trimmedBody.isEmpty
      ? null
      : trimmedBody;
  if (normalizedBody == message.body) {
    return message;
  }
  return message.copyWith(body: normalizedBody);
}

String? _normalizedChatId(String raw) {
  final chatId = raw.trim();
  return chatId.isEmpty ? null : chatId;
}

final class _PinChatSyncSession {
  final Set<String> pendingPublishes = <String>{};
  final Set<String> pendingRetractions = <String>{};
  final Set<String> pendingClearAllRetractions = <String>{};
  final Set<String> hydratingMissingReferences = <String>{};
  var syncInFlight = false;
  var archiveBootstrapInFlight = false;

  bool get hasPendingMutations =>
      pendingPublishes.isNotEmpty ||
      pendingRetractions.isNotEmpty ||
      pendingClearAllRetractions.isNotEmpty;

  bool queuePublish(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    final removed = pendingRetractions.remove(normalized);
    final added = pendingPublishes.add(normalized);
    return removed || added;
  }

  bool queueRetraction(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    final removed = pendingPublishes.remove(normalized);
    final added = pendingRetractions.add(normalized);
    return removed || added;
  }

  bool queueClearAllRetraction(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    final removedPublish = pendingPublishes.remove(normalized);
    final removedRetraction = pendingRetractions.remove(normalized);
    final added = pendingClearAllRetractions.add(normalized);
    return removedPublish || removedRetraction || added;
  }

  bool removePendingPublish(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    return pendingPublishes.remove(normalized);
  }

  bool removePendingRetraction(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    return pendingRetractions.remove(normalized);
  }

  bool removePendingClearAllRetraction(String messageStanzaId) {
    final normalized = messageStanzaId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    return pendingClearAllRetractions.remove(normalized);
  }

  bool removePendingMutation({
    required String messageStanzaId,
    required bool pinned,
  }) {
    return pinned
        ? removePendingPublish(messageStanzaId)
        : removePendingRetraction(messageStanzaId);
  }

  bool markSyncInFlight() {
    if (syncInFlight) {
      return false;
    }
    syncInFlight = true;
    return true;
  }

  bool markArchiveBootstrapInFlight() {
    if (archiveBootstrapInFlight) {
      return false;
    }
    archiveBootstrapInFlight = true;
    return true;
  }

  void clearPendingMutations() {
    pendingPublishes.clear();
    pendingRetractions.clear();
    pendingClearAllRetractions.clear();
  }

  void replacePendingPublishes(Iterable<String> messageIds) {
    pendingPublishes
      ..clear()
      ..addAll(
        messageIds
            .map((messageId) => messageId.trim())
            .where((messageId) => messageId.isNotEmpty),
      );
  }

  void replacePendingRetractions(Iterable<String> messageIds) {
    pendingRetractions
      ..clear()
      ..addAll(
        messageIds
            .map((messageId) => messageId.trim())
            .where((messageId) => messageId.isNotEmpty),
      );
  }

  void replacePendingClearAllRetractions(Iterable<String> messageIds) {
    pendingClearAllRetractions
      ..clear()
      ..addAll(
        messageIds
            .map((messageId) => messageId.trim())
            .where((messageId) => messageId.isNotEmpty),
      );
  }

  List<String> pendingPublishesSnapshot() =>
      pendingPublishes.toList(growable: false);

  List<String> pendingRetractionsSnapshot() =>
      pendingRetractions.toList(growable: false);

  List<String> pendingClearAllRetractionsSnapshot() =>
      pendingClearAllRetractions.toList(growable: false);
}

final class _MamCursorExpired extends XmppMessageException {}

final class _PrincipalHistoryPage {
  _PrincipalHistoryPage(this.onProgress, {this.historical = true});
  final bool historical;
  final HistorySaveProgress? onProgress;
  final entries = <String, Completer<LinkedXmppIngestionOutcome?>>{};
  int checked = 0;
  int added = 0;

  void complete(String id, LinkedXmppIngestionOutcome? outcome) {
    final entry = entries.putIfAbsent(
      id,
      Completer<LinkedXmppIngestionOutcome?>.new,
    );
    if (entry.isCompleted) return;
    entry.complete(outcome);
    if (outcome == null) return;
    checked++;
    if (outcome == LinkedXmppIngestionOutcome.insertedMessage) added++;
    onProgress?.call(checked, added);
  }
}

class MamPageResult {
  const MamPageResult({
    required this.complete,
    this.firstId,
    this.lastId,
    this.count,
    this.checked = 0,
    this.added = 0,
  });

  final bool complete;
  final String? firstId;
  final String? lastId;
  final int? count;
  final int checked;
  final int added;
}

Future<void> catchUpMamPages(
  Future<MamPageResult> Function(String? after) read, {
  bool Function()? isCurrent,
  String? initialAfter,
}) async {
  final afterIds = <String>{};
  if (initialAfter != null) {
    if (initialAfter.trim().isEmpty) {
      throw XmppMessageException(MamPageFailure.invalid);
    }
    afterIds.add(initialAfter);
  }
  while (true) {
    if (isCurrent?.call() == false) throw XmppAbortedException();
    final result = await read(afterIds.lastOrNull);
    if (isCurrent?.call() == false) throw XmppAbortedException();
    if (result.complete) return;
    final next = result.lastId;
    if (next == null || next.trim().isEmpty || !afterIds.add(next)) {
      throw XmppMessageException(MamPageFailure.invalid);
    }
  }
}

final class _ChatMamSession {
  _ChatMamSession({this.chatId});

  final AsyncQueue _archiveOperations = AsyncQueue();
  final String? chatId;
  final _beforeIds = <String>{};
  String? get beforeId => _beforeIds.lastOrNull;
  bool complete = false;
  bool catchUpCompleted = false;

  void applyPage(MamPageResult result, {String? before}) {
    if (result.complete) {
      complete = true;
      return;
    }
    final next = result.firstId;
    if (next == null ||
        next.trim().isEmpty ||
        next == before ||
        !_beforeIds.add(next)) {
      throw XmppMessageException(MamPageFailure.invalid);
    }
  }

  Future<T> runArchiveOperation<T>(Future<T> Function() operation) =>
      _archiveOperations.run(operation);
}

final class _CalendarMamSession {
  bool inFlight = false;
  bool snapshotSeen = false;
  bool snapshotUnavailableNotified = false;
  bool pageHadProcessingFailure = false;
  bool runHadProcessingFailure = false;
  String? newestArchiveResumeId;

  void beginPage() {
    pageHadProcessingFailure = false;
  }

  void recordPageProcessingFailure() {
    pageHadProcessingFailure = true;
    runHadProcessingFailure = true;
  }

  void resetRun() {
    snapshotSeen = false;
    snapshotUnavailableNotified = false;
    pageHadProcessingFailure = false;
    runHadProcessingFailure = false;
    newestArchiveResumeId = null;
  }
}

final class _CalendarSyncWork {
  const _CalendarSyncWork({
    required this.syncMessage,
    required this.event,
    required this.chatId,
    this.metadata,
  });

  final CalendarSyncMessage syncMessage;
  final mox.MessageEvent event;
  final FileMetadataData? metadata;
  final String chatId;
}

@visibleForTesting
Future<void> awaitAllWithIdleTimeout({
  required List<Future<void>> waits,
  required Duration idleTimeout,
}) {
  if (waits.isEmpty) {
    return Future<void>.value();
  }
  final progress = _IdleDeadlineProgress(
    pendingCount: waits.length,
    idleTimeout: idleTimeout,
  );
  for (final wait in waits) {
    unawaited(
      wait.then(
        (_) => progress.recordCompletion(),
        onError: progress.recordError,
      ),
    );
  }
  progress.restartDeadline();
  return progress.done;
}

final class _IdleDeadlineProgress {
  _IdleDeadlineProgress({required int pendingCount, required this.idleTimeout})
    : _pendingCount = pendingCount;

  final Duration idleTimeout;
  final Completer<void> _completer = Completer<void>();
  int _pendingCount;
  Timer? _deadline;

  late final Future<void> done = _completer.future.whenComplete(
    _cancelDeadline,
  );

  void restartDeadline() {
    _deadline?.cancel();
    _deadline = Timer(idleTimeout, _handleTimeout);
  }

  void recordCompletion() {
    _pendingCount -= 1;
    if (_completer.isCompleted) {
      return;
    }
    if (_pendingCount == 0) {
      _completer.complete();
    } else {
      restartDeadline();
    }
  }

  void recordError(Object error, StackTrace stackTrace) {
    if (_completer.isCompleted) {
      return;
    }
    _completer.completeError(error, stackTrace);
  }

  void _handleTimeout() {
    if (_completer.isCompleted) {
      return;
    }
    _completer.completeError(
      TimeoutException(
        'Progress stalled with $_pendingCount operations outstanding.',
        idleTimeout,
      ),
      StackTrace.current,
    );
  }

  void _cancelDeadline() {
    _deadline?.cancel();
    _deadline = null;
  }
}

enum MamGlobalSyncOutcome {
  completed,
  skippedUnsupported,
  skippedDenied,
  skippedInFlight,
  skippedResumed,
  failed,
}

enum CalendarMamOutcome {
  completed,
  skippedCoveredByGlobal,
  skippedUnsupported,
  skippedUnauthorized,
  skippedInFlight,
  incomplete,
  failed;

  bool get isSuccessful => switch (this) {
    CalendarMamOutcome.completed ||
    CalendarMamOutcome.skippedCoveredByGlobal ||
    CalendarMamOutcome.skippedUnsupported ||
    CalendarMamOutcome.skippedUnauthorized ||
    CalendarMamOutcome.skippedInFlight => true,
    CalendarMamOutcome.incomplete || CalendarMamOutcome.failed => false,
  };
}

final _capabilityCacheKey = XmppStateStore.registerKey(
  'message_peer_capabilities',
);
const String _mamGlobalLastIdKeyName = 'mam_global_last_id';
const String _mamForwardFromStartKeyName = 'mam_global_confirmed_empty';
const String _mamGlobalLastSyncKeyName = 'mam_global_last_sync';
const String _mamRecoveryKeyName = 'mam_forward_recovery';
const String _mamServerTimestampKeyName = 'mam_server_timestamp';
const String _mamGlobalDeniedUntilKeyName = 'mam_global_denied_until';
final _mamGlobalLastIdKey = XmppStateStore.registerKey(_mamGlobalLastIdKeyName);
final _mamGlobalLastSyncKey = XmppStateStore.registerKey(
  _mamGlobalLastSyncKeyName,
);
final _mamGlobalDeniedUntilKey = XmppStateStore.registerKey(
  _mamGlobalDeniedUntilKeyName,
);
const String _mamGlobalScopeFallback = 'default';
const String _mamGlobalScopeSeparator = ':';
final Map<String, RegisteredStateKey> _mamGlobalScopedKeyCache = {};
final Map<String, RegisteredStateKey> _pinArchiveBootstrapKeyCache = {};
final Map<String, RegisteredStateKey> _pinBannerLastSeenKeyCache = {};
const String _messageCollectionSyncSourceKeyName =
    'message_collection_sync_source_id';
const String _messageCollectionSyncPendingPublishesKeyName =
    'message_collection_sync_pending_publishes';
const String _messageCollectionSyncFlushPendingOperationName =
    'MessageService.flushPendingMessageCollectionSyncOnResume';
const String _messageCollectionSyncSnapshotBootstrapOperationName =
    'MessageService.bootstrapMessageCollectionSnapshotOnNegotiations';
const String _mdsDisplayedSyncSnapshotBootstrapOperationName =
    'MessageService.bootstrapMdsDisplayedSnapshotOnNegotiations';
final _messageCollectionSyncSourceKey = XmppStateStore.registerKey(
  _messageCollectionSyncSourceKeyName,
);
final _messageCollectionSyncPendingPublishesKey = XmppStateStore.registerKey(
  _messageCollectionSyncPendingPublishesKeyName,
);
const Duration _httpUploadSlotTimeout = Duration(seconds: 30);
const Duration _httpUploadPutTimeout = Duration(minutes: 2);
const Duration _httpAttachmentGetTimeout = Duration(minutes: 2);
const Duration _linkMediaResolveTimeout = Duration(seconds: 15);
const Duration _linkMediaNegativeResolutionTtl = Duration(minutes: 15);
const int _xmppAttachmentDownloadMaxRedirects = 5;
const int _aesGcmTagLengthBytes = 16;
const int _attachmentMaxFilenameLength = 120;
const int _attachmentMaxUrlLength = 2048;
const int _attachmentMaxMimeTypeLength = 128;
const int _attachmentSourceMaxCount = 8;
const String _attachmentFallbackName = 'attachment';
const int _attachmentCacheEmptyByteCount = 0;
const int _attachmentCacheMaxBytes = 256 * 1024 * 1024;
const String _attachmentCacheTempPrefix = '.';
const bool _attachmentCacheFollowLinks = false;
const String _attachmentCacheSessionPrefixLabel = 'session';
const String _attachmentCacheSessionPrefixSeparator = '_';
const Duration _inboundAttachmentAutoDownloadRateLimitWindow = Duration(
  minutes: 1,
);
const Duration _inboundAttachmentAutoDownloadRateLimitCleanupInterval =
    Duration(minutes: 5);
const int _inboundAttachmentAutoDownloadMaxEventsPerChat = 30;
const int _inboundAttachmentAutoDownloadMaxEventsGlobal = 120;
const int _linkMediaProbeMaxCandidatesPerMessage = 3;
const int _linkMediaNegativeResolutionMaxEntries = 512;
const int _linkMediaHtmlProbeMaxBytes = 128 * 1024;
const int _linkMediaHtmlCandidateMaxCount = 12;
const int _linkMediaHtmlCandidateProbeMaxCount = 3;
const WindowRateLimit _inboundAttachmentAutoDownloadPerChatRateLimit =
    WindowRateLimit(
      maxEvents: _inboundAttachmentAutoDownloadMaxEventsPerChat,
      window: _inboundAttachmentAutoDownloadRateLimitWindow,
    );
const WindowRateLimit _inboundAttachmentAutoDownloadGlobalRateLimit =
    WindowRateLimit(
      maxEvents: _inboundAttachmentAutoDownloadMaxEventsGlobal,
      window: _inboundAttachmentAutoDownloadRateLimitWindow,
    );
const WindowRateLimit _linkMediaProbePerChatRateLimit = WindowRateLimit(
  maxEvents: _inboundAttachmentAutoDownloadMaxEventsPerChat,
  window: _inboundAttachmentAutoDownloadRateLimitWindow,
);
const WindowRateLimit _linkMediaProbeGlobalRateLimit = WindowRateLimit(
  maxEvents: _inboundAttachmentAutoDownloadMaxEventsGlobal,
  window: _inboundAttachmentAutoDownloadRateLimitWindow,
);
const int mamLoginBackfillMessageLimit = 50;
const Duration _mamHandoffTimeout = Duration(seconds: 20);
const int _sharedPinBootstrapPageSize = mamLoginBackfillMessageLimit;
const Duration _mamGlobalDeniedBackoff = Duration(minutes: 5);
const int _calendarMamPageSize = mamLoginBackfillMessageLimit;
const int _calendarSnapshotDownloadMaxBytes =
    CalendarSnapshotCodec.maxCompressedBytes;
const Duration _calendarSyncDispatchTimeout = Duration(seconds: 30);
const String _calendarSnapshotDecodeFailedMessage =
    'Failed to decode snapshot attachment';
const String _calendarSnapshotMetadataMismatchMessage =
    'Snapshot metadata mismatch';
const String _calendarSyncWarningStorageKeyName = 'calendar_sync_warning_v1';
const Set<String> _safeHttpUploadLogHeaders = {
  HttpHeaders.contentLengthHeader,
  HttpHeaders.contentTypeHeader,
};
const Set<String> _allowedHttpUploadPutHeaders = {
  'authorization',
  'cookie',
  'expires',
};

class XmppPeerCapabilities {
  XmppPeerCapabilities({
    required List<String> features,
    this.assumeAllFeatures = false,
    this.capabilitiesResolvedAt,
  }) : features = List<String>.unmodifiable(features);

  final List<String> features;
  final bool assumeAllFeatures;
  final DateTime? capabilitiesResolvedAt;

  bool get supportsMarkers =>
      assumeAllFeatures || features.contains(mox.chatMarkersXmlns);

  bool get supportsReceipts =>
      assumeAllFeatures || features.contains(mox.deliveryXmlns);

  bool supportsFeature(String feature) {
    return assumeAllFeatures || features.contains(feature);
  }

  bool get supportsAxichatPins =>
      assumeAllFeatures || features.contains(_pinMutationXmlns);
}

class _PeerCapabilities {
  const _PeerCapabilities({
    required this.supportsMarkers,
    required this.supportsReceipts,
    required this.features,
    this.assumeAllFeatures = false,
    this.capabilitiesResolvedAt,
  });

  final bool supportsMarkers;
  final bool supportsReceipts;
  final List<String> features;
  final bool assumeAllFeatures;
  final DateTime? capabilitiesResolvedAt;

  Map<String, Object> toJson() => {
    'markers': supportsMarkers,
    'receipts': supportsReceipts,
    'features': features,
    'assumeAllFeatures': assumeAllFeatures,
    if (capabilitiesResolvedAt != null)
      'capabilitiesResolvedAt': capabilitiesResolvedAt!.millisecondsSinceEpoch,
  };

  static _PeerCapabilities fromJson(Map<dynamic, dynamic> json) =>
      _PeerCapabilities(
        supportsMarkers: json['markers'] as bool? ?? false,
        supportsReceipts: json['receipts'] as bool? ?? false,
        features: List<String>.from(
          json['features'] as List<dynamic>? ?? const <String>[],
        ),
        assumeAllFeatures: json['assumeAllFeatures'] as bool? ?? false,
        capabilitiesResolvedAt: switch (json['capabilitiesResolvedAt']) {
          final int timestamp => DateTime.fromMillisecondsSinceEpoch(timestamp),
          _ => null,
        },
      );

  static const empty = _PeerCapabilities(
    supportsMarkers: false,
    supportsReceipts: false,
    features: <String>[],
  );
}

List<String> _demoXmppFeatures() {
  const chatStateFeature = 'http://jabber.org/protocol/chatstates';
  final features = <String>{
    mox.chatMarkersXmlns,
    mox.deliveryXmlns,
    mox.messageReactionsXmlns,
    mox.mamXmlns,
    mox.httpFileUploadXmlns,
    mox.sfsXmlns,
    mox.fileUploadNotificationXmlns,
    mox.omemoXmlns,
    mox.pubsubXmlns,
    mox.pubsubOwnerXmlns,
    mox.pubsubEventXmlns,
    mox.userAvatarMetadataXmlns,
    mox.userAvatarDataXmlns,
    mox.vCardTempXmlns,
    mox.vCardTempUpdate,
    bookmarksNotifyFeature,
    bookmarksNodeXmlns,
    _reportingFeature,
    _pinMutationXmlns,
    chatStateFeature,
  };
  return features.toList()..sort();
}

_PeerCapabilities _demoPeerCapabilities() {
  final features = _demoXmppFeatures();
  return _PeerCapabilities(
    supportsMarkers: true,
    supportsReceipts: true,
    features: features,
    capabilitiesResolvedAt: DateTime.now(),
  );
}

class XmppAttachmentUpload {
  const XmppAttachmentUpload._({
    required this.metadata,
    required this.getUrl,
    required String putUrl,
    required List<XmppUploadHeader> headers,
    required String contentType,
    required int sizeBytes,
    required File file,
    required String accountJid,
    required EncryptionProtocol encryptionProtocol,
    String? conversationsAesGcmUrl,
    bool temporaryFile = false,
  }) : _putUrl = putUrl,
       _headers = headers,
       _contentType = contentType,
       _sizeBytes = sizeBytes,
       _file = file,
       _accountJid = accountJid,
       _encryptionProtocol = encryptionProtocol,
       _conversationsAesGcmUrl = conversationsAesGcmUrl,
       _temporaryFile = temporaryFile;

  final FileMetadataData metadata;
  final String getUrl;
  final String _putUrl;
  final List<XmppUploadHeader> _headers;
  final String _contentType;
  final int _sizeBytes;
  final File _file;
  final String _accountJid;
  final EncryptionProtocol _encryptionProtocol;
  final String? _conversationsAesGcmUrl;
  final bool _temporaryFile;

  bool get _isConversationsAesGcm => _conversationsAesGcmUrl != null;
}

class XmppUploadHeader {
  const XmppUploadHeader({required this.name, required this.value});

  final String name;
  final String value;
}

final class XmppUploadSlot {
  const XmppUploadSlot({
    required this.putUrl,
    required this.getUrl,
    this.headers = const [],
  });

  final String putUrl;
  final String getUrl;
  final List<XmppUploadHeader> headers;
}

enum _LinkMediaProbeMethod { head, get }

final class _LinkMediaProbeResponse {
  const _LinkMediaProbeResponse({
    required this.requestUrl,
    required this.finalUri,
    required this.mimeType,
    required this.contentLength,
    required this.contentDisposition,
    required this.bodyBytes,
  });

  final String requestUrl;
  final Uri finalUri;
  final String? mimeType;
  final int? contentLength;
  final String? contentDisposition;
  final List<int> bodyBytes;
}

final class _ResolvedLinkMedia {
  const _ResolvedLinkMedia({
    required this.url,
    required this.filename,
    required this.mimeType,
    this.sizeBytes,
  });

  final String url;
  final String filename;
  final String mimeType;
  final int? sizeBytes;
}

final class _MessageProcessingHintManager
    extends mox.MessageProcessingHintManager {
  static final _byTag = {
    for (final hint in mox.MessageProcessingHint.values) hint.toXML().tag: hint,
  };

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagXmlns: mox.messageProcessingHintsXmlns,
      priority: -99,
      callback: (stanza, state) async {
        if (stanza.type == 'error') return state;
        final hints = <mox.MessageProcessingHint>{
          for (final element in stanza.findTagsByXmlns(
            mox.messageProcessingHintsXmlns,
          ))
            ?_byTag[element.tag],
        };
        if (hints.isNotEmpty) {
          state.extensions.set(mox.MessageProcessingHintData(hints.toList()));
        }
        return state;
      },
    ),
  ];
}

List<mox.XmppManagerBase> buildDirectMessageManagers() => <mox.XmppManagerBase>[
  MessageStanzaManager(),
  mox.MessageManager(),
  XhtmlImManager(),
  mox.CarbonsManager(),
  mox.MAMManager(),
  mox.MessageDeliveryReceiptManager(),
  TransportChatMarkerManager(),
  mox.ChatMarkerManager(),
  AxiMessageRepliesManager(),
  mox.ChatStateManager(),
  mox.StableIdManager(),
  mox.DelayedDeliveryManager(),
  MessageRetractionManager(),
  mox.LastMessageCorrectionManager(),
  mox.MessageReactionsManager(),
  _MessageProcessingHintManager(),
  mox.EmeManager(),
  mox.OOBManager(),
  XmppHttpFileUploadManager(),
  mox.FileUploadNotificationManager(),
  mox.SFSManager(),
  OutboundXmlSanitizerManager(),
];

final class _PendingUploadIq implements mox.StanzaHandlerExtension {
  _PendingUploadIq(this.destination, this.elapsed, this.limit);

  final mox.JID destination;
  final Stopwatch elapsed;
  final Duration limit;
  final response = Completer<mox.Stanza?>();

  bool get isActive => !response.isCompleted && elapsed.elapsed < limit;
}

class XmppHttpFileUploadManager extends mox.XmppManagerBase {
  XmppHttpFileUploadManager() : super(mox.httpFileUploadManager);

  Completer<void> _streamReady = Completer<void>();
  mox.StreamNegotiationsDoneEvent? _streamNegotiation;
  Future<({mox.JID jid, int? maxBytes})?>? _serviceDiscovery;
  final _pendingIqs = <String, _PendingUploadIq>{};
  static const _serviceDiscoveryTimeout = Duration(minutes: 1);
  static const _maxSlotHeaders = 64;
  static final _headerNewlines = RegExp(r'[\r\n]');

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StreamNegotiationsDoneEvent) {
      _streamNegotiation = event;
      if (!event.resumed) {
        _serviceDiscovery = null;
        _cancelPendingIqs();
      }
    } else if (event is mox.ConnectionStateChangedEvent) {
      if (event.state == mox.XmppConnectionState.connected) {
        if (_streamNegotiation != null && !_streamReady.isCompleted) {
          _streamReady.complete();
        }
      } else {
        _streamNegotiation = null;
        if (_streamReady.isCompleted) _streamReady = Completer<void>();
        _cancelPendingIqs();
      }
    } else if (event is mox.StanzaSendingCancelledEvent) {
      _pendingIqs.remove(event.data.stanza.id)?.response.complete(null);
    }
  }

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(stanzaTag: 'iq', callback: _handleIqResponse),
  ];

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: -0x80000000,
      callback: (_, state) async {
        if (state.extensions.get<_PendingUploadIq>()?.isActive == false) {
          state.cancel = true;
        }
        return state;
      },
    ),
  ];

  Future<mox.StanzaHandlerData> _handleIqResponse(
    mox.Stanza iq,
    mox.StanzaHandlerData state,
  ) async {
    if (iq.type != 'result' && iq.type != 'error') return state;
    final pending = _pendingIqs[iq.id];
    if (pending == null ||
        !pending.isActive ||
        parseJid(iq.from) != pending.destination) {
      return state;
    }
    final account = getAttributes().getConnectionSettings().jid.toBare();
    if (iq.to != null && parseJid(iq.to)?.toBare() != account) return state;
    _pendingIqs.remove(iq.id);
    pending.response.complete(iq);
    return state..done = true;
  }

  void _cancelPendingIqs() {
    for (final pending in _pendingIqs.values) {
      pending.response.complete(null);
    }
    _pendingIqs.clear();
  }

  Future<mox.Stanza> _requestIq({
    required mox.JID destination,
    required mox.XMLNode query,
    required Completer<void> stream,
    required Stopwatch elapsed,
    Duration limit = _httpUploadSlotTimeout,
    Set<String>? probeIds,
  }) async {
    if (!stream.isCompleted || !identical(_streamReady, stream)) {
      throw XmppUploadUnavailableException();
    }
    final id = uuid.v4();
    final timeout = _remainingUploadTime(elapsed, limit);
    final pending = _PendingUploadIq(destination, elapsed, limit);
    _pendingIqs[id] = pending;
    probeIds?.add(id);
    try {
      final send = getAttributes().sendStanza(
        mox.StanzaDetails(
          mox.Stanza.iq(
            id: id,
            to: destination.toString(),
            type: 'get',
            children: [query],
          ),
          awaitable: false,
          extensions: mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
            pending,
          ]),
          shouldEncrypt: false,
        ),
      );
      final results = await Future.wait<mox.XMLNode?>([
        send,
        pending.response.future,
      ], eagerError: true).timeout(timeout);
      final iq = results.last;
      if (iq is! mox.Stanza || !identical(_streamReady, stream)) {
        throw XmppUploadUnavailableException();
      }
      return iq;
    } finally {
      probeIds?.remove(id);
      _pendingIqs.remove(id)?.response.complete(null);
    }
  }

  @override
  Future<bool> isSupported() async {
    final elapsed = Stopwatch()..start();
    try {
      await _waitForReadyStream(elapsed);
      final remaining = _remainingUploadTime(elapsed);
      final discovery = _discoverForStream();
      final service = await discovery.timeout(remaining);
      return service != null &&
          _streamReady.isCompleted &&
          identical(_serviceDiscovery, discovery);
    } on XmppUploadUnavailableException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<XmppUploadSlot> requestUploadSlot(
    String filename,
    int sizeBytes, {
    String? contentType,
  }) async {
    final elapsed = Stopwatch()..start();
    await _waitForReadyStream(elapsed);
    final discoveryDeadline = _remainingUploadTime(elapsed);
    final discovery = _discoverForStream();
    final service = await discovery.timeout(discoveryDeadline);
    await _waitForReadyStream(elapsed);
    if (!identical(_serviceDiscovery, discovery)) {
      throw XmppUploadUnavailableException();
    }
    if (service == null) throw XmppUploadNotSupportedException();
    final maxBytes = service.maxBytes;
    if (maxBytes != null && sizeBytes > maxBytes) {
      throw XmppFileTooBigException(maxBytes);
    }
    final response = await _requestIq(
      destination: service.jid,
      query: mox.XMLNode.xmlns(
        tag: 'request',
        xmlns: mox.httpFileUploadXmlns,
        attributes: {
          'filename': filename,
          'size': sizeBytes.toString(),
          'content-type': ?contentType,
        },
      ),
      stream: _streamReady,
      elapsed: elapsed,
    );
    if (!identical(_serviceDiscovery, discovery)) {
      throw XmppUploadUnavailableException();
    }
    if (response.type == 'error') throw _slotError(response);

    return _parseUploadSlot(response);
  }

  XmppMessageException _slotError(mox.Stanza response) {
    final error = _childrenInNamespace(
      response,
      'error',
      mox.stanzaXmlns,
    ).singleOrNull;
    if (error == null ||
        _childrenInNamespace(error, 'not-acceptable', mox.fullStanzaXmlns, [
          response,
        ]).isEmpty) {
      return XmppUploadUnavailableException();
    }
    const namespace = mox.httpFileUploadXmlns;
    final tooLarge = _childrenInNamespace(error, 'file-too-large', namespace, [
      response,
    ]).singleOrNull;
    if (tooLarge == null) return XmppUploadUnavailableException();
    final limit = _childrenInNamespace(tooLarge, 'max-file-size', namespace, [
      error,
      response,
    ]).singleOrNull;
    final maxBytes = int.tryParse(limit?.innerText().trim() ?? '', radix: 10);
    return XmppFileTooBigException(
      maxBytes != null && maxBytes >= 0 ? maxBytes : null,
    );
  }

  Duration _remainingUploadTime(
    Stopwatch elapsed, [
    Duration limit = _httpUploadSlotTimeout,
  ]) {
    final remaining = limit - elapsed.elapsed;
    if (remaining <= Duration.zero) {
      throw TimeoutException('HTTP upload slot deadline elapsed.');
    }
    return remaining;
  }

  Future<void> _waitForReadyStream(Stopwatch elapsed) async {
    final ready = _streamReady;
    await ready.future.timeout(_remainingUploadTime(elapsed));
    if (!identical(_streamReady, ready)) throw XmppUploadUnavailableException();
  }

  Future<({mox.JID jid, int? maxBytes})?> _discoverForStream() {
    final active = _serviceDiscovery;
    if (active != null) return active;
    late final Future<({mox.JID jid, int? maxBytes})?> discovery;
    discovery = _discoverService(_streamReady).onError<Exception>((
      error,
      stackTrace,
    ) {
      if (identical(_serviceDiscovery, discovery)) _serviceDiscovery = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    return _serviceDiscovery = discovery;
  }

  Future<({mox.JID jid, int? maxBytes})?> _discoverService(
    Completer<void> stream,
  ) async {
    final elapsed = Stopwatch()..start();
    final domain = getAttributes().getConnectionSettings().jid.toDomain();
    final server = await _queryUploadSupport(domain, stream, elapsed);
    if (server != null && server.supported) {
      return (jid: domain, maxBytes: server.maxBytes);
    }

    final visited = <mox.JID>{domain};
    final cursors = <String>{};
    String? after;
    var complete = server != null;
    while (true) {
      final response = await _requestIq(
        destination: domain,
        query: mox.XMLNode.xmlns(
          tag: 'query',
          xmlns: mox.discoItemsXmlns,
          children: [
            if (after != null) mox.ResultSetManagement(after: after).toXml(),
          ],
        ),
        stream: stream,
        elapsed: elapsed,
        limit: _serviceDiscoveryTimeout,
      );
      final items = _childrenInNamespace(
        response,
        'query',
        mox.discoItemsXmlns,
      ).singleOrNull;
      if (response.type != 'result' ||
          items == null ||
          items.attributes.containsKey('node')) {
        throw XmppUploadUnavailableException();
      }
      final entries = _childrenInNamespace(items, 'item', mox.discoItemsXmlns, [
        response,
      ]);
      final candidates = <mox.JID>{};
      for (final item in entries) {
        final rawJid = item.attributes['jid'];
        final jid = rawJid is String ? parseJid(rawJid) : null;
        if (jid == null || jid.domain.isEmpty) {
          complete = false;
        } else if (visited.add(jid)) {
          candidates.add(jid);
        }
      }
      if (candidates.isNotEmpty) {
        try {
          final service = await _probeUploadServices(
            candidates,
            stream,
            elapsed,
          );
          if (service != null) return service;
        } on XmppUploadUnavailableException {
          complete = false;
        }
      }
      final pages = _childrenInNamespace(items, 'set', mox.rsmXmlns, [
        response,
      ]);
      if (pages.isEmpty) {
        if (after != null && entries.isNotEmpty) complete = false;
        break;
      }
      final page = pages.singleOrNull;
      if (page == null) throw XmppUploadUnavailableException();
      Iterable<mox.XMLNode> pageChildren(String name) =>
          _childrenInNamespace(page, name, mox.rsmXmlns, [items, response]);
      final first = pageChildren('first').firstOrNull;
      final index = first?.attributes['index'];
      if (after == null &&
          index != null &&
          int.tryParse(index.toString()) != 0) {
        complete = false;
      }
      final last = pageChildren('last').singleOrNull?.innerText();
      if (entries.isEmpty) {
        final count = pageChildren('count').singleOrNull?.innerText().trim();
        if (first != null ||
            last != null ||
            (after == null && count != null && int.tryParse(count) != 0)) {
          complete = false;
        }
        break;
      }
      if (last == null || last.isEmpty || !cursors.add(last)) {
        throw XmppUploadUnavailableException();
      }
      after = last;
    }
    if (!complete) throw XmppUploadUnavailableException();
    return null;
  }

  Future<({mox.JID jid, int? maxBytes})?> _probeUploadServices(
    Set<mox.JID> candidates,
    Completer<void> stream,
    Stopwatch elapsed,
  ) async {
    final result = Completer<({mox.JID jid, int? maxBytes})?>();
    final remaining = candidates.iterator;
    final probeIds = <String>{};
    final start = elapsed.elapsed;
    final deadline = start < _httpUploadSlotTimeout
        ? _httpUploadSlotTimeout
        : _serviceDiscoveryTimeout;
    final stagger = (deadline - start) ~/ candidates.length;
    var unanswered = candidates.length;
    var complete = true;
    Timer? nextProbe;
    void startNext() {
      nextProbe?.cancel();
      if (result.isCompleted) return;
      if (!remaining.moveNext()) {
        if (unanswered == 0) {
          if (complete) {
            result.complete(null);
          } else {
            result.completeError(XmppUploadUnavailableException());
          }
        }
        return;
      }
      final jid = remaining.current;
      nextProbe = Timer(stagger, startNext);
      unawaited(
        _queryUploadSupport(
          jid,
          stream,
          elapsed,
          probeIds: probeIds,
        ).then<void>(
          (info) {
            if (result.isCompleted) return;
            if (info != null && info.supported) {
              result.complete((jid: jid, maxBytes: info.maxBytes));
              return;
            }
            unanswered--;
            if (info == null) complete = false;
            startNext();
          },
          onError: (Object error, StackTrace stack) {
            if (!result.isCompleted) result.completeError(error, stack);
          },
        ),
      );
    }

    try {
      startNext();
      return await result.future;
    } finally {
      nextProbe?.cancel();
      for (final id in probeIds) {
        _pendingIqs.remove(id)?.response.complete(null);
      }
    }
  }

  Future<({bool supported, int? maxBytes})?> _queryUploadSupport(
    mox.JID jid,
    Completer<void> stream,
    Stopwatch elapsed, {
    Set<String>? probeIds,
  }) async {
    const namespace = mox.discoInfoXmlns;
    final response = await _requestIq(
      destination: jid,
      query: mox.XMLNode.xmlns(tag: 'query', xmlns: namespace),
      stream: stream,
      elapsed: elapsed,
      limit: _serviceDiscoveryTimeout,
      probeIds: probeIds,
    );
    if (response.type != 'result') return null;
    final query = _childrenInNamespace(
      response,
      'query',
      namespace,
    ).singleOrNull;
    if (query == null || query.attributes.containsKey('node')) return null;
    final identities = _childrenInNamespace(query, 'identity', namespace, [
      response,
    ]);
    final features = _childrenInNamespace(query, 'feature', namespace, [
      response,
    ]);
    if (!identities.any(
          (identity) =>
              identity.attributes['category'] == 'store' &&
              identity.attributes['type'] == 'file',
        ) ||
        !features.any(
          (feature) => feature.attributes['var'] == mox.httpFileUploadXmlns,
        )) {
      bool missingAttribute(mox.XMLNode node, String name) {
        final value = node.attributes[name];
        return value is! String || value.trim().isEmpty;
      }

      if (identities.isEmpty ||
          features.isEmpty ||
          identities.any(
            (identity) =>
                missingAttribute(identity, 'category') ||
                missingAttribute(identity, 'type'),
          ) ||
          features.any((feature) => missingAttribute(feature, 'var'))) {
        return null;
      }
      return (supported: false, maxBytes: null);
    }
    for (final form in _childrenInNamespace(query, 'x', mox.dataFormsXmlns, [
      response,
    ])) {
      if (form.attributes['type'] != 'result') continue;
      final fields = _childrenInNamespace(form, 'field', mox.dataFormsXmlns, [
        query,
        response,
      ]);
      String? valueOf(String name) {
        final field = fields
            .where((field) => field.attributes['var'] == name)
            .singleOrNull;
        if (field == null) return null;
        return _childrenInNamespace(field, 'value', mox.dataFormsXmlns, [
          form,
          query,
          response,
        ]).singleOrNull?.innerText().trim();
      }

      if (valueOf('FORM_TYPE') == mox.httpFileUploadXmlns) {
        final limit = int.tryParse(valueOf('max-file-size') ?? '', radix: 10);
        return (
          supported: true,
          maxBytes: limit != null && limit >= 0 ? limit : null,
        );
      }
    }
    return (supported: true, maxBytes: null);
  }

  XmppUploadSlot _parseUploadSlot(mox.XMLNode response) {
    const namespace = mox.httpFileUploadXmlns;
    final slot = _childrenInNamespace(response, 'slot', namespace).singleOrNull;
    if (slot == null) throw XmppUploadMisconfiguredException();
    final put = _childrenInNamespace(slot, 'put', namespace, [
      response,
    ]).singleOrNull;
    final get = _childrenInNamespace(slot, 'get', namespace, [
      response,
    ]).singleOrNull;
    final putUrl = put?.attributes['url'];
    final getUrl = get?.attributes['url'];
    if (put == null || putUrl is! String || getUrl is! String) {
      throw XmppUploadMisconfiguredException();
    }
    if (put.children.length > _maxSlotHeaders) {
      throw XmppUploadMisconfiguredException(
        'Upload slot has too many headers.',
      );
    }

    final headers = <XmppUploadHeader>[];
    for (final header in _childrenInNamespace(put, 'header', namespace, [
      slot,
      response,
    ])) {
      final rawName = header.attributes['name'];
      if (rawName is! String) continue;
      final name = rawName.replaceAll(_headerNewlines, '');
      if (!_allowedHttpUploadPutHeaders.contains(name.toLowerCase())) continue;
      headers.add(
        XmppUploadHeader(
          name: name,
          value: header.innerText().replaceAll(_headerNewlines, ''),
        ),
      );
    }
    return XmppUploadSlot(
      putUrl: putUrl,
      getUrl: getUrl,
      headers: List.unmodifiable(headers),
    );
  }

  Iterable<mox.XMLNode> _childrenInNamespace(
    mox.XMLNode parent,
    String localName,
    String namespace, [
    List<mox.XMLNode> ancestors = const [],
  ]) sync* {
    for (final child in parent.children) {
      final separator = child.tag.indexOf(':');
      if (separator == 0 || child.tag.substring(separator + 1) != localName) {
        continue;
      }
      final declaration = separator < 0
          ? 'xmlns'
          : 'xmlns:${child.tag.substring(0, separator)}';
      final scope = [
        child,
        parent,
        ...ancestors,
      ].where((scope) => scope.attributes.containsKey(declaration)).firstOrNull;
      final xmlns = scope == null && separator < 0
          ? mox.stanzaXmlns
          : scope?.attributes[declaration];
      if (xmlns == namespace) {
        yield child;
      }
    }
  }
}

final class _XmppChatSendContext {
  const _XmppChatSendContext({required this.chat, required this.connection});

  final Chat chat;
  final XmppConnection connection;

  String get chatId => chat.chatId;

  String get accountJid {
    final value = chat.accountJid;
    if (value == null) {
      throw StateError('XMPP chat $chatId has no owning account.');
    }
    return value;
  }

  String get peerJid {
    final value = chat.peerJid;
    if (value == null) {
      throw StateError('XMPP chat $chatId has no peer.');
    }
    return value;
  }
}

enum _DraftReplicaPreparationStatus {
  ready,
  retryable,
  attachmentUnavailable,
  invalidPayload,
}

enum _DraftSaveKind { edit, send, roomSend }

mixin MessageService on XmppBase, BaseStreamService, BlockingService {
  Stream<
    ({
      UnknownSenderPolicy policy,
      Map<MessageTransport, Set<String>> ownedSenderAddresses,
      Map<({String accountJid, String peerJid}), ChatRequestPlacement>
      placements,
      Map<String, ChatSettingsSyncState> states,
    })
  >
  _chatListQueryInputs();
  final AsyncQueue _roomRetractionRecovery = AsyncQueue();
  final AsyncQueue _messageDeletionOperations = AsyncQueue();
  final AsyncQueue _messageCollectionPublicationQueue = AsyncQueue();

  Future<ChatDeletionSelection> captureChatDeletion(String chatId) =>
      _dbOpReturning<XmppDatabase, ChatDeletionSelection>(
        (db) => db.captureChatDeletion(chatId),
      );

  Future<void> deleteMessagesForMe({
    required String chatId,
    required List<String> messageIds,
  }) => _deleteMessagesLocally(
    ChatDeletionSelection(chatId: chatId, messageIds: messageIds),
  );

  Future<void> _deleteMessagesLocally(
    ChatDeletionSelection selection, {
    bool removeChat = false,
  }) => _messageDeletionOperations.run(() async {
    final epoch = lifecycleEpoch;
    await _dbOp<XmppDatabase>((db) async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      await db.deleteMessagesLocally(
        selection: selection,
        removeChat: removeChat,
      );
    });
  });

  static const int _maxLinkedXmppPendingMutationsPerAccount = 256;

  LinkedXmppConnectionProvider? _linkedXmppConnectionProvider;

  void bindLinkedXmppConnectionProvider(LinkedXmppConnectionProvider provider) {
    final current = _linkedXmppConnectionProvider;
    if (current != null && !identical(current, provider)) {
      throw StateError('A linked XMPP connection provider is already bound.');
    }
    _linkedXmppConnectionProvider = provider;
  }

  Future<bool> _isPersonalCalendarPubSubMigrationComplete();

  String? _draftSourceId;
  ({
    int epoch,
    int stream,
    bool recent,
    bool waitForCatchUp,
    Future<void> tail,
    Future<_DraftSnapshotResult> result,
  })?
  _draftSnapshotTask;
  ({int epoch, int stream, Future<DraftHistoryLoadResult> result})?
  _olderDraftPage;
  AsyncQueue _recentDraftReads = AsyncQueue();
  AsyncQueue _draftSyncOperations = AsyncQueue();
  final Map<Object, DraftMutationOperation> _draftMutationTails = {};
  final _sendingDraftIdsController = StreamController<Set<int>>.broadcast();
  Set<int> _sendingDraftIds = const <int>{};

  Set<int> get sendingDraftIds => _sendingDraftIds;

  Stream<Set<int>> sendingDraftIdsStream() => _sendingDraftIdsController.stream;

  void _publishSendingDraftIds() {
    final ids = <int>{
      for (final entry in _draftMutationTails.entries)
        if (entry.key case (
          epoch: final int epoch,
          draftId: final int id,
        ) when epoch == lifecycleEpoch && entry.value._sending)
          id,
    };
    if (setEquals(ids, _sendingDraftIds)) return;
    _sendingDraftIds = Set<int>.unmodifiable(ids);
    if (!_sendingDraftIdsController.isClosed) {
      _sendingDraftIdsController.add(_sendingDraftIds);
    }
  }

  Future<void> settleDraftMutations({required Object owner}) => Future.wait(
    _draftMutationTails.values
        .toSet()
        .where((operation) => identical(operation._owner, owner))
        .map((operation) => operation._completion.future),
  );

  Future<T> runDraftMutation<T>({
    required int? draftId,
    required Future<T> Function() operation,
    Object? owner,
  }) => _runDraftOperation(
    draftId: draftId,
    sending: false,
    owner: owner,
    operation: (_) => operation(),
  );

  Future<T> runDraftSend<T>({
    required int? draftId,
    required Future<T> Function(DraftMutationOperation operation) operation,
    Object? owner,
  }) => _runDraftOperation(
    draftId: draftId,
    sending: true,
    owner: owner,
    operation: operation,
  );

  Future<T> _runDraftOperation<T>({
    required int? draftId,
    required bool sending,
    required Object? owner,
    required Future<T> Function(DraftMutationOperation) operation,
  }) async {
    final epoch = lifecycleEpoch;
    _requireDraftSession(epoch);
    final key = draftId == null ? null : (epoch: epoch, draftId: draftId);
    final previous = key == null ? null : _draftMutationTails[key];
    if (previous?._sending == true) throw DraftMutationException.sendInProgress;
    final tail = DraftMutationOperation._(epoch, sending, draftId, owner);
    _draftMutationTails[tail] = tail;
    if (key != null) _draftMutationTails[key] = tail;
    if (sending && key != null) _publishSendingDraftIds();
    try {
      if (previous != null) await previous._completion.future;
      _requireDraftSession(epoch);
      tail._phase = _DraftMutationPhase.executing;
      return await operation(tail);
    } finally {
      tail._phase = _DraftMutationPhase.settled;
      tail._completion.complete();
      _draftMutationTails.removeWhere(
        (_, operation) => identical(operation, tail),
      );
      if (sending) _publishSendingDraftIds();
    }
  }

  void _requireActiveDraftSendOperation(
    DraftMutationOperation operation, {
    required int? draftId,
  }) {
    if (!identical(_draftMutationTails[operation], operation) ||
        !operation._sending ||
        operation._phase != _DraftMutationPhase.executing ||
        operation._draftId != draftId) {
      throw StateError(
        'The draft send operation is not active for this service and draft.',
      );
    }
    _requireDraftSession(operation._epoch);
  }

  void _requireDraftNotSending(
    int id, {
    DraftMutationOperation? sendOperation,
  }) {
    if (sendOperation != null) {
      if (sendOperation._draftId == null) {
        _requireActiveDraftSendOperation(sendOperation, draftId: null);
      } else {
        _requireActiveDraftSendOperation(sendOperation, draftId: id);
      }
    }
    final pending = _draftMutationTails[(epoch: lifecycleEpoch, draftId: id)];
    if (pending?._sending == true &&
        pending!._phase == _DraftMutationPhase.executing &&
        !identical(pending, sendOperation)) {
      throw DraftMutationException.sendInProgress;
    }
  }

  void _claimPreparedDraftSend(
    int id,
    DraftMutationOperation? operation, {
    required int? previousDraftId,
  }) {
    if (operation == null) {
      _requireDraftNotSending(id);
      return;
    }
    _requireActiveDraftSendOperation(operation, draftId: previousDraftId);
    final key = (epoch: operation._epoch, draftId: id);
    final pending = _draftMutationTails[key];
    if (pending != null && !identical(pending, operation)) {
      throw DraftMutationException.sendInProgress;
    }
    operation._draftId = id;
    _draftMutationTails[key] = operation;
    _publishSendingDraftIds();
  }

  StreamSubscription<Map<String, String>>? _draftWithdrawalSubscription;
  String? _publishingDraftContentId;
  final _draftEditors = <String, String?>{};
  Set<String> _scheduledDraftSyncIds = <String>{};
  ({int epoch, int stream, Future<void> future})?
  _messageCollectionSnapshotTask;
  final _messageCollectionHistoryQueue = AsyncQueue();
  String? _messageCollectionSourceId;
  int? _pendingMessageCollectionSyncEpoch;
  ({int epoch, Future<void> future})? _messageCollectionPendingLoad;
  final AsyncQueue _messageCollectionPendingOperations = AsyncQueue();
  final Map<String, ({Object version, DateTime readyAt})>
  _pendingMessageCollectionPublishes = {};
  Timer? _messageCollectionPublicationTimer;
  @visibleForTesting
  DateTime Function() messageCollectionSyncNow = DateTime.timestamp;
  static const _recipientRulesPendingItemId = 'recipient-rules:current';
  @visibleForTesting
  Duration messageCollectionMembershipSyncDelay = const Duration(
    milliseconds: 500,
  );
  bool _mdsDisplayedSnapshotInFlight = false;
  final Map<String, MdsDisplayedPayload> _pendingMdsDisplayedByPeer =
      <String, MdsDisplayedPayload>{};
  final Set<({String chatId, String messageId, String? body})>
  _pendingLinkMediaResolutionKeys =
      <({String chatId, String messageId, String? body})>{};
  final Map<String, DateTime> _failedLinkMediaResolutions =
      <String, DateTime>{};

  DraftsPubSubManager? get _draftsManager =>
      _connection.getManager<DraftsPubSubManager>();
  MessageCollectionsPubSubManager? get _messageCollectionsManager =>
      _connection.getManager<MessageCollectionsPubSubManager>();
  MdsDisplayedPubSubManager? get _mdsDisplayedManager =>
      _connection.getManager<MdsDisplayedPubSubManager>();

  Stream<List<Draft>> draftsStream({
    int start = 0,
    int end = basePageItemLimit,
  }) => createPaginatedStream<Draft, XmppDatabase>(
    watchFunction: (db) async => db.watchDrafts(start: start, end: end),
    getFunction: (db) => db.getDrafts(start: start, end: end),
  );

  Stream<List<DraftSyncIssueEntry>> draftSyncIssuesStream() =>
      createSingleItemStream<List<DraftSyncIssueEntry>, XmppDatabase>(
        watchFunction: (db) async => db.watchDraftReplicaSyncIssues(),
      );

  Future<Draft?> loadDraft(int id) async {
    final draft = await _dbOpReturning<XmppDatabase, Draft?>(
      (db) => db.getDraft(id),
    );
    return draft == null ? null : _ensureDraftReplicaValue(draft);
  }

  Future<ResolvedDraft?> loadResolvedDraft(int id) async {
    final draft = await loadDraft(id);
    if (draft == null) {
      return null;
    }
    return resolveDraft(draft);
  }

  Future<ResolvedDraft?> prepareDraftForEditing(int id) async {
    if (_draftMutationTails[(epoch: lifecycleEpoch, draftId: id)]?._sending ==
        true) {
      throw DraftMutationException.sendInProgress;
    }
    _requireDraftNotSending(id);
    var draft = await loadDraft(id);
    if (draft == null) {
      return null;
    }
    if (draft.calendarTaskIcsMessage != null && !draft.hasConflict) {
      draft = await _normalizeCalendarTaskDraft(draft) ?? await loadDraft(id);
      if (draft == null) {
        return null;
      }
    }
    return resolveDraft(draft);
  }

  Future<ResolvedDraft> resolveDraft(Draft draft) async {
    final recipients =
        await _dbOpReturning<XmppDatabase, List<ResolvedDraftRecipient>>(
          (db) => _resolveDraftRecipientsInDb(db, draft.recipients.values),
        );
    final chats = <Chat>[];
    for (final recipient in recipients) {
      final chat = recipient.chat;
      if (chat != null) {
        chats.add(chat);
      }
    }
    final projectedChats = await applyStoredChatSettingsToList(chats);
    var projectedChatIndex = 0;
    final projectedRecipients = <ResolvedDraftRecipient>[];
    for (final recipient in recipients) {
      if (recipient.chat == null) {
        projectedRecipients.add(recipient);
        continue;
      }
      projectedRecipients.add(
        ResolvedDraftRecipient(
          recipient: recipient.recipient,
          chat: projectedChats[projectedChatIndex],
          availability: recipient.availability,
        ),
      );
      projectedChatIndex++;
    }
    return ResolvedDraft(
      draft: draft,
      recipients: List<ResolvedDraftRecipient>.unmodifiable(
        projectedRecipients,
      ),
    );
  }

  Future<List<ResolvedDraftRecipient>> _resolveDraftRecipientsInDb(
    XmppDatabase db,
    Iterable<DraftRecipientData> recipients,
  ) async {
    final resolved = <ResolvedDraftRecipient>[];
    for (final recipient in recipients) {
      if (recipient.isUnresolvedAddressForTransport) {
        resolved.add(
          ResolvedDraftRecipient(
            recipient: recipient,
            chat: null,
            availability: DraftRecipientAvailability.unavailable,
          ),
        );
        continue;
      }
      switch (recipient.kind) {
        case DraftRecipientKind.address:
          final address = recipient.address;
          if (address == null || address.trim().isEmpty) {
            throw const FormatException('Invalid draft address recipient.');
          }
          final room = recipient.transport?.isEmail == true
              ? null
              : await _lookupXmppRoom(db, accountJid: myJid, peerJid: address);
          resolved.add(
            ResolvedDraftRecipient(
              recipient: DraftRecipientData.address(
                address: address.trim(),
                role: recipient.role,
                preferredTransport: recipient.preferredTransport,
                transport: recipient.transport,
              ),
              chat: room?.chat,
              availability: room?.isRoom == true
                  ? DraftRecipientAvailability.room
                  : DraftRecipientAvailability.available,
            ),
          );
        case DraftRecipientKind.xmpp:
          final accountJid = normalizedBareAddressValue(recipient.accountJid);
          final peerJid = normalizedBareAddressValue(recipient.peerJid);
          final transport = recipient.transport;
          if (accountJid == null ||
              peerJid == null ||
              transport == null ||
              !transport.isXmpp) {
            throw const FormatException('Invalid XMPP draft recipient.');
          }
          final chat = await db.getAccountChat(
            accountJid: accountJid,
            peerJid: peerJid,
          );
          final exactChat =
              chat != null &&
                  normalizedBareAddressValue(chat.accountJid) == accountJid &&
                  normalizedBareAddressValue(chat.peerJid) == peerJid &&
                  chat.supportsXmpp
              ? chat
              : null;
          resolved.add(
            ResolvedDraftRecipient(
              recipient: DraftRecipientData.xmpp(
                accountJid: accountJid,
                peerJid: peerJid,
                role: recipient.role,
                preferredTransport: recipient.preferredTransport,
                transport: transport,
              ),
              chat: exactChat,
              availability:
                  exactChat?.isXmppRoom == true ||
                      (exactChat == null &&
                          await db.hasRosterRoom(
                            accountJid: accountJid,
                            peerJid: peerJid,
                          ))
                  ? DraftRecipientAvailability.room
                  : DraftRecipientAvailability.available,
            ),
          );
        case DraftRecipientKind.email:
          final accountAddress = normalizedAddressValue(
            recipient.accountAddress,
          );
          final peerAddress = normalizedAddressValue(recipient.peerAddress);
          final transport = recipient.transport;
          if (accountAddress == null ||
              peerAddress == null ||
              transport == null ||
              !transport.isEmail) {
            throw const FormatException('Invalid email draft recipient.');
          }
          final chat = await db.getDirectChat(
            accountJid: accountAddress,
            peerJid: peerAddress,
          );
          resolved.add(
            ResolvedDraftRecipient(
              recipient: DraftRecipientData.email(
                accountAddress: accountAddress,
                peerAddress: peerAddress,
                role: recipient.role,
                preferredTransport: recipient.preferredTransport,
                transport: transport,
              ),
              chat: chat,
              availability: DraftRecipientAvailability.available,
            ),
          );
        case DraftRecipientKind.legacy:
          resolved.add(await _resolveLegacyDraftRecipientInDb(db, recipient));
      }
    }
    return List<ResolvedDraftRecipient>.unmodifiable(resolved);
  }

  Future<ResolvedDraftRecipient> _resolveLegacyDraftRecipientInDb(
    XmppDatabase db,
    DraftRecipientData recipient,
  ) async {
    final legacyJid = recipient.legacyJid;
    if (legacyJid == null || legacyJid.trim().isEmpty) {
      throw const FormatException('Invalid legacy draft recipient.');
    }
    final peerJid = MessageTransport.xmpp.addressKey(legacyJid);
    final principalJid = normalizedBareAddressValue(myJid);
    if (peerJid != null &&
        principalJid != null &&
        recipient.transport?.isEmail != true) {
      final chat = await db.getAccountChat(
        accountJid: principalJid,
        peerJid: peerJid,
      );
      if (chat != null &&
          normalizedBareAddressValue(chat.accountJid) == principalJid &&
          normalizedBareAddressValue(chat.peerJid) == peerJid &&
          chat.defaultTransport.isXmpp) {
        return ResolvedDraftRecipient(
          recipient: DraftRecipientData.xmpp(
            accountJid: principalJid,
            peerJid: peerJid,
            role: recipient.role,
            transport: chat.defaultTransport,
          ),
          chat: chat,
          availability: chat.isXmppRoom
              ? DraftRecipientAvailability.room
              : DraftRecipientAvailability.available,
        );
      }
    }
    final address = legacyJid.trim();
    return ResolvedDraftRecipient(
      recipient: DraftRecipientData.address(
        address: address,
        role: recipient.role,
        transport: recipient.transport,
      ),
      chat: null,
      availability: DraftRecipientAvailability.available,
    );
  }

  Future<ResolvedDraftRecipient> resolveDraftRecipientForChat({
    required String chatId,
    required MessageTransport transport,
  }) async {
    final db = await database;
    final portable = await _portableDraftRecipientsInDb(db, [
      DraftRecipientSelection.chat(
        chatId: chatId,
        role: 'to',
        transport: transport,
      ),
    ]);
    final resolved = await _resolveDraftRecipientsInDb(db, portable);
    if (resolved.length != 1 || !resolved.single.isAvailable) {
      throw XmppMessageException();
    }
    return resolved.single;
  }

  Future<List<DraftRecipientData>> _portableDraftRecipientsInDb(
    XmppDatabase db,
    Iterable<DraftRecipientSelection> selections,
  ) async {
    final recipients = <DraftRecipientData>[];
    for (final selection in selections) {
      switch (selection.kind) {
        case DraftRecipientSelectionKind.chat:
          final chatId = selection.chatId;
          final role = selection.role;
          if (chatId == null || chatId.trim().isEmpty || role == null) {
            throw const FormatException('Invalid selected draft chat.');
          }
          final chat = await db.getChat(chatId.trim());
          if (chat == null) {
            throw const FormatException('Selected draft chat is unavailable.');
          }
          if (chat.type == ChatType.groupChat) {
            throw const FormatException('Group chat drafts are unsupported.');
          }
          final transport = selection.transport ?? chat.defaultTransport;
          if (transport.isEmail
              ? !chat.supportsEmail &&
                    !chat.supportsEmailOutboundOverrideForDomain(
                      addressDomainPart(chat.accountJid),
                    )
              : !chat.supportsXmpp) {
            throw const FormatException(
              'Selected draft transport is unavailable.',
            );
          }
          if (transport.isXmpp) {
            final accountJid = normalizedBareAddressValue(chat.accountJid);
            final peerJid = normalizedBareAddressValue(chat.peerJid);
            if (accountJid == null || peerJid == null) {
              throw const FormatException(
                'Selected XMPP chat has no portable identity.',
              );
            }
            recipients.add(
              DraftRecipientData.xmpp(
                accountJid: accountJid,
                peerJid: peerJid,
                role: role,
                transport: transport,
                preferredTransport: selection.preferredTransport,
              ),
            );
            continue;
          }
          final accountAddress = normalizedAddressValue(chat.accountJid);
          final peerAddress = normalizedAddressValue(chat.peerJid);
          if (accountAddress == null || peerAddress == null) {
            throw const FormatException(
              'Selected email chat has no portable account identity.',
            );
          }
          recipients.add(
            DraftRecipientData.email(
              accountAddress: accountAddress,
              peerAddress: peerAddress,
              role: role,
              transport: transport,
              preferredTransport: selection.preferredTransport,
            ),
          );
        case DraftRecipientSelectionKind.portable:
          final recipient = selection.portableRecipient;
          if (recipient == null ||
              recipient.kind == DraftRecipientKind.legacy) {
            throw const FormatException('Invalid portable draft recipient.');
          }
          final parsed = DraftRecipientData.fromJson(recipient.toJson());
          if (parsed == null || parsed.kind == DraftRecipientKind.legacy) {
            throw const FormatException('Invalid portable draft recipient.');
          }
          if (parsed.transport?.isEmail != true &&
              (await _lookupXmppRoom(
                db,
                accountJid: parsed.kind == DraftRecipientKind.xmpp
                    ? parsed.accountJid
                    : myJid,
                peerJid: parsed.displayAddress,
              )).isRoom) {
            throw const FormatException('Group chat drafts are unsupported.');
          }
          recipients.add(parsed);
      }
    }
    return DraftRecipients(
      jids: const <String>[],
      storedRecipients: recipients,
    ).values;
  }

  Future<DraftDocument> _portableDraftDocumentInDb(
    XmppDatabase db,
    Draft draft,
  ) async {
    final portableRecipients = <DraftRecipientData>[];
    for (final recipient in draft.recipients.values) {
      if (recipient.kind != DraftRecipientKind.legacy) {
        final parsed = DraftRecipientData.fromJson(recipient.toJson());
        if (parsed == null || parsed.kind == DraftRecipientKind.legacy) {
          throw const FormatException('Invalid portable draft recipient.');
        }
        portableRecipients.add(parsed);
        continue;
      }
      final legacyJid = recipient.legacyJid;
      if (legacyJid == null || legacyJid.trim().isEmpty) {
        throw const FormatException('Invalid legacy draft recipient.');
      }
      final localChat = await db.getChat(legacyJid.trim());
      if (localChat != null) {
        portableRecipients.addAll(
          await _portableDraftRecipientsInDb(db, <DraftRecipientSelection>[
            DraftRecipientSelection.chat(
              chatId: localChat.chatId,
              role: recipient.role,
            ),
          ]),
        );
        continue;
      }
      final resolved = await _resolveDraftRecipientsInDb(
        db,
        <DraftRecipientData>[recipient],
      );
      portableRecipients.add(resolved.single.recipient);
    }
    return DraftDocument(
      recipients: DraftRecipients(
        jids: const <String>[],
        storedRecipients: portableRecipients,
      ).values,
      body: draft.body,
      subject: draft.subject,
      quotingStanzaId: draft.quotingStanzaId,
      quotingOriginId: draft.quotingOriginId,
      quotingMucStanzaId: draft.quotingMucStanzaId,
      quotingEmailMessageId: draft.quotingEmailMessageId,
      quotingEmailAccountJid: draft.quotingEmailAccountJid,
      quoteSnapshot: draft.quoteSnapshot,
      attachmentMetadataIds: draft.attachmentMetadata.values,
      calendarTaskIcsMessage: draft.calendarTaskIcsMessage,
      forwardedBlocks: draft.forwardedBlocks,
      mayHaveBeenSent: draft.mayHaveBeenSent,
    );
  }

  Future<Draft> _ensureDraftReplicaValue(Draft draft) async {
    final sourceId = await _ensureDraftSourceId();
    return _dbOpReturning<XmppDatabase, Draft>(
      (db) =>
          db.transaction(() => _importLocalDraftInDb(db, draft.id, sourceId)),
    );
  }

  Future<Draft> _importLocalDraftInDb(
    XmppDatabase db,
    int draftId,
    String localSourceId,
  ) async {
    var draft = await db.getDraft(draftId);
    if (draft == null) {
      throw DraftMutationException.staleEditor;
    }
    if (draft.causalToken != null) return draft;
    if (draft.syncMetadata.normalizedId.isEmpty) {
      final metadata = DraftSyncMetadata(
        id: uuid.v4(),
        sourceId: localSourceId,
        updatedAt: draft.draftUpdatedAt,
      );
      await db.updateDraftSyncMetadata(
        id: draft.id,
        draftSyncId: metadata.id,
        draftUpdatedAt: metadata.updatedAt,
        draftSourceId: metadata.sourceId,
      );
      draft = draft.copyWithSyncMetadata(metadata);
    }
    final document = DraftDocument.fromDraft(draft);
    final metadata = await db.getFileMetadataForIds(
      document.attachmentMetadataIds,
    );
    final metadataById = <String, FileMetadataData>{
      for (final entry in metadata) entry.id: entry,
    };
    if (document.attachmentMetadataIds.any(
      (id) => !metadataById.containsKey(id),
    )) {
      throw const FormatException(
        'Legacy draft attachment metadata is missing.',
      );
    }
    await db.applyLegacyDraftReplicaValue(
      value: DraftReplicaValue.fromLegacy(
        syncId: draft.draftSyncId,
        sourceId: draft.draftSourceId,
        updatedAt: draft.draftUpdatedAt,
        document: document,
        principalAccountJid: myJid,
      ),
      attachmentMetadata: <FileMetadataData>[
        for (final id in document.attachmentMetadataIds) metadataById[id]!,
      ],
    );
    final imported = await db.getDraft(draft.id);
    if (imported == null) {
      throw StateError('A preserved local draft must remain available.');
    }
    return imported;
  }

  Future<List<String>> availableXmppConversationAccounts() async {
    return List<String>.unmodifiable([
      for (final account in await xmppConversationAccountChoices())
        if (account.isAvailable) account.address,
    ]);
  }

  Future<List<ConversationAccountChoice>>
  xmppConversationAccountChoices() async {
    final principalJid = _validatedNormalizedBareJid(myJid);
    if (principalJid == null) return const [];
    return _dbOpReturning<XmppDatabase, List<ConversationAccountChoice>>((
      db,
    ) async {
      final linkedAccounts = await db.getLinkedXmppAccounts(
        principalJid: principalJid,
      );
      return List<ConversationAccountChoice>.unmodifiable([
        ConversationAccountChoice(
          address: principalJid,
          unavailableReason: _connectionForAccount(principalJid) == null
              ? ConversationAccountUnavailableReason.unavailable
              : null,
        ),
        for (final account in linkedAccounts)
          ConversationAccountChoice(
            address: account.accountJid,
            unavailableReason: !account.enabled
                ? ConversationAccountUnavailableReason.disabled
                : _validatedNormalizedBareJid(account.accountJid) !=
                          account.accountJid ||
                      _connectionForAccount(account.accountJid) == null
                ? ConversationAccountUnavailableReason.unavailable
                : null,
          ),
      ]);
    });
  }

  Future<bool> isKnownXmppRoom({
    required String accountJid,
    required String peerJid,
  }) => _dbOpReturning<XmppDatabase, bool>(
    (db) async => (await _lookupXmppRoom(
      db,
      accountJid: accountJid,
      peerJid: peerJid,
    )).isRoom,
  );

  Future<Chat?> principalRoomForPeer(String address) =>
      _dbOpReturning<XmppDatabase, Chat?>(
        (db) async => (await _lookupXmppRoom(
          db,
          accountJid: myJid,
          peerJid: address,
        )).chat,
      );

  Future<({Chat? chat, bool isRoom})> _lookupXmppRoom(
    XmppDatabase db, {
    required String? accountJid,
    required String peerJid,
  }) async {
    final account = normalizedBareAddressValue(accountJid);
    final peer = validatedRosterAddress(peerJid)?.toLowerCase();
    if (account == null || peer == null) return (chat: null, isRoom: false);
    final chat = await db.getAccountChat(
      type: ChatType.groupChat,
      accountJid: account,
      peerJid: peer,
    );
    if (chat != null && chat.isXmppRoom) return (chat: chat, isRoom: true);
    return (
      chat: null,
      isRoom: await db.hasRosterRoom(accountJid: account, peerJid: peer),
    );
  }

  Future<Chat> ensureXmppChatForPeer({
    required String accountJid,
    required String peerJid,
    bool provisional = false,
    String? existingChatId,
  }) async {
    final principalJid = _validatedNormalizedBareJid(myJid);
    final normalizedAccountJid = _validatedNormalizedBareJid(accountJid);
    final normalizedPeerJid = _validatedNormalizedBareJid(peerJid);
    if (principalJid == null ||
        normalizedAccountJid == null ||
        normalizedPeerJid == null ||
        _connectionForAccount(normalizedAccountJid) == null) {
      throw XmppMessageException();
    }
    return _dbOpReturning<XmppDatabase, Chat>((db) async {
      if (normalizedAccountJid != principalJid) {
        final account = await db.getLinkedXmppAccount(
          principalJid: principalJid,
          accountJid: normalizedAccountJid,
        );
        if (account == null || !account.enabled) {
          throw XmppMessageException();
        }
      }
      return db.transaction(() async {
        if (existingChatId != null) {
          final stored = await db.getStoredChat(existingChatId);
          if (stored == null ||
              stored.accountJid != normalizedAccountJid ||
              stored.peerJid != normalizedPeerJid ||
              stored.archived ||
              stored.isDetachedArchive ||
              stored.type != ChatType.chat ||
              !stored.supportsXmpp) {
            throw XmppMessageException();
          }
        }
        final chat = await db.ensureXmppChat(
          accountJid: normalizedAccountJid,
          peerJid: normalizedPeerJid,
          lastChangeTimestamp: DateTime.timestamp(),
          provisional: provisional,
        );
        if (existingChatId != null && chat.chatId != existingChatId) {
          throw XmppMessageException();
        }
        return chat;
      });
    });
  }

  Future<Chat?> loadChat(String jid) async {
    return applyStoredChatSettings(
      await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(jid)),
    );
  }

  Future<List<Chat>> loadChats({
    int start = 0,
    int end = basePageItemLimit,
  }) async {
    return applyStoredChatSettingsToList(
      await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChats(start: start, end: end),
      ),
    );
  }

  Future<List<Chat>> loadChatsByJids(Iterable<String> jids) async {
    return applyStoredChatSettingsToList(
      await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChatsByIds(jids),
      ),
    );
  }

  Future<List<Message>> loadAllMessagesForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getAllMessagesForChat(jid, filter: filter),
    );
  }

  Future<List<Message>> loadChatMessagesPage(
    String jid, {
    required int start,
    required int end,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getChatMessages(jid, start: start, end: end, filter: filter),
    );
  }

  Future<List<Message>> loadOwnedEmailExportPage({
    required String jid,
    required int offset,
    required int limit,
  }) => _dbOpReturning<XmppDatabase, List<Message>>(
    (db) => db.getOwnedEmailExportPage(jid, offset, limit),
  );

  Future<int> countOwnedEmailExportRows(String jid) =>
      _dbOpReturning<XmppDatabase, int>(
        (db) => db.countOwnedEmailExportRows(jid),
      );

  Future<int> countChatMessages(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  }) async {
    return _dbOpReturning<XmppDatabase, int>(
      (db) => db.countChatMessages(
        jid,
        filter: filter,
        includePseudoMessages: includePseudoMessages,
      ),
    );
  }

  Future<int> countChatMessagesThrough(
    String jid, {
    required DateTime throughTimestamp,
    required String throughMessageId,
    int? throughDeltaMsgId,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, int>(
      (db) => db.countChatMessagesThrough(
        jid,
        throughTimestamp: throughTimestamp,
        throughMessageId: throughMessageId,
        throughDeltaMsgId: throughDeltaMsgId,
        filter: filter,
      ),
    );
  }

  Future<Message?> loadOldestUnreadMessageForChat(
    Chat chat, {
    String? selfJid,
    String? emailSelfJid,
    String? myOccupantJid,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getOldestUnreadMessageForChat(
        chat.chatId,
        selfJid: selfJid,
        emailSelfJid: emailSelfJid,
        isGroupChat: chat.type == ChatType.groupChat,
        myOccupantJid: myOccupantJid,
        filter: filter,
      ),
    );
  }

  Future<List<String>> persistDraftAttachmentMetadata(
    Iterable<Attachment> attachments,
  ) async {
    if (attachments.isEmpty) {
      return const <String>[];
    }
    final List<String> metadataIds = <String>[];
    for (final attachment in attachments) {
      final metadataId = await _persistDraftAttachmentMetadata(attachment);
      metadataIds.add(metadataId);
    }
    return List.unmodifiable(metadataIds);
  }

  Future<List<String>> cloneDraftAttachmentMetadata(
    Iterable<String> sourceMetadataIds,
  ) async {
    final sourceIds = <String>[];
    final seen = <String>{};
    for (final sourceMetadataId in sourceMetadataIds) {
      final normalized = sourceMetadataId.trim();
      if (normalized.isEmpty || !seen.add(normalized)) {
        continue;
      }
      sourceIds.add(normalized);
    }
    if (sourceIds.isEmpty) {
      return const <String>[];
    }
    final clonedIds = <String>[];
    await _dbOp<XmppDatabase>((db) async {
      await db.transaction(() async {
        for (final sourceId in sourceIds) {
          final source = await db.getFileMetadata(sourceId);
          if (source == null) {
            continue;
          }
          final clone = source.copyWith(id: uuid.v4());
          await db.saveFileMetadata(clone);
          clonedIds.add(clone.id);
        }
      });
    });
    return List<String>.unmodifiable(clonedIds);
  }

  Future<ResolvedDraft?> duplicateDraft({
    required int id,
    required DraftCausalToken causalToken,
  }) async {
    final actorId = await _ensureDraftSourceId();
    final draftSyncId = uuid.v4();
    final duplicated = await _dbOpReturning<XmppDatabase, Draft?>(
      (db) => db.transaction(() async {
        final current = await db.getDraft(id);
        if (current == null ||
            current.hasConflict ||
            current.syncMetadata.normalizedId != causalToken.draftId ||
            !await db.draftCausalTokenIsCurrent(id: id, token: causalToken)) {
          return null;
        }
        final clonedMetadata = <FileMetadataData>[];
        for (final metadataId in current.attachmentMetadata.values) {
          final metadata = await db.getFileMetadata(metadataId);
          if (metadata == null) {
            throw StateError('Cannot duplicate incomplete draft attachments.');
          }
          clonedMetadata.add(metadata.copyWith(id: uuid.v4()));
        }
        final clonedMetadataIds = clonedMetadata
            .map((metadata) => metadata.id)
            .toList(growable: false);
        final document = (await _portableDraftDocumentInDb(
          db,
          current,
        )).withAttachmentMetadataIds(clonedMetadataIds);
        final result = await db.saveDraftReplicaValue(
          id: null,
          draftSyncId: draftSyncId,
          itemId: DraftReplicaValue.itemIdFor(
            draftSyncId: draftSyncId,
            actorId: actorId,
          ),
          actorId: actorId,
          observedToken: null,
          createdAt: DateTime.timestamp().toUtc(),
          document: document,
          attachmentMetadata: clonedMetadata,
          autosaveEnabled: current.autosaveEnabled,
        );
        return result.draft;
      }),
    );
    if (duplicated == null) {
      return null;
    }
    _scheduleDraftSync(duplicated.syncMetadata.normalizedId);
    return loadResolvedDraft(duplicated.id);
  }

  Future<ResolvedDraft> duplicateDraftSnapshot({
    required int? sourceDraftId,
    required DraftCausalToken? sourceCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String body,
    String? subject,
    String? quotingStanzaId,
    String? quotingOriginId,
    String? quotingMucStanzaId,
    String? quotingEmailMessageId,
    String? quotingEmailAccountJid,
    DraftQuoteSnapshot? quoteSnapshot,
    List<Attachment> attachments = const <Attachment>[],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool autosaveEnabled = false,
  }) async {
    final actorId = await _ensureDraftSourceId();
    final draftSyncId = uuid.v4();
    final committedAttachments = <ComposerAttachmentCommit>[];
    var draftPersisted = false;
    try {
      final duplicated = await _dbOpReturning<XmppDatabase, Draft>(
        (db) => db.transaction(() async {
          if ((sourceDraftId == null) != (sourceCausalToken == null)) {
            throw const FormatException(
              'A duplicate source requires both its draft and causal token.',
            );
          }
          final Draft? source;
          if (sourceDraftId != null) {
            source = await db.getDraft(sourceDraftId);
            if (source == null ||
                source.hasConflict ||
                source.syncMetadata.normalizedId !=
                    sourceCausalToken!.draftId ||
                !await db.draftCausalTokenIsCurrent(
                  id: sourceDraftId,
                  token: sourceCausalToken,
                )) {
              throw DraftMutationException.staleEditor;
            }
          } else {
            source = null;
          }
          final draftRecipients = await _portableDraftRecipientsInDb(
            db,
            recipients,
          );
          final clonedMetadata = <FileMetadataData>[];
          for (final metadata in preservedAttachmentMetadata) {
            final stored = await db.getFileMetadata(metadata.id);
            clonedMetadata.add(
              (stored ?? metadata.withLocalPath(null)).copyWith(id: uuid.v4()),
            );
          }
          for (final attachment in attachments) {
            final sourceMetadataId = attachment.metadataId?.trim();
            final sourceMetadata =
                sourceMetadataId == null || sourceMetadataId.isEmpty
                ? null
                : await db.getFileMetadata(sourceMetadataId);
            final cloneId = uuid.v4();
            clonedMetadata.add(
              await _attachmentMetadataForPersistenceInDb(
                db,
                attachment.copyWith(
                  sourceMetadata: sourceMetadata?.copyWith(id: cloneId),
                  metadataId: cloneId,
                ),
                committedAttachments: committedAttachments,
              ),
            );
          }
          final quoteTarget = DraftQuoteTarget.fromDraft(
            stanzaId: quotingStanzaId,
            originId: quotingOriginId,
            mucStanzaId: quotingMucStanzaId,
            emailMessageId: quotingEmailMessageId,
            emailAccountJid: quotingEmailAccountJid,
            snapshot: quoteSnapshot,
          );
          final document = DraftDocument(
            recipients: draftRecipients,
            body: body,
            subject: subject,
            quotingStanzaId: quoteTarget?.stanzaId,
            quotingOriginId: quoteTarget?.originId,
            quotingMucStanzaId: quoteTarget?.mucStanzaId,
            quotingEmailMessageId: quoteTarget?.emailMessageId,
            quotingEmailAccountJid: quoteTarget?.emailAccountJid,
            quoteSnapshot: quoteTarget?.snapshot,
            attachmentMetadataIds: clonedMetadata
                .map((metadata) => metadata.id)
                .toList(growable: false),
            forwardedBlocks: forwardedBlocks,
            mayHaveBeenSent: source?.mayHaveBeenSent == true,
          );
          final result = await db.saveDraftReplicaValue(
            id: null,
            draftSyncId: draftSyncId,
            itemId: DraftReplicaValue.itemIdFor(
              draftSyncId: draftSyncId,
              actorId: actorId,
            ),
            actorId: actorId,
            observedToken: null,
            createdAt: DateTime.timestamp().toUtc(),
            document: document,
            attachmentMetadata: clonedMetadata,
            autosaveEnabled: autosaveEnabled,
          );
          return result.draft;
        }),
      );
      draftPersisted = true;
      _scheduleDraftSync(duplicated.syncMetadata.normalizedId);
      return await resolveDraft(duplicated);
    } on XmppException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on ComposerAttachmentStagingException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    } on FileSystemException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on FormatException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on DraftMutationException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    }
  }

  void openDraftEditor(String ownerId, DraftCausalToken? token) {
    _draftEditors[ownerId] = token?.draftId;
    if (_publishingDraftContentId == token?.draftId) {
      _publishingDraftContentId = null;
    }
  }

  void closeDraftEditor(String ownerId) {
    final syncId = _draftEditors.remove(ownerId);
    if (syncId != null && !_draftEditors.containsValue(syncId)) {
      _scheduleDraftSync(syncId);
    }
  }

  Future<Draft> saveDraft({
    String? editorId,
    int? id,
    DraftCausalToken? baseCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String body,
    String? subject,
    String? quotingStanzaId,
    String? quotingOriginId,
    String? quotingMucStanzaId,
    String? quotingEmailMessageId,
    String? quotingEmailAccountJid,
    DraftQuoteSnapshot? quoteSnapshot,
    List<Attachment> attachments = const <Attachment>[],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool autoSave = false,
    String? emailWatermark,
    bool autosaveEnabled = false,
  }) => _saveDraft(
    kind: _DraftSaveKind.edit,
    editorId: editorId,
    id: id,
    baseCausalToken: baseCausalToken,
    recipients: recipients,
    body: body,
    subject: subject,
    quotingStanzaId: quotingStanzaId,
    quotingOriginId: quotingOriginId,
    quotingMucStanzaId: quotingMucStanzaId,
    quotingEmailMessageId: quotingEmailMessageId,
    quotingEmailAccountJid: quotingEmailAccountJid,
    quoteSnapshot: quoteSnapshot,
    attachments: attachments,
    preservedAttachmentMetadata: preservedAttachmentMetadata,
    forwardedBlocks: forwardedBlocks,
    autoSave: autoSave,
    emailWatermark: emailWatermark,
    autosaveEnabled: autosaveEnabled,
  );

  Future<DraftSendCheckpoint?> prepareDraftForSend({
    int? id,
    DraftCausalToken? baseCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String body,
    String? subject,
    String? quotingStanzaId,
    String? quotingOriginId,
    String? quotingMucStanzaId,
    String? quotingEmailMessageId,
    String? quotingEmailAccountJid,
    DraftQuoteSnapshot? quoteSnapshot,
    List<Attachment> attachments = const <Attachment>[],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool submissionBlocked = false,
    bool autosaveEnabled = false,
    DraftMutationOperation? sendOperation,
  }) async {
    if (sendOperation != null) {
      _requireActiveDraftSendOperation(sendOperation, draftId: id);
    }
    if ((id == null) != (baseCausalToken == null)) {
      throw DraftMutationException.staleEditor;
    }
    final containsRoom = await _dbOpReturning<XmppDatabase, bool>((db) async {
      String? account;
      for (final recipient in recipients) {
        if (recipient.kind != DraftRecipientSelectionKind.chat) continue;
        final chatId = recipient.chatId;
        if (chatId == null) throw const FormatException('Missing draft chat.');
        final chat = await db.getChat(chatId);
        if (chat == null || chat.type != ChatType.groupChat) continue;
        if (chat.isXmppRoom && (id != null || recipients.length != 1)) {
          throw XmppMessageException();
        }
        final owner = validatedBareAddress(chat.accountJid);
        if (owner == null || (account != null && owner != account)) {
          throw XmppMessageException();
        }
        account = owner;
      }
      return account != null;
    });
    if (containsRoom && id == null) return null;
    final saved = await _saveDraft(
      kind: submissionBlocked
          ? _DraftSaveKind.edit
          : containsRoom
          ? _DraftSaveKind.roomSend
          : _DraftSaveKind.send,
      autoSave: submissionBlocked,
      id: id,
      baseCausalToken: baseCausalToken,
      recipients: recipients,
      body: body,
      subject: subject,
      quotingStanzaId: quotingStanzaId,
      quotingOriginId: quotingOriginId,
      quotingMucStanzaId: quotingMucStanzaId,
      quotingEmailMessageId: quotingEmailMessageId,
      quotingEmailAccountJid: quotingEmailAccountJid,
      quoteSnapshot: quoteSnapshot,
      attachments: attachments,
      preservedAttachmentMetadata: preservedAttachmentMetadata,
      forwardedBlocks: forwardedBlocks,
      autosaveEnabled: autosaveEnabled,
      sendOperation: sendOperation,
    );
    return containsRoom
        ? DraftSendCheckpoint.withoutRecipients(saved)
        : DraftSendCheckpoint.savedContents(saved);
  }

  Future<DraftSendCheckpoint> markDraftNotSubmitted(
    DraftSendCheckpoint checkpoint, {
    required DraftCausalToken? previous,
    required DraftMutationOperation sendOperation,
  }) async {
    final draft = checkpoint.draft;
    final token = draft.causalToken;
    if (previous?.mayHaveBeenSent == true ||
        !draft.mayHaveBeenSent ||
        token == null ||
        token.headDot == null) {
      return checkpoint;
    }
    _requireActiveDraftSendOperation(sendOperation, draftId: draft.id);
    try {
      return await _dbOpReturning<XmppDatabase, DraftSendCheckpoint>(
        (db) => db.transaction(() async {
          final value = await db.getDraftReplicaValue(token.headItemIds.single);
          if (value == null ||
              !value.isLocalCheckpoint ||
              value.dot != token.headDot ||
              value.document?.lastSendAttempt != value.dot) {
            return checkpoint;
          }
          final unsent = value.copyWith(
            counter: value.counter + 1,
            causalContext: value.fullContext,
            createdAt: DateTime.timestamp().toUtc(),
            document:
                DraftDocument.fromDraft(
                  draft.copyWith(mayHaveBeenSent: false),
                ).withSendHistory(
                  sentRevisions: value.sentRevisions,
                  lastSendAttempt: null,
                ),
          );
          _requireDraftSession(sendOperation._epoch);
          if (!await _applyDraftWithStoredAttachments(db, unsent)) {
            return checkpoint;
          }
          final saved = unsent.toDraftSnapshot(
            id: draft.id,
            autosaveEnabled: draft.autosaveEnabled,
          );
          return checkpoint.recipientsSaved
              ? DraftSendCheckpoint.savedContents(saved)
              : DraftSendCheckpoint.withoutRecipients(saved);
        }),
      );
    } on XmppException catch (error, stackTrace) {
      _log.warning(
        'Could not clear the draft send warning.',
        error,
        stackTrace,
      );
      return checkpoint;
    }
  }

  Future<Draft> _saveDraft({
    String? editorId,
    required _DraftSaveKind kind,
    required int? id,
    required DraftCausalToken? baseCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String? body,
    required String? subject,
    required String? quotingStanzaId,
    required String? quotingOriginId,
    required String? quotingMucStanzaId,
    required String? quotingEmailMessageId,
    required String? quotingEmailAccountJid,
    required DraftQuoteSnapshot? quoteSnapshot,
    required List<Attachment> attachments,
    required List<FileMetadataData> preservedAttachmentMetadata,
    required List<DraftForwardedBlock> forwardedBlocks,
    bool autoSave = false,
    String? emailWatermark,
    required bool autosaveEnabled,
    DraftMutationOperation? sendOperation,
  }) async {
    if (sendOperation != null) {
      _requireActiveDraftSendOperation(sendOperation, draftId: id);
    }
    if (id != null) _requireDraftNotSending(id, sendOperation: sendOperation);
    final showSaveNotice = kind == _DraftSaveKind.edit && !autoSave;
    if (showSaveNotice) emitXmppOperation(_draftSaveStartEvent);
    var draftSaveSucceeded = false;
    try {
      var existingDraft = id == null
          ? null
          : await _dbOpReturning<XmppDatabase, Draft?>((db) => db.getDraft(id));
      if (existingDraft != null && existingDraft.causalToken == null) {
        existingDraft = await _ensureDraftReplicaValue(existingDraft);
      }
      if (baseCausalToken != null &&
          (baseCausalToken.draftId.trim().isEmpty ||
              baseCausalToken.headItemIds.isEmpty)) {
        throw const FormatException('Invalid draft causal token.');
      }
      if (existingDraft != null && baseCausalToken == null) {
        throw const FormatException(
          'Existing draft save requires its causal token.',
        );
      }
      final opened = baseCausalToken?.headDot;
      if (baseCausalToken != null && opened == null) {
        throw DraftMutationException.staleEditor;
      }
      final actorId = await _ensureDraftSourceId();
      final draftSyncId = switch ((baseCausalToken, existingDraft)) {
        (final token?, _) => token.draftId.trim(),
        (null, null) => uuid.v4(),
        (null, Draft()) => throw const FormatException(
          'Existing draft save requires its causal token.',
        ),
      };
      if (existingDraft != null &&
          existingDraft.syncMetadata.normalizedId != draftSyncId) {
        throw const FormatException(
          'Draft causal token belongs to another draft.',
        );
      }
      if (editorId != null && _draftEditors.containsKey(editorId)) {
        _draftEditors[editorId] = draftSyncId;
      }
      final quoteTarget = DraftQuoteTarget.fromDraft(
        stanzaId: quotingStanzaId,
        originId: quotingOriginId,
        mucStanzaId: quotingMucStanzaId,
        emailMessageId: quotingEmailMessageId,
        emailAccountJid: quotingEmailAccountJid,
        snapshot: quoteSnapshot,
      );
      final committedAttachments = <ComposerAttachmentCommit>[];
      late final ({
        DraftAttachmentMetadataIds attachmentMetadata,
        bool createdRevision,
        Set<String> retiredMetadataIds,
        Draft draft,
      })
      draftSave;
      try {
        draftSave =
            await _dbOpReturning<
              XmppDatabase,
              ({
                DraftAttachmentMetadataIds attachmentMetadata,
                bool createdRevision,
                Set<String> retiredMetadataIds,
                Draft draft,
              })
            >(
              (db) => db.transaction(() async {
                if (id != null) {
                  _requireDraftNotSending(id, sendOperation: sendOperation);
                }
                final stored = id == null ? null : await db.getDraft(id);
                if (stored != null && stored.draftSyncId != draftSyncId) {
                  throw DraftMutationException.staleEditor;
                }
                final current = stored == null && id != null
                    ? await db.getDraftBySyncId(draftSyncId)
                    : stored;
                final currentHeads = await db.getDraftReplicaValues(
                  draftSyncId,
                );
                if (kind != _DraftSaveKind.edit &&
                    opened != null &&
                    !currentHeads.any(
                      (head) =>
                          head.fullContext.contains(opened) &&
                          (current != null ||
                              head.kind == DraftReplicaKind.sent),
                    )) {
                  throw DraftMutationException.staleEditor;
                }
                final editorRevision = currentHeads
                    .where((head) => head.dot == opened)
                    .firstOrNull;
                final baseDocument = editorRevision?.document;
                final draftRecipients = kind == _DraftSaveKind.roomSend
                    ? const <DraftRecipientData>[]
                    : await _portableDraftRecipientsInDb(db, recipients);
                final preservedMetadataIds = DraftAttachmentMetadataIds(
                  preservedAttachmentMetadata
                      .map((metadata) => metadata.id)
                      .toList(growable: false),
                ).values;
                final baseAttachmentMetadataIds = kind == _DraftSaveKind.edit
                    ? baseDocument?.attachmentMetadataIds ?? const <String>[]
                    : const <String>[];
                final preservedMetadata = await db.getFileMetadataForIds(
                  preservedMetadataIds,
                );
                final attachmentMetadataById = <String, FileMetadataData>{
                  for (final metadata in preservedAttachmentMetadata)
                    metadata.id: metadata.withLocalPath(null),
                  for (final metadata in preservedMetadata)
                    metadata.id: metadata,
                };
                if (preservedMetadataIds.any(
                  (metadataId) =>
                      !attachmentMetadataById.containsKey(metadataId),
                )) {
                  throw const FormatException(
                    'Preserved draft attachment metadata is missing.',
                  );
                }
                final providedMetadataIds = <String>[];
                for (final attachment in attachments) {
                  final metadata = await _attachmentMetadataForPersistenceInDb(
                    db,
                    attachment,
                    committedAttachments: committedAttachments,
                  );
                  attachmentMetadataById[metadata.id] = metadata;
                  if (!providedMetadataIds.contains(metadata.id)) {
                    providedMetadataIds.add(metadata.id);
                  }
                }
                final includedMetadataIds = <String>{
                  ...preservedMetadataIds,
                  ...providedMetadataIds,
                };
                final orderedMetadataIds = <String>[];
                for (final metadataId in baseAttachmentMetadataIds) {
                  if (includedMetadataIds.contains(metadataId)) {
                    orderedMetadataIds.add(metadataId);
                  }
                }
                for (final metadataId in <String>[
                  ...preservedMetadataIds,
                  ...providedMetadataIds,
                ]) {
                  if (!orderedMetadataIds.contains(metadataId)) {
                    orderedMetadataIds.add(metadataId);
                  }
                }
                final attachmentMetadataRows = orderedMetadataIds
                    .map((metadataId) => attachmentMetadataById[metadataId]!)
                    .toList(growable: false);
                final attachmentMetadata = DraftAttachmentMetadataIds(
                  orderedMetadataIds,
                );
                final document = DraftDocument(
                  recipients: draftRecipients,
                  body: body,
                  subject: subject,
                  quotingStanzaId: quoteTarget?.stanzaId,
                  quotingOriginId: quoteTarget?.originId,
                  quotingMucStanzaId: quoteTarget?.mucStanzaId,
                  quotingEmailMessageId: quoteTarget?.emailMessageId,
                  quotingEmailAccountJid: quoteTarget?.emailAccountJid,
                  quoteSnapshot: quoteTarget?.snapshot,
                  attachmentMetadataIds: attachmentMetadata.values,
                  forwardedBlocks: forwardedBlocks,
                  mayHaveBeenSent:
                      kind != _DraftSaveKind.edit ||
                      baseCausalToken?.mayHaveBeenSent == true,
                );
                if (autoSave &&
                    current == null &&
                    !document.hasContent(emailWatermark: emailWatermark)) {
                  throw DraftMutationException.draftUnavailable;
                }
                Draft? unchanged;
                if (kind == _DraftSaveKind.edit &&
                    current != null &&
                    opened != null &&
                    editorRevision?.isLocalCheckpoint != true) {
                  if (baseDocument?.hasSameContent(
                        document,
                        includeSendHistory: false,
                      ) ==
                      true) {
                    unchanged = editorRevision!
                        .toDraftSnapshot(
                          id: current.id,
                          autosaveEnabled: current.autosaveEnabled,
                        )
                        .copyWith(draftCausalContext: baseCausalToken!.context);
                  } else if (!current.hasConflict &&
                      DraftDocument.fromDraft(
                        current,
                      ).hasSameContent(document)) {
                    unchanged =
                        current.draftCausalContext.nextCounter(actorId) ==
                            baseCausalToken!.context.nextCounter(actorId)
                        ? current.copyWith(
                            draftCausalContext: baseCausalToken.context,
                            draftSourceId: opened.actorId,
                            draftHeadItemIds: baseCausalToken.headItemIds
                                .toList(),
                          )
                        : current;
                  }
                }
                if (unchanged != null) {
                  for (final metadata in attachmentMetadataRows) {
                    await db.saveFileMetadata(metadata);
                  }
                  _requireDraftNotSending(
                    unchanged.id,
                    sendOperation: sendOperation,
                  );
                  return (
                    attachmentMetadata: attachmentMetadata,
                    createdRevision: false,
                    retiredMetadataIds: const <String>{},
                    draft: unchanged,
                  );
                }
                final retiredMetadataIds = await _draftReplicaAttachmentIds(
                  db,
                  draftSyncId,
                );
                final result = await db.saveDraftReplicaValue(
                  id: id,
                  draftSyncId: draftSyncId,
                  itemId: DraftReplicaValue.itemIdFor(
                    draftSyncId: draftSyncId,
                    actorId: actorId,
                  ),
                  actorId: actorId,
                  observedToken: baseCausalToken,
                  preparingSend: kind != _DraftSaveKind.edit,
                  createdAt: DateTime.timestamp().toUtc(),
                  document: document,
                  attachmentMetadata: attachmentMetadataRows,
                  autosaveEnabled: current?.autosaveEnabled ?? autosaveEnabled,
                );
                _claimPreparedDraftSend(
                  result.draft.id,
                  sendOperation,
                  previousDraftId: id,
                );
                return (
                  attachmentMetadata: attachmentMetadata,
                  createdRevision: true,
                  retiredMetadataIds: retiredMetadataIds,
                  draft: result.value.toDraftSnapshot(
                    id: result.draft.id,
                    autosaveEnabled: result.draft.autosaveEnabled,
                  ),
                );
              }),
            );
      } on XmppException {
        await _deleteCommittedComposerAttachments(committedAttachments);
        rethrow;
      } on ComposerAttachmentStagingException {
        await _deleteCommittedComposerAttachments(committedAttachments);
        rethrow;
      } on FileSystemException {
        await _deleteCommittedComposerAttachments(committedAttachments);
        rethrow;
      } on FormatException {
        await _deleteCommittedComposerAttachments(committedAttachments);
        rethrow;
      } on DraftMutationException {
        await _deleteCommittedComposerAttachments(committedAttachments);
        rethrow;
      }
      final attachmentMetadata = draftSave.attachmentMetadata;
      if (sendOperation != null) _requireDraftSession(sendOperation._epoch);
      final staleMetadataIds = draftSave.createdRevision
          ? (existingDraft?.attachmentMetadata ??
                    DraftAttachmentMetadataIds(const <String>[]))
                .staleComparedTo(attachmentMetadata.values)
          : const <String>[];
      draftSaveSucceeded = true;
      if (draftSave.createdRevision &&
          kind == _DraftSaveKind.edit &&
          !_draftEditors.containsValue(draftSyncId)) {
        _scheduleDraftSync(draftSave.draft.syncMetadata.normalizedId);
      }
      _scheduleDraftCleanup(
        metadataIds: <String>{
          ...staleMetadataIds,
          ...draftSave.retiredMetadataIds,
        },
      );
      return draftSave.draft;
    } finally {
      if (showSaveNotice) {
        emitXmppOperation(
          draftSaveSucceeded ? _draftSaveSuccessEvent : _draftSaveFailureEvent,
        );
      }
    }
  }

  Future<void> markDraftSent(
    Draft preparedDraft, {
    DraftMutationOperation? sendOperation,
  }) async {
    if (sendOperation != null) {
      _requireActiveDraftSendOperation(
        sendOperation,
        draftId: preparedDraft.id,
      );
    }
    final causalToken = preparedDraft.causalToken;
    if (causalToken == null) {
      throw const FormatException('Prepared draft has no causal token.');
    }
    try {
      await deleteDraft(
        id: preparedDraft.id,
        kind: DraftReplicaKind.sent,
        baseCausalToken: causalToken,
        sendOperation: sendOperation,
      );
    } on DraftMutationException catch (error) {
      if (error != DraftMutationException.staleEditor) rethrow;
    }
  }

  Future<Draft?> appendDraftAttachment({
    required int draftId,
    required DraftCausalToken causalToken,
    required Attachment attachment,
  }) async {
    _requireDraftNotSending(draftId);
    emitXmppOperation(_draftSaveStartEvent);
    final committedAttachments = <ComposerAttachmentCommit>[];
    var draftPersisted = false;
    var operationSucceeded = false;
    try {
      final base = await _dbOpReturning<XmppDatabase, Draft?>((db) async {
        final current = await db.getDraft(draftId);
        if (current == null ||
            current.syncMetadata.normalizedId != causalToken.draftId ||
            !await db.draftCausalTokenIsCurrent(
              id: draftId,
              token: causalToken,
            )) {
          return null;
        }
        return current;
      });
      if (base == null) {
        return null;
      }
      final metadata = await _dbOpReturning<XmppDatabase, FileMetadataData>(
        (db) => _attachmentMetadataForPersistenceInDb(
          db,
          attachment,
          committedAttachments: committedAttachments,
        ),
      );
      final sourceId = await _ensureDraftSourceId();
      final draft = await _dbOpReturning<XmppDatabase, Draft>(
        (db) => db.transaction(() async {
          _requireDraftNotSending(draftId);
          if (!await db.draftCausalTokenIsCurrent(
            id: draftId,
            token: causalToken,
          )) {
            throw DraftMutationException.staleEditor;
          }
          final attachmentMetadataIds = <String>[
            ...base.attachmentMetadataIds,
            metadata.id,
          ];
          final existingMetadata = await db.getFileMetadataForIds(
            base.attachmentMetadataIds,
          );
          final existingMetadataById = <String, FileMetadataData>{
            for (final item in existingMetadata) item.id: item,
          };
          final attachmentMetadata = <FileMetadataData>[];
          for (final metadataId in attachmentMetadataIds) {
            if (metadataId == metadata.id) {
              attachmentMetadata.add(metadata);
              continue;
            }
            final existing = existingMetadataById[metadataId];
            if (existing == null) {
              throw const FormatException(
                'Draft attachment metadata is missing.',
              );
            }
            attachmentMetadata.add(existing);
          }
          final document = DraftDocument.fromDraft(
            base,
          ).withAttachmentMetadataIds(attachmentMetadataIds);
          final updated = await db.saveDraftReplicaValue(
            id: base.id,
            draftSyncId: causalToken.draftId,
            itemId: DraftReplicaValue.itemIdFor(
              draftSyncId: causalToken.draftId,
              actorId: sourceId,
            ),
            actorId: sourceId,
            observedToken: causalToken,
            createdAt: DateTime.timestamp().toUtc(),
            document: document,
            attachmentMetadata: attachmentMetadata,
            autosaveEnabled: base.autosaveEnabled,
          );
          _requireDraftNotSending(draftId);
          return updated.draft;
        }),
      );
      draftPersisted = true;
      operationSucceeded = true;
      _scheduleDraftSync(draft.syncMetadata.normalizedId);
      return draft;
    } on XmppException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on ComposerAttachmentStagingException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    } on FileSystemException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on DraftMutationException {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } finally {
      emitXmppOperation(
        operationSucceeded ? _draftSaveSuccessEvent : _draftSaveFailureEvent,
      );
    }
  }

  Future<void> updateDraftAutosaveEnabled({
    required int id,
    required bool enabled,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.transaction(() async {
        _requireDraftNotSending(id);
        await db.updateDraftAutosaveEnabled(id: id, enabled: enabled);
        _requireDraftNotSending(id);
      }),
    );
  }

  Future<List<Attachment>> loadDraftAttachments(
    List<String> metadataIds,
  ) async {
    if (metadataIds.isEmpty) return const [];
    final attachments = <Attachment>[];
    for (final rawMetadataId in metadataIds) {
      final metadataId = rawMetadataId.trim();
      if (metadataId.isEmpty || isLinkMediaFileMetadata(metadataId)) {
        continue;
      }
      final metadata = await _dbOpReturning<XmppDatabase, FileMetadataData?>(
        (db) => db.getFileMetadata(metadataId),
      );
      if (metadata == null) {
        continue;
      }
      try {
        final localPath = metadata.path;
        final source = localPath != null && await File(localPath).exists()
            ? (path: localPath, fromDraftCopy: false)
            : await _loadInboundAttachmentFile(
                metadataId: metadata.id,
                draftSource: true,
              );
        if (source == null) continue;
        final sourceFile = File(source.path);
        if (!await sourceFile.exists()) {
          continue;
        }
        final size = metadata.sizeBytes ?? await sourceFile.length();
        attachments.add(
          Attachment(
            path: source.path,
            fromDraftCopy: source.fromDraftCopy,
            fileName: metadata.filename,
            sizeBytes: size,
            mimeType: metadata.mimeType,
            width: metadata.width,
            height: metadata.height,
            metadataId: metadata.id,
            sourceMetadata: metadata,
          ),
        );
      } on XmppException {
        continue;
      } on FileSystemException {
        continue;
      }
    }
    return attachments;
  }

  Future<Draft?> deleteDraft({
    required int id,
    DraftReplicaKind kind = DraftReplicaKind.discarded,
    DraftCausalToken? baseCausalToken,
    DraftMutationOperation? sendOperation,
  }) async {
    if (sendOperation != null) {
      _requireActiveDraftSendOperation(sendOperation, draftId: id);
    }
    _requireDraftNotSending(id, sendOperation: sendOperation);
    final draft = await loadDraft(id);
    if (draft == null) {
      return null;
    }
    if (baseCausalToken != null &&
        baseCausalToken.draftId != draft.syncMetadata.normalizedId) {
      throw const FormatException(
        'Draft causal token belongs to another draft.',
      );
    }
    if (kind == DraftReplicaKind.sent && baseCausalToken == null) {
      throw const FormatException('Sent draft value requires its base.');
    }
    final actorId = await _ensureDraftSourceId();
    final result =
        await _withDraftReplicaCleanup<
          ({Draft? draft, DraftReplicaValue value})?
        >(
          syncId: draft.syncMetadata.normalizedId,
          operation: (db) async {
            _requireDraftNotSending(id, sendOperation: sendOperation);
            final removed = await db.removeDraftWithReplicaValue(
              id: id,
              draftSyncId: draft.syncMetadata.normalizedId,
              itemId: DraftReplicaValue.itemIdFor(
                draftSyncId: draft.syncMetadata.normalizedId,
                actorId: actorId,
              ),
              actorId: actorId,
              createdAt: DateTime.timestamp().toUtc(),
              kind: kind,
              observedToken: baseCausalToken,
            );
            _requireDraftNotSending(id, sendOperation: sendOperation);
            return removed;
          },
        );
    if (result == null) {
      return null;
    }
    final removed = result.draft == null ? draft : null;
    if (removed != null) {
      _scheduleDraftCleanup(metadataIds: removed.attachmentMetadata.values);
    }
    if (!result.value.isLocalOnly) _scheduleDraftSync(result.value.draftSyncId);
    return removed;
  }

  Future<List<DraftReplicaValue>> loadDraftConflictHeads(int id) async {
    final draft = await loadDraft(id);
    if (draft == null) {
      return const <DraftReplicaValue>[];
    }
    return _dbOpReturning<XmppDatabase, List<DraftReplicaValue>>(
      (db) => db.getDraftReplicaValues(draft.syncMetadata.normalizedId),
    );
  }

  Future<({bool resolved, Draft? draft})> resolveDraftConflict({
    required int id,
    required String selectedItemId,
    required Map<String, int> expectedHeads,
  }) async {
    final actorId = await _ensureDraftSourceId();
    final draft = await loadDraft(id);
    if (draft == null) {
      return (resolved: false, draft: null);
    }
    final result =
        await _withDraftReplicaCleanup<
          ({Draft? draft, DraftReplicaValue value})?
        >(
          syncId: draft.syncMetadata.normalizedId,
          operation: (db) async {
            _requireDraftNotSending(id);
            final resolved = await db.resolveDraftConflict(
              id: id,
              selectedItemId: selectedItemId,
              expectedHeads: expectedHeads,
              localItemId: DraftReplicaValue.itemIdFor(
                draftSyncId: draft.syncMetadata.normalizedId,
                actorId: actorId,
              ),
              createdAt: DateTime.timestamp().toUtc(),
              actorId: actorId,
            );
            _requireDraftNotSending(id);
            return resolved;
          },
        );
    if (result == null) {
      return (resolved: false, draft: null);
    }
    _scheduleDraftSync(result.value.draftSyncId);
    return (resolved: true, draft: result.draft);
  }

  Future<bool> retryDraftReplicaSync(DraftReplicaValue value) async {
    void requireClosedEditor() {
      if (value.kind == DraftReplicaKind.content &&
          _draftEditors.containsValue(value.draftSyncId)) {
        throw DraftSyncEditorOpenException();
      }
    }

    requireClosedEditor();
    if (!protocolActionsReady || value.isLocalCheckpoint) return false;
    final previousIssue = value.syncIssue;
    final operationEpoch = lifecycleEpoch;
    final stream = negotiatedStreamEpoch;
    final synchronized = await _draftSyncOperations.run(() async {
      if (operationEpoch != lifecycleEpoch || stream != negotiatedStreamEpoch) {
        return false;
      }
      final actorId = await _ensureDraftSourceId();
      if (operationEpoch != lifecycleEpoch || stream != negotiatedStreamEpoch) {
        return false;
      }
      requireClosedEditor();
      await _dbOp<XmppDatabase>(
        (db) => db.markDraftReplicaSyncIssue(
          itemId: value.itemId,
          counter: value.counter,
          issue: null,
        ),
      );
      if (operationEpoch != lifecycleEpoch || stream != negotiatedStreamEpoch) {
        return false;
      }
      if (value.actorId != actorId) {
        return (await _syncDraftsSnapshotPass(
          operationEpoch,
          stream: stream,
        )).synced;
      }
      return _syncDraftItemFromStorage(value.draftSyncId, operationEpoch);
    });
    if (operationEpoch != lifecycleEpoch) return false;
    final stored = await _dbOpReturning<XmppDatabase, DraftReplicaValue?>(
      (db) => db.getDraftReplicaValue(value.itemId),
    );
    if (operationEpoch != lifecycleEpoch) return false;
    if (stored == null || stored.counter != value.counter) {
      return true;
    }
    if (stored.publicationState == 'published') {
      return true;
    }
    if (stored.publicationState == 'pending' && previousIssue != null) {
      await _dbOp<XmppDatabase>((db) async {
        _requireDraftSession(operationEpoch);
        await db.markDraftReplicaSyncIssue(
          itemId: value.itemId,
          counter: value.counter,
          issue: previousIssue,
        );
      });
    }
    requireClosedEditor();
    return synchronized && stored.publicationState == 'published';
  }

  int get negotiatedStreamEpoch => _bootstrapOperationEpoch;

  bool get canLoadDraftHistory =>
      protocolActionsReady &&
      pubSubSupport.canUsePepNodes &&
      _draftsManager != null &&
      _connection.getManager<PubSubManager>() != null;

  bool get hasOlderDrafts =>
      canLoadDraftHistory &&
      !_draftsManager!.historyComplete(negotiatedStreamEpoch);

  Future<bool> syncDraftsSnapshot({bool recent = false}) async =>
      (await _queueDraftSnapshot(recent: recent)).synced;

  Future<DraftRefreshResult> refreshDraftsFromServer() async =>
      protocolActionsReady
      ? (await _queueDraftSnapshot(recent: true, waitForCatchUp: true)).refresh
      : DraftRefreshResult.offline;

  Future<DraftHistoryLoadResult> loadOlderDraftsPage({
    bool Function(Draft)? includeDraft,
    bool Function()? isCurrent,
  }) async {
    if (!canLoadDraftHistory) return DraftHistoryLoadResult.failed;
    final epoch = lifecycleEpoch;
    final stream = negotiatedStreamEpoch;
    final active = _olderDraftPage;
    if (active != null && active.epoch == epoch && active.stream == stream) {
      return active.result;
    }
    late final Future<DraftHistoryLoadResult> result;
    result =
        _syncDraftsSnapshotPass(
          epoch,
          stream: stream,
          older: true,
          includeDraft: includeDraft,
          isCurrent: isCurrent,
        ).then((read) => read.history).whenComplete(() {
          if (identical(_olderDraftPage?.result, result)) {
            _olderDraftPage = null;
          }
        });
    _olderDraftPage = (epoch: epoch, stream: stream, result: result);
    return result;
  }

  Future<_DraftSnapshotResult> _queueDraftSnapshot({
    bool recent = false,
    bool waitForCatchUp = false,
  }) {
    final operations = _draftSyncOperations;
    final epoch = lifecycleEpoch;
    final awaitRecent =
        recent && (waitForCatchUp || XmppManualRefreshReport.current != null);
    final active = _draftSnapshotTask;
    if (active != null &&
        active.epoch == epoch &&
        active.stream == negotiatedStreamEpoch &&
        active.recent == recent &&
        (active.waitForCatchUp || !awaitRecent) &&
        identical(active.tail, operations.pending)) {
      final manager = _draftsManager;
      if (manager != null &&
          XmppBootstrapActivity.current?.group?.kind ==
              XmppOperationKind.pubSubDrafts) {
        return manager.syncOperation.run(
          visible: true,
          emit: emitXmppOperation,
          action: () => active.result,
          succeeded: (result) => result.synced,
        );
      }
      return active.result;
    }
    late final Future<_DraftSnapshotResult> result;
    final stream = negotiatedStreamEpoch;
    final writes = operations.pending;
    result =
        (recent
                ? _recentDraftReads.run(() async {
                    await writes;
                    return _syncDraftsSnapshotPass(
                      epoch,
                      stream: stream,
                      recent: true,
                      waitForCatchUp: awaitRecent,
                    );
                  })
                : operations.run(
                    () => _syncDraftsSnapshotPass(epoch, stream: stream),
                  ))
            .whenComplete(() {
              if (identical(_draftSnapshotTask?.result, result)) {
                _draftSnapshotTask = null;
              }
            });
    _draftSnapshotTask = (
      epoch: epoch,
      stream: stream,
      recent: recent,
      waitForCatchUp: awaitRecent,
      tail: recent ? writes : operations.pending,
      result: result,
    );
    return result;
  }

  void _requireDraftSession(int operationEpoch) {
    if (operationEpoch != lifecycleEpoch || myJid == null) {
      throw XmppAbortedException();
    }
  }

  Future<_DraftSnapshotResult> _syncDraftsSnapshotPass(
    int operationEpoch, {
    int? stream,
    bool recent = false,
    bool older = false,
    bool Function(Draft)? includeDraft,
    bool Function()? isCurrent,
    bool waitForCatchUp = false,
  }) async {
    _DraftSnapshotResult failed(Exception error, StackTrace stack) {
      if (SafeLogging.refreshDiagnosticsEnabled) {
        SafeLogging.traceRefresh(
          'drafts failure=${error.runtimeType} at=${stack.toString().split('\n').first}',
        );
      }
      return const _DraftSnapshotResult(DraftRefreshResult.failed);
    }

    try {
      _requireDraftSession(operationEpoch);
      if (older &&
          _draftsManager?.historyProgress(negotiatedStreamEpoch).newest ==
              null) {
        await _recentDraftReads.pending;
        _requireDraftSession(operationEpoch);
        if (stream != negotiatedStreamEpoch || isCurrent?.call() == false) {
          throw XmppAbortedException();
        }
      }
      if (older &&
          _draftsManager?.historyComplete(negotiatedStreamEpoch) == true) {
        return const _DraftSnapshotResult(
          DraftRefreshResult.refreshed,
          history: DraftHistoryLoadResult.exhausted,
        );
      }
      final pendingRetractions = recent || older
          ? await _draftSyncOperations.run(
              () => _importLegacyDraftSyncState(operationEpoch),
            )
          : await _importLegacyDraftSyncState(operationEpoch);
      _requireDraftSession(operationEpoch);
      if (!_connection.hasConnectionSettings) {
        return const _DraftSnapshotResult(DraftRefreshResult.unavailable);
      }
      if (!protocolActionsReady) {
        return const _DraftSnapshotResult(DraftRefreshResult.offline);
      }
      final support = await refreshPubSubSupport();
      _requireDraftSession(operationEpoch);
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'draft sync',
      );
      if (!support.canUsePepNodes || !decision.isAllowed) {
        return const _DraftSnapshotResult(DraftRefreshResult.unavailable);
      }
      final manager = _draftsManager;
      if (manager == null || _connection.getManager<PubSubManager>() == null) {
        return const _DraftSnapshotResult(DraftRefreshResult.unavailable);
      }
      final showSnapshot =
          XmppBootstrapActivity.current?.group?.kind ==
          XmppOperationKind.pubSubDrafts;
      await manager.ensureNode(emitOperationEvents: showSnapshot);
      _requireDraftSession(operationEpoch);
      if (stream != null && stream != negotiatedStreamEpoch) {
        return const _DraftSnapshotResult(DraftRefreshResult.offline);
      }
      if (recent) {
        await manager.subscribe(emitOperationEvents: showSnapshot);
      }
      _requireDraftSession(operationEpoch);
      final pageStream = negotiatedStreamEpoch;
      if (stream != null && stream != pageStream) {
        return const _DraftSnapshotResult(DraftRefreshResult.offline);
      }
      void requireCurrentStream() {
        _requireDraftSession(operationEpoch);
        if (pageStream != negotiatedStreamEpoch) throw XmppAbortedException();
      }

      final visibleDrafts = <String>{};
      final remoteCounters = <String, int>{};
      final legacyIds = <String>{};
      Future<bool> importItems(List<DraftSyncItem> items) async {
        requireCurrentStream();
        final retired = <String>{};
        final accepted = <DraftReplicaSyncPayload>[];
        var complete = true;
        await _dbOpReturning<XmppDatabase, void>(
          (db) => db.transaction(() async {
            for (final item in items) {
              try {
                switch (item) {
                  case final DraftReplicaSyncPayload replica:
                    await _applyRemoteDraftReplica(
                      replica,
                      deferredCleanup: retired,
                    );
                    accepted.add(replica);
                  case final DraftSyncPayload legacy:
                    legacyIds.add(legacy.syncId);
                    if (pendingRetractions.contains(legacy.syncId)) {
                      await _observeLegacyDraftRetraction(
                        legacy,
                        operationEpoch,
                      );
                    } else {
                      await _applyLegacyDraftContent(
                        legacy,
                        deferredCleanup: retired,
                      );
                    }
                  case DraftQuoteWithdrawalSyncPayload():
                    break;
                }
              } on FormatException {
                complete = false;
              } on XmppUnknownException catch (error) {
                if (error.wrapped is! FormatException) rethrow;
                complete = false;
              }
            }
            if (includeDraft != null) {
              for (final id in items.map((item) => item.syncId).toSet()) {
                final draft = await db.getDraftBySyncId(id);
                if (draft != null && includeDraft(draft)) {
                  visibleDrafts.add(id);
                } else {
                  visibleDrafts.remove(id);
                }
              }
            }
            requireCurrentStream();
          }),
        );
        _scheduleDraftCleanup(metadataIds: retired);
        for (final item in accepted) {
          manager.confirmRevision(item);
          final key = item.localReplicaId;
          if ((remoteCounters[key] ?? 0) < item.counter) {
            remoteCounters[key] = item.counter;
          }
        }
        return complete;
      }

      if (older || recent) {
        final account = myJid;
        if (account == null) throw XmppAbortedException();
        final cursorKey = XmppStateStore.registerKey(
          'draft_history_cursors_v2:$account',
        );
        final stored = await _dbOpReturning<XmppStateStore, Object?>(
          (ss) => ss.read(key: cursorKey),
        );
        requireCurrentStream();
        manager.restoreHistory(pageStream, stored);
        final recentCursors = <String>{};
        final catchUpTimer = waitForCatchUp ? (Stopwatch()..start()) : null;
        Duration? remainingCatchUpTime() => catchUpTimer == null
            ? null
            : _draftCatchUpBudget - catchUpTimer.elapsed;
        Future<({bool success, bool exhausted, bool moreRecent})> read() async {
          final before = manager.historyProgress(pageStream);
          final result = await manager.readHistoryPage(
            epoch: pageStream,
            older: older,
            recentCursors: recentCursors,
            readTimeout: remainingCatchUpTime(),
            apply: (items) =>
                _draftSyncOperations.run(() => importItems(items)),
          );
          requireCurrentStream();
          if (before != manager.historyProgress(pageStream)) {
            await _draftSyncOperations.run(() async {
              requireCurrentStream();
              final checkpoint = manager.historyCheckpoint(pageStream);
              var saved = false;
              try {
                saved = await _dbOpReturning<XmppStateStore, bool>(
                  (ss) => ss.write(key: cursorKey, value: checkpoint),
                );
                if (!saved) throw XmppSyncIncompleteException();
              } finally {
                if (!saved && pageStream == negotiatedStreamEpoch) {
                  manager.resetHistory();
                }
              }
            });
          }
          return result;
        }

        final result = await manager.syncOperation.run(
          visible: showSnapshot,
          emit: emitXmppOperation,
          action: () async {
            if (isCurrent?.call() == false) throw XmppAbortedException();
            var page = await read();
            while (older &&
                includeDraft != null &&
                page.success &&
                !page.exhausted &&
                visibleDrafts.length < manager.historyPageSize &&
                (isCurrent == null || isCurrent())) {
              page = await read();
            }
            if (!waitForCatchUp) return (page: page, incomplete: false);
            var succeeded = page.success;
            while (page.moreRecent && remainingCatchUpTime()! > Duration.zero) {
              page = await read();
              succeeded = page.success && succeeded;
            }
            final incomplete =
                page.moreRecent ||
                (!page.success && remainingCatchUpTime()! <= Duration.zero);
            return (
              page: (
                success: succeeded,
                exhausted: page.exhausted,
                moreRecent: page.moreRecent,
              ),
              incomplete: incomplete,
            );
          },
          succeeded: (r) => r.page.success && !r.incomplete,
        );
        requireCurrentStream();
        if (result.incomplete) {
          return const _DraftSnapshotResult(DraftRefreshResult.incomplete);
        }
        final page = result.page;
        if (recent && page.moreRecent) {
          final reads = _recentDraftReads;
          fireAndForget(() async {
            var more = true;
            while (more &&
                operationEpoch == lifecycleEpoch &&
                pageStream == negotiatedStreamEpoch) {
              more = await reads.run(() async {
                if (operationEpoch != lifecycleEpoch ||
                    pageStream != negotiatedStreamEpoch) {
                  return false;
                }
                return (await read()).moreRecent;
              });
            }
          }, operationName: 'MessageService.catchUpDraftPages');
        }
        if (older) {
          return _DraftSnapshotResult(
            page.success
                ? DraftRefreshResult.refreshed
                : DraftRefreshResult.failed,
            history: !page.success
                ? DraftHistoryLoadResult.failed
                : page.exhausted
                ? DraftHistoryLoadResult.exhausted
                : DraftHistoryLoadResult.more,
          );
        }
        final published = await _draftSyncOperations.run(() async {
          requireCurrentStream();
          final published = await _publishPendingDraftReplicas(
            manager: manager,
            operationEpoch: operationEpoch,
            remoteCounters: remoteCounters,
          );
          final retired = await _finishLegacyDraftRetractions(
            manager: manager,
            operationEpoch: operationEpoch,
            pendingRetractions: pendingRetractions,
            remoteLegacyIds: legacyIds,
            remoteSnapshotComplete: false,
          );
          return published && retired;
        });
        return _DraftSnapshotResult(
          page.success && published
              ? DraftRefreshResult.refreshed
              : DraftRefreshResult.failed,
        );
      }
      final snapshot = await manager.fetchAllWithStatus(
        emitOperationEvents: showSnapshot,
      );
      requireCurrentStream();
      final importsSucceeded = await importItems(snapshot.items);
      if (snapshot.isComplete && importsSucceeded) {
        await _markMissingPublishedDraftReplicasPending(
          remoteCounters: remoteCounters,
        );
      }
      final published = await _publishPendingDraftReplicas(
        manager: manager,
        operationEpoch: operationEpoch,
        remoteCounters: remoteCounters,
        remoteSnapshotComplete: snapshot.isComplete && importsSucceeded,
      );
      final retracted =
          importsSucceeded &&
          await _finishLegacyDraftRetractions(
            manager: manager,
            operationEpoch: operationEpoch,
            pendingRetractions: pendingRetractions,
            remoteLegacyIds: legacyIds,
            remoteSnapshotComplete: snapshot.isComplete,
          );
      SafeLogging.traceRefresh(
        'drafts fetched=${snapshot.isSuccess} complete=${snapshot.isComplete} imports=$importsSucceeded published=$published retracted=$retracted',
      );
      _requireDraftSession(operationEpoch);
      return _DraftSnapshotResult(
        snapshot.isSuccess && importsSucceeded && published && retracted
            ? DraftRefreshResult.refreshed
            : DraftRefreshResult.failed,
      );
    } on XmppAbortedException catch (error, stack) {
      if (older && isCurrent?.call() == false) {
        return const _DraftSnapshotResult(
          DraftRefreshResult.incomplete,
          history: DraftHistoryLoadResult.cancelled,
        );
      }
      return failed(error, stack);
    } on XmppException catch (error, stack) {
      return failed(error, stack);
    } on ComposerAttachmentStagingException catch (error, stack) {
      return failed(error, stack);
    } on FileSystemException catch (error, stack) {
      return failed(error, stack);
    } on FormatException catch (error, stack) {
      return failed(error, stack);
    } on DraftMutationException catch (error, stack) {
      return failed(error, stack);
    }
  }

  void requestMessageCollectionsRefreshAfterLink() {
    if (!protocolActionsReady || myJid == null) return;
    final epoch = lifecycleEpoch;
    final active = _messageCollectionSnapshotTask;
    fireAndForget(() async {
      if (active != null && active.epoch == epoch) {
        try {
          await active.future;
        } on XmppException catch (error, stackTrace) {
          _log.fine(
            'Previous message collection sync failed before post-link refresh.',
            error,
            stackTrace,
          );
        }
      }
      if (epoch != lifecycleEpoch || !protocolActionsReady || myJid == null) {
        return;
      }
      await syncMessageCollectionsSnapshot();
    }, operationName: 'MessageService.refreshMessageCollectionsAfterLink');
  }

  final folderPagingRevision = ValueNotifier(0);
  (int, int)? _folderCatalogAttempt;
  (int, int)? _folderImportSession;
  RequestStatus _folderImportStatus = RequestStatus.none;
  RequestStatus get folderImportStatus {
    final session = _folderImportSession;
    if (session == null || session.$1 != lifecycleEpoch) {
      return RequestStatus.none;
    }
    if (_folderImportStatus.isLoading && session.$2 != negotiatedStreamEpoch) {
      return RequestStatus.none;
    }
    return _folderImportStatus;
  }

  static final _remainingFolderImport = XmppStateStore.registerKey(
    'folder_import_remaining_v1',
  );

  static final _importRetention = XmppStateStore.registerKey(
    'folder_import_retention',
  );
  static final _replayRetention = XmppStateStore.registerKey(
    'folder_replay_retention',
  );

  Future<FolderLegacyImport> _folderImporter(
    MessageCollectionsPubSubManager manager,
    RegisteredStateKey key,
  ) => _dbOpReturning<XmppStateStore, FolderLegacyImport>((store) {
    final importer = manager.legacyImport;
    final saved = store.read(key: key);
    if (saved == null) return importer;
    if (saved is! Map) throw XmppSyncIncompleteException();
    for (final entry in saved.entries) {
      final id = entry.key;
      if (id is! String) throw XmppSyncIncompleteException();
      final item = _storedFolderReference(id, entry.value);
      if (item == null || isInternalArchiveStorageJid(item.chatId)) {
        throw XmppSyncIncompleteException();
      }
      importer.retain(item);
    }
    return importer;
  });

  Future<bool> _confirmFolderRetention(
    FolderLegacyImport importer,
    RegisteredStateKey key,
    bool Function() current,
  ) => importer.confirmRetention(
    current,
    checkpoint: (items) => _dbOpReturning<XmppStateStore, void>((store) async {
      if (!current()) throw XmppAbortedException();
      if (!await store.write(
        key: key,
        value: {for (final item in items) item.itemId: item.toXml().attributes},
      )) {
        throw XmppSyncIncompleteException();
      }
    }),
  );

  bool hasOlderCollectionItems(String collectionId) =>
      protocolActionsReady &&
      pubSubSupport.canUsePepNodes &&
      _messageCollectionsManager
              ?.contents(collectionId)
              .hasMore(negotiatedStreamEpoch) ==
          true;

  Future<void> refreshMessageCollections() async {
    if (!protocolActionsReady) throw XmppDisconnectedException();
    if (!pubSubSupport.canUsePepNodes || _messageCollectionsManager == null) {
      throw XmppSyncIncompleteException();
    }
    final epoch = lifecycleEpoch;
    final stream = negotiatedStreamEpoch;
    _connection.getManager<ContactsPubSubManager>()?.invalidateCoverage();
    await syncMessageCollectionsSnapshot();
    if (epoch != lifecycleEpoch ||
        stream != negotiatedStreamEpoch ||
        !protocolActionsReady) {
      throw XmppDisconnectedException();
    }
    await restoreContactFolderRules();
  }

  Future<void> syncMessageCollectionsSnapshot() {
    final epoch = lifecycleEpoch;
    final stream = negotiatedStreamEpoch;
    final active = _messageCollectionSnapshotTask;
    if (active != null && active.epoch == epoch && active.stream == stream) {
      return active.future;
    }
    late final Future<void> task;
    task = _syncMessageCollectionsSnapshot(epoch, stream).whenComplete(() {
      if (epoch == lifecycleEpoch && stream == negotiatedStreamEpoch) {
        _folderCatalogAttempt = (epoch, stream);
      }
      if (identical(_messageCollectionSnapshotTask?.future, task)) {
        _messageCollectionSnapshotTask = null;
      }
    });
    _messageCollectionSnapshotTask = (
      epoch: epoch,
      stream: stream,
      future: task,
    );
    return task;
  }

  Future<void> _syncMessageCollectionsSnapshot(int epoch, int stream) async {
    bool current() =>
        epoch == lifecycleEpoch && stream == negotiatedStreamEpoch;
    try {
      await database;
      if (!current()) return;
      final support = await refreshPubSubSupport();
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'message collection sync',
      );
      if (!decision.isAllowed || !current()) return;
      final manager = _messageCollectionsManager;
      if (manager == null) return;

      final rulesSynced = await _syncRecipientFolderRulesSnapshot(
        epoch,
        stream,
      );
      if (!current()) return;
      await manager.ensureNode();
      if (!current()) return;
      await manager.subscribe();
      if (!current()) return;
      await _importLegacyFolderDefinitions(manager, current);
      final snapshot = await manager.fetchAllWithStatus();
      if (!current()) return;

      final localRecords = await _localMessageCollectionDefinitions(
        includeInactive: true,
      );
      final localByItemId = <String, MessageCollectionEntry>{
        for (final entry in localRecords)
          MessageCollectionRecordSyncPayload.itemIdFor(collectionId: entry.id):
              entry,
      };
      for (final remote in snapshot.items) {
        if (!current()) return;
        if (SystemMessageCollection.isSystemId(remote.collectionId)) continue;
        final local = localByItemId[remote.itemId];
        if (local != null &&
            (local.updatedAt.isAfter(remote.updatedAt) ||
                (local.updatedAt == remote.updatedAt &&
                    !local.active &&
                    remote.active))) {
          continue;
        }
        localByItemId.remove(remote.itemId);
        await _applyMessageCollectionDefinitionSyncUpdate(remote);
      }
      if (!snapshot.isComplete) throw XmppSyncIncompleteException();
      for (final local in localByItemId.values) {
        final winner = await manager.publishIfNewer(
          _buildMessageCollectionDefinitionPayload(local),
          current,
        );
        if (!current()) return;
        if (winner == null) throw XmppSyncIncompleteException();
        await _applyMessageCollectionDefinitionSyncUpdate(winner);
      }
      await restoreContactFolderRules();
      if (!current()) return;
      if (!rulesSynced) throw XmppSyncIncompleteException();
      if (_pendingMessageCollectionPublishes.containsKey(
        _recipientRulesPendingItemId,
      )) {
        await _messageCollectionPublicationQueue.run(() async {
          if (!current()) throw XmppAbortedException();
          final pending =
              _pendingMessageCollectionPublishes[_recipientRulesPendingItemId];
          if (pending == null) return;
          if (!await _publishRecipientFolderRulesSnapshot(
            epoch,
            pending.version,
          )) {
            throw XmppSyncIncompleteException();
          }
          await _clearPendingMessageCollectionPublishes({
            _recipientRulesPendingItemId: pending.version,
          }, epoch);
        });
      }
      if (!current()) throw XmppAbortedException();
    } on TimeoutException {
      throw XmppSyncIncompleteException();
    } on XmppAbortedException {
      return;
    }
  }

  Future<void> restoreContactFolderRules();

  Future<void> _importLegacyFolderDefinitions(
    MessageCollectionsPubSubManager manager,
    bool Function() current,
  ) async {
    final importer = manager.legacyImport;
    final complete = await importer.complete(FolderLegacyImport.definitions);
    if (complete == true) return;
    if (complete == null) throw XmppSyncIncompleteException();
    final ids = await importer.ids();
    if (ids == null) throw XmppSyncIncompleteException();
    for (final id in ids.where(
      MessageCollectionRecordSyncPayload.isDefinitionId,
    )) {
      if (!current()) throw XmppAbortedException();
      final old = await importer.read(id);
      if (!old.success) throw XmppSyncIncompleteException();
      if (old.item case final MessageCollectionRecordSyncPayload definition) {
        if (await manager.publishIfNewer(definition, current) == null) {
          throw XmppSyncIncompleteException();
        }
      }
    }
    if (!current()) throw XmppAbortedException();
    if (ids.every(MessageCollectionRecordSyncPayload.isDefinitionId) &&
        !await importer.finish(FolderLegacyImport.references)) {
      throw XmppSyncIncompleteException();
    }
    if (!current()) throw XmppAbortedException();
    if (!await importer.finish(FolderLegacyImport.definitions)) {
      throw XmppSyncIncompleteException();
    }
  }

  Future<void> _importLegacyFolderReferences(
    MessageCollectionsPubSubManager manager,
    void Function() requireCurrent,
  ) async {
    final (saved, local) = await _messageCollectionHistoryQueue.run(() async {
      requireCurrent();
      final saved = await _dbOpReturning<XmppStateStore, List?>(
        (store) => store.read(key: _remainingFolderImport) as List?,
      );
      final local = saved == null
          ? await _localMessageCollectionEntries(includeInactive: true)
          : const <MessageCollectionMembershipEntry>[];
      return (saved, local);
    });
    requireCurrent();
    if (saved != null && saved.isEmpty) return;
    final importer = await _folderImporter(manager, _importRetention);
    requireCurrent();
    late final List<String> remaining;
    if (saved == null) {
      final complete = await importer.complete(FolderLegacyImport.references);
      if (complete == null) throw XmppSyncIncompleteException();
      final ids = complete ? <String>[] : await importer.ids();
      if (ids == null) throw XmppSyncIncompleteException();
      final retained = <String, List<String>>{};
      final limit = int.parse(manager.maxItemsValue);
      for (final row in local) {
        final keys = retained.putIfAbsent(row.collectionId, () => []);
        if (keys.length >= limit) continue;
        if (local.length > limit &&
            await _buildMessageCollectionPayload(row) == null) {
          continue;
        }
        keys.add(_membershipQueueKey(row));
      }
      remaining = [
        ...ids.where(
          (id) => !MessageCollectionRecordSyncPayload.isDefinitionId(id),
        ),
        for (final keys in retained.values) ...keys.reversed,
        if (!complete) FolderLegacyImport.references,
      ];
    } else {
      remaining = saved.cast<String>().toList();
    }
    bool current() {
      requireCurrent();
      return true;
    }

    final finishRemote = remaining.remove(FolderLegacyImport.references);
    Future<void> checkpoint({bool finished = false}) =>
        _dbOp<XmppStateStore>((store) async {
          requireCurrent();
          if (!await store.write(
            key: _remainingFolderImport,
            value: [
              ...remaining,
              if (finishRemote && !finished) FolderLegacyImport.references,
            ],
          )) {
            throw XmppSyncIncompleteException();
          }
        });
    if (saved == null && remaining.isNotEmpty) await checkpoint();
    while (remaining.isNotEmpty) {
      final batch = remaining.take(manager.historyPageSize).toList();
      final imported = <MessageCollectionSyncPayload>[];
      for (final key in batch) {
        requireCurrent();
        final localKey = key.startsWith('[');
        final MessageCollectionSyncPayload? reference;
        if (localKey) {
          final row = await _queuedFolderMembership(jsonDecode(key) as List);
          reference = row == null
              ? null
              : await _buildMessageCollectionPayload(row);
        } else {
          final result = await importer.read(key);
          if (!result.success) throw XmppSyncIncompleteException();
          reference = result.item as MessageCollectionSyncPayload?;
        }
        if (reference == null ||
            isInternalArchiveStorageJid(reference.chatId)) {
          continue;
        }
        final winner = await importer.publishReference(reference, current);
        requireCurrent();
        if (winner == null) throw XmppSyncIncompleteException();
        if (!localKey || !identical(reference, winner)) imported.add(winner);
      }
      if (imported.isNotEmpty) {
        await _messageCollectionHistoryQueue.run(() async {
          requireCurrent();
          await _importFolderReferences(imported);
        });
      }
      remaining.removeRange(0, batch.length);
      if (!importer.hasPendingRetention && remaining.isNotEmpty) {
        await checkpoint();
      }
    }
    if (importer.hasPendingRetention &&
        !await _messageCollectionPublicationQueue.run(
          () => _confirmFolderRetention(importer, _importRetention, current),
        )) {
      throw XmppSyncIncompleteException();
    }
    if (finishRemote && !await importer.finish(FolderLegacyImport.references)) {
      throw XmppSyncIncompleteException();
    }
    await checkpoint(finished: true);
  }

  bool canReadCollectionHistory(Chat? chat) {
    final principal = validatedBareAddress(myJid);
    return principal != null &&
        chat != null &&
        !chat.isDetachedArchive &&
        validatedBareAddress(chat.accountJid) != null &&
        validatedBareAddress(chat.peerJid) != null &&
        (chat.ownsXmppAccount(principal) || chat.supportsEmail);
  }

  Future<void> loadMessageCollectionPage({
    required String collectionId,
    String? chatId,
    FolderHistoryRequest request = FolderHistoryRequest.older,
    String query = '',
    int? visibleCount,
    bool Function()? isCurrent,
  }) async {
    final epoch = lifecycleEpoch;
    final stream = negotiatedStreamEpoch;
    void requireCurrent() {
      if (epoch != lifecycleEpoch ||
          stream != negotiatedStreamEpoch ||
          !protocolActionsReady) {
        throw XmppAbortedException();
      }
    }

    requireCurrent();
    if (chatId != null) {
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(chatId),
      );
      requireCurrent();
      if (!canReadCollectionHistory(chat)) return;
    }
    final manager = _messageCollectionsManager;
    if (!pubSubSupport.canUsePepNodes || manager == null) return;
    final session = (epoch, stream);
    if (_folderCatalogAttempt != session) {
      try {
        await syncMessageCollectionsSnapshot();
      } on XmppSyncIncompleteException {
        if (!SystemMessageCollection.isSystemId(collectionId)) {
          final local =
              await _dbOpReturning<XmppDatabase, MessageCollectionEntry?>(
                (db) => db.getMessageCollection(collectionId),
              );
          if (local?.active != true) rethrow;
        }
      }
      requireCurrent();
    }
    if (isCurrent?.call() == false) return;
    if (folderImportStatus.isNone ||
        (request == FolderHistoryRequest.resumeImport &&
            folderImportStatus.isFailure)) {
      _folderImportSession = session;
      _folderImportStatus = RequestStatus.loading;
      folderPagingRevision.value++;
      fireAndForget(() async {
        try {
          await _importLegacyFolderReferences(manager, requireCurrent);
          requireCurrent();
          _folderImportStatus = RequestStatus.success;
        } on XmppAbortedException {
          if (_folderImportSession == session) _folderImportSession = null;
        } finally {
          if (_folderImportSession == session &&
              _folderImportStatus.isLoading) {
            _folderImportStatus = RequestStatus.failure;
          }
          folderPagingRevision.value++;
        }
      }, operationName: 'MessageService.importLegacyFolderReferences');
    }
    if (request == FolderHistoryRequest.resumeImport) return;
    final older = request == FolderHistoryRequest.older;
    final node = manager.contents(collectionId);
    try {
      await node.historyQueue.run(() async {
        requireCurrent();
        if (isCurrent?.call() == false) return;
        if (older) {
          if (!node.hasMore(stream)) return;
          if (node.historyComplete(stream)) node.resetHistory();
        }
        await node.ensureNode();
        requireCurrent();
        if (!node.nodeSession.configurationConfirmed) {
          throw XmppSyncIncompleteException();
        }
        await node.subscribe();
        requireCurrent();
        final revision = node.nodeSession.subscriptionRevision;
        if (node.nodeSession.subscriptionReady && !node.coversStream(stream)) {
          node.resetHistory();
        }
        final recentCursors = <String>{};
        while (isCurrent?.call() != false) {
          final page = await node.readHistoryPage(
            older: older,
            recentCursors: recentCursors,
            epoch: stream,
            readTimeout: PubSubManager.itemRequestTimeout,
            apply: (items) => _messageCollectionHistoryQueue.run(() async {
              requireCurrent();
              await _importFolderReferences(items);
              requireCurrent();
              return true;
            }),
          );
          requireCurrent();
          if (!page.success) throw XmppSyncIncompleteException();
          if (page.moreRecent) continue;
          node.recordCoverage(stream, revision);
          if (page.exhausted) {
            if (visibleCount != null && !node.coversStream(stream)) {
              throw XmppSyncIncompleteException();
            }
            break;
          }
          if (!older || visibleCount == null || isCurrent?.call() == false) {
            break;
          }
          final target = visibleCount + node.historyPageSize;
          final rows = await messageCollectionItemsStream(
            collectionId,
            chatId: chatId,
            query: query,
            limit: target,
          ).first.timeout(PubSubManager.itemRequestTimeout);
          requireCurrent();
          if (rows.length >= target) break;
        }
      });
    } on TimeoutException {
      throw XmppSyncIncompleteException();
    } on SqliteException {
      throw XmppSyncIncompleteException();
    } finally {
      folderPagingRevision.value++;
    }
  }

  Future<void> syncMdsDisplayedSnapshot() async {
    if (_mdsDisplayedSnapshotInFlight) {
      return;
    }
    _mdsDisplayedSnapshotInFlight = true;
    try {
      await database;
      final manager = _mdsDisplayedManager;
      if (manager == null) {
        return;
      }
      await manager.ensureNode();
      await manager.subscribe();
      final stream = _bootstrapOperationEpoch;
      final revision = manager.nodeSession.subscriptionRevision;
      final snapshot = await manager.fetchAllWithStatus();
      if (!snapshot.isSuccess) {
        return;
      }
      final remoteByPeer = <String, MdsDisplayedPayload>{};
      for (final payload in snapshot.items) {
        if (isInternalArchiveStorageJid(payload.itemId)) {
          await manager.retractDisplayed(payload.itemId);
          continue;
        }
        final normalizedPayload = _normalizedMdsDisplayedPayload(payload);
        if (normalizedPayload == null) {
          continue;
        }
        remoteByPeer[normalizedPayload.itemId] = normalizedPayload;
        await _applyMdsDisplayedPayload(normalizedPayload);
      }
      if (snapshot.isComplete) {
        manager.cache.clear();
      }
      for (final payload in remoteByPeer.values) {
        manager.cache[payload.itemId] = payload;
      }
      if (snapshot.isComplete) {
        await _repairMdsDisplayedSnapshot(
          remoteByPeer: remoteByPeer,
          manager: manager,
        );
        if (stream == _bootstrapOperationEpoch) {
          manager.recordCoverage(stream, revision);
        }
      }
    } on XmppAbortedException {
      return;
    } finally {
      _mdsDisplayedSnapshotInFlight = false;
    }
  }

  Future<void> publishDraftSync(Draft draft) async {
    final operations = _draftSyncOperations;
    final operationEpoch = lifecycleEpoch;
    await operations.run(() async {
      _requireDraftSession(operationEpoch);
      final resolvedDraft = await _ensureDraftReplicaValue(draft);
      _requireDraftSession(operationEpoch);
      await _syncDraftItemFromStorage(
        resolvedDraft.syncMetadata.normalizedId,
        operationEpoch,
      );
    });
  }

  void _scheduleDraftSync(String syncId) {
    final normalized = syncId.trim();
    if (normalized.isEmpty) {
      return;
    }
    final scheduled = _scheduledDraftSyncIds;
    if (!scheduled.add(normalized)) {
      return;
    }
    final operations = _draftSyncOperations;
    final operationEpoch = lifecycleEpoch;
    unawaited(
      fireAndForget(
        () => operations.run(() async {
          scheduled.remove(normalized);
          await _syncDraftItemFromStorage(normalized, operationEpoch);
        }),
        operationName: 'MessageService.syncDraftFromLocalMutation',
      ),
    );
  }

  Future<bool> _syncDraftItemFromStorage(
    String syncId,
    int operationEpoch,
  ) async {
    final normalized = syncId.trim();
    if (normalized.isEmpty) {
      return true;
    }
    try {
      _requireDraftSession(operationEpoch);
      await _importLegacyDraftSyncState(operationEpoch);
      _requireDraftSession(operationEpoch);
      if (!_connection.hasConnectionSettings) {
        return false;
      }
      if (!protocolActionsReady) {
        return false;
      }
      final support = await refreshPubSubSupport();
      _requireDraftSession(operationEpoch);
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'draft sync',
      );
      if (!decision.isAllowed) {
        return false;
      }
      final manager = _draftsManager;
      if (manager == null) {
        return false;
      }
      await manager.ensureNode(emitOperationEvents: false);
      _requireDraftSession(operationEpoch);
      return await _publishPendingDraftReplicas(
        manager: manager,
        syncId: normalized,
        operationEpoch: operationEpoch,
      );
    } on XmppException {
      return false;
    } on ComposerAttachmentStagingException {
      return false;
    } on FileSystemException {
      return false;
    } on FormatException {
      return false;
    } on DraftMutationException {
      return false;
    }
  }

  Future<bool> _applyRemoteDraftReplica(
    DraftReplicaSyncPayload payload, {
    Set<String>? deferredCleanup,
  }) async {
    return await _withDraftReplicaCleanup<bool>(
      syncId: payload.syncId,
      introducedMetadataIds: payload.attachmentMetadataIds,
      deferredCleanup: deferredCleanup,
      operation: (db) async {
        final source = _draftReplicaValueFromPayload(
          payload,
          publicationState: payload.isSendCheckpoint
              ? 'localCheckpoint'
              : 'published',
        );
        return db.applyDraftReplicaValue(
          value: source,
          attachmentMetadata: payload.attachmentMetadata,
        );
      },
    );
  }

  DraftReplicaValue _draftReplicaValueFromPayload(
    DraftReplicaSyncPayload payload, {
    required String publicationState,
  }) {
    return DraftReplicaValue(
      itemId: payload.localReplicaId,
      draftSyncId: payload.syncId,
      actorId: payload.actorId,
      counter: payload.counter,
      causalContext: payload.causalContext,
      kind: payload.kind,
      createdAt: payload.createdAt.toUtc(),
      document: payload.document,
      withdrawnQuoteIds: payload.withdrawnQuoteIds,
      attachmentMetadataIds: payload.attachmentMetadataIds,
      publicationState: publicationState,
      syncIssue: null,
    );
  }

  Future<void> _markMissingPublishedDraftReplicasPending({
    required Map<String, int> remoteCounters,
  }) async {
    await _dbOp<XmppDatabase>((db) async {
      final values = await db.getAllDraftReplicaValues();
      for (final value in values) {
        if (value.publicationState == 'published' &&
            remoteCounters[value.itemId] != value.counter) {
          await db.markDraftReplicaSyncIssue(
            itemId: value.itemId,
            counter: value.counter,
            issue: null,
          );
        }
      }
    });
  }

  Future<bool> _publishPendingDraftReplicas({
    required DraftsPubSubManager manager,
    required int operationEpoch,
    String? syncId,
    Map<String, int> remoteCounters = const {},
    bool remoteSnapshotComplete = false,
  }) async {
    _requireDraftSession(operationEpoch);
    final actorId = await _ensureDraftSourceId();
    _requireDraftSession(operationEpoch);
    bool canPublishReplica(DraftReplicaValue value) {
      if (value.actorId == actorId) {
        return true;
      }
      final remoteCounter = remoteCounters[value.itemId];
      if (remoteCounter != null) return remoteCounter <= value.counter;
      return remoteSnapshotComplete;
    }

    final draftValues = syncId == null
        ? const <DraftReplicaValue>[]
        : await _dbOpReturning<XmppDatabase, List<DraftReplicaValue>>(
            (db) => db.getDraftReplicaValues(syncId),
          );
    final values = syncId == null
        ? await _dbOpReturning<XmppDatabase, List<DraftReplicaValue>>(
            (db) => db.getDraftReplicaValuesNeedingPublication(),
          )
        : draftValues.where((value) => value.publicationState == 'pending');
    var publicationsSucceeded = !draftValues.any((value) => value.isBlocked);
    for (final value in values) {
      final stored = await _dbOpReturning<XmppDatabase, DraftReplicaValue?>(
        (db) => db.getDraftReplicaValue(value.itemId),
      );
      if (stored == null ||
          stored.counter != value.counter ||
          !stored.isPending) {
        continue;
      }
      if (stored.isQuoteWithdrawalSuccessor) {
        if (syncId != null) publicationsSucceeded = false;
        continue;
      }
      if (_draftEditors.containsValue(value.draftSyncId) &&
          value.kind == DraftReplicaKind.content) {
        continue;
      }
      if (await _deferProtectedDraftReplica(stored, operationEpoch)) {
        if (syncId != null) publicationsSucceeded = false;
        continue;
      }
      if (value.document?.lastSendAttempt == value.dot) continue;
      if (manager.hasUnsupportedItem(value.itemId) ||
          manager.hasUnsupportedItem(
            DraftReplicaSyncPayload.revisionId(
              value.draftSyncId,
              value.actorId,
              value.counter,
            ),
          ) ||
          !canPublishReplica(value)) {
        if (syncId != null) publicationsSucceeded = false;
        continue;
      }
      if (value.attachmentMetadataIds.isNotEmpty) {
        final privacy = await manager.draftPrivacyStatus(value.itemId);
        _requireDraftSession(operationEpoch);
        if (privacy != PrivatePepNodeStatus.ready) {
          SafeLogging.traceRefresh('draft publication privacy=${privacy.name}');
          publicationsSucceeded = false;
          if (privacy == PrivatePepNodeStatus.rejected) {
            await _markDraftReplicaSyncIssue(
              value,
              DraftSyncIssue.serverRejected,
            );
          }
          continue;
        }
      }
      final preparation = await _prepareDraftReplicaPayload(
        value,
        operationEpoch,
      );
      _requireDraftSession(operationEpoch);
      if (preparation.status != _DraftReplicaPreparationStatus.ready) {
        SafeLogging.traceRefresh(
          'draft publication preparation=${preparation.status.name}',
        );
      }
      switch (preparation.status) {
        case _DraftReplicaPreparationStatus.retryable:
          publicationsSucceeded = false;
          continue;
        case _DraftReplicaPreparationStatus.attachmentUnavailable:
          publicationsSucceeded = false;
          await _markDraftReplicaSyncIssue(
            value,
            DraftSyncIssue.attachmentUnavailable,
          );
          continue;
        case _DraftReplicaPreparationStatus.invalidPayload:
          publicationsSucceeded = false;
          await _markDraftReplicaSyncIssue(
            value,
            DraftSyncIssue.invalidPayload,
          );
          continue;
        case _DraftReplicaPreparationStatus.ready:
          break;
      }
      final latest = await _dbOpReturning<XmppDatabase, DraftReplicaValue?>(
        (db) => db.getDraftReplicaValue(value.itemId),
      );
      _requireDraftSession(operationEpoch);
      if (latest == null ||
          !latest.isPending ||
          latest.counter != value.counter ||
          (value.kind == DraftReplicaKind.content &&
              _draftEditors.containsValue(value.draftSyncId))) {
        continue;
      }
      final content = value.kind == DraftReplicaKind.content;
      if (await _deferProtectedDraftReplica(latest, operationEpoch)) {
        if (syncId != null) publicationsSucceeded = false;
        continue;
      }
      if (content) _publishingDraftContentId = value.draftSyncId;
      bool stillCurrent() =>
          operationEpoch == lifecycleEpoch &&
          (!content || _publishingDraftContentId == value.draftSyncId);
      late final DraftReplicaPublishStatus status;
      try {
        status = await manager.publishDraftReplica(
          preparation.payload!,
          emitOperationEvents: false,
          stillCurrent: stillCurrent,
        );
        if (!stillCurrent()) continue;
      } finally {
        if (operationEpoch == lifecycleEpoch) _publishingDraftContentId = null;
      }
      _requireDraftSession(operationEpoch);
      SafeLogging.traceRefresh(
        'draft publication kind=${value.kind.name} outcome=${status.name}',
      );
      switch (status) {
        case DraftReplicaPublishStatus.retryable:
          final read = await manager.readItem(preparation.payload!.itemId);
          _requireDraftSession(operationEpoch);
          if (read.item case final DraftReplicaSyncPayload remote
              when read.success) {
            SafeLogging.traceRefresh(
              'draft publication readback newer=${remote.counter > value.counter} equal=${remote.counter == value.counter}',
            );
            if (remote.toXml().toXml() ==
                preparation.payload!.toXml().toXml()) {
              await _applyRemoteDraftReplica(remote);
              manager.confirmRevision(remote);
              final persisted =
                  await _dbOpReturning<XmppDatabase, DraftReplicaValue?>(
                    (db) => db.getDraftReplicaValue(value.itemId),
                  );
              if (persisted != null &&
                  (persisted.counter > value.counter ||
                      persisted.publicationState == 'published')) {
                continue;
              }
            }
          }
          publicationsSucceeded = false;
          continue;
        case DraftReplicaPublishStatus.payloadTooLarge:
          publicationsSucceeded = false;
          await _markDraftReplicaSyncIssue(
            value,
            DraftSyncIssue.payloadTooLarge,
          );
          continue;
        case DraftReplicaPublishStatus.serverRejected:
          publicationsSucceeded = false;
          await _markDraftReplicaSyncIssue(
            value,
            DraftSyncIssue.serverRejected,
          );
          continue;
        case DraftReplicaPublishStatus.published:
          await _dbOp<XmppDatabase>(
            (db) =>
                db.markDraftReplicaValuePublished(value.itemId, value.counter),
          );
          manager.confirmRevision(preparation.payload!);
      }
    }
    return publicationsSucceeded;
  }

  Future<
    ({_DraftReplicaPreparationStatus status, DraftReplicaSyncPayload? payload})
  >
  _prepareDraftReplicaPayload(
    DraftReplicaValue value,
    int operationEpoch,
  ) async {
    _requireDraftSession(operationEpoch);
    if (value.kind.isDeletion) {
      final payload = DraftReplicaSyncPayload(
        draftSyncId: value.draftSyncId,
        replicaItemId: DraftReplicaSyncPayload.revisionId(
          value.draftSyncId,
          value.actorId,
          value.counter,
        ),
        actorId: value.actorId,
        counter: value.counter,
        causalContext: value.causalContext,
        kind: value.kind,
        createdAt: value.createdAt,
        document: null,
        withdrawnQuoteIds: value.withdrawnQuoteIds,
        attachmentMetadata: const <FileMetadataData>[],
      );
      return (
        status: payload.isValid
            ? _DraftReplicaPreparationStatus.ready
            : _DraftReplicaPreparationStatus.invalidPayload,
        payload: payload.isValid ? payload : null,
      );
    }
    final attachmentMetadata = <FileMetadataData>[];
    for (final metadataId in value.attachmentMetadataIds) {
      final metadata = await _dbOpReturning<XmppDatabase, FileMetadataData?>(
        (db) => db.getFileMetadata(metadataId),
      );
      if (metadata == null) {
        return (
          status: _DraftReplicaPreparationStatus.attachmentUnavailable,
          payload: null,
        );
      }
      final resolution = await _resolveDraftReplicaAttachment(
        value: value,
        metadata: metadata,
        operationEpoch: operationEpoch,
      );
      _requireDraftSession(operationEpoch);
      if (resolution.status != _DraftReplicaPreparationStatus.ready) {
        return (status: resolution.status, payload: null);
      }
      attachmentMetadata.add(resolution.metadata!);
    }
    final payload = DraftReplicaSyncPayload(
      draftSyncId: value.draftSyncId,
      replicaItemId: DraftReplicaSyncPayload.revisionId(
        value.draftSyncId,
        value.actorId,
        value.counter,
      ),
      actorId: value.actorId,
      counter: value.counter,
      causalContext: value.causalContext,
      kind: value.kind,
      createdAt: value.createdAt,
      document: value.document,
      withdrawnQuoteIds: value.withdrawnQuoteIds,
      attachmentMetadata: attachmentMetadata,
    );
    return (
      status: payload.isValid
          ? _DraftReplicaPreparationStatus.ready
          : _DraftReplicaPreparationStatus.invalidPayload,
      payload: payload.isValid ? payload : null,
    );
  }

  Future<bool> _deferProtectedDraftReplica(
    DraftReplicaValue value,
    int operationEpoch,
  ) async {
    final document = value.document;
    if (document == null || !await _draftRequiresPrivateStorage(document)) {
      return false;
    }
    _requireDraftSession(operationEpoch);
    await _markDraftReplicaSyncIssue(value, DraftSyncIssue.protectedContent);
    return true;
  }

  Future<bool> _draftRequiresPrivateStorage(DraftDocument document) async {
    final db = await database;
    for (final recipient in document.authoritativeRecipients) {
      if (recipient.transport?.isEmail == true) continue;
      final accountJid = validatedBareAddress(recipient.accountJid);
      final peerJid = validatedBareAddress(recipient.peerJid);
      if (accountJid == null || peerJid == null) return true;
      final chat = await db.getAccountChat(
        accountJid: accountJid,
        peerJid: peerJid,
      );
      if (chat == null || chat.encryptionProtocol.isOmemo) return true;
    }
    final quote = document.quoteSnapshot;
    if (quote != null) {
      final chat = await db.getAccountChat(
        accountJid: quote.sourceAccountJid,
        peerJid: quote.sourcePeerJid,
      );
      if (chat == null || chat.encryptionProtocol.isOmemo) return true;
      if (chat.defaultTransport.isXmpp) {
        final references = [
          document.quotingStanzaId,
          document.quotingOriginId,
          document.quotingMucStanzaId,
        ].whereType<String>();
        if (references.length != 1) return true;
        final reference = references.single;
        final message = await db.getMessageByProtocolReferenceId(
          reference,
          chatId: chat.chatId,
        );
        if (message == null || message.encryptionProtocol.isOmemo) return true;
      }
    }
    return document.forwardedBlocks.isNotEmpty;
  }

  Future<FileMetadataData?> _reusableDraftAttachment(
    FileMetadataData metadata,
  ) async {
    final draft = metadata.draftDownloadMetadata;
    if (draft.hasEncryptedSource) return null;
    for (final url in draft.sourceUrls ?? const <String>[]) {
      final uri = Uri.tryParse(url);
      if (uri == null || uri.hasFragment) continue;
      try {
        await _validateInboundAttachmentDownloadUri(
          uri,
          allowHttp: false,
          allowInsecureHosts: false,
        );
        return draft.copyWith(sourceUrls: [url]);
      } on XmppException {
        continue;
      } on TimeoutException {
        continue;
      } on SocketException {
        continue;
      }
    }
    return null;
  }

  Future<({_DraftReplicaPreparationStatus status, FileMetadataData? metadata})>
  _resolveDraftReplicaAttachment({
    required DraftReplicaValue value,
    required FileMetadataData metadata,
    required int operationEpoch,
  }) async {
    _requireDraftSession(operationEpoch);
    final reusable = await _reusableDraftAttachment(metadata);
    _requireDraftSession(operationEpoch);
    if (reusable != null) {
      return (status: _DraftReplicaPreparationStatus.ready, metadata: reusable);
    }
    try {
      var path = metadata.path?.trim();
      if (path == null || path.isEmpty || !await File(path).exists()) {
        final sizeBytes = metadata.sizeBytes;
        if (!_hasAttachmentUrl(metadata) ||
            metadata.isHighRiskForAutoDownload ||
            sizeBytes == null ||
            sizeBytes > maxAttachmentAutoDownloadBytes ||
            sizeBytes > draftSyncMaxAttachmentSizeBytes ||
            !metadata.downloadCategory.isAutoDownloadAllowed(
              imagesEnabled: autoDownloadImages,
              videosEnabled: autoDownloadVideos,
              documentsEnabled: autoDownloadDocuments,
              archivesEnabled: autoDownloadArchives,
            )) {
          return (
            status: _DraftReplicaPreparationStatus.attachmentUnavailable,
            metadata: null,
          );
        }
        _requireDraftSession(operationEpoch);
        path = await downloadInboundAttachment(
          metadataId: metadata.id,
          maxBytesOverride: math.min(
            maxAttachmentAutoDownloadBytes,
            draftSyncMaxAttachmentSizeBytes,
          ),
        );
        _requireDraftSession(operationEpoch);
        if (path == null || path.isEmpty || !await File(path).exists()) {
          return (
            status: _DraftReplicaPreparationStatus.retryable,
            metadata: null,
          );
        }
      }
      final attachment = Attachment(
        path: path,
        fileName: metadata.filename,
        sizeBytes: await File(path).length(),
        mimeType: metadata.mimeType,
        width: metadata.width,
        height: metadata.height,
        metadataId: metadata.id,
      );
      _requireDraftSession(operationEpoch);
      final upload = await _uploadDraftAttachment(attachment);
      try {
        _requireDraftSession(operationEpoch);
        await _uploadDraftAttachmentFile(
          upload: upload,
          metadata: upload.metadata,
          message: null,
          shouldStore: false,
        );
        _requireDraftSession(operationEpoch);
        final uploaded = await _reusableDraftAttachment(upload.metadata);
        _requireDraftSession(operationEpoch);
        if (uploaded == null) {
          return (
            status: _DraftReplicaPreparationStatus.retryable,
            metadata: null,
          );
        }
        final saved = await _dbOpReturning<XmppDatabase, bool>(
          (db) => db.saveDraftReplicaFileMetadata(
            itemId: value.itemId,
            counter: value.counter,
            metadata: uploaded,
          ),
        );
        return saved
            ? (status: _DraftReplicaPreparationStatus.ready, metadata: uploaded)
            : (
                status: _DraftReplicaPreparationStatus.retryable,
                metadata: null,
              );
      } finally {
        await _deleteTemporaryAttachmentUploadFile(upload);
      }
    } on XmppException {
      return (status: _DraftReplicaPreparationStatus.retryable, metadata: null);
    } on FileSystemException {
      return (
        status: _DraftReplicaPreparationStatus.attachmentUnavailable,
        metadata: null,
      );
    }
  }

  Future<void> _markDraftReplicaSyncIssue(
    DraftReplicaValue value,
    DraftSyncIssue issue,
  ) {
    return _dbOp<XmppDatabase>(
      (db) => db.markDraftReplicaSyncIssue(
        itemId: value.itemId,
        counter: value.counter,
        issue: issue.name,
      ),
    );
  }

  Future<bool> _applyLegacyDraftContent(
    DraftSyncPayload payload, {
    Set<String>? deferredCleanup,
  }) async {
    return _withDraftReplicaCleanup<bool>(
      syncId: payload.syncId,
      introducedMetadataIds: payload.attachmentMetadataIds,
      deferredCleanup: deferredCleanup,
      operation: (db) => db.transaction(() async {
        final metadata = await _draftAttachmentMetadataFromSyncInDb(
          db,
          payload.attachments,
        );
        return db.applyLegacyDraftReplicaValue(
          value: DraftReplicaValue.fromLegacy(
            syncId: payload.syncId,
            sourceId: payload.sourceId,
            updatedAt: payload.updatedAt,
            document: _draftDocumentFromLegacyPayload(payload),
            principalAccountJid: myJid,
          ),
          attachmentMetadata: metadata,
        );
      }),
    );
  }

  Future<void> _observeLegacyDraftRetraction(
    DraftSyncPayload payload,
    int operationEpoch,
  ) async {
    _requireDraftSession(operationEpoch);
    final sourceId = await _ensureDraftSourceId();
    _requireDraftSession(operationEpoch);
    final legacy = DraftReplicaValue.fromLegacy(
      syncId: payload.syncId,
      sourceId: payload.sourceId,
      updatedAt: payload.updatedAt,
      document: _draftDocumentFromLegacyPayload(payload),
      principalAccountJid: myJid,
    );
    await _dbOpReturning<XmppDatabase, void>((db) {
      _requireDraftSession(operationEpoch);
      return db.transaction(() async {
        final current = await db.getDraftReplicaValues(payload.syncId);
        if (current.any(
          (value) =>
              value.dominates(legacy) &&
              (value.actorId != legacy.actorId ||
                  value.counter > legacy.counter),
        )) {
          return;
        }
        final local = current
            .where((value) => value.actorId == sourceId)
            .firstOrNull;
        var context = legacy.fullContext;
        for (final value in current) {
          context = context.mergedWith(value.causalContext);
        }
        if (local != null) {
          context = context.mergedWith(local.fullContext);
        }
        final DraftReplicaValue value;
        if (local == null) {
          value = DraftReplicaValue(
            itemId: DraftReplicaValue.itemIdFor(
              draftSyncId: payload.syncId,
              actorId: sourceId,
            ),
            draftSyncId: payload.syncId,
            actorId: sourceId,
            counter: context.nextCounter(sourceId),
            causalContext: context,
            kind: DraftReplicaKind.discarded,
            createdAt: DateTime.timestamp(),
            document: null,
            attachmentMetadataIds: const <String>[],
            publicationState: 'pending',
            syncIssue: null,
          );
        } else {
          value = local.copyWith(
            counter: context.nextCounter(sourceId),
            causalContext: context,
            createdAt: DateTime.timestamp(),
            publicationState: 'pending',
            clearSyncIssue: true,
          );
        }
        await _applyDraftWithStoredAttachments(db, value);
      });
    });
  }

  Future<bool> _applyDraftWithStoredAttachments(
    XmppDatabase db,
    DraftReplicaValue value,
  ) async {
    final metadata = await db.getFileMetadataForIds(
      value.attachmentMetadataIds,
    );
    final metadataById = {for (final entry in metadata) entry.id: entry};
    if (value.attachmentMetadataIds.any(
      (id) => !metadataById.containsKey(id),
    )) {
      throw const FormatException('Draft attachment metadata is missing.');
    }
    return db.applyDraftReplicaValue(
      value: value,
      attachmentMetadata: [
        for (final id in value.attachmentMetadataIds) metadataById[id]!,
      ],
    );
  }

  Future<bool> _finishLegacyDraftRetractions({
    required DraftsPubSubManager manager,
    required int operationEpoch,
    required Set<String> pendingRetractions,
    required Set<String> remoteLegacyIds,
    required bool remoteSnapshotComplete,
  }) async {
    if (pendingRetractions.isEmpty) return true;
    _requireDraftSession(operationEpoch);
    final sourceId = await _ensureDraftSourceId();
    _requireDraftSession(operationEpoch);
    var succeeded = true;
    for (final syncId in pendingRetractions) {
      final published = await _dbOpReturning<XmppDatabase, bool>((db) async {
        _requireDraftSession(operationEpoch);
        final current = await db.getDraftReplicaValues(syncId);
        final local = current
            .where((value) => value.actorId == sourceId)
            .firstOrNull;
        if (local != null) return local.publicationState == 'published';
        return current.any(
          (value) =>
              value.publicationState == 'published' &&
              value.causalContext.counters.containsKey(sourceId),
        );
      });
      _requireDraftSession(operationEpoch);
      if (!published ||
          (!remoteLegacyIds.contains(syncId) && !remoteSnapshotComplete)) {
        succeeded = false;
        continue;
      }
      if (remoteLegacyIds.contains(syncId)) {
        final retracted = await manager.retractDraft(syncId);
        _requireDraftSession(operationEpoch);
        if (!retracted) {
          succeeded = false;
          continue;
        }
      }
      await _dbOpReturning<XmppStateStore, void>((ss) async {
        _requireDraftSession(operationEpoch);
        final pending = _normalizeLegacyDraftSyncIds(
          (ss.read(key: _draftSyncPendingRetractionsKey) as List?)
              ?.cast<Object?>(),
        ).toSet()..remove(syncId);
        await ss.write(
          key: _draftSyncPendingRetractionsKey,
          value: pending.toList(growable: false),
        );
      });
      _requireDraftSession(operationEpoch);
    }
    return succeeded;
  }

  DraftDocument _draftDocumentFromLegacyPayload(DraftSyncPayload payload) {
    return DraftDocument(
      recipients: DraftRecipients(
        jids: payload.recipientJids,
        storedRecipients: <DraftRecipientData>[
          for (final recipient in payload.recipients)
            DraftRecipientData(
              jid: recipient.jid,
              role: recipient.role,
              transport: recipient.transport,
            ),
        ],
      ).values,
      body: payload.body,
      subject: payload.subject,
      quotingStanzaId: payload.quotingStanzaId,
      quotingOriginId: payload.quotingOriginId,
      quotingMucStanzaId: payload.quotingMucStanzaId,
      attachmentMetadataIds: payload.attachmentMetadataIds,
      calendarTaskIcsMessage: payload.calendarTaskIcsMessage,
      forwardedBlocks: payload.forwardedBlocks,
    );
  }

  Future<List<FileMetadataData>> _draftAttachmentMetadataFromSyncInDb(
    XmppDatabase db,
    List<DraftAttachmentRef> attachments,
  ) async {
    if (attachments.isEmpty) return const <FileMetadataData>[];
    final metadataRows = <FileMetadataData>[];
    for (final attachment in attachments) {
      final existing = await db.getFileMetadata(attachment.id);
      final merged = _mergeDraftAttachmentMetadata(
        attachment: attachment,
        existing: existing,
      );
      metadataRows.add(merged);
    }
    return List<FileMetadataData>.unmodifiable(metadataRows);
  }

  FileMetadataData _mergeDraftAttachmentMetadata({
    required DraftAttachmentRef attachment,
    FileMetadataData? existing,
  }) {
    final metadataId = _resolvedFileMetadataId(attachment.id);
    final normalizedName = _normalizeAttachmentText(
      attachment.filename,
      maxBytes: draftSyncMaxAttachmentNameBytes,
    );
    final normalizedMime = _normalizeAttachmentText(
      attachment.mimeType,
      maxBytes: draftSyncMaxAttachmentMimeBytes,
    );
    final mergedUrls = _mergeAttachmentUrls(
      existing?.draftDownloadMetadata.hasEncryptedSource == false
          ? existing?.draftDownloadMetadata.sourceUrls
          : null,
      attachment.url,
    );
    return FileMetadataData(
      id: metadataId,
      filename: normalizedName ?? existing?.filename ?? metadataId,
      sourceUrls: mergedUrls,
      mimeType: normalizedMime ?? existing?.mimeType,
      sizeBytes: attachment.sizeBytes ?? existing?.sizeBytes,
      width: attachment.width ?? existing?.width,
      height: attachment.height ?? existing?.height,
      plainTextHashes: existing?.plainTextHashes,
      thumbnailType: existing?.thumbnailType,
      thumbnailData: existing?.thumbnailData,
    ).copyWith(file: existing?.file);
  }

  bool _hasAttachmentUrl(FileMetadataData metadata) =>
      _firstAttachmentUrl(metadata) != null;

  bool _fileMetadataIsEncrypted(FileMetadataData metadata) =>
      metadata.encryptionKey?.trim().isNotEmpty == true ||
      metadata.encryptionIV?.trim().isNotEmpty == true ||
      metadata.encryptionScheme?.trim().isNotEmpty == true;

  String? _firstAttachmentUrl(FileMetadataData metadata) {
    final urls = metadata.sourceUrls;
    if (urls == null || urls.isEmpty) {
      return null;
    }
    for (final url in urls) {
      final trimmed = url.trim();
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
    }
    return null;
  }

  List<String>? _mergeAttachmentUrls(List<String>? existing, String? incoming) {
    final urls = <String>{};
    if (existing != null) {
      for (final value in existing) {
        final normalized = _normalizeAttachmentUrl(value);
        if (normalized != null) {
          urls.add(normalized);
        }
      }
    }
    final normalizedIncoming = _normalizeAttachmentUrl(incoming);
    if (normalizedIncoming != null) {
      urls.add(normalizedIncoming);
    }
    if (urls.isEmpty) {
      return null;
    }
    return urls.toList(growable: false);
  }

  String? _normalizeAttachmentText(String? value, {required int maxBytes}) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final clamped = clampUtf8Value(trimmed, maxBytes: maxBytes);
    if (clamped == null || clamped.trim().isEmpty) return null;
    return clamped;
  }

  String? _normalizeAttachmentUrl(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final clamped = clampUtf8Value(
      trimmed,
      maxBytes: draftSyncMaxAttachmentUrlBytes,
    );
    if (clamped == null || clamped.trim().isEmpty) return null;
    final uri = Uri.tryParse(clamped);
    if (uri == null || !uri.hasAuthority || !uri.hasScheme) return null;
    final scheme = uri.scheme.toLowerCase();
    if (!draftSyncAllowedAttachmentSchemes.contains(scheme)) return null;
    return uri.toString();
  }

  Future<Set<String>> _importLegacyDraftSyncState(int operationEpoch) async {
    _requireDraftSession(operationEpoch);
    final sourceId = await _ensureDraftSourceId();
    _requireDraftSession(operationEpoch);
    final retractions = await _dbOpReturning<XmppStateStore, Set<String>>((ss) {
      _requireDraftSession(operationEpoch);
      return _normalizeLegacyDraftSyncIds(
        (ss.read(key: _draftSyncPendingRetractionsKey) as List?)
            ?.cast<Object?>(),
      ).toSet();
    });
    _requireDraftSession(operationEpoch);
    await _dbOpReturning<XmppDatabase, void>(
      (db) => db.transaction(() async {
        _requireDraftSession(operationEpoch);
        final drafts = await db.getDrafts(start: 0, end: 0);
        for (final draft in drafts) {
          if (draft.causalToken == null) {
            await _importLocalDraftInDb(db, draft.id, sourceId);
          }
        }
        for (final syncId in retractions) {
          final current = await db.getDraftReplicaValues(syncId);
          if (current.isNotEmpty) continue;
          const context = DraftCausalContext.empty();
          await db.applyDraftReplicaValue(
            value: DraftReplicaValue(
              itemId: DraftReplicaValue.itemIdFor(
                draftSyncId: syncId,
                actorId: sourceId,
              ),
              draftSyncId: syncId,
              actorId: sourceId,
              counter: context.nextCounter(sourceId),
              causalContext: context,
              kind: DraftReplicaKind.discarded,
              createdAt: DateTime.timestamp(),
              document: null,
              attachmentMetadataIds: const <String>[],
              publicationState: 'pending',
              syncIssue: null,
            ),
            attachmentMetadata: const <FileMetadataData>[],
          );
        }
      }),
    );
    _requireDraftSession(operationEpoch);
    await _dbOpReturning<XmppStateStore, void>((ss) async {
      _requireDraftSession(operationEpoch);
      await ss.write(
        key: _draftSyncPendingPublishesKey,
        value: const <String>[],
      );
    });
    _requireDraftSession(operationEpoch);
    return retractions;
  }

  Iterable<String> _normalizeLegacyDraftSyncIds(Iterable<Object?>? raw) sync* {
    if (raw == null) {
      return;
    }
    for (final entry in raw) {
      final normalized = entry?.toString().trim();
      if (normalized != null && normalized.isNotEmpty) {
        yield normalized;
      }
    }
  }

  Future<Draft?> _normalizeCalendarTaskDraft(Draft draft) async {
    final calendarTaskIcsMessage = draft.calendarTaskIcsMessage;
    if (calendarTaskIcsMessage == null) {
      return draft;
    }
    final causalToken = draft.causalToken;
    if (causalToken == null ||
        draft.hasConflict ||
        draft.attachmentMetadata.values.length >= draftSyncMaxAttachments) {
      return null;
    }
    final isCurrent = await _dbOpReturning<XmppDatabase, bool>(
      (db) => db.draftCausalTokenIsCurrent(id: draft.id, token: causalToken),
    );
    if (!isCurrent) {
      return null;
    }
    final actorId = await _ensureDraftSourceId();
    final stage = await stageComposerAttachment(
      source: CalendarTaskAttachmentImportSource(
        task: calendarTaskIcsMessage.task,
      ),
      sessionId: uuid.v4(),
      fallbackId: uuid.v4(),
    );
    final committedAttachments = <ComposerAttachmentCommit>[];
    var draftPersisted = false;
    try {
      final normalized = await _dbOpReturning<XmppDatabase, Draft?>((db) async {
        if (!await db.draftCausalTokenIsCurrent(
          id: draft.id,
          token: causalToken,
        )) {
          return null;
        }
        final metadata = await _attachmentMetadataForPersistenceInDb(
          db,
          stage.attachment,
          committedAttachments: committedAttachments,
        );
        final existingMetadata = await db.getFileMetadataForIds(
          draft.attachmentMetadata.values,
        );
        final existingMetadataById = <String, FileMetadataData>{
          for (final entry in existingMetadata) entry.id: entry,
        };
        if (draft.attachmentMetadata.values.any(
          (metadataId) => !existingMetadataById.containsKey(metadataId),
        )) {
          throw const FormatException('Draft attachment metadata is missing.');
        }
        final baseDocument = DraftDocument.fromDraft(draft);
        final document = DraftDocument(
          recipients: baseDocument.recipients,
          body: baseDocument.body,
          subject: baseDocument.subject,
          quotingStanzaId: baseDocument.quotingStanzaId,
          quotingOriginId: baseDocument.quotingOriginId,
          quotingMucStanzaId: baseDocument.quotingMucStanzaId,
          quotingEmailMessageId: baseDocument.quotingEmailMessageId,
          quotingEmailAccountJid: baseDocument.quotingEmailAccountJid,
          quoteSnapshot: baseDocument.quoteSnapshot,
          attachmentMetadataIds: <String>[
            ...baseDocument.attachmentMetadataIds,
            metadata.id,
          ],
          calendarTaskIcsMessage: null,
          forwardedBlocks: baseDocument.forwardedBlocks,
          mayHaveBeenSent: baseDocument.mayHaveBeenSent,
        );
        return db.transaction(() async {
          if (!await db.draftCausalTokenIsCurrent(
            id: draft.id,
            token: causalToken,
          )) {
            return null;
          }
          final result = await db.saveDraftReplicaValue(
            id: draft.id,
            draftSyncId: causalToken.draftId,
            itemId: DraftReplicaValue.itemIdFor(
              draftSyncId: causalToken.draftId,
              actorId: actorId,
            ),
            actorId: actorId,
            observedToken: causalToken,
            createdAt: DateTime.timestamp().toUtc(),
            document: document,
            attachmentMetadata: <FileMetadataData>[
              for (final metadataId in draft.attachmentMetadata.values)
                existingMetadataById[metadataId]!,
              metadata,
            ],
            autosaveEnabled: draft.autosaveEnabled,
          );
          return result.draft;
        });
      });
      draftPersisted = normalized != null;
      if (normalized != null) {
        _scheduleDraftSync(normalized.syncMetadata.normalizedId);
      }
      return normalized;
    } finally {
      if (!draftPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      await deleteComposerStagedAttachmentPath(stage.staged.path);
    }
  }

  Future<String> _ensureDraftSourceId() async {
    final operationEpoch = lifecycleEpoch;
    final cached = _draftSourceId;
    if (cached != null && cached.trim().isNotEmpty) {
      return cached;
    }
    final stored = await _dbOpReturning<XmppStateStore, String?>(
      (ss) async => ss.read(key: _draftSyncSourceKey) as String?,
    );
    _requireDraftSession(operationEpoch);
    final trimmed = stored?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      _draftSourceId = trimmed;
      return trimmed;
    }
    final generated = uuid.v4();
    await _dbOp<XmppStateStore>(
      (ss) async => ss.write(key: _draftSyncSourceKey, value: generated),
    );
    _requireDraftSession(operationEpoch);
    _draftSourceId = generated;
    return generated;
  }

  Future<String> _persistDraftAttachmentMetadata(Attachment attachment) async {
    return _dbOpReturning<XmppDatabase, String>(
      (db) => _persistDraftAttachmentMetadataInDb(db, attachment),
    );
  }

  Future<String> _persistDraftAttachmentMetadataInDb(
    XmppDatabase db,
    Attachment attachment,
  ) async {
    final committedAttachments = <ComposerAttachmentCommit>[];
    final metadata = await _attachmentMetadataForPersistenceInDb(
      db,
      attachment,
      committedAttachments: committedAttachments,
    );
    var metadataPersisted = false;
    try {
      await db.saveFileMetadata(metadata);
      metadataPersisted = true;
    } on XmppException {
      if (!metadataPersisted) {
        await _deleteCommittedComposerAttachments(committedAttachments);
      }
      rethrow;
    } on ComposerAttachmentStagingException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    }
    return metadata.id;
  }

  Future<FileMetadataData> _attachmentMetadataForPersistenceInDb(
    XmppDatabase db,
    Attachment attachment, {
    List<ComposerAttachmentCommit>? committedAttachments,
  }) async {
    final metadataId = _resolvedFileMetadataId(attachment.metadataId);
    final stored = await db.getFileMetadata(metadataId);
    if (stored?.path case final path?) {
      if (await File(path).exists()) {
        return stored!;
      }
    }
    final existing = stored ?? attachment.sourceMetadata;
    if (existing != null && existing.id != metadataId) {
      throw const FormatException(
        'Attachment metadata identity does not match.',
      );
    }
    if (existing != null && attachment.fromDraftCopy) {
      return existing;
    }
    final committed = await commitComposerStagedAttachment(
      attachment: attachment,
      metadataId: metadataId,
      committedDirectory: await _composerAttachmentCommitDirectory(),
    );
    committedAttachments?.add(committed);
    final committedAttachment = committed.attachment;
    final fileName = committedAttachment.fileName.isNotEmpty
        ? committedAttachment.fileName
        : existing?.filename ?? p.basename(committedAttachment.path);
    final fileSizeBytes = committedAttachment.sizeBytes > 0
        ? committedAttachment.sizeBytes
        : existing?.sizeBytes;
    final metadata = FileMetadataData(
      id: metadataId,
      filename: fileName,
      path: committedAttachment.path,
      sourceUrls: existing?.sourceUrls,
      draftSourceUrls: existing?.draftSourceUrls,
      mimeType: committedAttachment.mimeType ?? existing?.mimeType,
      sizeBytes: fileSizeBytes,
      width: committedAttachment.width ?? existing?.width,
      height: committedAttachment.height ?? existing?.height,
      encryptionKey: existing?.encryptionKey,
      encryptionIV: existing?.encryptionIV,
      encryptionScheme: existing?.encryptionScheme,
      cipherTextHashes: existing?.cipherTextHashes,
      plainTextHashes: existing?.plainTextHashes,
      thumbnailType: existing?.thumbnailType,
      thumbnailData: existing?.thumbnailData,
    );
    return metadata;
  }

  Future<void> _deleteCommittedComposerAttachments(
    Iterable<ComposerAttachmentCommit> commits,
  ) async {
    for (final commit in commits) {
      await deleteCommittedComposerAttachment(commit);
    }
  }

  String _resolvedFileMetadataId(String? metadataId) {
    final normalized = metadataId?.trim();
    if (normalized == null || normalized.isEmpty) {
      return uuid.v4();
    }
    return normalized;
  }

  FileMetadataData _normalizedFileMetadataData(FileMetadataData metadata) {
    final normalizedId = _resolvedFileMetadataId(metadata.id);
    if (normalizedId == metadata.id) {
      return metadata;
    }
    return metadata.copyWith(id: normalizedId);
  }

  Attachment _attachmentForMetadata(
    Attachment attachment,
    FileMetadataData metadata,
  ) {
    final metadataPath = metadata.path?.trim();
    return attachment.copyWith(
      metadataId: metadata.id,
      path: metadataPath == null || metadataPath.isEmpty
          ? attachment.path
          : metadataPath,
      fileName: metadata.filename.isEmpty
          ? attachment.fileName
          : metadata.filename,
      mimeType: metadata.mimeType ?? attachment.mimeType,
      sizeBytes: metadata.sizeBytes ?? attachment.sizeBytes,
      width: metadata.width ?? attachment.width,
      height: metadata.height ?? attachment.height,
    );
  }

  FileMetadataData _mergeUploadMetadataIntoCommitted({
    required FileMetadataData committed,
    required FileMetadataData upload,
  }) {
    final normalizedUpload = _normalizedFileMetadataData(upload);
    return committed.copyWith(
      id: committed.id,
      filename: normalizedUpload.filename.isEmpty
          ? committed.filename
          : normalizedUpload.filename,
      sourceUrls: normalizedUpload.sourceUrls ?? committed.sourceUrls,
      mimeType: normalizedUpload.mimeType ?? committed.mimeType,
      sizeBytes: normalizedUpload.sizeBytes ?? committed.sizeBytes,
      width: normalizedUpload.width ?? committed.width,
      height: normalizedUpload.height ?? committed.height,
      encryptionKey: normalizedUpload.encryptionKey,
      encryptionIV: normalizedUpload.encryptionIV,
      encryptionScheme: normalizedUpload.encryptionScheme,
      cipherTextHashes: normalizedUpload.cipherTextHashes,
      plainTextHashes:
          normalizedUpload.plainTextHashes ?? committed.plainTextHashes,
      thumbnailType: normalizedUpload.thumbnailType ?? committed.thumbnailType,
      thumbnailData: normalizedUpload.thumbnailData ?? committed.thumbnailData,
    );
  }

  Future<void> _deleteDraftAttachmentMetadata(
    Iterable<String> metadataIds,
  ) async {
    if (metadataIds.isEmpty) return;
    await _dbOp<XmppDatabase>((db) async {
      for (final metadataId in metadataIds) {
        await db.deleteFileMetadata(metadataId);
      }
    });
  }

  Future<Set<String>> _draftReplicaAttachmentIds(
    XmppDatabase db,
    String syncId,
  ) async => <String>{
    for (final value in await db.getDraftReplicaValues(syncId))
      ...value.attachmentMetadataIds,
  };

  Future<T> _withDraftReplicaCleanup<T>({
    required String syncId,
    required Future<T> Function(XmppDatabase db) operation,
    Iterable<String> introducedMetadataIds = const <String>[],
    Set<String>? deferredCleanup,
  }) async {
    final retiredMetadataIds = <String>{...introducedMetadataIds};
    final result = await _dbOpReturning<XmppDatabase, T>(
      (db) => db.transaction(() async {
        retiredMetadataIds.addAll(await _draftReplicaAttachmentIds(db, syncId));
        return operation(db);
      }),
    );
    if (deferredCleanup == null) {
      _scheduleDraftCleanup(metadataIds: retiredMetadataIds);
    } else {
      deferredCleanup.addAll(retiredMetadataIds);
    }
    return result;
  }

  void _scheduleDraftCleanup({
    Iterable<String> metadataIds = const <String>[],
  }) {
    final resolvedMetadataIds = metadataIds.toList(growable: false);
    if (resolvedMetadataIds.isEmpty) {
      return;
    }
    final operationEpoch = lifecycleEpoch;
    unawaited(
      fireAndForget(() async {
        for (final metadataId in resolvedMetadataIds) {
          _requireDraftSession(operationEpoch);
          await _deleteDraftAttachmentMetadata(<String>[metadataId]);
        }
      }, operationName: 'MessageService.cleanDraftAttachments'),
    );
  }

  String? get _databasePrefix;

  Stream<CalendarSyncDispatch> get calendarSyncDispatchStream {
    scheduleMicrotask(_flushPendingCalendarSyncDispatches);
    return _calendarSyncDispatchController.stream;
  }

  Stream<CalendarSyncWarning> get calendarSyncWarningStream =>
      _calendarSyncWarningController.stream;

  CalendarSyncWarning? takePendingCalendarSyncWarning() {
    final storage = _calendarSyncWarningStorage();
    if (storage == null) {
      return null;
    }
    final raw = storage.read(_calendarSyncWarningStorageKey);
    final warning = raw is String ? _calendarSyncWarningFromWire(raw) : null;
    if (warning != null) {
      unawaited(storage.delete(_calendarSyncWarningStorageKey));
    }
    return warning;
  }

  Stream<List<Message>> messageStreamForChat(
    String jid, {
    int start = 0,
    int end = 50,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) {
    DateTime? previousEmissionAt;
    return _localMessageStreamForChat(
      jid: jid,
      start: start,
      end: end,
      filter: filter,
    ).map((messages) {
      final visibleMessages = _withoutLegacyCalendarSyncEnvelopes(messages);
      final now = DateTime.timestamp();
      final previousAt = previousEmissionAt;
      SafeLogging.profileTrace(
        'chat.messageStream',
        'emit',
        fields: <String, Object?>{
          'chatHash': SafeLogging.profileFingerprint(jid.trim()),
          'count': visibleMessages.length,
          'emailBacked': _emailBackedMessageCount(visibleMessages),
          'undisplayed': _undisplayedMessageCount(visibleMessages),
          'sinceLastMs': previousAt == null
              ? null
              : now.difference(previousAt).inMilliseconds,
        },
      );
      previousEmissionAt = now;
      return visibleMessages;
    });
  }

  Stream<List<RelatedChatHistoryPreview>> relatedChatHistoryPreviewsStream({
    required String principalChatId,
    required String principalAccountJid,
  }) {
    return createSingleItemStream<
      List<RelatedChatHistoryPreview>,
      XmppDatabase
    >(
      watchFunction: (db) async {
        final initial = await db.getRelatedChatHistoryPreviews(
          principalChatId: principalChatId,
          principalAccountJid: principalAccountJid,
        );
        return db
            .watchRelatedChatHistoryPreviews(
              principalChatId: principalChatId,
              principalAccountJid: principalAccountJid,
            )
            .startWith(initial);
      },
    );
  }

  List<Message> _withoutLegacyCalendarSyncEnvelopes(List<Message> messages) {
    List<Message>? visibleMessages;
    for (var index = 0; index < messages.length; index += 1) {
      final message = messages[index];
      final body = message.body?.trim();
      if (body != null &&
          body.isNotEmpty &&
          CalendarSyncMessage.isCalendarSyncEnvelope(body)) {
        visibleMessages ??= messages.sublist(0, index);
        continue;
      }
      visibleMessages?.add(message);
    }
    return visibleMessages == null
        ? messages
        : List<Message>.unmodifiable(visibleMessages);
  }

  int _emailBackedMessageCount(Iterable<Message> messages) {
    var count = 0;
    for (final message in messages) {
      if (message.isEmailBacked) {
        count += 1;
      }
    }
    return count;
  }

  int _undisplayedMessageCount(Iterable<Message> messages) {
    var count = 0;
    for (final message in messages) {
      if (!message.displayed) {
        count += 1;
      }
    }
    return count;
  }

  Future<List<Message>> loadChatMessagesBefore({
    required String jid,
    required DateTime beforeTimestamp,
    required String beforeMessageId,
    int? beforeDeltaMsgId,
    required int limit,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, List<Message>>((db) async {
      final messages = await db.getChatMessagesBefore(
        jid,
        beforeTimestamp: beforeTimestamp,
        beforeMessageId: beforeMessageId,
        beforeDeltaMsgId: beforeDeltaMsgId,
        limit: limit,
        filter: filter,
      );
      return _withoutLegacyCalendarSyncEnvelopes(messages);
    });
  }

  void notifyDemoOutboundTextMessage({
    required String chatId,
    required String body,
  }) {
    if (!kEnableDemoChats) return;
    if (this case final DemoScriptService demo) {
      demo.handleDemoOutboundTextMessage(chatId: chatId, body: body);
    }
  }

  void notifyDemoOutboundAttachmentMessage({required String chatId}) {
    if (!kEnableDemoChats) return;
    if (this case final DemoScriptService demo) {
      demo.handleDemoOutboundAttachmentMessage(chatId: chatId);
    }
  }

  Future<void> updateDemoChatActivity({required String chatId}) async {
    if (!kEnableDemoChats) return;
    final timestamp = await _resolveDemoTimestampForChat(chatId, demoNow());
    await _dbOp<XmppDatabase>((db) async {
      final chat = await db.getChat(chatId);
      if (chat == null) return;
      await db.updateChat(
        chatId: chat.chatId,
        changes: ChatsCompanion(lastChangeTimestamp: Value(timestamp)),
      );
    });
  }

  Stream<List<Message>> _localMessageStreamForChat({
    required String jid,
    required int start,
    required int end,
    required MessageTimelineFilter filter,
  }) {
    return createSingleItemStream<List<Message>, XmppDatabase>(
      watchFunction: (db) async {
        final messagesStream = db.watchChatMessages(
          jid,
          start: start,
          end: end,
          filter: filter,
        );
        final initialMessages = await db.getChatMessages(
          jid,
          start: start,
          end: end,
          filter: filter,
        );
        final initialMessageIds = initialMessages
            .map((message) => message.stanzaID)
            .where((id) => id.isNotEmpty)
            .toSet();
        final initialReactions = await db.getReactionsForMessages(
          initialMessageIds,
          chatId: jid,
        );
        final chat = await db.getChat(jid);
        final accountJid = normalizedBareAddressValue(chat?.accountJid);
        if (chat == null || accountJid == null) {
          throw XmppMessageException();
        }
        return _combineMessageAndReactionStreams(
          accountJid: accountJid,
          chatType: chat.type,
          messageStream: messagesStream,
          initialMessages: initialMessages,
          initialReactions: initialReactions,
          reactionStreamFactory: (ids) =>
              db.watchReactionsForMessages(ids, chatId: jid),
          reactionSnapshotLoader: (ids) =>
              db.getReactionsForMessages(ids, chatId: jid),
        );
      },
    );
  }

  Future<LinkedXmppIngestionOutcome> ingestLinkedXmppMessage({
    required mox.MessageEvent event,
    required String accountJid,
    required LinkedXmppMessageDelivery delivery,
  }) async {
    event = legacyOmemoFailureEvent(event);
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    if (normalizedAccountJid == null) {
      throw const FormatException('Invalid linked XMPP account JID.');
    }
    if (event.type == _messageTypeError) {
      await _handleError(event, accountJid: normalizedAccountJid);
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (event.type == _messageTypeGroupchat ||
        event.error != null ||
        (!sameBareAddress(event.from.toString(), normalizedAccountJid) &&
            !sameBareAddress(event.to.toString(), normalizedAccountJid))) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (_hasOversizedMessageHtml(event, _log) ||
        _hasOversizedMessageBody(event, _log)) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (_hasInvalidArchiveOrigin(event, normalizedAccountJid)) {
      _log.warning(_mamOriginRejectedLog);
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    return _ingestInboundConversationMessage(
      event,
      accountJid: normalizedAccountJid,
      delivery: delivery,
      metadata: _extractFileMetadata(event),
    );
  }

  Future<void> ingestLinkedXmppProtocolEvent({
    required mox.XmppEvent event,
    required String accountJid,
  }) async {
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    final principalJid = normalizedBareAddressValue(myJid);
    if (normalizedAccountJid == null ||
        principalJid == null ||
        normalizedAccountJid == principalJid) {
      return;
    }

    if (event is mox.StanzaAckedEvent) {
      await _applyStreamAcknowledgment(event, normalizedAccountJid);
      return;
    }

    if (event is mox.StanzaSendingCancelledEvent) {
      final stanzaId = event.data.stanza.id?.trim();
      final peerJid = normalizedBareAddressValue(event.data.stanza.to);
      if (stanzaId == null || stanzaId.isEmpty || peerJid == null) return;
      final message = await _dbOpReturning<XmppDatabase, Message?>((db) async {
        final chat = await db.getAccountChat(
          accountJid: normalizedAccountJid,
          peerJid: peerJid,
        );
        if (chat == null) return null;
        return db.getMessageByProtocolReferenceId(
          stanzaId,
          chatId: chat.chatId,
          senderJid: normalizedAccountJid,
        );
      });
      if (message == null) return;
      final omemoError = MessageError.fromOmemo(event.data.cancelReason);
      await _handleMessageSendFailure(
        message.stanzaID,
        error: omemoError.isNone ? MessageError.unknown : omemoError,
        chatId: message.chatId,
      );
      return;
    }

    final String? peerJid;
    final String? referenceId;
    final bool received;
    final bool displayed;
    if (event is mox.DeliveryReceiptReceivedEvent) {
      peerJid = normalizedBareAddressValue(event.from.toString());
      referenceId = event.id.trim();
      received = true;
      displayed = false;
    } else if (event is mox.ChatMarkerEvent) {
      peerJid = normalizedBareAddressValue(event.from.toString());
      referenceId = event.id.trim();
      received = _chatMarkerCountsAsReceived(event.type);
      displayed = _chatMarkerCountsAsDisplayed(event.type);
    } else if (event is XmppTransportChatMarkerEvent) {
      if (event.messageType == _messageTypeGroupchat) return;
      final from = normalizedBareAddressValue(event.from.toString());
      final to = normalizedBareAddressValue(event.to.toString());
      if (from == normalizedAccountJid) {
        await _applySelfDisplayedChatMarker(
          event,
          accountJid: normalizedAccountJid,
        );
        return;
      }
      referenceId = event.id.trim();
      if (to != normalizedAccountJid) return;
      peerJid = from;
      received = _chatMarkerCountsAsReceived(event.type);
      displayed = _chatMarkerCountsAsDisplayed(event.type);
    } else {
      return;
    }
    if (peerJid == null ||
        peerJid.isEmpty ||
        sameBareAddress(peerJid, normalizedAccountJid) ||
        referenceId.isEmpty) {
      return;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) =>
          db.getDirectChat(accountJid: normalizedAccountJid, peerJid: peerJid!),
    );
    if (chat == null) return;
    await _applyPeerOutboundMessageStatus(
      chatId: chat.chatId,
      id: referenceId,
      acked: true,
      received: received,
      displayed: displayed,
      applyThrough:
          event is mox.ChatMarkerEvent || event is XmppTransportChatMarkerEvent,
    );
  }

  Future<void> _applyStreamAcknowledgment(
    mox.StanzaAckedEvent event,
    String accountJid,
  ) async {
    if (event.stanza.tag != _messageTag) return;
    final stanzaId = normalizeWireMessageReferenceValue(event.stanza.id);
    final peerJid = validatedBareAddress(event.stanza.to);
    if (stanzaId == null || peerJid == null) return;
    await _dbOp<XmppDatabase>((db) async {
      final message = await db.getMessageByAccountStanzaId(
        accountJid: accountJid,
        stanzaId: stanzaId,
      );
      if (message == null) return;
      final chat = await db.getChat(message.chatId);
      if (chat == null ||
          !sameBareAddress(chat.accountJid, accountJid) ||
          !sameBareAddress(chat.peerJid, peerJid)) {
        return;
      }
      await db.markMessageAcked(message.stanzaID, chatId: chat.chatId);
    });
  }

  Future<void> acknowledgeXmppMessage({
    required mox.MessageEvent event,
    required String accountJid,
    required XmppConnection connection,
  }) async {
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    if (normalizedAccountJid == null ||
        !_connectionBelongsToAccount(connection, normalizedAccountJid) ||
        await _isBlockedInboundSender(event, normalizedAccountJid)) {
      return;
    }
    await _acknowledgeMessageOnAccount(
      event,
      accountJid: normalizedAccountJid,
      connection: connection,
    );
  }

  Future<Chat?> _ensureInboundXmppChat({
    required String accountJid,
    required String peerJid,
    required ChatType chatType,
    required mox.MessageEvent event,
  }) {
    return _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.transaction(() async {
        final existing = await db.getAccountChat(
          accountJid: accountJid,
          peerJid: peerJid,
        );
        if (existing != null) {
          return existing.type == chatType ? existing : null;
        }
        final Chat persisted;
        if (chatType == ChatType.chat) {
          persisted = await db.ensureXmppChat(
            accountJid: accountJid,
            peerJid: peerJid,
            lastChangeTimestamp: Chat.emptyActivityTimestamp,
          );
        } else {
          final created =
              Chat.xmpp(
                chatId: sameBareAddress(accountJid, myJid)
                    ? peerJid
                    : const Uuid().v4(),
                accountJid: accountJid,
                peerJid: peerJid,
              ).copyWith(
                type: chatType,
                lastChangeTimestamp: Chat.emptyActivityTimestamp,
              );
          await db.createChat(created);
          final stored = await db.getAccountChat(
            type: chatType,
            accountJid: accountJid,
            peerJid: peerJid,
          );
          if (stored == null) {
            throw StateError(
              'Failed to persist the canonical inbound XMPP chat identity.',
            );
          }
          persisted = stored;
        }
        if (normalizeWireMessageReferenceValue(event.id) != null &&
            await db.discardEmptyChatForDeletedReplay(
              Message.fromMox(
                event,
                chatId: persisted.chatId,
                accountJid: accountJid,
              ),
              chat: persisted,
              mutationTargetIds: {
                if (event.extensions.get<mox.LastMessageCorrectionData>()
                    case final correction?)
                  ?normalizeWireMessageReferenceValue(correction.id),
                if (event.extensions.get<mox.MessageRetractionData>()
                    case final retraction?)
                  ?normalizeWireMessageReferenceValue(retraction.id),
              },
            )) {
          return null;
        }
        return persisted;
      }),
    );
  }

  Future<LinkedXmppIngestionOutcome> _ingestInboundConversationMessage(
    mox.MessageEvent event, {
    required String accountJid,
    required LinkedXmppMessageDelivery? delivery,
    required FileMetadataData? metadata,
    int? archiveEpoch,
  }) async {
    event = legacyOmemoFailureEvent(event);
    if (event.encryptionError != null) metadata = null;
    final principalAccountJid = myJid;
    final isPrincipalAccount = accountJid == principalAccountJid;
    if (await _isBlockedInboundSender(event, accountJid)) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    final peerJid = _peerJidForEvent(event, accountJid: accountJid);
    if (peerJid == null) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (event.get<_ArchivedMessageStatus>() case final status?) {
      if (status.receipt case final receipt?) {
        if (isPrincipalAccount) {
          await _applyDeliveryReceipt(receipt);
        } else {
          await ingestLinkedXmppProtocolEvent(
            event: receipt,
            accountJid: accountJid,
          );
        }
      }
      if (status.marker case final marker?) {
        if (isPrincipalAccount) {
          await _applyTransportChatMarker(marker);
        } else {
          await ingestLinkedXmppProtocolEvent(
            event: marker,
            accountJid: accountJid,
          );
        }
      }
      if (status.standalone &&
          !event.displayable &&
          metadata == null &&
          event.encryptionError == null) {
        return LinkedXmppIngestionOutcome.protocolOnly;
      }
    }
    final chat = await _ensureInboundXmppChat(
      accountJid: accountJid,
      peerJid: peerJid,
      event: event,
      chatType: event.type == _messageTypeGroupchat
          ? ChatType.groupChat
          : ChatType.chat,
    );
    if (chat == null) {
      if (isPrincipalAccount) await _acknowledgeMessage(event);
      return LinkedXmppIngestionOutcome.durableMessage;
    }

    if (event.extensions.get<MessageRetractionTombstoneData>() != null) {
      final applied = await _handleArchivedRetractionTombstone(
        event,
        accountJid: accountJid,
        chat: chat,
      );
      if (applied && isPrincipalAccount) {
        await _acknowledgeMessage(event, chatId: chat.chatId);
      }
      return applied
          ? LinkedXmppIngestionOutcome.durableMessage
          : LinkedXmppIngestionOutcome.protocolOnly;
    }

    final reactionDisposition = await _handleReactions(
      event,
      accountJid: accountJid,
      chatId: chat.chatId,
    );
    if (reactionDisposition.consumesEvent) {
      return switch (reactionDisposition) {
        _InboundMutationDisposition.applied ||
        _InboundMutationDisposition.durablyQueued =>
          LinkedXmppIngestionOutcome.durableMutation,
        _ => LinkedXmppIngestionOutcome.protocolOnly,
      };
    }

    final isGroupChat = event.type == _messageTypeGroupchat;
    final chatType = isGroupChat ? ChatType.groupChat : ChatType.chat;
    if (normalizeWireMessageReferenceValue(event.id) == null) {
      final outcome = await _handleInboundConversationControls(
        event,
        accountJid: accountJid,
        chatId: chat.chatId,
        archiveEpoch: archiveEpoch,
      );
      if (outcome != null) return outcome;
      if (event.displayable ||
          event.encryptionError != null ||
          metadata != null) {
        _log.warning(
          'Ignoring inbound XMPP message without a valid stanza ID.',
        );
      }
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (isGroupChat &&
        (!resolveRoomStanzaId(
              event.get<mox.StableIdData>()?.stanzaIds,
              peerJid,
            ).valid ||
            event.get<RoomOccupantIdData>()?.valid == false)) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    var message = Message.fromMox(
      event,
      chatId: chat.chatId,
      accountJid: accountJid,
      senderRealJid: isPrincipalAccount
          ? _senderRealJidForInboundMessageEvent(event, chatType: chatType)
          : null,
    );
    if ((event.encryptionError != null ||
            event.extensions.get<mox.LastMessageCorrectionData>() != null) &&
        await _dbOpReturning<XmppDatabase, bool>(
          (db) => db.hasProcessedMessageCorrection(
            accountJid: accountJid,
            chatId: chat.chatId,
            senderJid: message.senderJid,
            stanzaId: message.stanzaID,
          ),
        )) {
      if (isPrincipalAccount) {
        await _acknowledgeMessage(event, chatId: chat.chatId);
      }
      return LinkedXmppIngestionOutcome.durableMutation;
    }
    final serverStanzaId = normalizeWireMessageReferenceValue(
      message.serverStanzaId,
    );
    final stableKey = isGroupChat
        ? _roomStableKey(event, message)
        : _stableKeyForEvent(event, scopeToSender: true);

    message = message.copyWith(
      timestamp: message.timestamp ?? DateTime.timestamp(),
    );
    final isServerThread =
        isPrincipalAccount && chat.isAxiImServerAnnouncementThread;
    if (isServerThread) {
      message = _normalizeDefaultDomainSystemMessage(message);
    } else if (!isPrincipalAccount) {
      final senderJid = normalizedBareAddressValue(message.senderJid);
      if (senderJid == null) {
        return LinkedXmppIngestionOutcome.protocolOnly;
      }
      message = message.copyWith(
        senderJid: senderJid,
        originID: normalizeWireMessageReferenceValue(message.trimmedOriginId),
        serverStanzaId: serverStanzaId,
        serverStanzaBy: serverStanzaId == null ? null : message.serverStanzaBy,
      );
    }

    final resolvedMetadata =
        metadata ??
        (message.pseudoMessageType == null
            ? _linkMediaFileMetadata(message.body)
            : null);
    if (isPrincipalAccount && message.isMailPushNotifyMarker) {
      await _acknowledgeMessage(event, chatId: chat.chatId);
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    message = _applyArchivedSelfAcknowledgement(
      message,
      event,
      accountJid: accountJid,
      chatType: chatType,
    );
    if (resolvedMetadata != null) {
      message = message.copyWith(
        fileMetadataID: resolvedMetadata.id,
        body: resolvedMetadata.xmppAttachmentCaption(message.body),
      );
    }
    final axiWelcomeDuplicateKey =
        isServerThread && _isArchivedOrOfflineMessage(event)
        ? _axiWelcomeDuplicateKey(message)
        : null;
    final stableScope = message.chatId;

    if (await _dbOpReturning<XmppDatabase, bool>(
      (db) => db.isMessageDeleted(message, chat: chat),
    )) {
      if (isPrincipalAccount) {
        await _acknowledgeMessage(event, chatId: chat.chatId);
      }
      return LinkedXmppIngestionOutcome.durableMessage;
    }

    Future<LinkedXmppIngestionOutcome> reconcileDuplicate() async {
      _log.fine(
        'Dropping duplicate message for ${message.chatId} (${message.stanzaID})',
      );
      final duplicateStanzaId = await _hydrateDuplicatePayload(
        incoming: message,
        authenticatedOmemo: event.encrypted && event.encryptionError == null
            ? event.get<LegacyOmemoData>()
            : null,
        metadata: resolvedMetadata,
        body: message.body,
        isArchivedDuplicate: event.isFromMAM,
        preserveReadState: delivery?.marksImportedRead ?? false,
      );
      if (resolvedMetadata == null &&
          duplicateStanzaId != null &&
          message.pseudoMessageType == null) {
        _scheduleStoredLinkMediaResolution(
          archiveEpoch: archiveEpoch,
          messageId: duplicateStanzaId,
          chatId: message.chatId,
          body: message.body,
          rateLimit: true,
        );
      }
      if (isPrincipalAccount) {
        await _acknowledgeMessage(event, chatId: chat.chatId);
      }
      return LinkedXmppIngestionOutcome.durableMessage;
    }

    if (await _isDuplicate(
      message,
      event,
      stableScope: stableScope,
      stableKey: stableKey,
      axiWelcomeDuplicateKey: axiWelcomeDuplicateKey,
    )) {
      return reconcileDuplicate();
    }

    if (event.encryptionError case LegacyOmemoException(
      failure: LegacyOmemoFailure.duplicateMessage,
    )) {
      final digest = message.omemoEnvelopeDigest;
      if (digest != null &&
          await _dbOpReturning<XmppDatabase, bool>(
            (db) => db.hasDecryptedOmemoEnvelope(
              chatId: message.chatId,
              senderJid: message.senderJid,
              digest: digest,
            ),
          )) {
        return LinkedXmppIngestionOutcome.protocolOnly;
      }
    }

    if (delivery == LinkedXmppMessageDelivery.historical &&
        !message.isFromAccount(accountJid) &&
        !(isGroupChat &&
            _isSelfArchivedMessageEvent(event: event, chatType: chatType))) {
      message = message.copyWith(received: true, displayed: true);
    }

    final controlOutcome = await _handleInboundConversationControls(
      event,
      accountJid: accountJid,
      chatId: chat.chatId,
      archiveEpoch: archiveEpoch,
    );
    if (controlOutcome != null) return controlOutcome;

    final hasInvite =
        isPrincipalAccount &&
        (event.get<DirectMucInviteData>() != null ||
            event.get<AxiMucInvitePayload>() != null);
    if (!event.displayable &&
        !hasInvite &&
        event.encryptionError == null &&
        resolvedMetadata == null) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    message = await _resolveInboundReplyIds(message, chatType: chatType);

    await _handleFile(event, message.senderJid);

    final oldOmemoData = event.get<mox.OmemoData>();
    if (isPrincipalAccount && oldOmemoData != null) {
      final data = oldOmemoData;
      final newRatchets = data.newRatchets.values.map((e) => e.length);
      final newCount = newRatchets.fold(0, (value, count) => value + count);
      final replacedRatchets = data.replacedRatchets.values.map(
        (e) => e.length,
      );
      final replacedCount = replacedRatchets.fold(
        0,
        (value, count) => value + count,
      );
      final pseudoMessageData = {
        'ratchetsAdded': newRatchets.toList(),
        'ratchetsReplaced': replacedRatchets.toList(),
      };

      if (newCount > 0) {
        await _storeMessage(
          Message(
            stanzaID: _connection.generateId(),
            senderJid: accountJid,
            chatId: message.chatId,
            pseudoMessageType: PseudoMessageType.newDevice,
            pseudoMessageData: pseudoMessageData,
          ),
        );
      }

      if (replacedCount > 0) {
        await _storeMessage(
          Message(
            stanzaID: _connection.generateId(),
            senderJid: accountJid,
            chatId: message.chatId,
            pseudoMessageType: PseudoMessageType.changedDevice,
            pseudoMessageData: pseudoMessageData,
          ),
        );
      }
    }

    _InboundMessageWrite? write;
    final correctionTargetId = event.extensions
        .get<mox.LastMessageCorrectionData>()
        ?.id;
    await _storeMessage(
      message,
      inboundMetadata: resolvedMetadata,
      correctionTargetId: correctionTargetId,
      onInboundWrite: (result) => write = result,
    );
    if (write == _InboundMessageWrite.roomReplay) {
      return reconcileDuplicate();
    }
    final storedMessage = await loadMessageByStanzaId(
      message.stanzaID,
      chatId: message.chatId,
    );
    if (chatType == ChatType.groupChat &&
        storedMessage != null &&
        !storedMessage.canMergeRoomMessage(message)) {
      return LinkedXmppIngestionOutcome.protocolOnly;
    }
    if (isPrincipalAccount &&
        storedMessage != null &&
        storedMessage.senderJid == message.senderJid) {
      if (stableKey != null) _rememberStableKey(stableScope, stableKey);
      if (axiWelcomeDuplicateKey != null) {
        _rememberAxiWelcomeDuplicateKey(axiWelcomeDuplicateKey);
      }
    }
    if (storedMessage?.retracted == true) message = storedMessage!;
    if (correctionTargetId != null && storedMessage == null) {
      return LinkedXmppIngestionOutcome.durableMutation;
    }
    if (resolvedMetadata == null &&
        !message.retracted &&
        message.pseudoMessageType == null) {
      _scheduleStoredLinkMediaResolution(
        archiveEpoch: archiveEpoch,
        messageId: message.stanzaID,
        chatId: message.chatId,
        body: message.body,
        rateLimit: true,
      );
    }
    if (resolvedMetadata != null &&
        !message.retracted &&
        delivery != LinkedXmppMessageDelivery.historical &&
        _allowInboundAttachmentAutoDownload(message.chatId)) {
      fireAndForget(
        () => _autoDownloadTrustedInboundAttachment(
          archiveEpoch: archiveEpoch,
          message: message,
          metadataId: resolvedMetadata.id,
        ),
        operationName: 'MessageService.autoDownloadInboundAttachment',
      );
    }

    if (isPrincipalAccount) {
      await _recordArchiveCursorForInboundMessage(
        message: message,
        event: event,
        isGroupChat: isGroupChat,
      );
    }
    final inserted = write == _InboundMessageWrite.inserted;
    if (inserted &&
        delivery != LinkedXmppMessageDelivery.historical &&
        !_isArchivedOrOfflineMessage(event)) {
      _messageStream.add(message);
    }
    if (isPrincipalAccount) {
      await _acknowledgeMessage(event, chatId: chat.chatId);
    }
    return inserted
        ? LinkedXmppIngestionOutcome.insertedMessage
        : LinkedXmppIngestionOutcome.durableMessage;
  }

  Future<LinkedXmppIngestionOutcome?> _handleInboundConversationControls(
    mox.MessageEvent event, {
    required String accountJid,
    required String chatId,
    required int? archiveEpoch,
  }) async {
    await _handleChatState(event, chatId: chatId, accountJid: accountJid);
    final correctionDisposition = await _handleCorrection(
      event,
      accountJid: accountJid,
      chatId: chatId,
      archiveEpoch: archiveEpoch,
    );
    if (correctionDisposition.consumesEvent) {
      return switch (correctionDisposition) {
        _InboundMutationDisposition.applied ||
        _InboundMutationDisposition.durablyQueued =>
          LinkedXmppIngestionOutcome.durableMutation,
        _ => LinkedXmppIngestionOutcome.protocolOnly,
      };
    }
    final retractionDisposition = await _handleRetraction(
      event,
      accountJid: accountJid,
      chatId: chatId,
    );
    if (retractionDisposition.consumesEvent) {
      return switch (retractionDisposition) {
        _InboundMutationDisposition.applied ||
        _InboundMutationDisposition.durablyQueued =>
          LinkedXmppIngestionOutcome.durableMutation,
        _ => LinkedXmppIngestionOutcome.protocolOnly,
      };
    }
    if (accountJid == myJid && await _handlePinMessageMutation(event)) {
      return LinkedXmppIngestionOutcome.durableMutation;
    }
    return null;
  }

  Future<FileMetadataData?> _storeMessage(
    Message message, {
    Attachment? attachment,
    FileMetadataData? inboundMetadata,
    FileMetadataData? uploadedMetadata,
    String? correctionTargetId,
    String? retryOfStanzaId,
    void Function(_InboundMessageWrite)? onInboundWrite,
  }) async {
    final chat = await loadChat(message.chatId);
    final accountJid = normalizedBareAddressValue(chat?.accountJid);
    if (chat == null || accountJid == null) {
      throw XmppMessageException();
    }
    final isPrincipalAccount = sameBareAddress(accountJid, myJid);
    final resolvedChatType = chat.type;
    final shouldSeedConversationIndex =
        isPrincipalAccount &&
        resolvedChatType == ChatType.chat &&
        !isMultiDeviceSyncMessage(
          subject: message.subject,
          body: message.body,
        ) &&
        await _dbOpReturning<XmppDatabase, bool>((db) async {
          final chat = await db.getChat(message.chatId);
          return chat != null;
        });
    final committedAttachments = <ComposerAttachmentCommit>[];
    FileMetadataData? attachmentMetadata;
    var messageSaved = false;
    try {
      await _dbOp<XmppDatabase>((db) async {
        await db.transaction(() async {
          if (resolvedChatType == ChatType.groupChat &&
              message.trimmedMucStanzaId != null &&
              (await _storedRoomMessageMatches(db, message)).isNotEmpty) {
            onInboundWrite?.call(_InboundMessageWrite.roomReplay);
            return;
          }
          if (inboundMetadata != null) {
            if (resolvedChatType == ChatType.groupChat) {
              final existing = await db.getMessageByStanzaID(
                message.stanzaID,
                chatId: message.chatId,
              );
              if (existing != null && !existing.canMergeRoomMessage(message)) {
                return;
              }
            }
            await db.saveFileMetadata(inboundMetadata);
          }
          if (attachment != null) {
            if (attachment.metadataId != message.fileMetadataID) {
              throw const FormatException(
                'Message attachment identity does not match.',
              );
            }
            FileMetadataData metadata;
            try {
              metadata = await _attachmentMetadataForPersistenceInDb(
                db,
                attachment,
                committedAttachments: committedAttachments,
              );
            } on ComposerAttachmentStagingException catch (error) {
              throw XmppMessageException(error);
            }
            if (uploadedMetadata != null) {
              metadata = _mergeUploadMetadataIntoCommitted(
                committed: metadata,
                upload: uploadedMetadata,
              );
            }
            await db.saveFileMetadata(metadata);
            attachmentMetadata = metadata;
          }
          if (_messageProvesDirectXmppCapability(message, resolvedChatType)) {
            await db.markDirectChatXmppCapable(message.chatId);
          }
          final result = await db.saveMessage(
            message,
            chatType: resolvedChatType,
            selfJid: accountJid,
            correctionTargetId: correctionTargetId,
          );
          if (retryOfStanzaId != null) {
            final original = await db.getMessageByStanzaID(
              retryOfStanzaId,
              chatId: message.chatId,
            );
            if (result.change != MessageSaveChange.inserted ||
                original == null ||
                original.senderJid != accountJid ||
                original.retracted ||
                original.error.isNone ||
                original.manualSendAgainStanzaID != null) {
              throw XmppMessageException();
            }
            await db.markMessageManualSendAgain(
              chatId: message.chatId,
              stanzaId: original.stanzaID,
              sendAgainStanzaId: message.stanzaID,
            );
          }
          if (result.change == MessageSaveChange.ignored) return;
          final stored = await db.getMessageByStanzaID(
            message.stanzaID,
            chatId: message.chatId,
          );
          if (stored == null) return;
          messageSaved = true;
          if (message.archiveTimestamp != null &&
              stored.senderJid == message.senderJid) {
            await _markPreLinkHistory(db, chat, stored);
          }
          if (result.change == MessageSaveChange.inserted) {
            onInboundWrite?.call(_InboundMessageWrite.inserted);
          }
          await _applyPendingRetractions(db, stored, resolvedChatType);
          if (!isPrincipalAccount) {
            await _applyPendingXmppMutations(
              db: db,
              message: stored,
              accountJid: accountJid,
            );
          }
        });
      });
    } on XmppException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    } on FileSystemException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    } on ComposerAttachmentStagingException {
      await _deleteCommittedComposerAttachments(committedAttachments);
      rethrow;
    }
    if (!messageSaved) return attachmentMetadata;
    await _applyMucInviteLifecycleToRoomState(message);
    if (shouldSeedConversationIndex) {
      await _seedConversationIndexForDirectChatCreation(message.chatId);
    }
    await _applyPendingOutboundMessageStatusesForChat(message.chatId);
    if (_pendingSelfDisplayedMarkersByChat.isNotEmpty) {
      await _applyPendingSelfDisplayedMarkersForChat(
        chat,
        message.referenceIds,
      );
    }
    if (isPrincipalAccount) {
      await _applyPendingMdsDisplayedForChat(chat);
      await _applyPendingInboundReactionsForMessage(message);
      await _applyPendingInboundPinMutationsForMessage(message);
    }
    return attachmentMetadata;
  }

  Future<void> _applyPendingXmppMutations({
    required XmppDatabase db,
    required Message message,
    required String accountJid,
  }) async {
    final principalJid = normalizedBareAddressValue(myJid);
    if (principalJid == null) return;
    final referenceIds = message.referenceIds;
    final pending = await db.getLinkedXmppPendingMutations(
      principalJid: principalJid,
      accountJid: accountJid,
      chatId: message.chatId,
      referenceIds: referenceIds,
    );
    final chat = await db.getChat(message.chatId);
    for (final mutation in pending) {
      final stored = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (stored == null ||
          ((mutation.kind == LinkedXmppPendingMutationKind.correction ||
                  mutation.kind == LinkedXmppPendingMutationKind.retraction) &&
              await db.isDeletedMessageReference(
                chatId: message.chatId,
                senderJid: mutation.senderJid,
                referenceId: mutation.referenceId,
              ))) {
        await db.deleteLinkedXmppPendingMutation(mutation);
        continue;
      }
      message = stored;
      final sender = mox.JID.fromString(mutation.senderJid);
      switch (mutation.kind) {
        case LinkedXmppPendingMutationKind.correction:
          if (mutation.body != null &&
              !message.retracted &&
              message.editable &&
              _correctionEncryptionIdentityMatches(
                message: message,
                correctionFingerprint: mutation.omemoFingerprint,
              ) &&
              message.authorizedForMutation(from: sender, actorRealJid: null)) {
            await db.saveMessageEdit(
              messageId: message.stanzaID,
              body: mutation.body,
              subject: mutation.subject == null
                  ? const Value.absent()
                  : Value(mutation.subject),
              correctionStanzaId: mutation.stanzaId,
              encryptionProtocol: mutation.omemoFingerprint == null
                  ? EncryptionProtocol.none
                  : EncryptionProtocol.omemo,
              chatId: message.chatId,
            );
            await _resyncLinkMediaAfterCorrection(
              db: db,
              message: message,
              body: mutation.body,
            );
          }
        case LinkedXmppPendingMutationKind.retraction:
          if (message.authorizedForMutation(from: sender, actorRealJid: null)) {
            await db.markMessageRetracted(
              message.stanzaID,
              chatId: message.chatId,
            );
          }
        case LinkedXmppPendingMutationKind.reaction:
          final senderJid = sender.toBare().toString();
          if (_isDirectReactionSenderAuthorized(
            senderJid: senderJid,
            accountJid: accountJid,
            peerJid: chat?.peerJid,
          )) {
            final emojis = (jsonDecode(mutation.emojisJson ?? '[]') as List)
                .cast<String>()
                .clampReactionEmojis();
            final existingState = await db.getReactionState(
              messageId: message.stanzaID,
              senderJid: senderJid,
              chatId: message.chatId,
            );
            if (!_isStaleDelayedReactionUpdate(
              delayedAt: mutation.delayedAt,
              existingState: existingState,
            )) {
              await db.clearReactionsForMessageSender(
                messageId: message.stanzaID,
                senderJid: senderJid,
                chatId: message.chatId,
              );
              await db.replaceReactions(
                messageId: message.stanzaID,
                senderJid: senderJid,
                emojis: emojis,
                updatedAt: mutation.occurredAt,
                identityVerified: true,
                chatId: message.chatId,
              );
            }
          }
      }
      await db.deleteLinkedXmppPendingMutation(mutation);
    }
  }

  bool _messageProvesDirectXmppCapability(Message message, ChatType chatType) {
    return chatType == ChatType.chat &&
        !message.isEmailBacked &&
        message.error == MessageError.none &&
        message.pseudoMessageType == null &&
        !isMultiDeviceSyncMessage(subject: message.subject, body: message.body);
  }

  Future<void> _applyMucInviteLifecycleToRoomState(Message message) async {}

  Future<void> _prepareOutboundChatSend({
    required String chatId,
    required ChatType chatType,
  }) async {}

  MucActorIdentity _outboundMessageIdentityForChat({
    required String chatId,
    required String accountJid,
    required ChatType chatType,
  }) => MucActorIdentity.direct(senderJid: accountJid);

  Future<Message> _refreshPendingOutboundMessageIdentityForChat({
    required Message message,
    required String accountJid,
    required ChatType chatType,
    required bool updateStoredMessage,
  }) async {
    if (chatType != ChatType.groupChat) {
      return message;
    }
    final senderIdentity = _outboundMessageIdentityForChat(
      chatId: message.chatId,
      accountJid: accountJid,
      chatType: chatType,
    );
    if (message.senderJid == senderIdentity.senderJid &&
        message.senderRealJid == senderIdentity.senderRealJid &&
        message.occupantID == senderIdentity.occupantId) {
      return message;
    }
    if (updateStoredMessage) {
      await _dbOp<XmppDatabase>(
        (db) => db.replacePendingOutboundMucIdentity(
          messageId: message.stanzaID,
          senderJid: senderIdentity.senderJid,
          senderRealJid: senderIdentity.senderRealJid,
          occupantID: senderIdentity.occupantId,
          chatId: message.chatId,
        ),
      );
    }
    return message.copyWith(
      senderJid: senderIdentity.senderJid,
      senderRealJid: senderIdentity.senderRealJid,
      occupantID: senderIdentity.occupantId,
    );
  }

  String? _senderRealJidForInboundMessageEvent(
    mox.MessageEvent event, {
    required ChatType chatType,
  }) => null;

  String? _senderRealJidForInboundMutationEvent(
    mox.MessageEvent event, {
    required bool isGroupChat,
  }) => null;

  void _scheduleArchiveSyncAfterJoin({
    required String chatId,
    required ChatType chatType,
  }) {}

  Future<bool> _canFetchArchiveForChat({
    required String chatId,
    required ChatType chatType,
  }) async {
    if (chatType == ChatType.groupChat) {
      return false;
    }
    return await resolveMamSupport();
  }

  String? _peerJidForEvent(
    mox.MessageEvent event, {
    required String accountJid,
  }) {
    final String peerJid;
    if (event.type == _messageTypeGroupchat) {
      peerJid = event.from.toBare().toString();
    } else {
      if (sameBareAddress(event.from.toString(), accountJid)) {
        peerJid = event.to.toBare().toString();
      } else {
        peerJid = event.from.toBare().toString();
      }
    }
    return normalizedBareAddressValue(peerJid);
  }

  Future<String?> _inboundChatIdForAccountPeer({
    required String? chatId,
    required String accountJid,
    required String peerJid,
  }) async {
    return _dbOpReturning<XmppDatabase, String?>((db) async {
      if (chatId != null) {
        final normalizedChatId = chatId.trim();
        if (normalizedChatId.isEmpty) {
          return null;
        }
        final chat = await db.getChat(normalizedChatId);
        if (chat == null ||
            !sameNormalizedAddressValue(chat.accountJid, accountJid) ||
            !sameNormalizedAddressValue(chat.peerJid, peerJid)) {
          return null;
        }
        return chat.chatId;
      }
      final chat = await db.getAccountChat(
        accountJid: accountJid,
        peerJid: peerJid,
      );
      return chat?.chatId;
    });
  }

  Future<String?> _principalChatIdForPeer(String peerJid) async {
    final accountJid = normalizedBareAddressValue(myJid);
    final normalizedPeerJid = normalizedBareAddressValue(peerJid);
    if (accountJid == null || normalizedPeerJid == null) {
      return null;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) =>
          db.getAccountChat(accountJid: accountJid, peerJid: normalizedPeerJid),
    );
    return chat?.chatId;
  }

  bool _isInboundMessageMutationAuthorized(mox.MessageEvent event) {
    if (event.type != _messageTypeGroupchat) {
      return true;
    }
    return event.isFromMAM;
  }

  bool _isInboundPinMutationAuthorized(mox.MessageEvent event) {
    return _isInboundMessageMutationAuthorized(event);
  }

  bool _isSelfMutationEvent(mox.MessageEvent event) {
    final accountJid = myJid;
    if (accountJid == null) {
      return false;
    }
    if (event.type == _messageTypeGroupchat) {
      return false;
    }
    return sameNormalizedAddressValue(
      event.from.toBare().toString(),
      accountJid,
    );
  }

  bool _isSelfArchivedMessageEvent({
    required mox.MessageEvent event,
    required ChatType chatType,
  }) {
    return false;
  }

  ({String senderJid, bool identityVerified})?
  _resolveInboundReactionSenderIdentity({
    required String senderJid,
    required String? senderRealJid,
    required String chatId,
    required bool isGroupChat,
    required bool isArchived,
  }) {
    if (!isGroupChat) {
      final normalizedSenderJid = validatedBareAddress(senderJid);
      if (normalizedSenderJid == null) {
        return null;
      }
      return (senderJid: normalizedSenderJid, identityVerified: true);
    }
    return (senderJid: senderJid, identityVerified: false);
  }

  ({String pinnerJid, bool identityVerified})?
  _resolveInboundPinSenderIdentity({
    required String senderJid,
    required String? senderRealJid,
    required String chatId,
    required bool isGroupChat,
    required bool isArchived,
  }) {
    final senderIdentity = _resolveInboundReactionSenderIdentity(
      senderJid: senderJid,
      senderRealJid: senderRealJid,
      chatId: chatId,
      isGroupChat: isGroupChat,
      isArchived: isArchived,
    );
    if (senderIdentity == null) {
      return null;
    }
    return (
      pinnerJid: senderIdentity.senderJid,
      identityVerified: senderIdentity.identityVerified,
    );
  }

  _PendingInboundPinMutation _canonicalizeInboundPinMutationForTarget({
    required String chatId,
    required ChatType chatType,
    required Message message,
    required _PendingInboundPinMutation mutation,
  }) {
    return mutation;
  }

  Future<bool> _canPinInChat({
    required String chatId,
    required ChatType chatType,
  }) async {
    if (isInternalArchiveStorageJid(chatId)) {
      return false;
    }
    final chat = await _loadPinChat(chatId);
    if (chat?.archived == true || chat?.isDetachedArchive == true) {
      return false;
    }
    if (chatType == ChatType.groupChat) {
      return false;
    }
    if (isAxichatWelcomeThreadJid(chatId)) {
      return true;
    }
    if (chatType == ChatType.chat &&
        chat?.encryptionProtocol == EncryptionProtocol.omemo) {
      return false;
    }
    if (chat == null) return false;
    final capabilities = await resolvePeerCapabilitiesForChat(
      chatId: chat.chatId,
    );
    return capabilities.supportsAxichatPins;
  }

  bool _canClearAnyPinsForChat({
    required String chatId,
    required ChatType chatType,
  }) => false;

  Future<bool> _isInboundPinClearAllAuthorized(mox.MessageEvent event) async =>
      false;

  Set<String> _selfPinnerJidsForChat({
    required String chatId,
    required ChatType chatType,
    required String selfPinnerJid,
  }) {
    final normalizedSelfPinner = selfPinnerJid.trim();
    if (normalizedSelfPinner.isEmpty) {
      return const <String>{};
    }
    return <String>{normalizedSelfPinner};
  }

  List<String> _pinReferencesForMessage({
    required String messageReferenceId,
    required Message message,
  }) {
    final references = <String>{};

    void addReference(String? value) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) {
        return;
      }
      references.add(trimmed);
    }

    addReference(messageReferenceId);
    addReference(message.trimmedStanzaId);
    addReference(message.trimmedOriginId);
    addReference(message.trimmedMucStanzaId);
    return references.toList(growable: false);
  }

  Future<List<PinEntry>> _activeSelfPinRowsForMessage({
    required String chatId,
    required ChatType chatType,
    required Message message,
    required String messageReferenceId,
    required String selfPinnerJid,
  }) async {
    final pinnerJids = _selfPinnerJidsForChat(
      chatId: chatId,
      chatType: chatType,
      selfPinnerJid: selfPinnerJid,
    );
    if (pinnerJids.isEmpty) {
      return const <PinEntry>[];
    }
    final references = _pinReferencesForMessage(
      messageReferenceId: messageReferenceId,
      message: message,
    );
    if (references.isEmpty) {
      return const <PinEntry>[];
    }
    return await _dbOpReturning<XmppDatabase, List<PinEntry>>((db) async {
      final entries = <PinEntry>[];
      final seen = <String>{};
      for (final pinnerJid in pinnerJids) {
        for (final pinReference in references) {
          final entry = await db.getMessagePin(
            chatId: chatId,
            messageReferenceId: pinReference,
            pinnerJid: pinnerJid,
          );
          if (entry?.active != true) {
            continue;
          }
          final key = '${entry!.pinnerJid}\u0000${entry.messageReferenceId}';
          if (seen.add(key)) {
            entries.add(entry);
          }
        }
      }
      return entries;
    });
  }

  Future<PinnedMessageAggregate?> _activePinnedAggregateForMessage({
    required String chatId,
    required Message message,
    required String messageReferenceId,
    required String selfPinnerJid,
  }) async {
    final references = _pinReferencesForMessage(
      messageReferenceId: messageReferenceId,
      message: message,
    );
    if (references.isEmpty) {
      return null;
    }
    return await _activePinnedAggregateForReferences(
      chatId: chatId,
      references: references.toSet(),
      selfPinnerJid: selfPinnerJid,
    );
  }

  Future<PinnedMessageAggregate?> _activePinnedAggregateForReference({
    required String chatId,
    required String messageReferenceId,
    required String selfPinnerJid,
  }) async {
    final normalizedReference = messageReferenceId.trim();
    if (normalizedReference.isEmpty) {
      return null;
    }
    return await _activePinnedAggregateForReferences(
      chatId: chatId,
      references: {normalizedReference},
      selfPinnerJid: selfPinnerJid,
    );
  }

  Future<PinnedMessageAggregate?> _activePinnedAggregateForReferences({
    required String chatId,
    required Set<String> references,
    required String selfPinnerJid,
  }) async {
    if (references.isEmpty) {
      return null;
    }
    return await _dbOpReturning<XmppDatabase, PinnedMessageAggregate?>((
      db,
    ) async {
      final aggregates = await db.getPinnedMessageAggregates(
        chatId: chatId,
        selfPinnerJid: selfPinnerJid,
      );
      for (final aggregate in aggregates) {
        if (references.contains(aggregate.messageReferenceId.trim())) {
          return aggregate;
        }
      }
      return null;
    });
  }

  Future<bool> _isInboundPinSenderAuthorized({
    required String chatId,
    required ChatType chatType,
    required _PendingInboundPinMutation mutation,
  }) async {
    if (mutation.scope == PinMessageMutationScope.all) {
      return true;
    }
    if (chatType == ChatType.groupChat) {
      return false;
    }
    final chat = await _loadPinChat(chatId);
    return sameNormalizedAddressValue(mutation.pinnerJid, chat?.peerJid) ||
        sameNormalizedAddressValue(mutation.pinnerJid, myJid);
  }

  void _updateUnsupportedArchiveChats(Set<String> chatIds) {}

  Future<void> _sendOutboundChatStateForContext({
    required _XmppChatSendContext context,
    required mox.ChatState state,
  }) async {
    await context.connection.sendChatState(
      state: state,
      jid: context.peerJid,
      messageType: _messageTypeChat,
    );
  }

  Future<DateTime> _resolveDemoTimestampForChat(
    String jid,
    DateTime candidate,
  ) async {
    return _dbOpReturning<XmppDatabase, DateTime>((db) async {
      final messages = await db.getChatMessages(jid, start: 0, end: 1);
      final DateTime? lastTimestamp = messages.isNotEmpty
          ? messages.first.timestamp
          : null;
      final now = DateTime.timestamp();
      final nextCandidate = candidate.isAfter(now) ? candidate : now;
      if (lastTimestamp == null) {
        return nextCandidate;
      }
      if (nextCandidate.isAfter(lastTimestamp)) {
        return nextCandidate;
      }
      return lastTimestamp.add(const Duration(milliseconds: 1));
    });
  }

  Future<int> countLocalMessages({
    required String jid,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  }) async {
    return _dbOpReturning<XmppDatabase, int>(
      (db) => db.countChatMessages(
        jid,
        filter: filter,
        includePseudoMessages: includePseudoMessages,
      ),
    );
  }

  Future<void> _updateMamSupport(bool supported) async {
    final alreadyResolved = _mamSupportResolved;
    if (alreadyResolved && _mamSupported == supported) return;
    _mamSupportResolved = true;
    _mamSupported = supported;
    if (!_mamSupportController.isClosed) {
      _mamSupportController.add(supported);
    }
  }

  void _clearMamSupportState() {
    _mamSupportResolved = false;
    _mamSupported = false;
  }

  @visibleForTesting
  Future<void> setMamSupportOverride(bool? supported) async {
    _mamSupportOverride = supported;
    if (supported != null) {
      await _updateMamSupport(supported);
    }
  }

  Future<void> purgeMessageHistory({bool awaitDatabase = true}) async {
    _resetStableKeyCache();
    final chats = awaitDatabase ? await _loadAllChatsPaged() : const <Chat>[];
    await _dbOp<XmppDatabase>(
      (db) => db.clearMessageHistory(),
      awaitDatabase: awaitDatabase,
    );
    await _clearSharedPinArchiveBootstrapMarkers(
      chats.map((chat) => chat.peerJid).whereType<String>(),
    );
  }

  void _resetStableKeyCache() {
    _seenStableKeys.clear();
    _stableKeyOrder.clear();
    _seenAxiWelcomeDuplicateKeys.clear();
    _axiWelcomeDuplicateKeyOrder.clear();
  }

  String? _roomStableKey(mox.MessageEvent event, Message message) {
    final roomId = message.trimmedMucStanzaId;
    if (roomId != null) return jsonEncode(['room', roomId]);
    final origin = message.trimmedOriginId;
    if (origin != null) {
      return jsonEncode(['origin', event.from.toString(), origin]);
    }
    final id = normalizeWireMessageReferenceValue(event.id);
    return id == null
        ? null
        : jsonEncode(['message', event.from.toString(), id]);
  }

  String? _stableKeyForEvent(
    mox.MessageEvent event, {
    bool scopeToSender = false,
  }) {
    final stableIdData = event.extensions.get<mox.StableIdData>();
    final stanzaIds = stableIdData?.stanzaIds;
    if (stanzaIds != null && stanzaIds.isNotEmpty) {
      final stanza = stanzaIds.first;
      return 'sid:${stanza.id}@${stanza.by.toBare()}';
    }
    final sender = scopeToSender && event.type == _messageTypeGroupchat
        ? event.from
        : event.from.toBare();
    if (stableIdData?.originId case final origin?) {
      return scopeToSender ? 'oid:$sender:$origin' : 'oid:$origin';
    }
    if (event.id != null) {
      return 'mid:${event.id}-$sender';
    }
    return null;
  }

  bool _stableKeySeen(String chatId, String key) =>
      _seenStableKeys[chatId]?.contains(key) ?? false;

  void _rememberStableKey(String chatId, String key) {
    final seen = _seenStableKeys.putIfAbsent(chatId, () => <String>{});
    final order = _stableKeyOrder.putIfAbsent(chatId, () => Queue<String>());
    if (seen.contains(key)) return;
    seen.add(key);
    order.addLast(key);
    if (order.length > _stableKeyLimit) {
      final evicted = order.removeFirst();
      seen.remove(evicted);
    }
  }

  String? _axiWelcomeDuplicateKey(Message message) {
    if (!isAxiImServerAnnouncementJid(message.senderJid)) return null;
    final body = message.body?.trim();
    final timestamp = message.timestamp?.toUtc();
    if (body == null || body.isEmpty || timestamp == null) {
      return null;
    }
    return '${timestamp.toIso8601String()}|$body';
  }

  bool _axiWelcomeDuplicateKeySeen(String key) {
    return _seenAxiWelcomeDuplicateKeys.contains(key);
  }

  void _rememberAxiWelcomeDuplicateKey(String key) {
    const duplicateKeyLimit = 32;
    if (_seenAxiWelcomeDuplicateKeys.contains(key)) {
      return;
    }
    _seenAxiWelcomeDuplicateKeys.add(key);
    _axiWelcomeDuplicateKeyOrder.addLast(key);
    if (_axiWelcomeDuplicateKeyOrder.length > duplicateKeyLimit) {
      final evicted = _axiWelcomeDuplicateKeyOrder.removeFirst();
      _seenAxiWelcomeDuplicateKeys.remove(evicted);
    }
  }

  Future<bool> _hasStoredAxiWelcomeDuplicate(
    Message message,
    String key,
  ) async {
    const recentMessageLimit = 10;
    return _dbOpReturning<XmppDatabase, bool>((db) async {
      final recentMessages = await db.getChatMessages(
        message.chatId,
        start: 0,
        end: recentMessageLimit,
      );
      for (final existing in recentMessages) {
        if (_axiWelcomeDuplicateKey(existing) == key) {
          return true;
        }
      }
      return false;
    });
  }

  Future<bool> _isDuplicate(
    Message message,
    mox.MessageEvent event, {
    required String stableScope,
    String? stableKey,
    required String? axiWelcomeDuplicateKey,
  }) async {
    if (event.encryptionError == null) {
      if (stableKey != null && _stableKeySeen(stableScope, stableKey)) {
        return true;
      }
      if (axiWelcomeDuplicateKey != null &&
          _axiWelcomeDuplicateKeySeen(axiWelcomeDuplicateKey)) {
        return true;
      }
    }
    final existing = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => _storedXmppDuplicate(db: db, message: message),
    );
    if (existing != null) {
      return true;
    }
    if (axiWelcomeDuplicateKey == null) {
      return false;
    }
    return _hasStoredAxiWelcomeDuplicate(message, axiWelcomeDuplicateKey);
  }

  Future<Iterable<Message>> _storedRoomMessageMatches(
    XmppDatabase db,
    Message message,
  ) async {
    final roomId = message.trimmedMucStanzaId;
    final originId = message.trimmedOriginId;
    final candidates = await db.getMessagesByProtocolReferenceIds([
      ?roomId,
      ?originId,
      message.stanzaID,
    ], chatId: message.chatId);
    if (roomId != null) {
      final assigned = candidates.where(
        (stored) => stored.trimmedMucStanzaId == roomId,
      );
      if (assigned.isNotEmpty) return assigned;
    }
    return candidates.where(
      (stored) =>
          stored.senderJid == message.senderJid &&
          (roomId == null || stored.trimmedMucStanzaId == null) &&
          (stored.stanzaID == message.stanzaID ||
              (originId != null && stored.trimmedOriginId == originId)),
    );
  }

  Future<Message?> _storedXmppDuplicate({
    required XmppDatabase db,
    required Message message,
  }) async {
    if (message.isMucOccupantSender || message.trimmedMucStanzaId != null) {
      return (await _storedRoomMessageMatches(db, message)).singleOrNull;
    }
    final serverStanzaId = message.serverStanzaId?.trim();
    final serverStanzaBy = message.serverStanzaBy?.trim();
    if (serverStanzaId != null &&
        serverStanzaId.isNotEmpty &&
        serverStanzaBy != null &&
        serverStanzaBy.isNotEmpty) {
      final existing = await db.getMessageByServerStanzaId(
        chatId: message.chatId,
        serverStanzaId: serverStanzaId,
        serverStanzaBy: serverStanzaBy,
      );
      if (existing != null) {
        return existing;
      }
    }
    final originId = message.trimmedOriginId;
    if (originId != null) {
      final existing = await db.getMessageByOriginID(
        originId,
        chatId: message.chatId,
        senderJid: message.senderJid,
      );
      if (existing != null) {
        return existing;
      }
    }
    final stanzaId = message.trimmedStanzaId;
    if (stanzaId == null) {
      return null;
    }
    return db.getMessageByStanzaId(
      chatId: message.chatId,
      stanzaId: stanzaId,
      senderJid: message.senderJid,
    );
  }

  Future<void> _markPreLinkHistory(
    XmppDatabase db,
    Chat chat,
    Message message,
  ) async {
    final stamp = message.archiveTimestamp;
    final account = chat.accountJid;
    final principal = myJid;
    if (stamp == null ||
        chat.providerInboxHistory ||
        chat.type != ChatType.chat ||
        message.pseudoMessageType != null ||
        message.isEmailBacked ||
        chat.chatId != message.chatId ||
        principal == null ||
        account == null ||
        account == principal) {
      return;
    }
    final linked = await db.getLinkedXmppAccount(
      principalJid: principal,
      accountJid: account,
    );
    if (linked != null && stamp.isBefore(linked.linkedAt)) {
      await db.updateChat(
        chatId: chat.chatId,
        changes: const ChatsCompanion(providerInboxHistory: Value(true)),
      );
    }
  }

  Future<String?> _hydrateDuplicatePayload({
    required Message incoming,
    LegacyOmemoData? authenticatedOmemo,
    FileMetadataData? metadata,
    String? body,
    bool isArchivedDuplicate = false,
    bool preserveReadState = false,
  }) async {
    final hasText = body?.trim().isNotEmpty == true;
    String? duplicateMessageId;
    String? updatedMessageId;
    var updatedDisplayed = false;
    await _dbOp<XmppDatabase>((db) async {
      await db.transaction(() async {
        Message? existing;
        existing = await _storedXmppDuplicate(db: db, message: incoming);
        final incomingMucStanzaId = incoming.trimmedMucStanzaId;
        if (existing == null) return;
        if ((incoming.isMucOccupantSender ||
                incoming.trimmedMucStanzaId != null) &&
            !existing.canMergeRoomMessage(incoming)) {
          return;
        }
        duplicateMessageId = existing.stanzaID;
        if (incoming.archiveTimestamp != null &&
            existing.archiveTimestamp == null) {
          existing = existing.copyWith(
            archiveTimestamp: incoming.archiveTimestamp,
          );
          await db.updateMessage(existing);
        }

        final chat = await db.getChat(incoming.chatId);
        if (isArchivedDuplicate &&
            chat != null &&
            existing.senderJid == incoming.senderJid) {
          await _markPreLinkHistory(db, chat, existing);
        }
        final chatAccountJid = chat?.accountJid;
        final recoverOmemo =
            existing.isUndecryptedOmemoPlaceholder &&
            !existing.retracted &&
            !existing.edited &&
            !existing.isEmailBacked &&
            !incoming.isEmailBacked &&
            incoming.encryptionProtocol.isOmemo &&
            incoming.error.isNone &&
            authenticatedOmemo != null &&
            incoming.senderJid == authenticatedOmemo.sender.jid &&
            incoming.deviceID == authenticatedOmemo.sender.deviceId &&
            (existing.deviceID == null ||
                existing.deviceID == authenticatedOmemo.sender.deviceId) &&
            incoming.omemoFingerprint == authenticatedOmemo.fingerprint &&
            existing.senderJid == incoming.senderJid &&
            existing.chatId == incoming.chatId &&
            chat?.chatId == incoming.chatId &&
            chat?.type == ChatType.chat &&
            chat?.defaultTransport.isXmpp == true &&
            chatAccountJid != null &&
            normalizedBareAddressValue(chatAccountJid) == chatAccountJid &&
            (incoming.senderJid == chatAccountJid ||
                incoming.senderJid == chat?.peerJid);
        final canHydrateContent =
            !existing.retracted &&
            (!existing.isUndecryptedOmemoPlaceholder || recoverOmemo);
        final shouldUpdateDisplayed =
            !recoverOmemo &&
            !preserveReadState &&
            incoming.displayed &&
            !existing.displayed;
        final shouldUpdateReceived =
            !recoverOmemo &&
            !preserveReadState &&
            (incoming.received || shouldUpdateDisplayed) &&
            !existing.received;
        final shouldAckExistingArchivedSelfMessage =
            isArchivedDuplicate &&
            chatAccountJid != null &&
            existing.isFromAccount(chatAccountJid);
        final shouldUpdateAcked =
            (incoming.acked ||
                shouldUpdateReceived ||
                shouldAckExistingArchivedSelfMessage) &&
            !existing.acked;
        final existingMucStanzaId = existing.trimmedMucStanzaId;
        final shouldUpdateMucStanzaId =
            incomingMucStanzaId != null &&
            incomingMucStanzaId.isNotEmpty &&
            (existingMucStanzaId == null || existingMucStanzaId.isEmpty);
        final incomingServerStanzaId = incoming.serverStanzaId?.trim();
        final existingServerStanzaId = existing.serverStanzaId?.trim();
        final shouldUpdateServerStanzaId =
            incomingServerStanzaId != null &&
            incomingServerStanzaId.isNotEmpty &&
            (existingServerStanzaId == null || existingServerStanzaId.isEmpty);
        final incomingServerStanzaBy = incoming.serverStanzaBy?.trim();
        final existingServerStanzaBy = existing.serverStanzaBy?.trim();
        final shouldUpdateServerStanzaBy =
            incomingServerStanzaBy != null &&
            incomingServerStanzaBy.isNotEmpty &&
            (existingServerStanzaBy == null || existingServerStanzaBy.isEmpty);
        final incomingSenderRealJid = incoming.effectiveSenderRealJid;
        final existingSenderRealJid = existing.effectiveSenderRealJid;
        final shouldUpdateSenderRealJid =
            incomingSenderRealJid != null &&
            incomingSenderRealJid.isNotEmpty &&
            existingSenderRealJid == null;
        final incomingOccupantID = incoming.occupantID?.trim();
        final existingOccupantID = existing.occupantID?.trim();
        final shouldUpdateOccupantID =
            incomingOccupantID != null &&
            incomingOccupantID.isNotEmpty &&
            (existingOccupantID == null ||
                existingOccupantID.isEmpty ||
                existingOccupantID == existing.senderJid);

        final needsMetadata =
            canHydrateContent &&
            metadata != null &&
            (existing.fileMetadataID == null ||
                existing.fileMetadataID!.isEmpty);
        final needsBody =
            canHydrateContent &&
            hasText &&
            (existing.body == null || existing.body!.isEmpty);
        if (!recoverOmemo &&
            !needsMetadata &&
            !needsBody &&
            !shouldUpdateMucStanzaId &&
            !shouldUpdateServerStanzaId &&
            !shouldUpdateServerStanzaBy &&
            !shouldUpdateSenderRealJid &&
            !shouldUpdateOccupantID &&
            !shouldUpdateAcked &&
            !shouldUpdateReceived &&
            !shouldUpdateDisplayed) {
          return;
        }

        if (recoverOmemo) {
          await db.updateMessage(
            existing.copyWith(
              body: incoming.body,
              htmlBody: incoming.htmlBody,
              error: MessageError.none,
              deviceID: incoming.deviceID,
              omemoFingerprint: incoming.omemoFingerprint,
              omemoEnvelopeDigest: incoming.omemoEnvelopeDigest,
              noStore: existing.noStore || incoming.noStore,
              trust: incoming.trust,
              trusted: incoming.trusted,
            ),
          );
          updatedMessageId = existing.stanzaID;
        }
        await db.updateMessageAttachment(
          messageId: existing.stanzaID,
          metadata: needsMetadata ? metadata : null,
          body: needsBody ? body : null,
          chatId: existing.chatId,
        );
        if (shouldUpdateMucStanzaId) {
          updatedMessageId = existing.stanzaID;
          await db.saveMessageMucStanzaId(
            messageId: existing.stanzaID,
            mucStanzaId: incomingMucStanzaId,
            chatId: existing.chatId,
          );
        }
        if (shouldUpdateServerStanzaId || shouldUpdateServerStanzaBy) {
          updatedMessageId = existing.stanzaID;
          await db.saveMessageServerStanzaId(
            messageId: existing.stanzaID,
            serverStanzaId: incomingServerStanzaId,
            serverStanzaBy: incomingServerStanzaBy,
            chatId: existing.chatId,
          );
        }
        if (shouldUpdateSenderRealJid || shouldUpdateOccupantID) {
          updatedMessageId = existing.stanzaID;
          await db.hydrateMessageMucIdentity(
            messageId: existing.stanzaID,
            senderRealJid: shouldUpdateSenderRealJid
                ? incomingSenderRealJid
                : null,
            occupantID: shouldUpdateOccupantID ? incomingOccupantID : null,
            chatId: existing.chatId,
          );
        }

        if (shouldUpdateDisplayed) {
          updatedDisplayed = true;
          await db.markMessageDisplayed(
            existing.stanzaID,
            chatId: existing.chatId,
          );
        }
        if (shouldUpdateReceived) {
          await db.markMessageReceived(
            existing.stanzaID,
            chatId: existing.chatId,
          );
        }
        if (shouldUpdateAcked) {
          await db.markMessageAcked(existing.stanzaID, chatId: existing.chatId);
        }
        if (updatedMessageId != null) {
          final updatedMessage = await db.getMessageByStanzaID(
            updatedMessageId!,
            chatId: incoming.chatId,
          );
          if (updatedMessage != null) {
            final chat = await db.getChat(updatedMessage.chatId);
            final accountJid = normalizedBareAddressValue(chat?.accountJid);
            if (chat != null) {
              await _applyPendingRetractions(db, updatedMessage, chat.type);
            }
            if (accountJid != null && !sameBareAddress(accountJid, myJid)) {
              await _applyPendingXmppMutations(
                db: db,
                message: updatedMessage,
                accountJid: accountJid,
              );
            }
          }
        }
      });
    });
    if (updatedDisplayed) {
      await _updateUnreadCountForChat(incoming.chatId);
    }
    if (updatedMessageId == null) {
      return duplicateMessageId;
    }
    final updatedMessage = await _dbOpReturning<XmppDatabase, Message?>(
      (db) =>
          db.getMessageByStanzaID(updatedMessageId!, chatId: incoming.chatId),
    );
    if (updatedMessage != null) {
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(updatedMessage.chatId),
      );
      if (chat != null && sameBareAddress(chat.accountJid, myJid)) {
        await _applyPendingMdsDisplayedForChat(chat);
        await _applyPendingInboundReactionsForMessage(updatedMessage);
        await _applyPendingInboundPinMutationsForMessage(updatedMessage);
      }
    }
    return duplicateMessageId;
  }

  @visibleForTesting
  Future<String?> hydrateDuplicatePayloadForTest({
    required Message incoming,
    FileMetadataData? metadata,
    String? body,
    bool isArchivedDuplicate = false,
    bool preserveReadState = false,
  }) {
    return _hydrateDuplicatePayload(
      incoming: incoming,
      metadata: metadata,
      body: body,
      isArchivedDuplicate: isArchivedDuplicate,
      preserveReadState: preserveReadState,
    );
  }

  Future<Chat?> _principalRoomChat(XmppDatabase db, String roomJid) async {
    final accountJid = myJid;
    if (accountJid == null) return null;
    final room = await db.getAccountChat(
      type: ChatType.groupChat,
      accountJid: accountJid,
      peerJid: roomJid,
    );
    if (room == null ||
        !room.transport.isXmpp ||
        room.type != ChatType.groupChat) {
      return null;
    }
    return room;
  }

  Future<void> _hydrateInboundGroupchatMucStanzaId(
    InboundGroupchatMucStanzaIdEvent event,
  ) async {
    final stanzaId = event.stanzaId.trim();
    final mucStanzaId = event.mucStanzaId.trim();
    final roomJid = _normalizeMucRoomJidCandidate(
      event.sender.toBare().toString(),
    );
    if (stanzaId.isEmpty || mucStanzaId.isEmpty || roomJid == null) {
      return;
    }

    final updatedMessage = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.transaction(() async {
        final room = await _principalRoomChat(db, roomJid);
        if (room == null) return null;
        final existing = await db.getMessageByStanzaID(
          stanzaId,
          chatId: room.chatId,
        );
        if (existing == null ||
            existing.senderJid != event.sender.toString() ||
            existing.trimmedMucStanzaId != null ||
            (existing.trimmedOriginId != null &&
                event.originId != null &&
                existing.trimmedOriginId != event.originId) ||
            !_isCurrentRoomSelfOccupant(event.sender) ||
            !sameBareAddress(existing.senderRealJid, myJid) ||
            existing.conflictsWithRoomAuthor(
              occupantId: event.occupantId,
              realJid: event.senderRealJid,
            )) {
          return null;
        }
        await db.hydrateMessageMucIdentity(
          occupantID: event.occupantId,
          messageId: existing.stanzaID,
          mucStanzaId: mucStanzaId,
          chatId: existing.chatId,
        );
        final stored = await db.getMessageByStanzaID(
          existing.stanzaID,
          chatId: room.chatId,
        );
        if (stored == null || stored.trimmedMucStanzaId != mucStanzaId) {
          return null;
        }
        await _applyPendingRetractions(db, stored, ChatType.groupChat);
        return db.getMessageByStanzaID(stored.stanzaID, chatId: room.chatId);
      }),
    );
    if (updatedMessage == null) {
      return;
    }
    await _applyPendingInboundReactionsForMessage(updatedMessage);
    await _applyPendingInboundPinMutationsForMessage(updatedMessage);
  }

  RegisteredStateKey _archiveCursorKeyFor(String jid) =>
      _archiveCursorKeys.putIfAbsent(
        jid,
        () => XmppStateStore.registerKey('mam_archive_cursor_v2_$jid'),
      );

  Future<void> _recordArchiveCursorTimestamp(
    String chatId,
    DateTime? timestamp,
  ) async {
    if (timestamp == null) return;
    final key = _archiveCursorKeyFor(chatId);
    await _dbOp<XmppStateStore>((ss) async {
      final raw = ss.read(key: key) as String?;
      final existing = raw == null ? null : DateTime.tryParse(raw);
      if (existing != null && !timestamp.isAfter(existing)) {
        return;
      }
      await ss.write(key: key, value: timestamp.toIso8601String());
    }, awaitDatabase: true);
  }

  Future<DateTime?> loadArchiveCursorTimestamp(String chatId) async {
    return await _dbOpReturning<XmppStateStore, DateTime?>((ss) {
      final raw = ss.read(key: _archiveCursorKeyFor(chatId)) as String?;
      return raw == null ? null : DateTime.tryParse(raw);
    });
  }

  Future<void> _recordArchiveCursorForInboundMessage({
    required Message message,
    required mox.MessageEvent event,
    required bool isGroupChat,
  }) async {
    final timestamp = message.timestamp;
    if (timestamp == null) {
      return;
    }
    if (_isSelfMutationEvent(event) ||
        _isSelfArchivedMessageEvent(
          event: event,
          chatType: isGroupChat ? ChatType.groupChat : ChatType.chat,
        )) {
      return;
    }
    await _recordArchiveCursorTimestamp(message.chatId, timestamp);
  }

  String _mamScopeToken() {
    final prefix = _databasePrefix?.trim();
    if (prefix != null && prefix.isNotEmpty) {
      return _hashMamScope(prefix);
    }
    final jid = myJid?.trim();
    if (jid != null && jid.isNotEmpty) {
      return _hashMamScope(jid);
    }
    return _mamGlobalScopeFallback;
  }

  String _hashMamScope(String value) {
    final bytes = utf8.encode(value);
    return crypto.sha256.convert(bytes).toString();
  }

  RegisteredStateKey _mamScopedKey(String baseName) {
    final scope = _mamScopeToken();
    final scopedName = '$baseName$_mamGlobalScopeSeparator$scope';
    return _mamGlobalScopedKeyCache.putIfAbsent(
      scopedName,
      () => XmppStateStore.registerKey(scopedName),
    );
  }

  RegisteredStateKey _pinArchiveBootstrapKeyFor(String chatId) {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      throw StateError('Pin archive bootstrap requires a chat ID.');
    }
    return _pinArchiveBootstrapKeyCache.putIfAbsent(
      normalizedChat,
      () => XmppStateStore.registerKey(
        '$_pinArchiveBootstrapKeyPrefix$normalizedChat',
      ),
    );
  }

  RegisteredStateKey _pinBannerLastSeenKeyFor(String chatId) {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      throw StateError('Pin banner state requires a chat ID.');
    }
    return _pinBannerLastSeenKeyCache.putIfAbsent(
      normalizedChat,
      () => XmppStateStore.registerKey(
        '$_pinBannerLastSeenKeyPrefix$normalizedChat',
      ),
    );
  }

  Future<bool> _sharedPinArchiveBootstrapComplete(String chatId) async {
    final raw = await _dbOpReturning<XmppStateStore, String?>(
      (ss) => ss.read(key: _pinArchiveBootstrapKeyFor(chatId)) as String?,
    );
    return raw?.trim().isNotEmpty == true;
  }

  Future<void> _markSharedPinArchiveBootstrapComplete(String chatId) async {
    await _dbOp<XmppStateStore>(
      (ss) => ss.write(
        key: _pinArchiveBootstrapKeyFor(chatId),
        value: DateTime.timestamp().toUtc().toIso8601String(),
      ),
      awaitDatabase: true,
    );
  }

  Future<void> _clearSharedPinArchiveBootstrapMarkers(
    Iterable<String> chatIds,
  ) async {
    final normalized = chatIds
        .map(_normalizedChatId)
        .whereType<String>()
        .toSet();
    if (normalized.isEmpty) {
      return;
    }
    for (final chatId in normalized) {
      _pinSyncSession(chatId).archiveBootstrapInFlight = false;
    }
    await _dbOp<XmppStateStore>((ss) async {
      for (final chatId in normalized) {
        await ss.delete(key: _pinArchiveBootstrapKeyFor(chatId));
      }
    }, awaitDatabase: true);
  }

  Future<String?> _readMamScopedString({
    required String baseName,
    required RegisteredStateKey legacyKey,
  }) async {
    final scopedKey = _mamScopedKey(baseName);
    final scoped = await _dbOpReturning<XmppStateStore, String?>(
      (ss) => ss.read(key: scopedKey) as String?,
    );
    final normalizedScoped = baseName == _mamGlobalLastIdKeyName
        ? scoped
        : scoped?.trim();
    if (normalizedScoped != null && normalizedScoped.isNotEmpty) {
      return normalizedScoped;
    }
    final legacy = await _dbOpReturning<XmppStateStore, String?>(
      (ss) => ss.read(key: legacyKey) as String?,
    );
    final normalizedLegacy = baseName == _mamGlobalLastIdKeyName
        ? legacy
        : legacy?.trim();
    if (normalizedLegacy == null || normalizedLegacy.isEmpty) {
      return null;
    }
    await _dbOp<XmppStateStore>((ss) async {
      await ss.write(key: scopedKey, value: normalizedLegacy);
      await ss.delete(key: legacyKey);
    }, awaitDatabase: true);
    return normalizedLegacy;
  }

  Future<DateTime?> _readMamScopedTimestamp({
    required String baseName,
    required RegisteredStateKey legacyKey,
  }) async {
    final raw = await _readMamScopedString(
      baseName: baseName,
      legacyKey: legacyKey,
    );
    if (raw == null) {
      return null;
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return parsed;
    }
    final scopedKey = _mamScopedKey(baseName);
    await _dbOp<XmppStateStore>(
      (ss) async => ss.delete(key: scopedKey),
      awaitDatabase: true,
    );
    return null;
  }

  Future<String?> _loadMamGlobalLastId() async {
    return await _readMamScopedString(
      baseName: _mamGlobalLastIdKeyName,
      legacyKey: _mamGlobalLastIdKey,
    );
  }

  Future<void> _storeMamGlobalLastId(
    String value, {
    Object? syncOwner,
    int? operationEpoch,
  }) async {
    if (value.isEmpty) return;
    final scopedKey = _mamScopedKey(_mamGlobalLastIdKeyName);
    await _dbOpReturning<XmppStateStore, void>((ss) async {
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (!await ss.write(key: scopedKey, value: value)) {
        throw XmppMessageException();
      }
      await ss.delete(key: _mamGlobalLastIdKey);
    });
    _log.info('Stored global MAM last id: lastId=$value.');
  }

  Future<DateTime?> _verifiedMamTimestamp() =>
      _dbOpReturning<XmppStateStore, DateTime?>((store) {
        final value = store.read(
          key: _mamScopedKey(_mamServerTimestampKeyName),
        );
        return value is String ? DateTime.tryParse(value)?.toUtc() : null;
      });

  Future<DateTime?> _loadMamGlobalLastSync() async {
    return await _readMamScopedTimestamp(
      baseName: _mamGlobalLastSyncKeyName,
      legacyKey: _mamGlobalLastSyncKey,
    );
  }

  Future<void> _storeMamGlobalLastSync(
    DateTime timestamp, {
    Object? syncOwner,
    int? operationEpoch,
  }) async {
    final scopedKey = _mamScopedKey(_mamGlobalLastSyncKeyName);
    await _dbOp<XmppStateStore>((ss) async {
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (!await ss.writeAll(
        data: {
          scopedKey: timestamp.toUtc().toIso8601String(),
          _mamScopedKey(_mamServerTimestampKeyName): timestamp
              .toUtc()
              .toIso8601String(),
        },
      )) {
        throw XmppMessageException();
      }
      await ss.delete(key: _mamGlobalLastSyncKey);
    }, awaitDatabase: true);
    _log.info('Stored global MAM last sync: timestamp=${timestamp.toUtc()}.');
  }

  Future<DateTime?> _loadMamGlobalDeniedUntil() async {
    final scope = _mamScopeToken();
    if (_mamGlobalDeniedUntilLoaded && _mamGlobalDeniedUntilScope == scope) {
      return _mamGlobalDeniedUntil;
    }
    _mamGlobalDeniedUntilScope = scope;
    final loaded = await _readMamScopedTimestamp(
      baseName: _mamGlobalDeniedUntilKeyName,
      legacyKey: _mamGlobalDeniedUntilKey,
    );
    _mamGlobalDeniedUntil = loaded;
    _mamGlobalDeniedUntilLoaded = true;
    return loaded;
  }

  Future<void> _storeMamGlobalDeniedUntil(
    DateTime? until, {
    Object? syncOwner,
    int? operationEpoch,
  }) async {
    final scope = _mamScopeToken();
    final scopedKey = _mamScopedKey(_mamGlobalDeniedUntilKeyName);
    await _dbOp<XmppStateStore>((ss) async {
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (until == null) {
        await ss.delete(key: scopedKey);
        await ss.delete(key: _mamGlobalDeniedUntilKey);
        return;
      }
      await ss.write(key: scopedKey, value: until.toUtc().toIso8601String());
      await ss.delete(key: _mamGlobalDeniedUntilKey);
    }, awaitDatabase: true);
    _throwIfMamGlobalSyncOwnerChanged(
      operationEpoch: operationEpoch,
      syncOwner: syncOwner,
    );
    _mamGlobalDeniedUntilScope = scope;
    _mamGlobalDeniedUntilLoaded = true;
    _mamGlobalDeniedUntil = until;
  }

  Future<List<Message>> searchChatMessages({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    SearchSortOrder sortOrder = SearchSortOrder.newestFirst,
    int limit = 200,
  }) async {
    final trimmed = query?.trim() ?? '';
    final trimmedSubject = subject?.trim() ?? '';
    final normalizedCollectionId = collectionId?.trim();
    if (trimmed.isEmpty &&
        trimmedSubject.isEmpty &&
        (normalizedCollectionId == null || normalizedCollectionId.isEmpty) &&
        recipient == null &&
        sender == null) {
      return const [];
    }
    return await _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.searchChatMessages(
        chatId: chatId,
        query: trimmed,
        subject: trimmedSubject,
        excludeSubject: excludeSubject,
        filter: filter,
        collectionId: normalizedCollectionId,
        recipient: recipient,
        sender: sender,
        limit: limit,
        ascending: sortOrder == SearchSortOrder.oldestFirst,
      ),
    );
  }

  Stream<List<Message>> searchChatMessagesStream({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    SearchSortOrder sortOrder = SearchSortOrder.newestFirst,
    int limit = 200,
  }) => _chatListQueryInputs().switchMap(
    (input) => createSingleItemStream<List<Message>, XmppDatabase>(
      watchFunction: (db) async => db.watchSearchChatMessages(
        chatId: chatId,
        query: query,
        subject: subject,
        excludeSubject: excludeSubject,
        filter: filter,
        collectionId: collectionId,
        recipient: recipient,
        sender: sender,
        unknownSenderPolicy: input.policy,
        ownedSenderAddresses: input.ownedSenderAddresses,
        requestPlacements: input.placements,
        limit: limit,
        ascending: sortOrder == SearchSortOrder.oldestFirst,
      ),
    ),
  );

  Future<List<String>> subjectsForChat(String chatId) async =>
      await _dbOpReturning<XmppDatabase, List<String>>(
        (db) => db.subjectsForChat(chatId),
      );

  Stream<List<MessageCollectionMembershipEntry>>
  messageCollectionMembershipsStream(String collectionId, {String? chatId}) =>
      createPaginatedStream<MessageCollectionMembershipEntry, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchMessageCollectionMemberships(collectionId, chatId: chatId),
        getFunction: (db) =>
            db.getMessageCollectionMemberships(collectionId, chatId: chatId),
      );

  Stream<List<MessageCollectionMembershipEntry>>
  allMessageCollectionMembershipsStream({
    bool includeInactive = false,
    String? chatId,
  }) =>
      createSingleItemStream<
        List<MessageCollectionMembershipEntry>,
        XmppDatabase
      >(
        watchFunction: (db) async => db.watchAllMessageCollectionMemberships(
          includeInactive: includeInactive,
          chatId: chatId,
        ),
      );

  Stream<List<MessageCollectionEntry>> messageCollectionsStream({
    bool includeInactive = false,
    bool includeSystem = true,
  }) => createSingleItemStream<List<MessageCollectionEntry>, XmppDatabase>(
    watchFunction: (db) async => db.watchMessageCollections(
      includeInactive: includeInactive,
      includeSystem: includeSystem,
    ),
  );

  Stream<Map<String, int>> folderUnreadCountsStream() =>
      _chatListQueryInputs().switchMap(
        (input) => createSingleItemStream<Map<String, int>, XmppDatabase>(
          watchFunction: (db) async => db.watchFolderUnreadCounts(
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
          ),
        ),
      );

  Stream<List<FolderMessageItem>> messageCollectionItemsStream(
    String collectionId, {
    String? chatId,
    String query = '',
    bool ascending = false,
    int? limit,
  }) => _chatListQueryInputs().switchMap(
    (input) => createSingleItemStream<List<FolderMessageItem>, XmppDatabase>(
      watchFunction: (db) async => db.watchFolderMessageItems(
        collectionId,
        chatId: chatId,
        query: query,
        ascending: ascending,
        limit: limit,
        unknownSenderPolicy: input.policy,
        ownedSenderAddresses: input.ownedSenderAddresses,
        requestPlacements: input.placements,
      ),
    ),
  );

  Stream<List<EmailRecipientSuggestion>> emailRecipientSuggestionsStream({
    String? accountJid,
    bool bySender = false,
  }) => _chatListQueryInputs().switchMap(
    (input) =>
        createSingleItemStream<List<EmailRecipientSuggestion>, XmppDatabase>(
          watchFunction: (db) async => db.watchEmailRecipientSuggestions(
            accountJid: accountJid,
            bySender: bySender,
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
          ),
        ),
  );

  Stream<List<EmailRecipientEntry>> emailRecipientsStream({
    required String chatId,
    required String messageId,
  }) => createSingleItemStream<List<EmailRecipientEntry>, XmppDatabase>(
    watchFunction: (db) async =>
        db.watchEmailRecipients(chatId: chatId, messageId: messageId),
  );

  Stream<List<EmailRecipientSearchResult>> emailRecipientSearchStream({
    String? address,
    EmailRecipientFilter? sender,
    String? accountJid,
    String? chatId,
    String? collectionId,
    String query = '',
    bool ascending = false,
    int? limit,
  }) => _chatListQueryInputs().switchMap(
    (input) =>
        createSingleItemStream<List<EmailRecipientSearchResult>, XmppDatabase>(
          watchFunction: (db) async => db.watchEmailRecipientSearch(
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
            address: address,
            sender: sender,
            accountJid: accountJid,
            chatId: chatId,
            collectionId: collectionId,
            query: query,
            ascending: ascending,
            limit: limit,
          ),
        ),
  );

  Stream<List<RecipientFolderRule>> recipientFolderRulesStream() =>
      createSingleItemStream<List<RecipientFolderRule>, XmppDatabase>(
        watchFunction: (db) async => db.watchRecipientFolderRules(),
      );

  Stream<Set<String>> recipientMessageFoldersStream({
    required String chatId,
    required String messageId,
  }) => _chatListQueryInputs().switchMap(
    (input) => createSingleItemStream<Set<String>, XmppDatabase>(
      watchFunction: (db) async => db.watchRecipientMessageFolders(
        chatId: chatId,
        messageId: messageId,
        unknownSenderPolicy: input.policy,
        ownedSenderAddresses: input.ownedSenderAddresses,
        requestPlacements: input.placements,
      ),
    ),
  );

  Future<RecipientFolderRule> saveRecipientFolderRule({
    String? ruleId,
    required String accountJid,
    required String address,
    required String collectionId,
    required bool enabled,
    bool deleted = false,
    bool matchFrom = false,
    String? recipientAddress,
  }) {
    final epoch = lifecycleEpoch;
    Future<RecipientFolderRule> save() async {
      if (epoch != lifecycleEpoch ||
          !protocolActionsReady ||
          !pubSubSupport.canUsePepNodes) {
        throw XmppMessageException();
      }
      final account = validatedEmailAddress(accountJid)?.toLowerCase();
      final matchAddress = validatedEmailAddress(address)?.toLowerCase();
      final recipient = validatedEmailAddress(recipientAddress)?.toLowerCase();
      final id = ruleId ?? const Uuid().v4();
      if (account == null ||
          matchAddress == null ||
          (recipientAddress != null && (!matchFrom || recipient == null)) ||
          !RecipientFolderRulesSnapshot.isValidRuleId(id)) {
        throw const FormatException('Invalid recipient rule.');
      }
      final manager = _connection
          .getManager<RecipientFolderRulesPubSubManager>();
      if (manager == null ||
          !await _readRecipientFolderRulesForPublication(
            manager,
            epoch,
            emitOperationEvents: false,
          )) {
        throw XmppMessageException();
      }
      final local = await _recipientFolderRulesSnapshot(epoch);
      final existing = local.rules
          .where((rule) => rule.ruleId == id)
          .singleOrNull;
      if (existing?.deleted == true && !deleted) throw XmppMessageException();
      final updatedAtUs = DateTime.timestamp().microsecondsSinceEpoch;
      final staged = RecipientFolderRule(
        matchFrom: matchFrom,
        recipientAddress: recipient,
        ruleId: id,
        updateId: const Uuid().v4(),
        accountJid: account,
        address: matchAddress,
        collectionId: collectionId,
        updatedAtUs: existing != null && existing.updatedAtUs >= updatedAtUs
            ? existing.updatedAtUs + 1
            : updatedAtUs,
        enabled: enabled,
        deleted: deleted,
      );
      final payload = await _recipientFolderRulesSnapshot(epoch, edit: staged);
      if (epoch != lifecycleEpoch || !protocolActionsReady) {
        throw XmppMessageException();
      }
      if (staged.enabled &&
          !staged.deleted &&
          !SystemMessageCollection.isSystemId(collectionId)) {
        final row = await _dbOpReturning<XmppDatabase, MessageCollectionEntry?>(
          (db) => db.getMessageCollection(collectionId),
        );
        final catalog = _messageCollectionsManager;
        if (catalog == null || row == null) throw XmppMessageException();
        final confirmed = await catalog.publishIfNewer(
          _buildMessageCollectionDefinitionPayload(row),
          () => epoch == lifecycleEpoch && protocolActionsReady,
        );
        if (confirmed?.active != true) throw XmppMessageException();
      }
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      await manager.publishSnapshot(payload, emitOperationEvents: false);
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      final confirmation = await manager.readItem(
        RecipientFolderRulesSnapshot.itemId,
        emitOperationEvents: false,
      );
      final snapshot = confirmation.item;
      if (!confirmation.success ||
          snapshot == null ||
          !snapshot.rules.contains(staged) ||
          !await _mergeRecipientFolderRulesSnapshot(snapshot, epoch)) {
        throw XmppMessageException();
      }
      return staged;
    }

    return _messageCollectionPublicationQueue
        .run(save)
        .onError<TimeoutException>(
          (error, stackTrace) => throw XmppSyncIncompleteException(),
        );
  }

  void _scheduleMessageCollectionPublication() {
    if (!protocolActionsReady) return;
    final now = messageCollectionSyncNow();
    if (_pendingMessageCollectionPublishes.values.any(
      (pending) => !pending.readyAt.isAfter(now),
    )) {
      fireAndForget(
        _flushPendingMessageCollectionSync,
        operationName: 'MessageService.publishMessageCollections',
      );
    }
    _armMessageCollectionPublicationTimer();
  }

  void _armMessageCollectionPublicationTimer() {
    _messageCollectionPublicationTimer?.cancel();
    _messageCollectionPublicationTimer = null;
    if (!protocolActionsReady) return;
    final now = messageCollectionSyncNow();
    DateTime? earliest;
    for (final pending in _pendingMessageCollectionPublishes.values) {
      if (pending.readyAt.isAfter(now) &&
          (earliest == null || pending.readyAt.isBefore(earliest))) {
        earliest = pending.readyAt;
      }
    }
    if (earliest == null) return;
    final epoch = lifecycleEpoch;
    _messageCollectionPublicationTimer = Timer(earliest.difference(now), () {
      _messageCollectionPublicationTimer = null;
      if (epoch != lifecycleEpoch) return;
      _scheduleMessageCollectionPublication();
    });
  }

  Future<RecipientFolderRulesSnapshot> _recipientFolderRulesSnapshot(
    int epoch, {
    RecipientFolderRule? edit,
  }) async {
    final principal = validatedBareAddress(myJid);
    if (principal == null || epoch != lifecycleEpoch) {
      throw XmppAbortedException();
    }
    return _dbOpReturning<XmppDatabase, RecipientFolderRulesSnapshot>(
      (db) => db.transaction(() async {
        if (epoch != lifecycleEpoch) throw XmppAbortedException();
        final stored = await db.getRecipientFolderRules(includeDeleted: true);
        if (edit != null && !edit.deleted && edit.enabled) {
          final target = await db.getMessageCollection(edit.collectionId);
          if (target?.active != true) throw XmppMessageException();
        }
        final rules = [
          for (final rule in stored)
            if (rule.ruleId != edit?.ruleId) rule,
          ?edit,
        ];
        if (epoch != lifecycleEpoch) throw XmppAbortedException();
        return RecipientFolderRulesSnapshot(
          principalJid: principal,
          rules: rules,
        );
      }),
    );
  }

  Future<bool> _mergeRecipientFolderRulesSnapshot(
    RecipientFolderRulesSnapshot snapshot,
    int epoch,
  ) async {
    if (epoch != lifecycleEpoch ||
        snapshot.principalJid != validatedBareAddress(myJid)) {
      return false;
    }
    return _dbOpReturning<XmppDatabase, bool>((db) async {
      try {
        await db.transaction(() async {
          if (epoch != lifecycleEpoch) throw XmppAbortedException();
          for (final rule in snapshot.rules) {
            await db.saveRecipientFolderRule(rule);
          }
          for (final collection in snapshot.legacyDefinitions) {
            await db.applyMessageCollectionDefinitionMutation(
              collectionId: collection.collectionId,
              updatedAt: collection.updatedAt,
              active: collection.active,
            );
          }
        });
        return epoch == lifecycleEpoch;
      } on FormatException {
        _log.fine('Ignoring an inconsistent recipient rule snapshot.');
        return false;
      }
    });
  }

  Future<bool> _applyRecipientFolderRulesSnapshot(
    RecipientFolderRulesSnapshot snapshot,
  ) async {
    final epoch = lifecycleEpoch;
    if (!await _mergeRecipientFolderRulesSnapshot(snapshot, epoch)) {
      return false;
    }
    final local = await _recipientFolderRulesSnapshot(epoch);
    if (local.toXml().toXml() != snapshot.toXml().toXml()) {
      await _queueMessageCollectionPublish(
        _recipientRulesPendingItemId,
        expectedEpoch: epoch,
      );
    }
    return true;
  }

  Future<bool> _syncRecipientFolderRulesSnapshot(int epoch, int stream) async {
    final manager = _connection.getManager<RecipientFolderRulesPubSubManager>();
    if (manager == null) return true;
    bool current() =>
        epoch == lifecycleEpoch && stream == negotiatedStreamEpoch;
    if (!current()) return false;
    await manager.ensureNode();
    if (!current()) return false;
    await manager.subscribe();
    if (!current()) return false;
    final read = await manager.readItem(RecipientFolderRulesSnapshot.itemId);
    if (!current() || !read.success) return false;
    final remote = read.item;
    if (remote != null) {
      return _applyRecipientFolderRulesSnapshot(remote);
    }
    final local = await _recipientFolderRulesSnapshot(epoch);
    if (local.rules.isNotEmpty) {
      await _queueMessageCollectionPublish(
        _recipientRulesPendingItemId,
        expectedEpoch: epoch,
      );
    }
    return true;
  }

  Future<bool> _publishRecipientFolderRulesSnapshot(
    int epoch,
    Object version,
  ) async {
    final manager = _connection.getManager<RecipientFolderRulesPubSubManager>();
    if (manager == null ||
        !await _readRecipientFolderRulesForPublication(manager, epoch)) {
      return false;
    }
    final payload = await _recipientFolderRulesSnapshot(epoch);
    if (epoch != lifecycleEpoch ||
        !identical(
          _pendingMessageCollectionPublishes[_recipientRulesPendingItemId]
              ?.version,
          version,
        )) {
      return false;
    }
    return manager.publishSnapshot(payload);
  }

  Future<bool> _readRecipientFolderRulesForPublication(
    RecipientFolderRulesPubSubManager manager,
    int epoch, {
    bool emitOperationEvents = true,
  }) async {
    if (epoch != lifecycleEpoch) return false;
    await manager.ensureNode(emitOperationEvents: emitOperationEvents);
    if (epoch != lifecycleEpoch) return false;
    await manager.subscribe(emitOperationEvents: emitOperationEvents);
    if (epoch != lifecycleEpoch) return false;
    final read = await manager.readItem(
      RecipientFolderRulesSnapshot.itemId,
      emitOperationEvents: emitOperationEvents,
    );
    if (epoch != lifecycleEpoch || !read.success) return false;
    final snapshot = read.item;
    return snapshot == null ||
        await _mergeRecipientFolderRulesSnapshot(snapshot, epoch);
  }

  Stream<List<FolderMessageItem>> importantFolderItemsStream({
    String? chatId,
  }) => messageCollectionItemsStream(
    SystemMessageCollection.important.id,
    chatId: chatId,
  );

  Stream<List<MessageCollectionMembershipEntry>> importantMessagesStream({
    String? chatId,
  }) => messageCollectionMembershipsStream(
    SystemMessageCollection.important.id,
    chatId: chatId,
  );

  Future<MessageCollectionEntry> createMessageCollection({
    required String title,
    bool deferPublication = false,
  }) async {
    final normalizedTitle = normalizeCustomMessageCollectionTitle(title);
    if (normalizedTitle == null) {
      throw const MessageCollectionNameException(
        MessageCollectionNameFailure.empty,
      );
    }
    final collectionId = normalizeCustomMessageCollectionId(normalizedTitle);
    if (collectionId == null) {
      throw const MessageCollectionNameException(
        MessageCollectionNameFailure.empty,
      );
    }
    if (SystemMessageCollection.isSystemId(collectionId)) {
      throw const MessageCollectionNameException(
        MessageCollectionNameFailure.reserved,
      );
    }
    final existing =
        await _dbOpReturning<XmppDatabase, List<MessageCollectionEntry>>(
          (db) => db.getMessageCollections(
            includeInactive: false,
            includeSystem: false,
          ),
        );
    final normalizedCollectionIdKey = collectionId.toLowerCase();
    final duplicate = existing.any((collection) {
      return collection.id.trim().toLowerCase() == normalizedCollectionIdKey;
    });
    if (duplicate) {
      throw const MessageCollectionNameException(
        MessageCollectionNameFailure.duplicate,
      );
    }

    final updatedAt = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyMessageCollectionDefinitionMutation(
        collectionId: collectionId,
        updatedAt: updatedAt,
        active: true,
      ),
    );
    final entry = await _dbOpReturning<XmppDatabase, MessageCollectionEntry?>(
      (db) => db.getMessageCollection(collectionId),
    );
    if (entry == null) {
      throw XmppMessageException();
    }
    if (deferPublication) {
      await _queueMessageCollectionPublish(jsonEncode([entry.id]));
      _scheduleMessageCollectionPublication();
    } else {
      await publishMessageCollectionDefinitionSyncEntry(entry);
    }
    return entry;
  }

  Future<bool> setMessageCollectionMembership({
    required String collectionId,
    required String chatId,
    required String messageId,
    required bool active,
  }) async {
    final epoch = lifecycleEpoch;
    final normalizedCollectionId = collectionId.trim();
    final normalizedChatId = chatId.trim();
    if (normalizedCollectionId.isEmpty || normalizedChatId.isEmpty) {
      return false;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(normalizedChatId),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(messageId, chatId: normalizedChatId),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final principalJid = validatedBareAddress(myJid);
    if (principalJid == null ||
        chat == null ||
        message == null ||
        message.chatId != chat.chatId ||
        (chat.isLinkedXmppChat(principalJid) && !message.isEmailBacked)) {
      return false;
    }
    final isGroupChat = chat.type == ChatType.groupChat;
    final messageReferenceId = message
        .collectionReference(isGroupChat: isGroupChat)
        ?.value;
    if (messageReferenceId == null) {
      return false;
    }
    await _normalizeMessageCollectionAliasState(
      collectionId: normalizedCollectionId,
      chatId: normalizedChatId,
      canonicalMessageReferenceId: messageReferenceId,
      aliases: message.referenceIds,
      message: message,
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final addedAt = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyMessageCollectionMembershipMutation(
        collectionId: normalizedCollectionId,
        chatId: normalizedChatId,
        messageReferenceId: messageReferenceId,
        messageStanzaId: message.isEmailBacked ? null : message.trimmedStanzaId,
        messageOriginId: message.isEmailBacked
            ? messageReferenceId
            : message.trimmedOriginId,
        messageMucStanzaId: message.trimmedMucStanzaId,
        deltaAccountId: message.deltaMsgId == null
            ? null
            : message.deltaAccountId,
        deltaMsgId: message.deltaMsgId,
        addedAt: addedAt,
        active: active,
      ),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final entry =
        await _dbOpReturning<XmppDatabase, MessageCollectionMembershipEntry?>(
          (db) => db.getMessageCollectionMembership(
            collectionId: normalizedCollectionId,
            chatId: normalizedChatId,
            messageReferenceId: messageReferenceId,
          ),
        );
    if (entry == null) {
      return false;
    }
    final payload = await _buildMessageCollectionPayload(entry);
    if (payload != null) {
      await _queueMessageCollectionPublish(
        _membershipQueueKey(entry),
        debounce: true,
        expectedEpoch: epoch,
      );
      _scheduleMessageCollectionPublication();
    }
    return true;
  }

  Future<bool> removeMessageCollectionMembership(FolderMessageItem item) async {
    final epoch = lifecycleEpoch;
    if (item.isContactRuleDerived) {
      return false;
    }
    final normalizedCollectionId = item.collectionId.trim();
    final normalizedChatId = item.chatId.trim();
    final normalizedReferenceId = item.messageReferenceId.trim();
    if (normalizedCollectionId.isEmpty ||
        normalizedChatId.isEmpty ||
        normalizedReferenceId.isEmpty) {
      return false;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(normalizedChatId),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final principalJid = validatedBareAddress(myJid);
    if (chat == null || principalJid == null) {
      return false;
    }
    final stored =
        await _dbOpReturning<XmppDatabase, MessageCollectionMembershipEntry?>(
          (db) => db.getMessageCollectionMembership(
            collectionId: normalizedCollectionId,
            chatId: normalizedChatId,
            messageReferenceId: normalizedReferenceId,
          ),
        );
    if (stored == null ||
        (chat.isLinkedXmppChat(principalJid) &&
            !_isEmailMessageCollectionEntry(chat, stored))) {
      final message = item.message;
      if (stored != null || message == null || !message.isEmailBacked) {
        return false;
      }
      return setMessageCollectionMembership(
        collectionId: normalizedCollectionId,
        chatId: normalizedChatId,
        messageId: message.stanzaID,
        active: false,
      );
    }
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final removedAt = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyMessageCollectionMembershipMutation(
        collectionId: normalizedCollectionId,
        chatId: normalizedChatId,
        messageReferenceId: normalizedReferenceId,
        messageStanzaId: stored.messageStanzaId,
        messageOriginId: stored.messageOriginId,
        messageMucStanzaId: stored.messageMucStanzaId,
        deltaAccountId: stored.deltaAccountId,
        deltaMsgId: stored.deltaMsgId,
        addedAt: removedAt,
        active: false,
      ),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final entry =
        await _dbOpReturning<XmppDatabase, MessageCollectionMembershipEntry?>(
          (db) => db.getMessageCollectionMembership(
            collectionId: normalizedCollectionId,
            chatId: normalizedChatId,
            messageReferenceId: normalizedReferenceId,
          ),
        );
    if (entry == null) {
      return false;
    }
    final payload = await _buildMessageCollectionPayload(entry);
    if (payload != null) {
      await _queueMessageCollectionPublish(
        _membershipQueueKey(entry),
        debounce: true,
        expectedEpoch: epoch,
      );
      _scheduleMessageCollectionPublication();
    }
    return true;
  }

  Future<void> _normalizeMessageCollectionAliasState({
    required String collectionId,
    required String chatId,
    required String canonicalMessageReferenceId,
    required Set<String> aliases,
    required Message message,
  }) async {
    final normalizedCollectionId = collectionId.trim();
    final normalizedChatId = chatId.trim();
    final canonicalId = canonicalMessageReferenceId.trim();
    if (normalizedCollectionId.isEmpty ||
        normalizedChatId.isEmpty ||
        canonicalId.isEmpty) {
      return;
    }
    final normalizedAliases = <String>{
      canonicalId,
      for (final alias in aliases)
        if (alias.trim().isNotEmpty) alias.trim(),
    };
    await _dbOp<XmppDatabase>(
      (db) => db.normalizeMessageCollectionMembershipAliases(
        collectionId: normalizedCollectionId,
        chatId: normalizedChatId,
        canonicalMessageReferenceId: canonicalId,
        aliases: normalizedAliases,
        messageStanzaId: message.isEmailBacked ? null : message.trimmedStanzaId,
        messageOriginId: message.trimmedOriginId,
        messageMucStanzaId: message.trimmedMucStanzaId,
        deltaAccountId: message.deltaMsgId == null
            ? null
            : message.deltaAccountId,
        deltaMsgId: message.deltaMsgId,
      ),
    );
  }

  Future<DateTime?> loadLastSeenPinnedMessageAt(String chatId) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return null;
    }
    final raw = await _dbOpReturning<XmppStateStore, Object?>(
      (ss) => ss.read(key: _pinBannerLastSeenKeyFor(normalizedChat)),
    );
    return _lastSeenPinnedMessageAtFromRaw(raw);
  }

  Future<void> saveLastSeenPinnedMessageAt({
    required String chatId,
    required DateTime seenAt,
  }) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    await _dbOp<XmppStateStore>(
      (ss) => ss.write(
        key: _pinBannerLastSeenKeyFor(normalizedChat),
        value: seenAt.toUtc().toIso8601String(),
      ),
      awaitDatabase: true,
    );
  }

  DateTime? _lastSeenPinnedMessageAtFromRaw(Object? raw) {
    final rawSeenAt = switch (raw) {
      String value => value.trim(),
      Map value => value['pinnedAt']?.toString().trim(),
      _ => null,
    };
    if (rawSeenAt == null || rawSeenAt.isEmpty) {
      return null;
    }
    return DateTime.tryParse(rawSeenAt)?.toUtc();
  }

  Stream<List<PinnedMessageAggregate>> pinnedMessagesStream(
    String chatId,
  ) async* {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      yield const <PinnedMessageAggregate>[];
      return;
    }
    final selfPinnerJid = _selfPinnerJid();
    if (selfPinnerJid == null) {
      yield const <PinnedMessageAggregate>[];
      return;
    }
    await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
    setPinSyncActiveForChat(normalizedChat, active: true);
    try {
      yield* _watchPinnedMessagesFromStorage(
        normalizedChat: normalizedChat,
        selfPinnerJid: selfPinnerJid,
      );
    } finally {
      setPinSyncActiveForChat(normalizedChat, active: false);
    }
  }

  Stream<List<PinnedMessageAggregate>> storedPinnedMessagesStream(
    String chatId,
  ) async* {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      yield const <PinnedMessageAggregate>[];
      return;
    }
    final selfPinnerJid = _selfPinnerJid();
    if (selfPinnerJid == null) {
      yield const <PinnedMessageAggregate>[];
      return;
    }
    await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
    yield* _watchPinnedMessagesFromStorage(
      normalizedChat: normalizedChat,
      selfPinnerJid: selfPinnerJid,
    );
  }

  Stream<List<PinnedMessageAggregate>> _watchPinnedMessagesFromStorage({
    required String normalizedChat,
    required String selfPinnerJid,
  }) async* {
    yield* databaseReloadStream
        .startWith(null)
        .switchMap((_) async* {
          try {
            final stream =
                await _dbOpReturning<
                  XmppDatabase,
                  Stream<List<PinnedMessageAggregate>>
                >((db) async {
                  final reset = databaseReloadStream.first;
                  final watchStream = db.watchPinnedMessageAggregates(
                    chatId: normalizedChat,
                    selfPinnerJid: selfPinnerJid,
                  );
                  final initial = await db.getPinnedMessageAggregates(
                    chatId: normalizedChat,
                    selfPinnerJid: selfPinnerJid,
                  );
                  return watchStream.takeUntil(reset).startWith(initial);
                });
            yield* stream;
          } on XmppAbortedException {
            return;
          }
        })
        .handleError((_, _) {}, test: (error) => error is XmppAbortedException);
  }

  _PinChatSyncSession _pinSyncSession(String chatId) =>
      _pinChatSyncSessions.putIfAbsent(chatId, _PinChatSyncSession.new);

  _PinChatSyncSession? _existingPinSyncSession(String chatId) =>
      _pinChatSyncSessions[chatId];

  String? _selfBareJid() {
    return validatedBareAddress(myJid);
  }

  String? _selfPinnerJid() {
    final selfBare = _selfBareJid()?.trim();
    if (selfBare == null || selfBare.isEmpty) {
      return null;
    }
    return normalizedBareAddressValue(selfBare);
  }

  Future<void> _ensureLegacyPinnedMessagesMigrated(String selfPinnerJid) async {
    final normalizedPinner = selfPinnerJid.trim();
    if (normalizedPinner.isEmpty) {
      return;
    }
    final complete = await _dbOpReturning<XmppStateStore, String?>(
      (ss) => ss.read(key: _pinLegacyPinnerMigrationKey) as String?,
    );
    if (complete?.trim().isNotEmpty == true) {
      return;
    }
    await _dbOp<XmppDatabase>(
      (db) => db.copyLegacyPinnedMessagesToPinRows(pinnerJid: normalizedPinner),
      awaitDatabase: true,
    );
    await _dbOp<XmppStateStore>(
      (ss) => ss.write(
        key: _pinLegacyPinnerMigrationKey,
        value: DateTime.timestamp().toUtc().toIso8601String(),
      ),
      awaitDatabase: true,
    );
  }

  bool _chatSupportsArchiveQueries(Chat? chat) {
    if (chat == null) {
      return true;
    }
    final principalJid = normalizedBareAddressValue(myJid);
    if (chat.archived ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread ||
        principalJid == null ||
        !chat.ownsXmppAccount(principalJid)) {
      return false;
    }
    return chat.peerJid != null;
  }

  Future<Chat?> _loadPinChat(String chatId) async {
    return await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(chatId),
    );
  }

  Future<Message?> _loadPersistedPinTarget({
    required String chatId,
    required Message message,
  }) async {
    final stored = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(message.stanzaID, chatId: message.chatId),
    );
    final chat = await _loadPinChat(chatId);
    final principalJid = normalizedBareAddressValue(myJid);
    if (stored == null ||
        stored.chatId != chatId ||
        stored.isEmailBacked ||
        chat == null ||
        principalJid == null ||
        !chat.ownsXmppAccount(principalJid)) {
      return null;
    }
    return stored;
  }

  void setPinSyncActiveForChat(String chatId, {required bool active}) {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    if (active) {
      _activePinSyncChats.add(normalizedChat);
      return;
    }
    _activePinSyncChats.remove(normalizedChat);
  }

  bool _isPinSyncActiveForChat(String chatId) {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return false;
    }
    return _activePinSyncChats.contains(normalizedChat);
  }

  Future<void> pinMessage({
    required String chatId,
    required Message message,
  }) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    final targetMessage = await _loadPersistedPinTarget(
      chatId: normalizedChat,
      message: message,
    );
    if (targetMessage == null) {
      throw XmppMessageException();
    }
    final chat = await _loadPinChat(normalizedChat);
    if (chat == null) {
      throw XmppMessageException();
    }
    final resolvedChatType = chat.type;
    final rawReference = targetMessage.pinId(
      isGroupChat: resolvedChatType == ChatType.groupChat,
    );
    if (rawReference == null) {
      return;
    }
    if (!await _canPinInChat(
      chatId: normalizedChat,
      chatType: resolvedChatType,
    )) {
      throw XmppPinPermissionException();
    }
    final reference = await _normalizePinMessageReferenceForChat(
      chatId: normalizedChat,
      chatType: resolvedChatType,
      messageReferenceId: rawReference,
    );
    if (reference == null) {
      return;
    }
    final messageId = reference;
    final selfPinnerJid = _selfPinnerJid();
    if (selfPinnerJid == null) {
      return;
    }
    await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
    final activeAggregate = await _activePinnedAggregateForMessage(
      chatId: normalizedChat,
      message: targetMessage,
      messageReferenceId: reference,
      selfPinnerJid: selfPinnerJid,
    );
    if (activeAggregate != null) {
      throw XmppPinAlreadyPinnedException();
    }
    final pinnedAt = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyMessagePinMutation(
        chatId: normalizedChat,
        messageReferenceId: reference,
        messageStanzaId: targetMessage.trimmedStanzaId,
        messageOriginId: targetMessage.trimmedOriginId,
        messageMucStanzaId: targetMessage.trimmedMucStanzaId,
        pinnerJid: selfPinnerJid,
        pinnedAt: pinnedAt,
        active: true,
        identityVerified: true,
      ),
    );
    if (chat.encryptionProtocol.isOmemo ||
        isAxichatWelcomeThreadJid(normalizedChat)) {
      return;
    }
    await _queuePinPublish(normalizedChat, messageId);
    unawaited(
      fireAndForget(
        () => _flushPendingPinSyncForExplicitChat(normalizedChat),
        operationName: _pinSyncFlushOperationName,
      ),
    );
  }

  Future<void> unpinMessage({
    required String chatId,
    required Message message,
  }) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      throw XmppMessageException();
    }
    final targetMessage = await _loadPersistedPinTarget(
      chatId: normalizedChat,
      message: message,
    );
    if (targetMessage == null) {
      throw XmppMessageException();
    }
    final chat = await _loadPinChat(normalizedChat);
    if (chat == null) {
      throw XmppMessageException();
    }
    final resolvedChatType = chat.type;
    final rawReference = targetMessage.pinId(
      isGroupChat: resolvedChatType == ChatType.groupChat,
    );
    if (rawReference == null) {
      throw XmppMessageException();
    }
    if (!await _canPinInChat(
      chatId: normalizedChat,
      chatType: resolvedChatType,
    )) {
      throw XmppPinPermissionException();
    }
    final reference = await _normalizePinMessageReferenceForChat(
      chatId: normalizedChat,
      chatType: resolvedChatType,
      messageReferenceId: rawReference,
    );
    if (reference == null) {
      throw XmppMessageException();
    }
    final messageId = reference;
    final selfPinnerJid = _selfPinnerJid();
    if (selfPinnerJid == null) {
      throw XmppMessageException();
    }
    await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
    final unpinnedAt = DateTime.timestamp().toUtc();
    final canClearAnyPins = _canClearAnyPinsForChat(
      chatId: normalizedChat,
      chatType: resolvedChatType,
    );
    final pinsToClear = canClearAnyPins
        ? const <PinEntry>[]
        : await _activeSelfPinRowsForMessage(
            chatId: normalizedChat,
            chatType: resolvedChatType,
            message: targetMessage,
            messageReferenceId: reference,
            selfPinnerJid: selfPinnerJid,
          );
    final scope = canClearAnyPins
        ? PinMessageMutationScope.all
        : pinsToClear.isNotEmpty
        ? PinMessageMutationScope.own
        : null;
    if (scope == null) {
      throw XmppPinPermissionException();
    }
    if (scope == PinMessageMutationScope.own) {
      await _dbOp<XmppDatabase>((db) async {
        for (final pinToClear in pinsToClear) {
          final ownReferenceId = pinToClear.messageReferenceId.trim();
          if (ownReferenceId.isEmpty) {
            continue;
          }
          await db.applyMessagePinMutation(
            chatId: normalizedChat,
            messageReferenceId: ownReferenceId,
            messageStanzaId: pinToClear.messageStanzaId,
            messageOriginId: pinToClear.messageOriginId,
            messageMucStanzaId: pinToClear.messageMucStanzaId,
            pinnerJid: pinToClear.pinnerJid,
            pinnedAt: unpinnedAt,
            active: false,
            identityVerified: pinToClear.identityVerified,
          );
        }
      });
    } else {
      await _dbOp<XmppDatabase>(
        (db) => db.clearMessagePins(
          chatId: normalizedChat,
          messageReferenceId: reference,
          pinnedAt: unpinnedAt,
        ),
      );
    }
    if (chat.encryptionProtocol.isOmemo ||
        isAxichatWelcomeThreadJid(normalizedChat)) {
      return;
    }
    if (scope == PinMessageMutationScope.own) {
      await _queuePinRetraction(normalizedChat, messageId);
    } else {
      await _queuePinClearAllRetraction(normalizedChat, messageId);
    }
    unawaited(
      fireAndForget(
        () => _flushPendingPinSyncForExplicitChat(normalizedChat),
        operationName: _pinSyncFlushOperationName,
      ),
    );
  }

  Future<void> syncPinnedMessagesForChat(String chatId) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    if (isAxichatWelcomeThreadJid(normalizedChat)) {
      return;
    }
    final chat = await _loadPinChat(normalizedChat);
    if (chat == null || chat.archived || chat.isDetachedArchive) {
      return;
    }
    final chatType = chat.type;
    if (!await _canPinInChat(chatId: normalizedChat, chatType: chatType)) {
      return;
    }
    if (!_connection.hasConnectionSettings) {
      return;
    }
    final syncSession = _pinSyncSession(normalizedChat);
    if (!syncSession.markSyncInFlight()) {
      return;
    }
    try {
      await database;
      final selfPinnerJid = _selfPinnerJid();
      if (selfPinnerJid != null) {
        await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
      }
      await _ensurePendingPinSyncLoaded();
      await _normalizeActivePinnedMessageAliasesForChat(normalizedChat);
      try {
        await _ensureSharedPinArchiveBootstrapped(chat);
      } on XmppAbortedException {
        _log.fine(_pinArchiveBootstrapAbortedLog);
      } on Exception catch (error, stackTrace) {
        _log.fine(_pinArchiveBootstrapFailedLog, error, stackTrace);
      }
      await _flushPendingSharedPinMutationsForChat(chatId: normalizedChat);
    } on XmppAbortedException {
      return;
    } finally {
      syncSession.syncInFlight = false;
    }
  }

  final _log = Logger('MessageService');
  StreamController<Message> _messageStream =
      StreamController<Message>.broadcast();
  StreamController<CalendarSyncDispatch> _calendarSyncDispatchController =
      StreamController<CalendarSyncDispatch>.broadcast();
  StreamController<CalendarSyncWarning> _calendarSyncWarningController =
      StreamController<CalendarSyncWarning>.broadcast();
  final Queue<CalendarSyncDispatch> _pendingCalendarSyncDispatches =
      Queue<CalendarSyncDispatch>();

  final Map<String, _OutboundMessageSummary> _outboundMessageSummaries =
      <String, _OutboundMessageSummary>{};
  final Map<String, _OutboundPinMutation> _outboundPinMutationsByStanzaId =
      <String, _OutboundPinMutation>{};
  final Map<String, _OutboundReactionMutation>
  _outboundReactionMutationsByStanzaId = <String, _OutboundReactionMutation>{};

  static const _stableKeyLimit = 500;
  static const _mamDiscoChatLimit = 500;
  static const _calendarSyncMamWorkOutcomeLimit = 1000;
  Future<MamGlobalSyncOutcome>? _mamGlobalSyncFuture;
  Completer<Completer<MamGlobalSyncOutcome>?>? _scheduledMamCatchUp;
  Completer<MamGlobalSyncOutcome>? _activeMamBootstrapResult;
  Future<MamGlobalSyncOutcome>? get _activeGlobalMamSync =>
      _mamGlobalSyncOwner == null ? null : _mamGlobalSyncFuture;
  bool get _mamGlobalSyncInFlight => _mamGlobalSyncFuture != null;
  XmppPubSubOperation? _mamGlobalSyncOwner;
  XmppPubSubOperation? _pendingManualMamOperation;
  bool _mamCatchUpPendingCarbons = false;
  final Set<Completer<Never>> _mamStreamAbortWaiters = <Completer<Never>>{};
  bool _hasMamNegotiatedStream = false;
  bool _mamNegotiationResumed = false;
  bool _mamGlobalSyncCompletedSinceConnect = false;
  bool _mamGlobalCalendarProcessingFailed = false;
  bool _mamGlobalArchiveReplayInterrupted = false;
  final Map<String, _CalendarMamSession> _calendarMamSessions =
      <String, _CalendarMamSession>{};
  StreamController<_CalendarSyncWork> _calendarSyncQueue =
      StreamController<_CalendarSyncWork>();
  StreamSubscription<void>? _calendarSyncQueueSubscription;
  int _calendarSyncWorkCompletions = 0;
  Completer<void> _calendarSyncAbortSignal = Completer<void>();
  Duration _calendarSyncMamPageIdleTimeout = _calendarSyncDispatchTimeout;
  final Map<({String mamId, String queryId}), Completer<void>>
  _calendarSyncMamWorkWaiters =
      <({String mamId, String queryId}), Completer<void>>{};
  final Map<
    ({String mamId, String queryId}),
    ({Object? error, StackTrace? stackTrace})
  >
  _calendarSyncMamWorkOutcomes =
      <
        ({String mamId, String queryId}),
        ({Object? error, StackTrace? stackTrace})
      >{};
  final Queue<({String mamId, String queryId})>
  _calendarSyncMamWorkOutcomeOrder = Queue<({String mamId, String queryId})>();
  final Set<String> _mucJoinMamSyncRooms = {};
  DateTime? _mamGlobalDeniedUntil;
  String? _mamGlobalDeniedUntilScope;
  bool _mamGlobalDeniedUntilLoaded = false;

  final Map<String, Set<String>> _seenStableKeys = {};
  final Map<String, Queue<String>> _stableKeyOrder = {};
  final Set<String> _seenAxiWelcomeDuplicateKeys = <String>{};
  final Queue<String> _axiWelcomeDuplicateKeyOrder = Queue<String>();
  final Map<String, RegisteredStateKey> _archiveCursorKeys = {};
  bool _mamSupportResolved = false;
  bool _mamSupported = false;
  bool? _mamSupportOverride;
  StreamController<bool> _mamSupportController =
      StreamController<bool>.broadcast();
  final Map<String, _ChatMamSession> _chatMamSessions = {};

  final Map<String, _PeerCapabilities> _capabilityCache = {};
  final Map<String, Future<_PeerCapabilities>> _capabilityRequests = {};
  var _capabilityCacheLoaded = false;
  final Map<
    ({
      int operationEpoch,
      String metadataId,
      bool draftSource,
      ({String chatId, String stanzaId})? messageKey,
      bool? allowHttpOverride,
      bool? allowInsecureHostsOverride,
      int? maxBytesOverride,
    }),
    Future<({String path, bool fromDraftCopy})?>
  >
  _inboundAttachmentDownloads = {};
  final Map<String, Map<String, _PendingOutboundMessageStatus>>
  _pendingOutboundMessageStatusesByChat = {};
  final Map<({String accountJid, String peerJid}), Set<String>>
  _pendingSelfDisplayedMarkersByChat = {};
  final Map<String, _PendingReadMarker> _pendingReadMarkersByChat = {};
  final Map<String, Map<String, _PendingInboundAcknowledgement>>
  _pendingInboundAcknowledgementsByTarget = {};
  final Object _receiptRetryBootstrapOperationKey = Object();
  int? _attachmentCacheBytes;
  Directory? _attachmentDirectory;
  String? _attachmentCacheSessionPrefix;
  final WindowRateLimiter _inboundAttachmentAutoDownloadGlobalLimiter =
      WindowRateLimiter(_inboundAttachmentAutoDownloadGlobalRateLimit);
  final KeyedWindowRateLimiter _inboundAttachmentAutoDownloadChatLimiter =
      KeyedWindowRateLimiter(
        limit: _inboundAttachmentAutoDownloadPerChatRateLimit,
        cleanupInterval: _inboundAttachmentAutoDownloadRateLimitCleanupInterval,
      );
  final WindowRateLimiter _linkMediaProbeGlobalLimiter = WindowRateLimiter(
    _linkMediaProbeGlobalRateLimit,
  );
  final KeyedWindowRateLimiter _linkMediaProbeChatLimiter =
      KeyedWindowRateLimiter(
        limit: _linkMediaProbePerChatRateLimit,
        cleanupInterval: _inboundAttachmentAutoDownloadRateLimitCleanupInterval,
      );
  bool _pendingPinSyncLoaded = false;
  final Map<String, _PinChatSyncSession> _pinChatSyncSessions = {};
  final Set<String> _activePinSyncChats = <String>{};
  final Map<String, Map<String, Map<String, _PendingInboundReaction>>>
  _pendingInboundReactionsByChatAndReference = {};
  final Map<String, Map<String, List<_PendingInboundPinMutation>>>
  _pendingInboundPinMutationsByChatAndReference = {};

  Future<void> publishMessageCollectionSyncEntry(
    MessageCollectionMembershipEntry entry,
  ) async {
    final epoch = lifecycleEpoch;
    final payload = await _buildMessageCollectionPayload(entry);
    if (payload == null) return;
    await _queueMessageCollectionPublish(
      _membershipQueueKey(entry),
      expectedEpoch: epoch,
    );
    await _flushPendingMessageCollectionSync();
  }

  Future<void> publishMessageCollectionDefinitionSyncEntry(
    MessageCollectionEntry entry,
  ) async {
    final epoch = lifecycleEpoch;
    if (entry.isSystem) return;
    await _queueMessageCollectionPublish(
      jsonEncode([entry.id]),
      expectedEpoch: epoch,
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    await _flushPendingMessageCollectionSync();
  }

  Future<void> _applyMessageCollectionDefinitionSyncUpdate(
    MessageCollectionRecordSyncPayload payload,
  ) async {
    if (SystemMessageCollection.isSystemId(payload.collectionId)) {
      return;
    }
    await _dbOp<XmppDatabase>(
      (db) => db.applyMessageCollectionDefinitionMutation(
        collectionId: payload.collectionId,
        updatedAt: payload.updatedAt.toUtc(),
        active: payload.active,
      ),
    );
  }

  MessageCollectionRecordSyncPayload _buildMessageCollectionDefinitionPayload(
    MessageCollectionEntry entry,
  ) {
    return MessageCollectionRecordSyncPayload(
      collectionId: entry.id,
      updatedAt: entry.updatedAt.toUtc(),
      active: entry.active,
    );
  }

  Future<List<MessageCollectionEntry>> _localMessageCollectionDefinitions({
    bool includeInactive = false,
  }) async {
    return await _dbOpReturning<XmppDatabase, List<MessageCollectionEntry>>(
      (db) => db.getMessageCollections(
        includeInactive: includeInactive,
        includeSystem: false,
      ),
    );
  }

  Future<void> _importFolderReferences(
    Iterable<MessageCollectionSyncPayload> items,
  ) async {
    final epoch = lifecycleEpoch;
    final principal = validatedBareAddress(myJid)?.toLowerCase();
    if (principal == null) throw XmppAbortedException();
    final byChat = <(String, String), List<MessageCollectionSyncPayload>>{};
    for (final item in items) {
      if (isInternalArchiveStorageJid(item.chatId)) {
        await _messageCollectionsManager
            ?.contents(item.collectionId)
            .retractItem(item.itemId);
        if (epoch != lifecycleEpoch) throw XmppAbortedException();
        continue;
      }
      final peer = normalizedAddressValue(item.chatId);
      if (peer == null) throw XmppSyncIncompleteException();
      final mailbox = item.emailAccountJid;
      final account = mailbox == null
          ? principal
          : MessageCollectionSyncPayload.normalizeMailbox(mailbox);
      if (account == null || (mailbox != null && account == principal)) {
        continue;
      }
      byChat.putIfAbsent((account, peer), () => []).add(item);
    }
    await _dbOpReturning<XmppDatabase, void>((db) async {
      for (final group in byChat.entries) {
        final (account, peer) = group.key;
        final chat = await db.getAccountChat(
          accountJid: account,
          peerJid: peer,
        );
        if (epoch != lifecycleEpoch) throw XmppAbortedException();
        if (chat == null || chat.isDetachedArchive) {
          await _deferFolderReferences(
            jsonEncode([account, peer]),
            group.value,
          );
        } else {
          for (final payload in group.value) {
            await _storeFolderReference(db, chat.chatId, payload);
          }
        }
      }
    });
  }

  Future<void> _deferFolderReferences(
    String owner,
    List<MessageCollectionSyncPayload> items,
  ) => _dbOpReturning<XmppStateStore, void>((store) async {
    final key = _pendingFolderReferencesKey;
    final groups = Map.of((store.read(key: key) as Map?) ?? const {});
    final entries = Map.of((groups[owner] as Map?) ?? const {});
    for (final item in items) {
      final existing = _storedFolderReference(
        item.itemId,
        entries[item.itemId],
      );
      if (existing != null &&
          (existing.updatedAt.isAfter(item.updatedAt) ||
              (existing.updatedAt == item.updatedAt && !existing.active))) {
        continue;
      }
      entries[item.itemId] = item.toXml().attributes;
    }
    groups[owner] = entries;
    if (!await store.write(key: key, value: groups)) {
      throw XmppSyncIncompleteException();
    }
  });

  Future<void> _storeFolderReference(
    XmppDatabase db,
    String localChatId,
    MessageCollectionSyncPayload payload,
  ) => db.transaction(() async {
    await db.applyMessageCollectionMembershipMutation(
      collectionId: payload.collectionId,
      chatId: localChatId,
      messageReferenceId: payload.messageReferenceId,
      messageStanzaId: payload.messageStanzaId,
      messageOriginId: payload.messageOriginId,
      messageMucStanzaId: payload.messageMucStanzaId,
      deltaAccountId: null,
      deltaMsgId: null,
      addedAt: payload.updatedAt.toUtc(),
      active: payload.active,
    );
    await db.normalizeMessageCollectionMembershipAliases(
      collectionId: payload.collectionId,
      chatId: localChatId,
      canonicalMessageReferenceId: payload.messageReferenceId,
      aliases: payload.aliases,
      messageStanzaId: payload.messageStanzaId,
      messageOriginId: payload.messageOriginId,
      messageMucStanzaId: payload.messageMucStanzaId,
      deltaAccountId: null,
      deltaMsgId: null,
    );
  });

  static final _pendingFolderReferencesKey = XmppStateStore.registerKey(
    'pending_folder_references',
  );

  MessageCollectionSyncPayload? _storedFolderReference(
    String id,
    Object? attributes,
  ) => attributes is Map
      ? MessageCollectionSyncPayload.fromXml(
          mox.XMLNode(
            tag: 'entry',
            attributes: Map<String, dynamic>.from(attributes),
          ),
          itemId: id,
        )
      : null;

  Future<void> _applyPendingFolderReferences(Chat chat) {
    final epoch = lifecycleEpoch;
    final owner = jsonEncode([
      chat.accountJid?.toLowerCase(),
      chat.peerJid?.toLowerCase(),
    ]);
    return _messageCollectionHistoryQueue.run(() async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      await _dbOpReturning<XmppStateStore, void>((store) async {
        final groups = store.read(key: _pendingFolderReferencesKey) as Map?;
        final entries = groups?[owner] as Map?;
        if (entries == null) return;
        final applied = await _dbOpReturning<XmppDatabase, bool>((db) async {
          final current = await db.getChat(chat.chatId);
          if (current == null ||
              current.isDetachedArchive ||
              current.accountJid != chat.accountJid ||
              current.peerJid != chat.peerJid) {
            return false;
          }
          for (final entry in entries.entries) {
            final payload = _storedFolderReference(
              entry.key as String,
              entry.value,
            );
            if (payload == null) throw XmppSyncIncompleteException();
            await _storeFolderReference(db, current.chatId, payload);
          }
          return true;
        });
        if (!applied) return;
        final remaining = Map.of(groups!)..remove(owner);
        if (!await store.write(
          key: _pendingFolderReferencesKey,
          value: remaining,
        )) {
          throw XmppSyncIncompleteException();
        }
      });
    });
  }

  String _membershipQueueKey(MessageCollectionMembershipEntry row) =>
      jsonEncode([row.collectionId, row.chatId, row.messageReferenceId]);

  Future<MessageCollectionMembershipEntry?> _queuedFolderMembership(
    List parts,
  ) => _dbOpReturning<XmppDatabase, MessageCollectionMembershipEntry?>(
    (db) => db.getMessageCollectionMembership(
      collectionId: parts[0] as String,
      chatId: parts[1] as String,
      messageReferenceId: parts[2] as String,
    ),
  );

  Future<MessageCollectionSyncPayload?> _buildMessageCollectionPayload(
    MessageCollectionMembershipEntry entry,
  ) async {
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(entry.chatId),
    );
    final principalJid = validatedBareAddress(myJid)?.toLowerCase();
    if (chat == null || principalJid == null || chat.isDetachedArchive) {
      return null;
    }
    final isEmail = _isEmailMessageCollectionEntry(chat, entry);
    final accountJid = isEmail
        ? MessageCollectionSyncPayload.normalizeMailbox(chat.accountJid)
        : validatedAccountAddress(chat.accountJid)?.toLowerCase();
    final wireChatJid = isEmail
        ? MessageCollectionSyncPayload.normalizeMailbox(chat.peerJid)
        : validatedBareAddress(chat.peerJid)?.toLowerCase();
    if (accountJid == null ||
        wireChatJid == null ||
        isInternalArchiveStorageJid(wireChatJid)) {
      return null;
    }
    final wireReference = isEmail
        ? MessageCollectionSyncPayload.normalizeEmailReference(
            entry.messageReferenceId,
          )
        : _wireMessageCollectionReferenceForEntry(entry);
    if (!isEmail && accountJid != principalJid) {
      return null;
    }
    if (wireReference == null) {
      return null;
    }
    if (!isEmail) {
      if (chat.encryptionProtocol.isOmemo) return null;
      final message = await _dbOpReturning<XmppDatabase, Message?>(
        (db) => db.getMessageByProtocolReferenceId(
          wireReference,
          chatId: chat.chatId,
        ),
      );
      if (message?.encryptionProtocol.isOmemo == true) return null;
    }
    return MessageCollectionSyncPayload(
      collectionId: entry.collectionId,
      chatId: wireChatJid,
      emailAccountJid: accountJid == principalJid ? null : accountJid,
      messageReferenceId: wireReference,
      messageStanzaId: !isEmail
          ? MessageCollectionSyncPayload.normalizeXmppReference(
              entry.messageStanzaId,
            )
          : null,
      messageOriginId: isEmail ? wireReference : null,
      messageMucStanzaId: isEmail
          ? null
          : MessageCollectionSyncPayload.normalizeXmppReference(
              entry.messageMucStanzaId,
            ),
      updatedAt: entry.addedAt.toUtc(),
      active: entry.active,
      sourceId: await _ensureMessageCollectionSyncSourceId(),
    );
  }

  bool _isEmailMessageCollectionEntry(
    Chat chat,
    MessageCollectionMembershipEntry entry,
  ) {
    final emailReference = MessageCollectionSyncPayload.normalizeEmailReference(
      entry.messageReferenceId,
    );
    return chat.defaultTransport.isEmail ||
        entry.deltaMsgId != null ||
        entry.deltaAccountId != null ||
        (entry.messageStanzaId == null &&
            entry.messageMucStanzaId == null &&
            emailReference != null &&
            entry.messageOriginId == emailReference);
  }

  String? _wireMessageCollectionReferenceForEntry(
    MessageCollectionMembershipEntry entry,
  ) {
    final reference = entry.messageReferenceId.trim();
    final mucStanzaId = entry.messageMucStanzaId?.trim();
    if (mucStanzaId != null &&
        mucStanzaId.isNotEmpty &&
        reference == mucStanzaId) {
      return MessageCollectionSyncPayload.normalizeXmppReference(mucStanzaId);
    }
    final stanzaId = entry.messageStanzaId?.trim();
    if (stanzaId == null || stanzaId.isEmpty) {
      if (reference == entry.messageOriginId?.trim()) {
        return null;
      }
      return MessageCollectionSyncPayload.normalizeXmppReference(reference);
    }
    return MessageCollectionSyncPayload.normalizeXmppReference(stanzaId);
  }

  Future<List<MessageCollectionMembershipEntry>>
  _localMessageCollectionEntries({bool includeInactive = false}) async {
    return await _dbOpReturning<
      XmppDatabase,
      List<MessageCollectionMembershipEntry>
    >(
      (db) => db.getAllMessageCollectionMemberships(
        includeInactive: includeInactive,
      ),
    );
  }

  Future<String> _ensureMessageCollectionSyncSourceId() async {
    await _ensurePendingMessageCollectionSyncLoaded();
    final existing = _messageCollectionSourceId?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final generated = const Uuid().v4();
    await _dbOp<XmppStateStore>(
      (ss) async =>
          ss.write(key: _messageCollectionSyncSourceKey, value: generated),
      awaitDatabase: true,
    );
    _messageCollectionSourceId = generated;
    return generated;
  }

  Future<void> _ensurePendingMessageCollectionSyncLoaded() {
    final epoch = lifecycleEpoch;
    if (_pendingMessageCollectionSyncEpoch == epoch) return Future.value();
    final pending = _messageCollectionPendingLoad;
    if (pending != null && pending.epoch == epoch) return pending.future;
    late final Future<void> task;
    task = _loadPendingMessageCollectionSync(epoch).whenComplete(() {
      if (identical(_messageCollectionPendingLoad?.future, task)) {
        _messageCollectionPendingLoad = null;
      }
    });
    _messageCollectionPendingLoad = (epoch: epoch, future: task);
    return task;
  }

  Future<void> _loadPendingMessageCollectionSync(int epoch) async {
    await _dbOp<XmppStateStore>((ss) async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      final rawSource = ss.read(key: _messageCollectionSyncSourceKey);
      final rawPublishes =
          (ss.read(key: _messageCollectionSyncPendingPublishesKey) as List?)
              ?.cast<Object?>();
      _messageCollectionSourceId = rawSource?.toString().trim();
      _pendingMessageCollectionPublishes
        ..clear()
        ..addEntries(
          _normalizePendingMessageCollectionIds(rawPublishes).map(
            (id) => MapEntry(id, (
              version: Object(),
              readyAt: messageCollectionSyncNow(),
            )),
          ),
        );
    }, awaitDatabase: true);
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    _pendingMessageCollectionSyncEpoch = epoch;
  }

  Iterable<String> _normalizePendingMessageCollectionIds(
    List<Object?>? raw,
  ) sync* {
    if (raw == null || raw.isEmpty) {
      return;
    }
    for (final entry in raw) {
      final normalized = entry?.toString().trim();
      if (normalized == null || normalized.isEmpty) {
        continue;
      }
      yield normalized;
    }
  }

  Future<void> _persistPendingMessageCollectionSyncNow(
    int epoch, {
    Set<String> completed = const {},
  }) async {
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (_pendingMessageCollectionSyncEpoch != epoch) {
      return;
    }
    final pending = [
      for (final id in _pendingMessageCollectionPublishes.keys)
        if (!completed.contains(id)) id,
    ];
    await _dbOp<XmppStateStore>((ss) async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      if (!await ss.write(
        key: _messageCollectionSyncPendingPublishesKey,
        value: pending,
      )) {
        throw XmppSyncIncompleteException();
      }
    }, awaitDatabase: true);
  }

  Future<void> _queueMessageCollectionPublish(
    String itemId, {
    int? expectedEpoch,
    bool debounce = false,
  }) {
    final epoch = lifecycleEpoch;
    return _messageCollectionPendingOperations.run(() async {
      if (epoch != lifecycleEpoch ||
          (expectedEpoch != null && expectedEpoch != epoch)) {
        throw XmppAbortedException();
      }
      final normalized = itemId.trim();
      if (normalized.isEmpty) return;
      await _ensurePendingMessageCollectionSyncLoaded();
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      _pendingMessageCollectionPublishes[normalized] = (
        version: Object(),
        readyAt: messageCollectionSyncNow().add(
          debounce ? messageCollectionMembershipSyncDelay : Duration.zero,
        ),
      );
      await _persistPendingMessageCollectionSyncNow(epoch);
    });
  }

  Future<void> _clearPendingMessageCollectionPublishes(
    Map<String, Object> versions,
    int epoch,
  ) => _messageCollectionPendingOperations.run(() async {
    if (epoch != lifecycleEpoch) return;
    final completed = {
      for (final entry in versions.entries)
        if (identical(
          _pendingMessageCollectionPublishes[entry.key]?.version,
          entry.value,
        ))
          entry.key,
    };
    if (completed.isEmpty) return;
    await _persistPendingMessageCollectionSyncNow(epoch, completed: completed);
    if (epoch != lifecycleEpoch) return;
    completed.forEach(_pendingMessageCollectionPublishes.remove);
  });

  Future<void> _flushPendingMessageCollectionSync() {
    final epoch = lifecycleEpoch;
    return _messageCollectionPublicationQueue.run(() async {
      if (epoch != lifecycleEpoch) return;
      Future<void> flush() => _flushPendingMessageCollectionSyncNow(epoch);
      if (XmppBootstrapActivity.current?.group?.isFolderSync == true) {
        return flush();
      }
      final accountJid = validatedBareAddress(myJid);
      if (accountJid == null) return;
      await XmppBootstrapActivity(
        accountJid: accountJid,
        isCurrent: () => epoch == lifecycleEpoch && protocolActionsReady,
        group: XmppPubSubOperation(
          folderCatalogNode,
          XmppOperationKind.pubSubFetch,
        ),
      ).run(flush);
    });
  }

  Future<void> _flushPendingMessageCollectionSyncNow(int epoch) async {
    await _ensurePendingMessageCollectionSyncLoaded();
    if (epoch != lifecycleEpoch) return;
    if (_pendingMessageCollectionPublishes.isEmpty) {
      return;
    }
    final support = await refreshPubSubSupport();
    if (epoch != lifecycleEpoch) return;
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'message collection sync',
    );
    if (!decision.isAllowed) {
      return;
    }
    final manager = _messageCollectionsManager;
    if (manager == null) return;
    final now = messageCollectionSyncNow();
    final pendingPublishes = <String, Object>{
      for (final entry in _pendingMessageCollectionPublishes.entries)
        if (!entry.value.readyAt.isAfter(now)) entry.key: entry.value.version,
    };
    final legacy = <String, List<String>>{};
    final hashes = pendingPublishes.keys
        .where(
          (id) => id != _recipientRulesPendingItemId && !id.startsWith('['),
        )
        .toSet();
    if (hashes.any(MessageCollectionRecordSyncPayload.isDefinitionId)) {
      for (final row in await _localMessageCollectionDefinitions(
        includeInactive: true,
      )) {
        final id = MessageCollectionRecordSyncPayload.itemIdFor(
          collectionId: row.id,
        );
        if (hashes.contains(id)) legacy[id] = [row.id];
      }
    }
    bool current() => epoch == lifecycleEpoch && protocolActionsReady;
    FolderLegacyImport? replay;
    final awaitingRetention = <String, Object>{};
    if (hashes.any(
      (id) => !MessageCollectionRecordSyncPayload.isDefinitionId(id),
    )) {
      replay = await _folderImporter(manager, _replayRetention);
      for (final row in await _localMessageCollectionEntries(
        includeInactive: true,
      )) {
        final id = MessageCollectionSyncPayload.itemIdFor(
          collectionId: row.collectionId,
          chatId: row.chatId,
          messageReferenceId: row.messageReferenceId,
        );
        if (hashes.contains(id)) {
          legacy[id] = [row.collectionId, row.chatId, row.messageReferenceId];
        }
      }
    }
    for (final entry in pendingPublishes.entries) {
      if (epoch != lifecycleEpoch) return;
      final itemId = entry.key;
      final version = entry.value;
      if (!identical(
        _pendingMessageCollectionPublishes[itemId]?.version,
        version,
      )) {
        continue;
      }
      if (itemId == _recipientRulesPendingItemId) {
        final published = await _publishRecipientFolderRulesSnapshot(
          epoch,
          version,
        );
        if (epoch != lifecycleEpoch) return;
        if (published) {
          await _clearPendingMessageCollectionPublishes({
            itemId: version,
          }, epoch);
        }
        continue;
      }
      final historical = hashes.contains(itemId);
      final key = historical ? legacy[itemId] : jsonDecode(itemId) as List;
      if (key != null && key.length == 1) {
        final row = await _dbOpReturning<XmppDatabase, MessageCollectionEntry?>(
          (db) => db.getMessageCollection(key.single as String),
        );
        if (row != null) {
          if (!current()) return;
          final winner = await manager.publishIfNewer(
            _buildMessageCollectionDefinitionPayload(row),
            current,
          );
          if (winner == null) continue;
          if (!current()) return;
          await _applyMessageCollectionDefinitionSyncUpdate(winner);
        }
      } else if (key != null) {
        final row = await _queuedFolderMembership(key);
        if (row != null) {
          final reference = await _buildMessageCollectionPayload(row);
          if (reference == null) continue;
          if (!current()) return;
          final winner = historical
              ? await replay!.publishReference(reference, current)
              : await manager
                    .contents(reference.collectionId)
                    .publishIfNewer(reference, current);
          if (winner == null) continue;
          if (!identical(winner, reference)) {
            await _messageCollectionHistoryQueue.run(() async {
              if (current()) await _importFolderReferences([winner]);
            });
          }
        }
      }
      if (historical &&
          !MessageCollectionRecordSyncPayload.isDefinitionId(itemId)) {
        awaitingRetention[itemId] = version;
        continue;
      }
      await _clearPendingMessageCollectionPublishes({itemId: version}, epoch);
    }
    if (replay != null &&
        await _confirmFolderRetention(replay, _replayRetention, current)) {
      await _clearPendingMessageCollectionPublishes(awaitingRetention, epoch);
    }
    if (epoch != lifecycleEpoch) return;
    _armMessageCollectionPublicationTimer();
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _draftSyncSnapshotBootstrapOperationName,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _draftSyncSnapshotBootstrapOperationName,
        run: () async {
          final epoch = lifecycleEpoch;
          final db = await database;
          _requireDraftSession(epoch);
          var previous = <String>{};
          _draftWithdrawalSubscription ??= db
              .watchPendingDraftQuoteWithdrawals()
              .listen((pending) {
                if (epoch != lifecycleEpoch) return;
                final added = pending.keys.toSet().difference(previous);
                previous = pending.keys.toSet();
                for (final id in added.map((key) => pending[key]!).toSet()) {
                  _scheduleDraftSync(id);
                }
              });
          if (!await syncDraftsSnapshot(recent: true)) {
            throw XmppMessageException();
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _messageCollectionSyncSnapshotBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _messageCollectionSyncSnapshotBootstrapOperationName,
        run: syncMessageCollectionsSnapshot,
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _messageCollectionSyncFlushPendingOperationName,
        priority: 2,
        startAfter: const [
          _messageCollectionSyncSnapshotBootstrapOperationName,
        ],
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: _messageCollectionSyncFlushPendingOperationName,
        run: () async {
          await _flushPendingMessageCollectionSync();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _mdsDisplayedSyncSnapshotBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _mdsDisplayedSyncSnapshotBootstrapOperationName,
        run: () async {
          if (_mdsDisplayedManager?.coversStream(_bootstrapOperationEpoch) !=
              true) {
            await syncMdsDisplayedSnapshot();
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _mamGlobalBootstrapOperationName,
        priority: 1,
        startAfter: const [_blocklistFetchOnLoginOperationName],
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: _mamGlobalBootstrapOperationName,
        run: () async {
          final runEpoch = _bootstrapOperationEpoch;
          final previous = _mamGlobalSyncOwner == null
              ? _mamGlobalSyncFuture
              : null;
          final account = myJid;
          if (account == null) throw XmppAbortedException();
          final historyStart = _archiveBlocklistReady().then((ready) {
            if (!ready || _bootstrapRunAborted(runEpoch)) return null;
            return _principalHistoryBoundary(account);
          });
          final sync = _catchUpPrincipalOnLogin(
            account,
            runEpoch,
            historyStart,
          );
          final handoff = Completer<MamGlobalSyncOutcome>();
          _activeMamBootstrapResult = handoff;
          unawaited(
            sync.then<void>(
              handoff.complete,
              onError: (Object error, StackTrace trace) {
                handoff.complete(MamGlobalSyncOutcome.failed);
              },
            ),
          );
          _joinScheduledMamCatchUp();
          if (previous != null) {
            await Future.any<MamGlobalSyncOutcome>([
              previous.onError<XmppException>(
                (_, _) => MamGlobalSyncOutcome.failed,
              ),
              sync,
            ]).timeout(_mamHandoffTimeout);
          }
          final outcome = await sync;
          if (_bootstrapRunAborted(runEpoch) ||
              outcome == MamGlobalSyncOutcome.skippedInFlight) {
            throw XmppAbortedException();
          }
          if (outcome == MamGlobalSyncOutcome.failed) {
            throw XmppMessageException();
          }
          if (outcome == MamGlobalSyncOutcome.completed &&
              await historyStart is Map &&
              await _dbOpReturning<XmppStateStore, bool>((store) {
                final current = store.read(
                  key: _principalHistoryCursorKey(account),
                );
                return current is Map &&
                    (current.containsKey('before') ||
                        current.containsKey('end'));
              }) &&
              !_bootstrapRunAborted(runEpoch)) {
            await _tryInitialPrincipalHistory(account);
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _pinSyncFlushOperationName,
        priority: 2,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: _pinSyncFlushOperationName,
        run: () async {
          await _flushPendingPinSync();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _receiptRetryBootstrapOperationKey,
        priority: 2,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName:
            'MessageService.flushPendingReceiptRetriesOnNegotiations',
        run: () async {
          await _flushPendingReceiptRetries();
        },
      ),
    );
    manager
      ..registerHandler<mox.StreamNegotiationsDoneEvent>((_) async {
        final epoch = _bootstrapOperationEpoch;
        fireAndForget(
          () => _roomRetractionRecovery.run(() => _retryRoomRetractions(epoch)),
          operationName: 'MessageService.retryRoomRetractions',
        );
      })
      ..registerHandler<RecipientFolderRulesUpdatedEvent>((event) async {
        if (await _applyRecipientFolderRulesSnapshot(event.snapshot)) {
          _scheduleMessageCollectionPublication();
        }
      })
      ..registerHandler<MessageCollectionSyncUpdatedEvent>((event) async {
        final payload = event.payload;
        switch (payload) {
          case MessageCollectionRecordSyncPayload():
            await _applyMessageCollectionDefinitionSyncUpdate(payload);
          case MessageCollectionSyncPayload():
            final epoch = lifecycleEpoch;
            await _messageCollectionHistoryQueue.run(() async {
              if (epoch == lifecycleEpoch) {
                await _importFolderReferences([payload]);
              }
            });
        }
      })
      ..registerHandler<DraftHistoryClearedEvent>((event) async {
        final epoch = lifecycleEpoch;
        await _draftSyncOperations.run(() async {
          if (myJid != event.account || epoch != lifecycleEpoch) return;
          final key = XmppStateStore.registerKey(
            'draft_history_cursors_v2:${event.account}',
          );
          await _dbOp<XmppStateStore>((ss) async {
            await ss.delete(key: key);
          });
        });
      })
      ..registerHandler<DraftItemUpdatedEvent>((event) async {
        final epoch = lifecycleEpoch;
        await _draftSyncOperations.run(() async {
          if (myJid != event.account || epoch != lifecycleEpoch) return;
          switch (event.item) {
            case final DraftReplicaSyncPayload replica:
              await _applyRemoteDraftReplica(replica);
              _draftsManager?.confirmRevision(replica);
            case final DraftSyncPayload legacy:
              await _applyLegacyDraftContent(legacy);
            case DraftQuoteWithdrawalSyncPayload():
              break;
          }
        });
      })
      ..registerHandler<MdsDisplayedUpdatedEvent>((event) async {
        await _applyMdsDisplayedPayload(event.payload);
      })
      ..registerHandler<MdsDisplayedRetractedEvent>((event) async {
        _pendingMdsDisplayedByPeer.remove(
          MessageTransport.xmpp.addressKey(event.chatId),
        );
      })
      ..registerHandler<InboundGroupchatMucStanzaIdEvent>((event) async {
        await _hydrateInboundGroupchatMucStanzaId(event);
      })
      ..registerHandler<mox.MessageEvent>((event) async {
        final mam = event.extensions.get<mox.MAMContextData>();
        final history = _manualHistoryQueries[mam?.queryId];
        final mamId = mam?.mamId;
        Future<LinkedXmppIngestionOutcome> process() async {
          event = legacyOmemoFailureEvent(event);
          final archiveEpoch = event.isFromMAM
              ? _bootstrapOperationEpoch
              : null;
          final accountJid = normalizedBareAddressValue(myJid);
          if (accountJid == null) {
            throw XmppAbortedException();
          }
          if (await _handleError(event, accountJid: accountJid)) {
            await _rejectCalendarSyncMamEvent(event);
            return LinkedXmppIngestionOutcome.protocolOnly;
          }
          if (_hasOversizedMessageHtml(event, _log)) {
            await _rejectCalendarSyncMamEvent(event);
            return LinkedXmppIngestionOutcome.skipped;
          }
          if (_hasInvalidArchiveOrigin(event, myJid)) {
            if (event.isCarbon) {
              _log.warning(_carbonOriginRejectedLog);
            }
            if (event.isFromMAM) {
              _log.warning(_mamOriginRejectedLog);
              await _rejectCalendarSyncMamEvent(event);
            }
            return LinkedXmppIngestionOutcome.protocolOnly;
          }
          if (_hasInvalidAxiImServerAnnouncementOrigin(event, myJid)) {
            _log.warning(_serverAnnouncementOriginRejectedLog);
            await _rejectCalendarSyncMamEvent(event);
            return LinkedXmppIngestionOutcome.skipped;
          }
          if (_handleMailPushHint(event)) {
            await _acknowledgeMessage(event);
            return LinkedXmppIngestionOutcome.protocolOnly;
          }
          final metadata = _extractFileMetadata(event);
          if (await _handleCalendarSync(event, metadata: metadata)) {
            return LinkedXmppIngestionOutcome.protocolOnly;
          }
          if (_hasOversizedMessageBody(event, _log)) {
            await _rejectCalendarSyncMamEvent(event);
            return LinkedXmppIngestionOutcome.skipped;
          }

          return _ingestInboundConversationMessage(
            event,
            accountJid: accountJid,
            delivery: history?.historical == true
                ? LinkedXmppMessageDelivery.historical
                : null,
            metadata: metadata,
            archiveEpoch: archiveEpoch,
          );
        }

        if (history == null || mamId == null || mamId.isEmpty) {
          await process();
        } else {
          history.entries.putIfAbsent(
            mamId,
            Completer<LinkedXmppIngestionOutcome?>.new,
          );
          LinkedXmppIngestionOutcome? outcome;
          try {
            outcome = await process();
          } finally {
            if (identical(history, _manualHistoryQueries[mam?.queryId])) {
              history.complete(mamId, outcome);
            }
          }
        }
      })
      ..registerHandler<MucArchiveSyncRequestedEvent>((event) async {
        final roomJid = event.roomJid.trim();
        if (roomJid.isEmpty) return;
        _scheduleArchiveSyncAfterJoin(
          chatId: roomJid,
          chatType: ChatType.groupChat,
        );
      })
      ..registerHandler<XmppTransportChatMarkerEvent>(_applyTransportChatMarker)
      ..registerHandler<mox.ChatMarkerEvent>((event) async {
        _log.info('Received chat marker');

        final peerJid = event.from.toBare().toString();
        if (sameNormalizedAddressValue(peerJid, myJid)) {
          return;
        }
        await _recordObservedPeerCapabilities(
          jid: peerJid,
          supportsMarkers: true,
        );
        final chatId = await _principalChatIdForPeer(peerJid);
        if (chatId == null) return;
        final isDisplayed = _chatMarkerCountsAsDisplayed(event.type);
        final isReceived = _chatMarkerCountsAsReceived(event.type);
        const bool isAcked = true;
        await _applyPeerOutboundMessageStatus(
          chatId: chatId,
          id: event.id,
          acked: isAcked,
          received: isReceived,
          displayed: isDisplayed,
          applyThrough: true,
        );
      })
      ..registerHandler<mox.DeliveryReceiptReceivedEvent>(
        _applyDeliveryReceipt,
      );
  }

  Future<void> _applyTransportChatMarker(
    XmppTransportChatMarkerEvent event,
  ) async {
    final accountJid = normalizedBareAddressValue(myJid);
    final fromBare = normalizedBareAddressValue(event.from.toString());
    if (accountJid == null ||
        fromBare == null ||
        !(event.isCarbon || event.isArchived) ||
        event.messageType == _messageTypeGroupchat) {
      return;
    }
    if (fromBare == accountJid) {
      await _applySelfDisplayedChatMarker(event, accountJid: accountJid);
      return;
    }
    final toBare = event.to.toBare().toString();
    if (toBare.isNotEmpty && !sameNormalizedAddressValue(toBare, accountJid)) {
      return;
    }
    final referenceId = event.id.trim();
    if (referenceId.isEmpty) return;

    await _recordObservedPeerCapabilities(jid: fromBare, supportsMarkers: true);
    final chatId = await _principalChatIdForPeer(fromBare);
    if (chatId == null) return;
    await _applyPeerOutboundMessageStatus(
      chatId: chatId,
      id: referenceId,
      acked: true,
      received: _chatMarkerCountsAsReceived(event.type),
      displayed: _chatMarkerCountsAsDisplayed(event.type),
      applyThrough: true,
    );
  }

  Future<void> _applyDeliveryReceipt(
    mox.DeliveryReceiptReceivedEvent event,
  ) async {
    final peerJid = event.from.toBare().toString();
    if (sameNormalizedAddressValue(peerJid, myJid)) {
      return;
    }
    await _recordObservedPeerCapabilities(jid: peerJid, supportsReceipts: true);
    final chatId = await _principalChatIdForPeer(peerJid);
    if (chatId == null) return;
    await _applyPeerOutboundMessageStatus(
      chatId: chatId,
      id: event.id,
      acked: true,
      received: true,
      displayed: false,
      applyThrough: false,
    );
  }

  Future<List<Chat>> _loadAllChatsPaged() async {
    final chats = <Chat>[];
    var start = 0;
    while (true) {
      final page = await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChats(start: start, end: start + _mamDiscoChatLimit),
      );
      if (page.isEmpty) break;
      chats.addAll(page);
      if (page.length < _mamDiscoChatLimit) break;
      start += page.length;
    }
    return List<Chat>.unmodifiable(chats);
  }

  Future<void> _catchUpChatFromArchive({
    required String jid,
    required DateTime? since,
    required bool isMuc,
  }) async {
    if (since == null) return;
    String? afterId;
    while (true) {
      final result = await fetchSinceFromArchive(
        jid: jid,
        since: since,
        pageSize: mamLoginBackfillMessageLimit,
        isMuc: isMuc,
        after: afterId,
      );
      final nextAfterId = result.lastId ?? afterId;
      if (result.complete || nextAfterId == null || nextAfterId == afterId) {
        break;
      }
      afterId = nextAfterId;
    }
  }

  Future<MamGlobalSyncOutcome> syncGlobalMamCatchUp({
    int pageSize = mamLoginBackfillMessageLimit,
  }) => _startGlobalMamCatchUp(pageSize: pageSize);

  Future<MamGlobalSyncOutcome> _startGlobalMamCatchUp({
    int pageSize = mamLoginBackfillMessageLimit,
    bool explicitRecovery = false,
  }) async {
    if (pageSize < 1) return MamGlobalSyncOutcome.failed;
    if (_mamGlobalSyncInFlight) {
      _log.info('Global MAM sync skipped: already in flight.');
      return MamGlobalSyncOutcome.skippedInFlight;
    }
    final operation = _performGlobalMamCatchUp(
      pageSize: pageSize,
      explicitRecovery: explicitRecovery,
    );
    _mamGlobalSyncFuture = operation;
    try {
      return await operation;
    } finally {
      if (identical(_mamGlobalSyncFuture, operation)) {
        _mamGlobalSyncFuture = null;
      }
    }
  }

  Future<MamGlobalSyncOutcome> _performGlobalMamCatchUp({
    required int pageSize,
    required bool explicitRecovery,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final syncOwner =
        _pendingManualMamOperation ?? XmppPubSubOperation.globalHistory();
    _pendingManualMamOperation = null;
    _mamGlobalSyncOwner = syncOwner;
    var started = false;
    var success = false;
    try {
      if (!await _archiveBlocklistReady()) return MamGlobalSyncOutcome.failed;

      await database;
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      _mamGlobalCalendarProcessingFailed = false;
      _mamGlobalArchiveReplayInterrupted = false;
      await _resolveMamSupportForAccount();
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (_mamSupportResolved && !_mamSupported) {
        _log.info('Global MAM sync skipped: unsupported by account.');
        return MamGlobalSyncOutcome.skippedUnsupported;
      }

      final deniedUntil = await _loadMamGlobalDeniedUntil();
      if (!explicitRecovery &&
          deniedUntil != null &&
          deniedUntil.isAfter(DateTime.timestamp())) {
        _log.info('Global MAM sync skipped: deniedUntil=$deniedUntil.');
        return MamGlobalSyncOutcome.skippedDenied;
      }

      String? after = await _loadMamGlobalLastId();
      final account = myJid;
      if (account == null) throw XmppAbortedException();
      final historyKey = _principalHistoryCursorKey(account);
      final recoveryKey = _mamScopedKey(_mamRecoveryKeyName);
      var recovering = await _dbOpReturning<XmppStateStore, bool>(
        (store) =>
            store.read(key: recoveryKey) == true ||
            switch (store.read(key: historyKey)) {
              {'recoverForward': true} => true,
              _ => false,
            },
      );
      final anchor = after != null
          ? null
          : recovering
          ? await _verifiedMamTimestamp()
          : await _loadMamGlobalLastSync();
      final forwardFromStartKey = _mamScopedKey(_mamForwardFromStartKeyName);
      final queryLatest =
          !recovering &&
          after == null &&
          anchor == null &&
          !await _dbOpReturning<XmppStateStore, bool>(
            (store) => store.read(key: forwardFromStartKey) == true,
          );
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (queryLatest) {
        final history = await _dbOpReturning<XmppStateStore, Object?>(
          (store) => store.read(key: historyKey),
        );
        if (history != true && !(history is String && history.isNotEmpty)) {
          return MamGlobalSyncOutcome.failed;
        }
        _throwIfMamGlobalSyncOwnerChanged(
          operationEpoch: operationEpoch,
          syncOwner: syncOwner,
        );
      }
      started = true;
      final privateCalendarHadCompleteCoverage =
          _readPersonalCalendarSyncState().hasCompleteCoverage;
      syncOwner.start(emitXmppOperation);
      DateTime? start = after == null ? anchor : null;
      String? before = queryLatest ? '' : null;
      _log.info(
        'Global MAM sync started: '
        'pageSize=$pageSize '
        'after=$after '
        'anchor=$anchor '
        'before=$before.',
      );

      final startedWithCarbons = _connection.carbonsEnabled == true;
      if (!startedWithCarbons) _mamCatchUpPendingCarbons = true;
      DateTime? latestMessageTime;
      var restarted = false;
      while (true) {
        final queryId = 'axi-mam-${uuid.v4()}';
        final receipt = recovering
            ? _PrincipalHistoryPage(null, historical: false)
            : null;
        if (receipt != null) _manualHistoryQueries[queryId] = receipt;
        late AccountMamPage result;
        try {
          result = await _fetchGlobalMamPage(
            queryId: queryId,
            after: after,
            before: before,
            start: start,
            pageSize: pageSize,
          );
          if (receipt != null) {
            if ((!result.complete && result.entries.isEmpty) ||
                (result.entries.isNotEmpty && result.rsm?.last == null)) {
              throw XmppMessageException();
            }
            await _confirmPrincipalPage(result, receipt);
          }
        } on _MamCursorExpired {
          if (after == null || restarted) rethrow;
          final expired = after;
          await _dbOpReturning<XmppStateStore, void>((store) async {
            _throwIfMamGlobalSyncOwnerChanged(
              operationEpoch: operationEpoch,
              syncOwner: syncOwner,
            );
            final current = store.read(key: historyKey);
            final updates = <RegisteredStateKey, Object?>{
              recoveryKey: true,
              _mamScopedKey(_mamGlobalLastIdKeyName): null,
            };
            if (current == expired ||
                (current is Map && current['before'] == expired)) {
              updates[historyKey] = {'expired': expired};
            }
            if (!await store.writeAll(data: updates)) {
              throw XmppMessageException();
            }
          });
          start = await _verifiedMamTimestamp();
          after = null;
          before = null;
          recovering = restarted = true;
          continue;
        } finally {
          if (receipt != null) _manualHistoryQueries.remove(queryId);
        }
        _throwIfMamGlobalSyncOwnerChanged(
          operationEpoch: operationEpoch,
          syncOwner: syncOwner,
        );
        for (final message in result.entries) {
          final stamp = message.timestamp;
          if (stamp != null &&
              (latestMessageTime == null || stamp.isAfter(latestMessageTime))) {
            latestMessageTime = stamp;
          }
        }
        final lastId = result.rsm?.last;
        final hasProgress = lastId != null && lastId != after;
        _log.fine(
          'Global MAM page fetched: '
          'lastId=$lastId '
          'complete=${result.complete} '
          'hasProgress=$hasProgress.',
        );
        if (hasProgress) {
          after = lastId;
          _throwIfMamGlobalSyncOwnerChanged(
            operationEpoch: operationEpoch,
            syncOwner: syncOwner,
          );
          await _storeMamGlobalLastId(
            lastId,
            syncOwner: syncOwner,
            operationEpoch: operationEpoch,
          );
          _throwIfMamGlobalSyncOwnerChanged(
            operationEpoch: operationEpoch,
            syncOwner: syncOwner,
          );
        } else if (before == '' &&
            (result.complete || !startedWithCarbons) &&
            result.entries.isEmpty &&
            result.rsm?.first == null &&
            lastId == null) {
          await _dbOp<XmppStateStore>((store) async {
            _throwIfMamGlobalSyncOwnerChanged(
              operationEpoch: operationEpoch,
              syncOwner: syncOwner,
            );
            if (!await store.write(key: forwardFromStartKey, value: true)) {
              throw XmppMessageException();
            }
          }, awaitDatabase: true);
        }
        if (result.complete || lastId == null) {
          break;
        }
        if (!hasProgress) {
          _log.fine(_mamGlobalNoProgressLog);
          throw XmppMessageException();
        }
        before = null;
        start = null;
      }

      if (recovering) {
        await _dbOpReturning<XmppStateStore, void>((store) async {
          _throwIfMamGlobalSyncOwnerChanged(
            operationEpoch: operationEpoch,
            syncOwner: syncOwner,
          );
          final updates = <RegisteredStateKey, Object?>{recoveryKey: null};
          final current = store.read(key: historyKey);
          if (current case {'expired': String()}) {
            updates[historyKey] = _recoveredHistoryBoundary(after, start);
          }
          if (after == null) {
            updates[_mamGlobalLastSyncKey] = null;
            updates[_mamScopedKey(_mamGlobalLastIdKeyName)] = null;
            updates[_mamScopedKey(_mamGlobalLastSyncKeyName)] = start
                ?.toIso8601String();
            updates[forwardFromStartKey] = start == null;
          }
          if (!await store.writeAll(data: updates)) {
            throw XmppMessageException();
          }
        });
      }
      final anchorTimestamp = latestMessageTime ?? DateTime.timestamp().toUtc();
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (latestMessageTime != null) {
        await _storeMamGlobalLastSync(
          latestMessageTime,
          syncOwner: syncOwner,
          operationEpoch: operationEpoch,
        );
      }
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      await _storeMamGlobalDeniedUntil(
        null,
        syncOwner: syncOwner,
        operationEpoch: operationEpoch,
      );
      _throwIfMamGlobalSyncOwnerChanged(
        operationEpoch: operationEpoch,
        syncOwner: syncOwner,
      );
      if (privateCalendarHadCompleteCoverage &&
          !_mamGlobalCalendarProcessingFailed) {
        await _writePersonalCalendarSyncStateForMamGlobal(
          _readPersonalCalendarSyncState().markCoverageComplete(
            completedAt: anchorTimestamp,
            calendarJid: bareAddress(myJid) ?? myJid,
            archiveJid: bareAddress(myJid) ?? myJid,
          ),
          syncOwner: syncOwner,
          operationEpoch: operationEpoch,
        );
        _throwIfMamGlobalSyncOwnerChanged(
          operationEpoch: operationEpoch,
          syncOwner: syncOwner,
        );
      }
      if (operationEpoch == lifecycleEpoch) {
        _mamGlobalSyncCompletedSinceConnect =
            !_mamGlobalCalendarProcessingFailed;
      }
      if (startedWithCarbons) _mamCatchUpPendingCarbons = false;
      success = true;
      _log.info(
        'Global MAM sync completed: '
        'anchorTimestamp=$anchorTimestamp '
        'calendarProcessingFailed=$_mamGlobalCalendarProcessingFailed '
        'completedSinceConnect=$_mamGlobalSyncCompletedSinceConnect.',
      );
      return MamGlobalSyncOutcome.completed;
    } on XmppAbortedException {
      _log.info(
        'Global MAM sync aborted: '
        'operationEpoch=$operationEpoch '
        'currentEpoch=$lifecycleEpoch '
        'ownerActive=${_ownsMamGlobalSync(syncOwner, operationEpoch)}.',
      );
      return MamGlobalSyncOutcome.failed;
    } on Exception catch (error, stackTrace) {
      _log.fine('Global MAM sync failed.', error, stackTrace);
      if (!_ownsMamGlobalSync(syncOwner, operationEpoch)) {
        return MamGlobalSyncOutcome.failed;
      }
      final backoff = DateTime.timestamp().add(_mamGlobalDeniedBackoff);
      await _storeMamGlobalDeniedUntil(
        backoff,
        syncOwner: syncOwner,
        operationEpoch: operationEpoch,
      );
      _log.info(
        'Global MAM sync failed: '
        'error=${error.runtimeType} '
        'deniedUntil=$backoff.',
      );
      return MamGlobalSyncOutcome.failed;
    } finally {
      if (identical(_mamGlobalSyncOwner, syncOwner)) {
        _mamGlobalSyncOwner = null;
      }
      if (started && lifecycleEpoch == operationEpoch) {
        syncOwner.finish(emitXmppOperation, success: success);
      }
    }
  }

  void _throwIfMamGlobalSyncOwnerChanged({
    int? operationEpoch,
    Object? syncOwner,
  }) {
    if (syncOwner == null && operationEpoch == null) {
      return;
    }
    if (!_ownsMamGlobalSync(syncOwner, operationEpoch)) {
      throw XmppAbortedException();
    }
  }

  bool _ownsMamGlobalSync(Object? syncOwner, int? operationEpoch) {
    if (syncOwner == null || operationEpoch == null) {
      return true;
    }
    return operationEpoch == lifecycleEpoch &&
        identical(_mamGlobalSyncOwner, syncOwner) &&
        !_mamGlobalArchiveReplayInterrupted;
  }

  final _manualHistoryQueries = <String, _PrincipalHistoryPage>{};

  final principalHistoryImports = HistoryImports();

  RegisteredStateKey _principalHistoryCursorKey(String accountJid) =>
      _mamScopedKey('mam_manual_before_${_hashMamScope(accountJid)}');

  Object _recoveredHistoryBoundary(String? head, DateTime? since) {
    if (head != null) return head;
    if (since != null) return {'end': since.toUtc().toIso8601String()};
    return true;
  }

  Future<Object?> _principalHistoryBoundary(String account) async {
    final epoch = _bootstrapOperationEpoch;
    final key = _principalHistoryCursorKey(account);
    final stored = await _dbOpReturning<XmppStateStore, Object?>(
      (store) => store.read(key: key),
    );
    if (stored != null) return stored;
    final head = await _loadMamGlobalLastId();
    final since = head == null ? await _loadMamGlobalLastSync() : null;
    return _dbOpReturning<XmppStateStore, Object?>((store) async {
      if (_bootstrapRunAborted(epoch) || myJid != account) {
        throw XmppAbortedException();
      }
      final saved = store.read(key: key);
      if (saved != null) return saved;
      final Object boundary;
      if (head != null) {
        boundary = {'before': head};
      } else if (since != null) {
        boundary = {
          'end': since
              .toUtc()
              .subtract(const Duration(microseconds: 1))
              .toIso8601String(),
        };
      } else if (store.read(key: _mamScopedKey(_mamForwardFromStartKeyName)) ==
          true) {
        boundary = true;
      } else {
        return null;
      }
      if (!await store.write(key: key, value: boundary)) {
        throw XmppMessageException();
      }
      return boundary;
    });
  }

  Future<MamGlobalSyncOutcome> _catchUpPrincipalOnLogin(
    String account,
    int epoch,
    Future<Object?> historyStart,
  ) async {
    final boundary = await historyStart;
    if (!await _archiveBlocklistReady()) return MamGlobalSyncOutcome.failed;
    if (boundary == null && await resolveMamSupport()) {
      if (_bootstrapRunAborted(epoch) || myJid != account) {
        throw XmppAbortedException();
      }
      await _tryInitialPrincipalHistory(account);
    }
    if (_bootstrapRunAborted(epoch) || myJid != account) {
      throw XmppAbortedException();
    }
    return _syncMamForNegotiatedStream(pageSize: mamLoginBackfillMessageLimit);
  }

  Future<void> _tryInitialPrincipalHistory(String account) async {
    if (principalHistoryImports.progress.any(
      (p) => p.source.address == account && p.stage == HistoryStage.failed,
    )) {
      return;
    }
    try {
      await importPrincipalHistory(account, HistoryImports.defaultLimit);
    } on HistoryImportUnavailable {
      _log.fine('Initial principal history import interrupted.');
    }
  }

  Future<void> importPrincipalHistory(String accountJid, int limit) {
    final epoch = _bootstrapOperationEpoch;
    return principalHistoryImports.import(
      source: HistorySource(MessageTransport.xmpp, accountJid),
      limit: limit,
      fetch: (size, saving) async {
        try {
          if (_bootstrapRunAborted(epoch) || accountJid != myJid) {
            throw XmppAbortedException();
          }
          final page = await importPrincipalHistoryPage(
            accountJid,
            size,
            onProgress: saving,
          );
          return HistoryPage(page.checked, page.added, page.complete);
        } on XmppException {
          throw const HistoryImportUnavailable();
        } on TimeoutException {
          throw const HistoryImportUnavailable();
        }
      },
    );
  }

  Future<MamPageResult> importPrincipalHistoryPage(
    String accountJid,
    int limit, {
    HistorySaveProgress? onProgress,
  }) async {
    if (accountJid != myJid || limit < 1 || limit > 200) {
      throw XmppMessageException();
    }
    final epoch = lifecycleEpoch;
    final streamEpoch = _bootstrapOperationEpoch;
    void check() {
      if (accountJid != myJid ||
          epoch != lifecycleEpoch ||
          _bootstrapRunAborted(streamEpoch)) {
        throw XmppAbortedException();
      }
    }

    if (!await _archiveBlocklistReady(retry: true).timeout(_mamQueryTimeout)) {
      throw XmppMessageException();
    }
    check();
    final key = _principalHistoryCursorKey(accountJid);
    var boundary = await _principalHistoryBoundary(accountJid);
    check();
    if (boundary case {'expired': final String expired}) {
      final queued = _pendingMamBootstrap;
      if (queued != null) {
        final result = await _untilMamDisconnect(() => queued);
        check();
        if (result != MamGlobalSyncOutcome.completed &&
            result != MamGlobalSyncOutcome.skippedDenied) {
          throw XmppMessageException();
        }
      }
      final headKey = _mamScopedKey(_mamGlobalLastIdKeyName);
      final recoveryKey = _mamScopedKey(_mamRecoveryKeyName);
      boundary = await _dbOpReturning<XmppStateStore, Object?>((store) async {
        check();
        final current = store.read(key: key);
        if (current is! Map || current['expired'] != expired) return current;
        final head = store.read(key: headKey);
        if (head is String &&
            head.isNotEmpty &&
            head != expired &&
            store.read(key: recoveryKey) != true &&
            current['recoverForward'] != true) {
          if (!await store.write(key: key, value: head)) {
            throw XmppMessageException();
          }
          return head;
        }
        if (!await store.writeAll(
          data: {recoveryKey: true, if (head == expired) headKey: null},
        )) {
          throw XmppMessageException();
        }
        return current;
      });
      if (boundary case {'expired': String()}) {
        final result =
            await (_activeGlobalMamSync ??
                _startGlobalMamCatchUp(explicitRecovery: true));
        check();
        if (result != MamGlobalSyncOutcome.completed) {
          throw XmppMessageException();
        }
        boundary = await _dbOpReturning<XmppStateStore, Object?>(
          (store) => store.read(key: key),
        );
      }
      check();
    }
    if (boundary == true) return const MamPageResult(complete: true);
    String before = '';
    DateTime? end;
    switch (boundary) {
      case null:
        break;
      case String cursor when cursor.isNotEmpty:
        before = cursor;
      case {'before': final String id} when id.isNotEmpty:
        before = id;
      case {'end': final String stamp}
          when DateTime.tryParse(stamp)?.isUtc == true:
        end = DateTime.parse(stamp);
      default:
        throw XmppMessageException();
    }
    final queryId = 'axi-history-${uuid.v4()}';
    final progress = _PrincipalHistoryPage(onProgress);
    _manualHistoryQueries[queryId] = progress;
    try {
      final result = await _fetchGlobalMamPage(
        before: before,
        end: end,
        pageSize: limit,
        queryId: queryId,
        showProgress: false,
      );
      check();
      if (!result.complete &&
          (result.rsm?.first == null ||
              result.rsm!.first!.isEmpty ||
              result.rsm!.first == before ||
              result.entries.isEmpty)) {
        throw XmppMessageException();
      }
      final page = await _confirmPrincipalPage(result, progress);
      check();
      await _dbOpReturning<XmppStateStore, void>((store) async {
        check();
        final headKey = _mamScopedKey(_mamGlobalLastIdKeyName);
        final timeKey = _mamScopedKey(_mamGlobalLastSyncKeyName);
        final emptyKey = _mamScopedKey(_mamForwardFromStartKeyName);
        final head = store.read(key: headKey);
        final updates = <RegisteredStateKey, Object?>{
          key: result.complete ? true : result.rsm!.first!,
        };
        if (boundary == null &&
            head == null &&
            store.read(key: timeKey) == null &&
            store.read(key: emptyKey) != true) {
          if (result.entries.isEmpty) {
            updates[emptyKey] = true;
          } else {
            final last = result.rsm?.last;
            if (last == null || last.isEmpty) throw XmppMessageException();
            updates[headKey] = last;
            final stamp = result.entries.last.timestamp;
            if (stamp != null) {
              updates[timeKey] = stamp.toIso8601String();
              updates[_mamScopedKey(_mamServerTimestampKeyName)] = stamp
                  .toIso8601String();
            }
          }
        }
        if (!await store.writeAll(data: updates)) throw XmppMessageException();
      });
      check();
      return page;
    } on _MamCursorExpired {
      if (before.isNotEmpty) {
        await _dbOpReturning<XmppStateStore, void>((store) async {
          check();
          final current = store.read(key: key);
          if (current == before ||
              (current is Map && current['before'] == before)) {
            if (!await store.write(key: key, value: {'expired': before})) {
              throw XmppMessageException();
            }
          }
        });
      }
      rethrow;
    } finally {
      _manualHistoryQueries.remove(queryId);
    }
  }

  Future<MamPageResult> _confirmPrincipalPage(
    AccountMamPage result,
    _PrincipalHistoryPage progress,
  ) async {
    progress.onProgress?.call(
      progress.checked,
      progress.added,
      page: (length: result.entries.length, complete: result.complete),
    );
    final outcomes = progress.entries;
    final waits = <Future<LinkedXmppIngestionOutcome?>>[];
    final isMucJid = _connection.getManager<LegacyOmemoManager>()?.isMucJid;
    for (final entry in result.entries) {
      final message = entry.message;
      if (message == null) {
        progress.complete(entry.id, LinkedXmppIngestionOutcome.skipped);
      } else if (outcomes.containsKey(entry.id) ||
          !MessageStanzaManager.consumesArchiveMessage(
            message,
            isMucJid: isMucJid,
          )) {
        waits.add(
          outcomes
              .putIfAbsent(entry.id, Completer<LinkedXmppIngestionOutcome?>.new)
              .future,
        );
      } else {
        progress.complete(entry.id, LinkedXmppIngestionOutcome.protocolOnly);
      }
    }
    final saved = await waitForMamIngestion(
      Future.wait(waits),
      checked: () => progress.checked,
      idleTimeout: _mamQueryTimeout,
      untilDisconnected: (writes) => _untilMamDisconnect(() => writes),
    );

    if (saved.contains(null)) throw XmppMessageException();
    return MamPageResult(
      complete: result.complete,
      checked: result.entries.length,
      added: saved
          .where((e) => e == LinkedXmppIngestionOutcome.insertedMessage)
          .length,
    );
  }

  Future<AccountMamPage> _fetchGlobalMamPage({
    required String queryId,
    bool showProgress = true,
    String? before,
    String? after,
    DateTime? start,
    DateTime? end,
    int pageSize = mamLoginBackfillMessageLimit,
  }) async {
    final connection = _connection;
    var success = false;
    if (showProgress) emitXmppOperation(_mamFetchStartEvent);
    try {
      final mamManager = connection.getManager<mox.MAMManager>();
      if (mamManager == null) {
        _log.warning('MAM manager unavailable; ensure it is registered.');
        throw XmppMessageException();
      }
      final options = mox.MAMQueryOptions(
        withJid: null,
        start: start,
        end: end,
        formType: mox.mamXmlns,
        forceForm: true,
        queryId: queryId,
      );
      final result = await _queryMamArchive(
        mamManager: mamManager,
        to: null,
        options: options,
        rsm: mox.ResultSetManagement(
          before: before,
          after: after,
          max: pageSize,
        ),
      );
      if (result == null) throw XmppMessageException();
      await _waitForCalendarSyncMamResults(queryId: queryId, result: result);
      success = true;
      return result;
    } finally {
      if (showProgress) {
        emitXmppOperation(
          success ? _mamFetchSuccessEvent : _mamFetchFailureEvent,
        );
      }
    }
  }

  @override
  List<mox.XmppManagerBase> get featureManagers => <mox.XmppManagerBase>[
    ...super.featureManagers,
    ...buildDirectMessageManagers(),
    AccountMamQueryGate(accountJid: () => myJid),
    MUCManager(),
  ];

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers {
    return <mox.XmppManagerBase>[
      ...super.pubSubFeatureManagers,
      DraftsPubSubManager(),
      MessageCollectionsPubSubManager(),
      RecipientFolderRulesPubSubManager(),
      MdsDisplayedPubSubManager(),
    ];
  }

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    '$draftsPubSubNode+notify',
    messageCollectionsNotifyFeature,
    RecipientFolderRulesPubSubManager.notifyFeature,
    mdsDisplayedNotifyFeature,
  ];

  mox.MessageEvent _buildOutgoingMessageEvent({
    required Message message,
    required String peerJid,
    Message? quotedMessage,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
    ChatType chatType = ChatType.chat,
  }) {
    final targetJid = mox.JID.fromString(peerJid);
    final isGroupChat = chatType == ChatType.groupChat;
    final quotedJid = quotedMessage == null
        ? null
        : _parseReplyQuotedJid(senderJid: quotedMessage.senderJid);
    final isPrivateMucMessage = isGroupChat && targetJid.resource.isNotEmpty;
    final toJid = isGroupChat && !isPrivateMucMessage
        ? targetJid.toBare()
        : targetJid;
    final type = isGroupChat && !isPrivateMucMessage ? 'groupchat' : 'chat';

    return message.toMox(
      replyId: message.storedReplyId,
      quotedBody: quotedMessage?.readableText,
      quotedJid: quotedJid,
      extraExtensions: extraExtensions,
      toJid: toJid,
      type: type,
    );
  }

  Future<bool> _sendOutboundMessageStanza({
    required _XmppChatSendContext context,
    required Message message,
    required _OutboundMessageKind kind,
    required int sessionEpoch,
    Message? quotedMessage,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
  }) async {
    final db = await database;
    final chat = await db.getChat(context.chatId);
    if (chat == null || await db.isMessageDeleted(message, chat: chat)) {
      throw XmppMessageException();
    }
    if (sessionEpoch != lifecycleEpoch) throw XmppAbortedException();
    if (chat.encryptionProtocol.isOmemo &&
        !message.encryptionProtocol.isOmemo) {
      throw XmppMessageException();
    }
    final stanza = _buildOutgoingMessageEvent(
      message: message,
      peerJid: context.peerJid,
      quotedMessage: quotedMessage,
      extraExtensions: extraExtensions,
      chatType: context.chat.type,
    );
    if (kDebugMode) {
      final to = stanza.to;
      final toHasResource = to.resource.trim().isNotEmpty;
      final toIsBare = to.toBare() == to;
      final stanzaType = stanza.type ?? 'chat';
      _log.fine(
        'Outbound ${kind.label} stanza: '
        'chatType=${context.chat.type.name} '
        'type=$stanzaType '
        'toBare=$toIsBare '
        'toHasResource=$toHasResource',
      );
    }
    _trackOutboundMessageSummary(
      stanza: stanza,
      accountJid: context.accountJid,
      chatType: context.chat.type,
      kind: kind,
      chatId: context.chatId,
    );
    try {
      return await context.connection.sendMessage(stanza);
    } on TimeoutException {
      throw XmppAbortedException();
    } on SocketException {
      throw XmppAbortedException();
    }
  }

  mox.JID? _parseReplyQuotedJid({required String senderJid}) {
    try {
      final parsed = mox.JID.fromString(senderJid);
      return parsed;
    } on Exception {
      return null;
    }
  }

  ({String? stanzaId, String? originId, String? mucStanzaId})
  _outboundReplyIds({required Message message, required ChatType chatType}) {
    if (chatType == ChatType.groupChat) {
      final mucStanzaId = message.trimmedMucStanzaId;
      if (mucStanzaId == null) {
        throw XmppMessageException();
      }
      return (stanzaId: null, originId: null, mucStanzaId: mucStanzaId);
    }
    final originId = message.trimmedOriginId;
    if (originId != null) {
      return (stanzaId: null, originId: originId, mucStanzaId: null);
    }
    final stanzaId = message.trimmedStanzaId;
    if (stanzaId == null) {
      throw XmppMessageException();
    }
    return (stanzaId: stanzaId, originId: null, mucStanzaId: null);
  }

  String? _outboundAttachmentGroupReplyId({
    required String? groupQuotedStanzaId,
    required String? transportGroupId,
    required Message? quotedMessage,
  }) {
    final explicitReference = _normalizedOutboundQuotedStanzaId(
      groupQuotedStanzaId,
    );
    if (explicitReference != null) {
      return explicitReference;
    }
    if (transportGroupId == null || quotedMessage == null) {
      return null;
    }
    return quotedMessage.storedReplyId;
  }

  Future<Message> _resolveInboundReplyIds(
    Message message, {
    required ChatType chatType,
  }) async {
    final referenceId = message.storedReplyId?.trim();
    if (referenceId == null ||
        referenceId.isEmpty ||
        isLegacyWireMessageReferenceValue(referenceId)) {
      return message;
    }
    if (chatType == ChatType.groupChat) {
      return message.copyWith(
        replyStanzaId: null,
        replyOriginId: null,
        replyMucStanzaId: referenceId,
      );
    }
    final target = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByProtocolReferenceId(
        referenceId,
        chatId: message.chatId,
      ),
    );
    if (target?.trimmedOriginId == referenceId) {
      return message.copyWith(
        replyStanzaId: null,
        replyOriginId: referenceId,
        replyMucStanzaId: null,
      );
    }
    if (target?.trimmedStanzaId == referenceId) {
      return message.copyWith(
        replyStanzaId: referenceId,
        replyOriginId: null,
        replyMucStanzaId: null,
      );
    }
    if (target?.trimmedMucStanzaId == referenceId) {
      return message.copyWith(
        replyStanzaId: null,
        replyOriginId: null,
        replyMucStanzaId: referenceId,
      );
    }
    return message.copyWith(
      replyStanzaId: referenceId,
      replyOriginId: null,
      replyMucStanzaId: null,
    );
  }

  Future<Message?> _messageByDirectionalReference({
    required XmppDatabase db,
    required String chatId,
    required String referenceId,
    required String? preferredSenderJid,
    bool allowUniqueFallback = true,
  }) async {
    final candidates = await db.getMessagesByProtocolReferenceIds(<String>[
      referenceId,
    ], chatId: chatId);
    final normalizedPreferredSenderJid = normalizedBareAddressValue(
      preferredSenderJid,
    );
    if (normalizedPreferredSenderJid != null) {
      Message? preferred;
      for (final candidate in candidates) {
        if (sameBareAddress(
          candidate.senderJid,
          normalizedPreferredSenderJid,
        )) {
          if (preferred != null) {
            return null;
          }
          preferred = candidate;
        }
      }
      if (preferred != null) {
        return preferred;
      }
    }
    return allowUniqueFallback && candidates.length == 1
        ? candidates.single
        : null;
  }

  Future<String?> _resolveOutboundPinMessageId({
    required String chatId,
    required String messageId,
    required bool isGroupChat,
  }) async {
    final trimmedMessageId = messageId.trim();
    if (trimmedMessageId.isEmpty) {
      return null;
    }
    if (!isGroupChat) {
      return trimmedMessageId;
    }
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) =>
          db.getMessageByProtocolReferenceId(trimmedMessageId, chatId: chatId),
    );
    if (message == null) {
      return null;
    }
    return message.pinId(isGroupChat: true);
  }

  Future<void> _sendReactionUpdate({
    required Message message,
    required List<String> emojis,
    required List<String> previousEmojis,
    required ChatType chatType,
    required _XmppChatSendContext context,
  }) async {
    final sender = context.accountJid;
    final fromJid = mox.JID.fromString(sender);
    final connection = context.connection;
    final isGroupChat = chatType == ChatType.groupChat;
    if (isGroupChat) {
      await _prepareOutboundChatSend(
        chatId: message.chatId,
        chatType: chatType,
      );
    }
    final reactionTarget = message.reactionId(isGroupChat: isGroupChat);
    if (reactionTarget == null || reactionTarget.isEmpty) {
      return;
    }
    final stanzaId = connection.generateId();
    _log.fine(
      'Sending reaction stanza=$stanzaId chat=${message.chatId} '
      'groupchat=$isGroupChat',
    );
    final reactionExtensions = <mox.StanzaHandlerExtension>[
      ?await _chatActionEncryption(context),
      mox.MessageIdData(stanzaId),
      if (!message.noStore)
        const mox.MessageProcessingHintData([mox.MessageProcessingHint.store]),
      mox.MessageReactionsData(reactionTarget, emojis),
    ];
    final reactionEvent = mox.MessageEvent(
      fromJid,
      mox.JID.fromString(context.peerJid),
      false,
      mox.TypedMap<mox.StanzaHandlerExtension>.fromList(reactionExtensions),
      id: stanzaId,
      type: isGroupChat ? _messageTypeGroupchat : 'chat',
    );
    _trackOutboundReactionMutation(
      stanzaId: stanzaId,
      chatId: message.chatId,
      messageId: message.stanzaID,
      senderJid: sender,
      previousEmojis: previousEmojis,
    );
    try {
      final sent = await connection.sendMessage(reactionEvent);
      if (!sent) {
        throw XmppMessageException();
      }
    } catch (error, stackTrace) {
      if (isGroupChat) {
        await _eventManager.executeHandlers(
          OutboundGroupchatStanzaRejectedEvent(stanzaId: stanzaId),
        );
      }
      _takeOutboundReactionMutation(stanzaId);
      _log.warning(
        'Failed to send reaction for ${message.stanzaID}',
        error,
        stackTrace,
      );
      rethrow;
    }
    await _dbOp<XmppDatabase>(
      (db) => db.replaceReactions(
        messageId: message.stanzaID,
        senderJid: sender,
        emojis: emojis,
        updatedAt: DateTime.timestamp().toUtc(),
        identityVerified: true,
        chatId: message.chatId,
      ),
    );
  }

  String _resolveOutboundMessageType(String? messageType) {
    final trimmed = messageType?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _outboundSummaryUnknownType;
    }
    return trimmed;
  }

  void _trackOutboundMessageSummary({
    required mox.MessageEvent stanza,
    required String accountJid,
    required ChatType chatType,
    required _OutboundMessageKind kind,
    required String chatId,
  }) {
    final String? stanzaId = stanza.id;
    if (stanzaId == null || stanzaId.isEmpty) {
      return;
    }

    final String messageType = _resolveOutboundMessageType(stanza.type);
    final mox.TypedMap<mox.StanzaHandlerExtension> extensions =
        stanza.extensions;
    final bool hasBody =
        extensions.get<mox.MessageBodyData>()?.body?.isNotEmpty ?? false;
    final bool hasHtml =
        extensions.get<XhtmlImData>()?.xhtmlBody.isNotEmpty ?? false;
    final List<_OutboundMessageFlag> flags = <_OutboundMessageFlag>[
      if (extensions.get<mox.ChatState>() != null)
        _OutboundMessageFlag.chatState,
      if (extensions.get<mox.MarkableData>() != null)
        _OutboundMessageFlag.markable,
      if (extensions.get<mox.MessageDeliveryReceiptData>() != null)
        _OutboundMessageFlag.receipt,
      if (extensions.get<mox.ChatMarkerData>() != null)
        _OutboundMessageFlag.marker,
      if (extensions.get<mox.MessageProcessingHintData>() != null)
        _OutboundMessageFlag.processingHints,
      if (extensions.get<mox.ReplyData>() != null) _OutboundMessageFlag.reply,
      if (extensions.get<mox.MessageRetractionData>() != null)
        _OutboundMessageFlag.retraction,
      if (extensions.get<mox.LastMessageCorrectionData>() != null)
        _OutboundMessageFlag.correction,
      if (extensions.get<LegacyOmemoEncryptionData>() != null ||
          extensions.get<mox.OmemoData>() != null)
        _OutboundMessageFlag.omemo,
      if (extensions.get<mox.OOBData>() != null) _OutboundMessageFlag.oob,
      if (extensions.get<mox.StatelessFileSharingData>() != null)
        _OutboundMessageFlag.sfs,
      if (extensions.get<mox.FileUploadNotificationData>() != null)
        _OutboundMessageFlag.uploadNotification,
      if (extensions.get<XhtmlImData>() != null) _OutboundMessageFlag.xhtml,
      if (extensions.get<PinMessageMutationData>() != null)
        _OutboundMessageFlag.pinMutation,
    ];
    final String normalizedChatId = chatId.trim();
    final _OutboundMessageSummary summary = _OutboundMessageSummary(
      accountJid: accountJid,
      kind: kind,
      chatType: chatType,
      messageType: messageType,
      hasBody: hasBody,
      hasHtml: hasHtml,
      flags: flags,
      chatId: normalizedChatId,
    );
    _outboundMessageSummaries[stanzaId] = summary;
    _trimOutboundMessageSummaries();
  }

  void _trackOutboundPinMutation({
    required String stanzaId,
    required String chatId,
    required String messageStanzaId,
    required bool pinned,
    required PinMessageMutationScope scope,
  }) {
    final trimmedStanzaId = stanzaId.trim();
    final normalizedChat = _normalizedChatId(chatId);
    final trimmedMessageId = messageStanzaId.trim();
    if (trimmedStanzaId.isEmpty ||
        normalizedChat == null ||
        trimmedMessageId.isEmpty) {
      return;
    }
    _outboundPinMutationsByStanzaId[trimmedStanzaId] = _OutboundPinMutation(
      chatId: normalizedChat,
      messageStanzaId: trimmedMessageId,
      pinned: pinned,
      scope: scope,
    );
  }

  _OutboundPinMutation? _takeOutboundPinMutation(String? stanzaId) {
    final trimmedStanzaId = stanzaId?.trim();
    if (trimmedStanzaId == null || trimmedStanzaId.isEmpty) {
      return null;
    }
    return _outboundPinMutationsByStanzaId.remove(trimmedStanzaId);
  }

  void _trackOutboundReactionMutation({
    required String stanzaId,
    required String chatId,
    required String messageId,
    required String senderJid,
    required List<String> previousEmojis,
  }) {
    final trimmedStanzaId = stanzaId.trim();
    final normalizedChat = _normalizedChatId(chatId);
    final trimmedMessageId = messageId.trim();
    final normalizedSender = senderJid.trim();
    if (trimmedStanzaId.isEmpty ||
        normalizedChat == null ||
        trimmedMessageId.isEmpty ||
        normalizedSender.isEmpty) {
      return;
    }
    _outboundReactionMutationsByStanzaId[trimmedStanzaId] =
        _OutboundReactionMutation(
          chatId: normalizedChat,
          messageId: trimmedMessageId,
          senderJid: normalizedSender,
          previousEmojis: List<String>.unmodifiable(previousEmojis),
        );
    if (_outboundReactionMutationsByStanzaId.length > _outboundSummaryLimit) {
      _outboundReactionMutationsByStanzaId.remove(
        _outboundReactionMutationsByStanzaId.keys.first,
      );
    }
  }

  _OutboundReactionMutation? _takeOutboundReactionMutation(String? stanzaId) {
    final trimmedStanzaId = stanzaId?.trim();
    if (trimmedStanzaId == null || trimmedStanzaId.isEmpty) {
      return null;
    }
    return _outboundReactionMutationsByStanzaId.remove(trimmedStanzaId);
  }

  void _dropOutboundPinMutationByAction({
    required String chatId,
    required String messageStanzaId,
    required bool pinned,
    PinMessageMutationScope? scope,
  }) {
    final normalizedChat = _normalizedChatId(chatId);
    final trimmedMessageId = messageStanzaId.trim();
    if (normalizedChat == null || trimmedMessageId.isEmpty) {
      return;
    }
    _outboundPinMutationsByStanzaId.removeWhere(
      (_, mutation) =>
          mutation.chatId == normalizedChat &&
          mutation.messageStanzaId == trimmedMessageId &&
          mutation.pinned == pinned &&
          (scope == null || mutation.scope == scope),
    );
  }

  bool _hasOutboundPinMutationInFlight({
    required String chatId,
    required String messageStanzaId,
    required bool pinned,
    PinMessageMutationScope? scope,
  }) {
    final normalizedChat = _normalizedChatId(chatId);
    final trimmedMessageId = messageStanzaId.trim();
    if (normalizedChat == null || trimmedMessageId.isEmpty) {
      return false;
    }
    for (final mutation in _outboundPinMutationsByStanzaId.values) {
      if (mutation.chatId == normalizedChat &&
          mutation.messageStanzaId == trimmedMessageId &&
          mutation.pinned == pinned &&
          (scope == null || mutation.scope == scope)) {
        return true;
      }
    }
    return false;
  }

  void _trimOutboundMessageSummaries() {
    if (_outboundMessageSummaries.length <= _outboundSummaryLimit) {
      return;
    }
    final String oldestKey = _outboundMessageSummaries.keys.first;
    _outboundMessageSummaries.remove(oldestKey);
  }

  EncryptionProtocol _resolveOutboundEncryptionProtocol(
    EncryptionProtocol protocol,
  ) {
    if (protocol != EncryptionProtocol.omemo) return protocol;
    if (this is OmemoService) return protocol;
    throw XmppMessageException();
  }

  String? _outboundOmemoFingerprint(
    EncryptionProtocol protocol, {
    required LegacyOmemoManager? manager,
  }) {
    if (protocol != EncryptionProtocol.omemo) {
      return null;
    }
    if (this is! OmemoService) {
      throw XmppMessageException();
    }
    if (manager == null || !manager.isInitialized) {
      throw XmppMessageException();
    }
    return manager.engine.ownFingerprint;
  }

  Future<_XmppChatSendContext> _resolveXmppChatSendContext(
    String chatId,
  ) async {
    final chat = await _requireWritableXmppChat(chatId);
    final accountJid = _validatedNormalizedBareJid(chat.accountJid);
    final peerJid = _validatedNormalizedBareJid(chat.peerJid);
    if (accountJid == null ||
        peerJid == null ||
        chat.accountJid != accountJid ||
        chat.peerJid != peerJid) {
      throw XmppMessageException();
    }
    final principalJid = _validatedNormalizedBareJid(myJid);
    if (principalJid == null) {
      throw XmppMessageException();
    }
    if (chat.type == ChatType.groupChat && accountJid != principalJid) {
      throw XmppMessageException();
    }
    final connection = _connectionForAccount(accountJid);
    if (connection == null) {
      throw XmppMessageException();
    }
    return _XmppChatSendContext(chat: chat, connection: connection);
  }

  Future<LegacyOmemoEncryptionData?> _chatActionEncryption(
    _XmppChatSendContext context,
  ) async {
    final epoch = lifecycleEpoch;
    final chat = await _requireWritableXmppChat(context.chatId);
    if (lifecycleEpoch != epoch) throw XmppAbortedException();
    if (chat.accountJid != context.accountJid ||
        chat.peerJid != context.peerJid ||
        !identical(
          _connectionForAccount(context.accountJid),
          context.connection,
        )) {
      throw XmppMessageException();
    }
    if (!chat.encryptionProtocol.isOmemo) return null;
    return const LegacyOmemoEncryptionData(protectAction: true);
  }

  @override
  XmppConnection? _connectionForAccount(String accountJid) {
    final normalizedAccountJid = _validatedNormalizedBareJid(accountJid);
    final principalJid = _validatedNormalizedBareJid(myJid);
    if (normalizedAccountJid == null || principalJid == null) {
      return null;
    }
    final connection = normalizedAccountJid == principalJid
        ? _connection
        : _linkedXmppConnectionProvider?.connectionForAccount(
            normalizedAccountJid,
          );
    return connection != null &&
            _connectionBelongsToAccount(connection, normalizedAccountJid)
        ? connection
        : null;
  }

  bool _connectionBelongsToAccount(
    XmppConnection connection,
    String accountJid,
  ) {
    if (!connection.hasConnectionSettings) return false;
    return sameBareAddress(
      connection.connectionSettings.jid.toString(),
      accountJid,
    );
  }

  String _localMessageText(String text, String? normalizedHtml) {
    if (text.isNotEmpty) return text;
    if (normalizedHtml == null) return '';
    return HtmlContentCodec.toPlainText(normalizedHtml);
  }

  String _outboundMessageText(String text, String? normalizedHtml) {
    if (text.isNotEmpty) return text;
    if (normalizedHtml == null) return '';
    if (!isMessageHtmlWithinLimit(normalizedHtml)) {
      throw XmppMessageException();
    }
    final converted = HtmlContentCodec.toCompletePlainText(normalizedHtml);
    if (converted == null) throw XmppMessageException();
    return converted;
  }

  Future<void> storeLocalMessage({
    required String chatId,
    required String text,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    Message? quotedMessage,
    String? quotedStanzaId,
    PseudoMessageType? pseudoMessageType,
    Map<String, dynamic>? pseudoMessageData,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final context = await _resolveXmppChatSendContext(chatId);
    final accountJid = context.accountJid;
    final resolvedChatType = context.chat.type;
    final encryptionProtocol = _resolveOutboundEncryptionProtocol(
      context.chat.encryptionProtocol,
    );
    final senderIdentity = _outboundMessageIdentityForChat(
      chatId: context.chatId,
      accountJid: accountJid,
      chatType: resolvedChatType,
    );
    final normalizedHtml = HtmlContentCodec.normalizeHtml(htmlBody);
    final messageText = _localMessageText(text, normalizedHtml);
    final resolvedForwardedFrom = forwardedFromJid?.trim();
    final resolvedOriginalSender = forwardedOriginalSenderLabel?.trim();
    final resolvedPseudoData = forwarded
        ? <String, dynamic>{
            ...(pseudoMessageData ?? const <String, dynamic>{}),
            'forwarded': true,
            if (resolvedForwardedFrom != null &&
                resolvedForwardedFrom.isNotEmpty)
              'forwardedFromJid': resolvedForwardedFrom,
            if (resolvedOriginalSender != null &&
                resolvedOriginalSender.isNotEmpty)
              'forwardedOriginalSenderLabel': resolvedOriginalSender,
          }
        : pseudoMessageData;
    final timestamp = demoOfflineMode
        ? await _resolveDemoTimestampForChat(context.chatId, demoNow())
        : DateTime.timestamp();
    final ({String? stanzaId, String? originId, String? mucStanzaId})
    resolvedReplyIds = quotedMessage == null
        ? (
            stanzaId: _normalizedOutboundQuotedStanzaId(quotedStanzaId),
            originId: null,
            mucStanzaId: null,
          )
        : _outboundReplyIds(message: quotedMessage, chatType: resolvedChatType);
    final omemoFingerprint = _outboundOmemoFingerprint(
      encryptionProtocol,
      manager: context.connection.getManager<LegacyOmemoManager>(),
    );
    final stanzaId = context.connection.generateId();
    final content = ChatSubjectCodec.splitDisplayBody(
      body: messageText,
      subject: subject,
    );
    var message = Message(
      stanzaID: stanzaId,
      senderJid: senderIdentity.senderJid,
      senderRealJid: senderIdentity.senderRealJid,
      chatId: context.chatId,
      occupantID: senderIdentity.occupantId,
      body: content.body,
      subject: content.subject,
      htmlBody: normalizedHtml,
      encryptionProtocol: encryptionProtocol,
      omemoFingerprint: omemoFingerprint,
      noStore: false,
      replyStanzaId: resolvedReplyIds.stanzaId,
      replyOriginId: resolvedReplyIds.originId,
      replyMucStanzaId: resolvedReplyIds.mucStanzaId,
      timestamp: timestamp,
      acked: true,
      received: true,
      displayed: true,
      pseudoMessageType: pseudoMessageType,
      pseudoMessageData: resolvedPseudoData,
    );
    _log.info(
      'Storing local message ${message.stanzaID} '
      '(length=${messageText.length} chars)',
    );
    if (pseudoMessageType == null) {
      final metadata = _linkMediaFileMetadata(message.body);
      if (metadata != null) {
        await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(metadata));
        message = message.copyWith(fileMetadataID: metadata.id);
      }
    }
    await _storeMessage(message);
    onLocalMessageStored?.call(message.stanzaID);
    if (pseudoMessageType == null && message.fileMetadataID == null) {
      _scheduleStoredLinkMediaResolution(
        messageId: message.stanzaID,
        chatId: message.chatId,
        body: message.body,
        rateLimit: false,
      );
    }
  }

  bool _draftPartWasSubmitted(Message? stored, String accountJid) {
    if (stored == null) return false;
    if (stored.senderJid != accountJid) throw XmppMessageException();
    return (stored.error.isNone && stored.draftPartSubmitted) ||
        stored.acked ||
        stored.received ||
        stored.displayed ||
        stored.manualSendAgainStanzaID != null ||
        stored.retracted;
  }

  Future<void> _markDraftPartSubmitted(
    XmppDatabase db,
    String id,
    String chatId,
    MessageError? previousError,
  ) async {
    try {
      await db.markDraftPartSubmitted(
        id,
        chatId: chatId,
        previousError: previousError,
      );
    } on Exception catch (error, stackTrace) {
      if (error is! SqliteException && error is! DriftRemoteException) rethrow;
      _log.warning(
        'Could not record submitted draft part $id',
        error,
        stackTrace,
      );
    }
  }

  Future<void> sendMessage({
    required String chatId,
    required String text,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    Message? quotedMessage,
    String? quotedStanzaId,
    bool? storeLocally,
    bool noStore = false,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    String? storedMessageId;
    try {
      await submitMessage(
        chatId: chatId,
        text: text,
        subject: subject,
        htmlBody: htmlBody,
        forwarded: forwarded,
        forwardedFromJid: forwardedFromJid,
        forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
        quotedMessage: quotedMessage,
        quotedStanzaId: quotedStanzaId,
        storeLocally: storeLocally,
        noStore: noStore,
        extraExtensions: extraExtensions,
        onLocalMessageStored: (messageId) {
          storedMessageId = messageId;
          onLocalMessageStored?.call(messageId);
        },
      );
    } on XmppAbortedException {
      rethrow;
    } on XmppException {
      if (!await _hasStoredSendFailure(chatId, storedMessageId)) rethrow;
    }
  }

  Future<bool> _hasStoredSendFailure(String chatId, String? messageId) async {
    if (messageId == null) return false;
    final message = await loadMessageByStanzaId(messageId, chatId: chatId);
    return message != null && message.error.isNotNone;
  }

  Future<Chat> _requireWritableXmppChat(String chatId) async {
    if (isInternalArchiveStorageJid(chatId)) {
      throw XmppMessageException();
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(chatId),
    );
    if (chat == null ||
        chat.archived ||
        chat.isDetachedArchive ||
        !chat.defaultTransport.isXmpp ||
        chat.type == ChatType.note ||
        _validatedNormalizedBareJid(chat.accountJid) == null ||
        _validatedNormalizedBareJid(chat.peerJid) == null) {
      throw XmppMessageException();
    }
    return chat;
  }

  Future<void> submitMessage({
    required String chatId,
    required String text,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    Message? quotedMessage,
    String? quotedStanzaId,
    bool? storeLocally,
    bool noStore = false,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final context = await _resolveXmppChatSendContext(chatId);
    await _sendOutboundMessageWithContext(
      context: context,
      stanzaId: context.connection.generateId(),
      text: text,
      subject: subject,
      htmlBody: htmlBody,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
      quotedMessage: quotedMessage,
      quotedStanzaId: quotedStanzaId,
      storeLocally: storeLocally,
      noStore: noStore,
      extraExtensions: extraExtensions,
      onLocalMessageStored: onLocalMessageStored,
    );
  }

  Future<void> _sendOutboundMessageWithContext({
    required _XmppChatSendContext context,
    required String text,
    String? retryOfStanzaId,
    required String stanzaId,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    Message? quotedMessage,
    String? quotedStanzaId,
    bool? storeLocally,
    bool noStore = false,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final normalizedHtml = HtmlContentCodec.normalizeHtml(htmlBody);
    final messageText = _outboundMessageText(text, normalizedHtml);
    if (!isXmppMessageContentWithinLimits(
      subject: subject,
      text: messageText,
      htmlBody: htmlBody,
      quotedBody: quotedMessage?.readableText,
    )) {
      throw XmppMessageException();
    }
    final accountJid = context.accountJid;
    final connection = context.connection;
    final chatId = context.chatId;
    final resolvedEncryptionProtocol = _resolveOutboundEncryptionProtocol(
      context.chat.encryptionProtocol,
    );
    final offlineDemo = demoOfflineMode;
    final resolvedChatType = context.chat.type;
    final senderIdentity = _outboundMessageIdentityForChat(
      chatId: chatId,
      accountJid: accountJid,
      chatType: resolvedChatType,
    );
    final shouldStore = storeLocally ?? true;
    final String? resolvedForwardedFrom = forwardedFromJid?.trim();
    final String? resolvedOriginalSender = forwardedOriginalSenderLabel?.trim();
    final Map<String, dynamic>? resolvedPseudoData = forwarded
        ? <String, dynamic>{
            'forwarded': true,
            if (resolvedForwardedFrom != null &&
                resolvedForwardedFrom.isNotEmpty)
              'forwardedFromJid': resolvedForwardedFrom,
            if (resolvedOriginalSender != null &&
                resolvedOriginalSender.isNotEmpty)
              'forwardedOriginalSenderLabel': resolvedOriginalSender,
          }
        : null;
    final DateTime timestamp = offlineDemo
        ? await _resolveDemoTimestampForChat(chatId, demoNow())
        : DateTime.timestamp();
    final ({String? stanzaId, String? originId, String? mucStanzaId})
    resolvedReplyIds = quotedMessage == null
        ? (
            stanzaId: _normalizedOutboundQuotedStanzaId(quotedStanzaId),
            originId: null,
            mucStanzaId: null,
          )
        : _outboundReplyIds(message: quotedMessage, chatType: resolvedChatType);
    final omemoFingerprint = _outboundOmemoFingerprint(
      resolvedEncryptionProtocol,
      manager: connection.getManager<LegacyOmemoManager>(),
    );
    final content = ChatSubjectCodec.splitDisplayBody(
      body: messageText,
      subject: subject,
    );
    var message = Message(
      stanzaID: stanzaId,
      senderJid: senderIdentity.senderJid,
      senderRealJid: senderIdentity.senderRealJid,
      chatId: chatId,
      occupantID: senderIdentity.occupantId,
      body: content.body,
      subject: content.subject,
      htmlBody: normalizedHtml,
      encryptionProtocol: resolvedEncryptionProtocol,
      omemoFingerprint: omemoFingerprint,
      noStore:
          noStore ||
          extraExtensions.whereType<mox.MessageProcessingHintData>().any(
            (extension) =>
                extension.hints.contains(mox.MessageProcessingHint.noStore),
          ),
      replyStanzaId: resolvedReplyIds.stanzaId,
      replyOriginId: resolvedReplyIds.originId,
      replyMucStanzaId: resolvedReplyIds.mucStanzaId,
      timestamp: timestamp,
      pseudoMessageType: null,
      pseudoMessageData: resolvedPseudoData,
    );
    _log.info(
      'Sending message ${message.stanzaID} (length=${messageText.length} chars)',
    );
    if (shouldStore) {
      final metadata = _linkMediaFileMetadata(message.body);
      if (metadata != null) {
        await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(metadata));
        message = message.copyWith(fileMetadataID: metadata.id);
      }
    }
    if (shouldStore) {
      await _storeMessage(message, retryOfStanzaId: retryOfStanzaId);
      onLocalMessageStored?.call(message.stanzaID);
      if (message.fileMetadataID == null) {
        _scheduleStoredLinkMediaResolution(
          messageId: message.stanzaID,
          chatId: message.chatId,
          body: message.body,
          rateLimit: false,
        );
      }
    }
    if (resolvedEncryptionProtocol == EncryptionProtocol.omemo &&
        resolvedChatType == ChatType.chat) {
      final decision = await _omemoDecision(
        peerJid: context.peerJid,
        manager: connection.getManager<LegacyOmemoManager>(),
      );
      if (!decision.isAllowed) {
        final messageError = _messageErrorForOmemoDecision(decision);
        if (shouldStore) {
          await _handleMessageSendFailure(
            message.stanzaID,
            error: messageError,
            chatId: message.chatId,
          );
        }
        throw XmppMessageException(messageError);
      }
    }

    final onSubmitted = extraExtensions
        .whereType<_OrderedOmemoSend>()
        .firstOrNull
        ?.onSubmitted;
    if (offlineDemo) {
      if (this is DemoScriptService) {
        (this as DemoScriptService)
          .._scheduleDemoAck(message.stanzaID, chatId: message.chatId)
          .._handleDemoOutboundTextMessage(
            message: message,
            pseudoMessageType: null,
          );
      }
      if (onSubmitted != null) await onSubmitted();
      return;
    }
    try {
      await _prepareOutboundChatSend(
        chatId: chatId,
        chatType: resolvedChatType,
      );
      message = await _refreshPendingOutboundMessageIdentityForChat(
        message: message,
        accountJid: accountJid,
        chatType: resolvedChatType,
        updateStoredMessage: shouldStore,
      );
    } catch (error, stackTrace) {
      _log.warning(
        'Failed to prepare outbound send for ${message.stanzaID}',
        error,
        stackTrace,
      );
      if (shouldStore) {
        await _handleMessageSendFailure(
          message.stanzaID,
          chatId: message.chatId,
        );
      }
      throw XmppMessageException();
    }
    try {
      final sent = await _sendOutboundMessageStanza(
        context: context,
        message: message,
        quotedMessage: quotedMessage,
        extraExtensions: extraExtensions,
        kind: _OutboundMessageKind.message,
        sessionEpoch: operationEpoch,
      );
      if (!sent) {
        if (shouldStore) {
          await _handleMessageSendFailure(
            message.stanzaID,
            chatId: message.chatId,
          );
        }
        throw XmppMessageException();
      }
    } on XmppAbortedException {
      rethrow;
    } catch (error, stackTrace) {
      if (resolvedChatType == ChatType.groupChat) {
        await _eventManager.executeHandlers(
          OutboundGroupchatStanzaRejectedEvent(stanzaId: message.stanzaID),
        );
      }
      _log.warning(
        'Failed to send message ${message.stanzaID}',
        error,
        stackTrace,
      );
      if (shouldStore) {
        await _handleMessageSendFailure(
          message.stanzaID,
          chatId: message.chatId,
        );
      }
      throw XmppMessageException();
    }
    if (onSubmitted != null) await onSubmitted();
    if (shouldStore && resolvedChatType == ChatType.chat) {
      await acceptMessageRequest(
        message.chatId,
        operationEpoch: operationEpoch,
      );
    }
  }

  String? _normalizedOutboundQuotedStanzaId(String? value) {
    final normalized = value?.trim();
    if (normalized == null ||
        normalized.isEmpty ||
        isLegacyWireMessageReferenceValue(normalized)) {
      return null;
    }
    return normalized;
  }

  Future<XmppAttachmentUpload> sendLocalOnlyAttachment({
    required String chatId,
    required Attachment attachment,
    String? subject,
    String? htmlCaption,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? transportGroupId,
    int? attachmentOrder,
    Message? quotedMessage,
    String? quotedStanzaId,
    String? groupQuotedStanzaId,
    XmppAttachmentUpload? upload,
    void Function(String messageId)? onLocalMessageStored,
  }) {
    return submitAttachment(
      chatId: chatId,
      attachment: attachment,
      subject: subject,
      htmlCaption: htmlCaption,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
      transportGroupId: transportGroupId,
      attachmentOrder: attachmentOrder,
      quotedMessage: quotedMessage,
      quotedStanzaId: quotedStanzaId,
      groupQuotedStanzaId: groupQuotedStanzaId,
      upload: upload,
      onLocalMessageStored: onLocalMessageStored,
      localOnly: true,
    );
  }

  Future<({List<XmppAttachmentUpload?> uploads, Future<void> Function() send})>
  prepareCaptionedOmemoAttachments({
    required String chatId,
    required String caption,
    required List<Attachment> attachments,
    Draft? draft,
    String? subject,
    String? htmlCaption,
    Message? quotedMessage,
    String? quotedStanzaId,
    bool noStore = false,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    List<XmppAttachmentUpload?> reusableUploads = const [],
    void Function(String messageId)? onLocalMessageStored,
    void Function()? onPartSubmitted,
  }) async {
    final epoch = lifecycleEpoch;
    final context = await _resolveXmppChatSendContext(chatId);
    if (context.chat.type != ChatType.chat ||
        context.chat.encryptionProtocol != EncryptionProtocol.omemo ||
        attachments.isEmpty ||
        (quotedMessage != null && quotedMessage.chatId != chatId) ||
        (reusableUploads.isNotEmpty &&
            reusableUploads.length != attachments.length) ||
        (draft != null &&
            (!draft.hasSyncIdentity ||
                draft.attachmentMetadata.values.length !=
                    attachments.length))) {
      throw XmppMessageException();
    }
    if (!isXmppMessageContentWithinLimits(
      text: caption,
      subject: subject,
      htmlBody: htmlCaption,
      quotedBody: quotedMessage?.readableText,
    )) {
      throw XmppMessageException();
    }
    if (!demoOfflineMode) {
      final decision = await _omemoDecision(
        peerJid: context.peerJid,
        manager: context.connection.getManager<LegacyOmemoManager>(),
      );
      if (!decision.isAllowed) {
        throw XmppMessageException(_messageErrorForOmemoDecision(decision));
      }
    }

    String partId(List<Object?> part) => draft == null
        ? context.connection.generateId()
        : uuid.v5(
            Namespace.url.value,
            jsonEncode([
              'axichat/omemo-attachment',
              draft.draftSyncId,
              chatId,
              ...part,
            ]),
          );
    final content = ChatSubjectCodec.splitDisplayBody(
      body: caption,
      subject: subject,
    );
    final captionId = partId([
      'caption',
      content.body,
      content.subject,
      htmlCaption,
      quotedMessage?.stanzaID,
      quotedStanzaId,
    ]);
    final fileIds = [
      for (var i = 0; i < attachments.length; i++)
        partId(['file', if (draft != null) draft.attachmentMetadata.values[i]]),
    ];
    final uploads = List<XmppAttachmentUpload?>.filled(
      attachments.length,
      null,
    );
    final db = await database;
    final failed = <String, Message>{};
    Future<bool> alreadySubmitted(String id) async {
      if (draft == null) return false;
      final stored = await db.getMessageByStanzaID(id, chatId: chatId);
      if (stored == null) return false;
      if (_draftPartWasSubmitted(stored, context.accountJid)) return true;
      failed[id] = stored;
      return false;
    }

    final remaining = <int>[];
    for (final (i, file) in attachments.indexed) {
      if (await alreadySubmitted(fileIds[i])) continue;
      remaining.add(i);
      if (demoOfflineMode) continue;
      final reusable = reusableUploads.isEmpty ? null : reusableUploads[i];
      if (reusable != null &&
          reusable._isConversationsAesGcm &&
          reusable._accountJid == context.accountJid) {
        uploads[i] = reusable;
        continue;
      }
      final previous = failed[fileIds[i]];
      final String metadataId;
      if (previous == null) {
        metadataId = uuid.v4();
      } else {
        final id = previous.fileMetadataID;
        if (id == null) throw XmppMessageException();
        metadataId = id;
      }
      final upload = await _uploadAttachment(
        file.forNewUpload(metadataId: metadataId),
        connection: context.connection,
        accountJid: context.accountJid,
        operationEpoch: epoch,
        encryptForLegacyOmemo: true,
        encryptionProtocol: EncryptionProtocol.omemo,
      );
      try {
        await _uploadAttachmentFile(
          upload: upload,
          metadata: upload.metadata,
          message: null,
          shouldStore: false,
          operationEpoch: epoch,
        );
        uploads[i] = upload;
      } finally {
        await _deleteTemporaryAttachmentUploadFile(upload);
      }
    }
    _requireAttachmentSession(epoch);
    Future<void> submit() async {
      _requireAttachmentSession(epoch);
      final current = await _resolveXmppChatSendContext(chatId);
      if (!identical(context.connection, current.connection) ||
          current.chat.encryptionProtocol != EncryptionProtocol.omemo ||
          current.accountJid != context.accountJid ||
          current.peerJid != context.peerJid) {
        throw XmppMessageException();
      }
      _OrderedOmemoSend orderedPart(String id) => _OrderedOmemoSend(
        onSubmitted: () async {
          onPartSubmitted?.call();
          if (draft != null) {
            await _markDraftPartSubmitted(db, id, chatId, failed[id]?.error);
          }
        },
      );
      if (!await alreadySubmitted(captionId)) {
        await _sendOutboundMessageWithContext(
          context: context,
          stanzaId: captionId,
          text: caption,
          subject: subject,
          noStore: noStore,
          htmlBody: htmlCaption,
          quotedMessage: quotedMessage,
          quotedStanzaId: quotedStanzaId,
          forwarded: forwarded,
          forwardedFromJid: forwardedFromJid,
          forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
          extraExtensions: [orderedPart(captionId)],
          onLocalMessageStored: onLocalMessageStored,
        );
      }
      final groupId = attachments.length > 1 ? partId(['group']) : null;
      for (final i in remaining) {
        _requireAttachmentSession(epoch);
        if (await alreadySubmitted(fileIds[i])) continue;
        final upload = uploads[i];
        final file = attachments[i].copyWith(caption: '');
        uploads[i] = await _sendAttachmentWithContext(
          context: context,
          stanzaId: fileIds[i],
          orderedOmemoSend: orderedPart(fileIds[i]),
          noStore: noStore,
          attachment: upload == null
              ? file
              : file.forNewUpload(metadataId: upload.metadata.id),
          operationEpoch: epoch,
          localOnly: false,
          forwarded: forwarded,
          forwardedFromJid: forwardedFromJid,
          forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
          transportGroupId: groupId,
          attachmentOrder: i,
          upload: upload,
        );
      }
    }

    late final Future<void> submission = submit();
    return (
      uploads: List<XmppAttachmentUpload?>.unmodifiable(uploads),
      send: () => submission,
    );
  }

  Future<XmppAttachmentUpload?> sendAttachment({
    required String chatId,
    required Attachment attachment,
    bool noStore = false,
    String? subject,
    String? htmlCaption,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? transportGroupId,
    int? attachmentOrder,
    Message? quotedMessage,
    String? quotedStanzaId,
    String? groupQuotedStanzaId,
    XmppAttachmentUpload? upload,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final operationEpoch = lifecycleEpoch;
    String? storedMessageId;
    try {
      return await submitAttachment(
        chatId: chatId,
        attachment: attachment,
        noStore: noStore,
        subject: subject,
        htmlCaption: htmlCaption,
        forwarded: forwarded,
        forwardedFromJid: forwardedFromJid,
        forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
        transportGroupId: transportGroupId,
        attachmentOrder: attachmentOrder,
        quotedMessage: quotedMessage,
        quotedStanzaId: quotedStanzaId,
        groupQuotedStanzaId: groupQuotedStanzaId,
        upload: upload,
        onLocalMessageStored: (messageId) {
          storedMessageId = messageId;
          onLocalMessageStored?.call(messageId);
        },
        localOnly: false,
      );
    } on XmppAbortedException {
      rethrow;
    } on XmppException {
      _requireAttachmentSession(operationEpoch);
      if (!await _hasStoredSendFailure(chatId, storedMessageId)) rethrow;
      return null;
    }
  }

  Future<XmppAttachmentUpload> submitAttachment({
    required String chatId,
    required Attachment attachment,
    String? subject,
    required bool localOnly,
    bool noStore = false,
    String? htmlCaption,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? transportGroupId,
    int? attachmentOrder,
    Message? quotedMessage,
    String? quotedStanzaId,
    String? groupQuotedStanzaId,
    XmppAttachmentUpload? upload,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final context = await _resolveXmppChatSendContext(chatId);
    _requireAttachmentSession(operationEpoch);
    return _sendAttachmentWithContext(
      context: context,
      stanzaId: context.connection.generateId(),
      attachment: attachment,
      noStore: noStore,
      operationEpoch: operationEpoch,
      subject: subject,
      localOnly: localOnly,
      htmlCaption: htmlCaption,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
      transportGroupId: transportGroupId,
      attachmentOrder: attachmentOrder,
      quotedMessage: quotedMessage,
      quotedStanzaId: quotedStanzaId,
      groupQuotedStanzaId: groupQuotedStanzaId,
      upload: upload,
      onLocalMessageStored: onLocalMessageStored,
    );
  }

  Future<XmppAttachmentUpload> _sendAttachmentWithContext({
    required _XmppChatSendContext context,
    required Attachment attachment,
    required int operationEpoch,
    String? subject,
    required bool localOnly,
    required String stanzaId,
    _OrderedOmemoSend? orderedOmemoSend,
    required bool noStore,
    String? htmlCaption,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? transportGroupId,
    int? attachmentOrder,
    Message? quotedMessage,
    String? quotedStanzaId,
    String? groupQuotedStanzaId,
    XmppAttachmentUpload? upload,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final normalizedHtmlCaption = HtmlContentCodec.normalizeHtml(htmlCaption);
    final captionText = attachment.caption?.trim() ?? '';
    final caption = localOnly
        ? _localMessageText(captionText, normalizedHtmlCaption)
        : _outboundMessageText(captionText, normalizedHtmlCaption);
    if (!localOnly &&
        !isXmppMessageContentWithinLimits(
          subject: subject,
          text: caption,
          htmlBody: htmlCaption,
          quotedBody: quotedMessage?.readableText,
        )) {
      throw XmppMessageException();
    }
    final accountJid = context.accountJid;
    final connection = context.connection;
    final chatId = context.chatId;
    final resolvedEncryptionProtocol = _resolveOutboundEncryptionProtocol(
      context.chat.encryptionProtocol,
    );
    final resolvedChatType = context.chat.type;
    final ({String? stanzaId, String? originId, String? mucStanzaId})
    resolvedReplyIds = quotedMessage == null
        ? (
            stanzaId: _normalizedOutboundQuotedStanzaId(quotedStanzaId),
            originId: null,
            mucStanzaId: null,
          )
        : _outboundReplyIds(message: quotedMessage, chatType: resolvedChatType);
    if (!localOnly &&
        !demoOfflineMode &&
        resolvedEncryptionProtocol == EncryptionProtocol.omemo &&
        resolvedChatType == ChatType.chat &&
        (attachment.caption?.trim().isNotEmpty == true ||
            normalizedHtmlCaption != null ||
            subject?.trim().isNotEmpty == true)) {
      throw XmppMessageException();
    }
    final encryptUploadForLegacyOmemo =
        !localOnly &&
        !demoOfflineMode &&
        resolvedEncryptionProtocol == EncryptionProtocol.omemo &&
        resolvedChatType == ChatType.chat;
    final compatibleUpload =
        upload == null ||
            upload._isConversationsAesGcm == encryptUploadForLegacyOmemo &&
                sameBareAddress(upload._accountJid, accountJid) &&
                upload._encryptionProtocol == resolvedEncryptionProtocol
        ? upload
        : null;
    final senderIdentity = _outboundMessageIdentityForChat(
      chatId: chatId,
      accountJid: accountJid,
      chatType: resolvedChatType,
    );
    var metadataId = switch ((compatibleUpload, upload)) {
      (final reusable?, _) => reusable.metadata.id,
      (null, null) => _resolvedFileMetadataId(attachment.metadataId),
      (null, XmppAttachmentUpload()) => uuid.v4(),
    };
    var attachmentWithMetadataId = attachment.copyWith(metadataId: metadataId);
    final existingMetadata =
        await _dbOpReturning<XmppDatabase, FileMetadataData?>(
          (db) => db.getFileMetadata(metadataId),
        );
    final sourceMetadata =
        existingMetadata ?? attachmentWithMetadataId.sourceMetadata;
    if (compatibleUpload == null &&
        (attachment.fromDraftCopy ||
            (sourceMetadata != null &&
                !localOnly &&
                !demoOfflineMode &&
                _fileMetadataIsEncrypted(sourceMetadata) !=
                    encryptUploadForLegacyOmemo &&
                (_fileMetadataIsEncrypted(sourceMetadata) ||
                    _hasAttachmentUrl(sourceMetadata))))) {
      metadataId = uuid.v4();
      attachmentWithMetadataId = attachment.forNewUpload(
        metadataId: metadataId,
      );
    } else if (upload != null && compatibleUpload == null) {
      attachmentWithMetadataId = attachment.forNewUpload(
        metadataId: metadataId,
      );
    }
    final content = ChatSubjectCodec.splitDisplayBody(
      body: caption,
      subject: subject,
    );
    final body = content.body.isNotEmpty ? content.body : null;
    final String? resolvedForwardedFrom = forwardedFromJid?.trim();
    final String? resolvedOriginalSender = forwardedOriginalSenderLabel?.trim();
    final DateTime timestamp = demoOfflineMode
        ? await _resolveDemoTimestampForChat(chatId, demoNow())
        : DateTime.timestamp();
    final resolvedGroupQuotedStanzaId = _outboundAttachmentGroupReplyId(
      groupQuotedStanzaId: groupQuotedStanzaId,
      transportGroupId: transportGroupId,
      quotedMessage: quotedMessage,
    );
    final omemoFingerprint = _outboundOmemoFingerprint(
      resolvedEncryptionProtocol,
      manager: connection.getManager<LegacyOmemoManager>(),
    );
    var message = Message(
      stanzaID: stanzaId,
      senderJid: senderIdentity.senderJid,
      senderRealJid: senderIdentity.senderRealJid,
      chatId: chatId,
      occupantID: senderIdentity.occupantId,
      body: body,
      subject: content.subject,
      htmlBody: normalizedHtmlCaption,
      encryptionProtocol: resolvedEncryptionProtocol,
      noStore: noStore,
      omemoFingerprint: omemoFingerprint,
      timestamp: timestamp,
      fileMetadataID: metadataId,
      replyStanzaId: resolvedReplyIds.stanzaId,
      replyOriginId: resolvedReplyIds.originId,
      replyMucStanzaId: resolvedReplyIds.mucStanzaId,
      acked: localOnly,
      received: localOnly,
      displayed: localOnly,
      pseudoMessageData: forwarded
          ? <String, dynamic>{
              'forwarded': true,
              if (resolvedForwardedFrom != null &&
                  resolvedForwardedFrom.isNotEmpty)
                'forwardedFromJid': resolvedForwardedFrom,
              if (resolvedOriginalSender != null &&
                  resolvedOriginalSender.isNotEmpty)
                'forwardedOriginalSenderLabel': resolvedOriginalSender,
            }
          : null,
    );
    const shouldStore = true;
    _requireAttachmentSession(operationEpoch);
    final metadata = (await _storeMessage(
      message,
      attachment: attachmentWithMetadataId,
      uploadedMetadata: compatibleUpload?.metadata,
    ))!;
    final attachmentForSend = _attachmentForMetadata(
      attachmentWithMetadataId,
      metadata,
    );
    onLocalMessageStored?.call(message.stanzaID);
    if (!localOnly &&
        !demoOfflineMode &&
        resolvedEncryptionProtocol == EncryptionProtocol.omemo &&
        !encryptUploadForLegacyOmemo) {
      await _handleMessageSendFailure(
        message.stanzaID,
        error: MessageError.omemoUnsupported,
        chatId: message.chatId,
      );
      throw XmppMessageException(MessageError.omemoUnsupported);
    }
    if (encryptUploadForLegacyOmemo) {
      final decision = await _omemoDecision(
        peerJid: context.peerJid,
        manager: connection.getManager<LegacyOmemoManager>(),
      );
      _requireAttachmentSession(operationEpoch);
      if (!decision.isAllowed) {
        final messageError = _messageErrorForOmemoDecision(decision);
        await _handleMessageSendFailure(
          message.stanzaID,
          error: messageError,
          chatId: message.chatId,
        );
        throw XmppMessageException(messageError);
      }
    }
    if (transportGroupId != null || attachmentOrder != null) {
      await _dbOp<XmppDatabase>((db) async {
        final persisted = await db.getMessageByStanzaID(
          message.stanzaID,
          chatId: message.chatId,
        );
        if (persisted == null) {
          return;
        }
        await db.addMessageAttachment(
          messageId: persisted.stanzaID,
          fileMetadataId: metadata.id,
          transportGroupId: transportGroupId,
          sortOrder: attachmentOrder,
          groupQuotedStanzaId: resolvedGroupQuotedStanzaId,
          chatId: persisted.chatId,
        );
      });
    }
    if (localOnly) {
      await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(metadata));
      final localFile = File(attachmentForSend.path);
      final localContentType = metadata.mimeType ?? 'application/octet-stream';
      final localSize = metadata.sizeBytes ?? attachmentForSend.sizeBytes;
      final localSourceUrls = metadata.sourceUrls;
      final localUrl = localSourceUrls != null && localSourceUrls.isNotEmpty
          ? localSourceUrls.first
          : Uri.file(attachmentForSend.path).toString();
      return XmppAttachmentUpload._(
        metadata: metadata,
        getUrl: localUrl,
        putUrl: localUrl,
        headers: const [],
        contentType: localContentType,
        sizeBytes: localSize,
        file: localFile,
        accountJid: accountJid,
        encryptionProtocol: resolvedEncryptionProtocol,
      );
    }
    if (demoOfflineMode) {
      await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(metadata));
      if (this is DemoScriptService) {
        (this as DemoScriptService)._scheduleDemoAck(
          message.stanzaID,
          chatId: message.chatId,
        );
      }
      final demoFile = File(attachmentForSend.path);
      final demoContentType = metadata.mimeType ?? 'application/octet-stream';
      final demoSize = metadata.sizeBytes ?? attachmentForSend.sizeBytes;
      final demoSourceUrls = metadata.sourceUrls;
      final demoGetUrl = demoSourceUrls != null && demoSourceUrls.isNotEmpty
          ? demoSourceUrls.first
          : Uri.file(attachmentForSend.path).toString();
      await orderedOmemoSend?.onSubmitted?.call();
      return XmppAttachmentUpload._(
        metadata: metadata,
        getUrl: demoGetUrl,
        putUrl: demoGetUrl,
        headers: const [],
        contentType: demoContentType,
        sizeBytes: demoSize,
        file: demoFile,
        accountJid: accountJid,
        encryptionProtocol: resolvedEncryptionProtocol,
      );
    }
    try {
      await _prepareOutboundChatSend(
        chatId: chatId,
        chatType: resolvedChatType,
      );
      _requireAttachmentSession(operationEpoch);
      message = await _refreshPendingOutboundMessageIdentityForChat(
        message: message,
        accountJid: accountJid,
        chatType: resolvedChatType,
        updateStoredMessage: shouldStore,
      );
    } catch (error, stackTrace) {
      _requireAttachmentSession(operationEpoch);
      _log.warning(
        'Failed to prepare outbound attachment send ${message.stanzaID}',
        error,
        stackTrace,
      );
      if (shouldStore) {
        await _handleMessageSendFailure(
          message.stanzaID,
          chatId: message.chatId,
        );
      }
      throw XmppMessageException();
    }
    Future<void> storeUploadFailure([
      MessageError reason = MessageError.fileUploadFailure,
    ]) {
      _requireAttachmentSession(operationEpoch);
      return _handleMessageSendFailure(
        message.stanzaID,
        chatId: message.chatId,
        error: reason,
      );
    }

    late final XmppAttachmentUpload resolvedUpload;
    try {
      _requireAttachmentSession(operationEpoch);
      resolvedUpload =
          compatibleUpload ??
          await _uploadAttachment(
            attachmentForSend,
            connection: connection,
            accountJid: accountJid,
            operationEpoch: operationEpoch,
            encryptForLegacyOmemo: encryptUploadForLegacyOmemo,
            encryptionProtocol: resolvedEncryptionProtocol,
          );
    } on XmppFileTooBigException {
      if (shouldStore) await storeUploadFailure(MessageError.fileTooLarge);
      rethrow;
    } on XmppException {
      if (shouldStore) await storeUploadFailure();
      rethrow;
    } on Exception {
      if (shouldStore) await storeUploadFailure();
      throw XmppMessageException(MessageError.fileUploadFailure);
    }
    late final FileMetadataData updatedMetadata;
    try {
      _requireAttachmentSession(operationEpoch);
      updatedMetadata = _mergeUploadMetadataIntoCommitted(
        committed: metadata,
        upload: resolvedUpload.metadata,
      );
      if (compatibleUpload == null) {
        await _uploadAttachmentFile(
          upload: resolvedUpload,
          metadata: updatedMetadata,
          message: message,
          shouldStore: shouldStore,
          operationEpoch: operationEpoch,
        );
      }
      _requireAttachmentSession(operationEpoch);
      await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(updatedMetadata));
    } finally {
      if (compatibleUpload == null) {
        await _deleteTemporaryAttachmentUploadFile(resolvedUpload);
      }
    }

    _requireAttachmentSession(operationEpoch);
    try {
      final getUrl = resolvedUpload.getUrl;
      final extraExtensions = <mox.StanzaHandlerExtension>[
        ?orderedOmemoSend,
        const mox.MessageProcessingHintData([mox.MessageProcessingHint.store]),
        if (!encryptUploadForLegacyOmemo) ...[
          _sfsDataForAttachment(metadata: updatedMetadata, url: getUrl),
          mox.OOBData(getUrl, updatedMetadata.filename),
        ],
      ];
      final conversationsAesGcmUrl = resolvedUpload._conversationsAesGcmUrl;
      if (encryptUploadForLegacyOmemo && conversationsAesGcmUrl == null) {
        throw XmppMessageException();
      }
      final wireMessage = encryptUploadForLegacyOmemo
          ? message.copyWith(body: conversationsAesGcmUrl, htmlBody: null)
          : message;
      final sent = await _sendOutboundMessageStanza(
        context: context,
        message: wireMessage,
        quotedMessage: encryptUploadForLegacyOmemo ? null : quotedMessage,
        extraExtensions: extraExtensions,
        kind: _OutboundMessageKind.attachment,
        sessionEpoch: operationEpoch,
      );
      _requireAttachmentSession(operationEpoch);
      if (!sent) {
        throw XmppMessageException();
      }
    } on XmppAbortedException {
      rethrow;
    } catch (error, stackTrace) {
      _requireAttachmentSession(operationEpoch);
      if (resolvedChatType == ChatType.groupChat) {
        await _eventManager.executeHandlers(
          OutboundGroupchatStanzaRejectedEvent(stanzaId: message.stanzaID),
        );
      }
      _log.warning(
        'Failed to send attachment message ${message.stanzaID}',
        error,
        stackTrace,
      );
      if (shouldStore) await storeUploadFailure(MessageError.notDelivered);
      throw XmppMessageException(MessageError.notDelivered);
    }
    final onSubmitted = orderedOmemoSend?.onSubmitted;
    if (onSubmitted != null) await onSubmitted();
    if (resolvedChatType == ChatType.chat) {
      await acceptMessageRequest(
        message.chatId,
        operationEpoch: operationEpoch,
      );
    }
    return resolvedUpload;
  }

  void _requireAttachmentSession(int operationEpoch) {
    if (operationEpoch != lifecycleEpoch) throw XmppAbortedException();
  }

  Future<XmppAttachmentUpload> _uploadDraftAttachment(
    Attachment attachment,
  ) async {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) {
      throw XmppMessageException();
    }
    return _uploadAttachment(
      attachment,
      connection: _connection,
      accountJid: accountJid,
      operationEpoch: lifecycleEpoch,
      encryptForLegacyOmemo: false,
      encryptionProtocol: EncryptionProtocol.none,
    );
  }

  Future<void> _uploadDraftAttachmentFile({
    required XmppAttachmentUpload upload,
    required FileMetadataData metadata,
    required Message? message,
    required bool shouldStore,
  }) => _uploadAttachmentFile(
    upload: upload,
    metadata: metadata,
    message: message,
    shouldStore: shouldStore,
    operationEpoch: lifecycleEpoch,
  );

  Future<XmppAttachmentUpload> _uploadAttachment(
    Attachment attachment, {
    required XmppConnection connection,
    required String accountJid,
    required int operationEpoch,
    bool encryptForLegacyOmemo = false,
    EncryptionProtocol encryptionProtocol = EncryptionProtocol.none,
  }) async {
    final uploadManager = connection.getManager<XmppHttpFileUploadManager>();
    if (uploadManager == null) {
      _log.warning('HTTP upload manager unavailable; ensure it is registered.');
      throw XmppUploadUnavailableException();
    }
    final file = File(attachment.path);
    if (!await file.exists()) {
      _log.warning('Attachment missing on disk.');
      throw XmppMessageException(MessageError.fileUploadFailure);
    }
    final actualSize = await file.length();
    _log.fine(
      'Attachment size check: declared=${attachment.sizeBytes} '
      'actual=$actualSize',
    );
    if (attachment.sizeBytes > 0 && attachment.sizeBytes != actualSize) {
      _log.fine(
        'Attachment size mismatch; declared=${attachment.sizeBytes} '
        'actual=$actualSize. Using actual size.',
      );
    }
    final filename = attachment.fileName.isEmpty
        ? p.basename(file.path)
        : p.normalize(attachment.fileName);
    final contentType = attachment.mimeType?.isNotEmpty == true
        ? attachment.mimeType!
        : 'application/octet-stream';
    var plaintextSize = actualSize;
    var uploadSize = actualSize;
    var uploadFile = file;
    var temporaryFile = false;
    var retainTemporaryFile = false;
    String? encryptionKey;
    String? encryptionIV;
    String? conversationsAesGcmAnchor;
    try {
      if (encryptForLegacyOmemo) {
        final keyAndIv = secureBytes(44);
        final iv = keyAndIv.sublist(0, 12);
        final key = keyAndIv.sublist(12);
        final directory = await appOwnedTemporaryDirectory(
          xmppEncryptedUploadTempDirectoryName,
        );
        await directory.create(recursive: true);
        uploadFile = File(p.join(directory.path, '${uuid.v4()}.aesgcm'));
        temporaryFile = true;
        final cipher = pointycastle.GCMBlockCipher(pointycastle.AESEngine())
          ..init(
            true,
            pointycastle.AEADParameters<pointycastle.KeyParameter>(
              pointycastle.KeyParameter(Uint8List.fromList(key)),
              _aesGcmTagLengthBytes * 8,
              Uint8List.fromList(iv),
              Uint8List(0),
            ),
          );

        Stream<List<int>> encryptedChunks() async* {
          await for (final chunk in file.openRead()) {
            final input = chunk is Uint8List
                ? chunk
                : Uint8List.fromList(chunk);
            final output = Uint8List(input.length + cipher.blockSize);
            final outputLength = cipher.processBytes(
              input,
              0,
              input.length,
              output,
              0,
            );
            if (outputLength > 0) {
              yield Uint8List.sublistView(output, 0, outputLength);
            }
          }
          final output = Uint8List(cipher.blockSize + _aesGcmTagLengthBytes);
          final outputLength = cipher.doFinal(output, 0);
          if (outputLength < _aesGcmTagLengthBytes) {
            throw XmppMessageException(MessageError.fileUploadFailure);
          }
          yield Uint8List.sublistView(output, 0, outputLength);
        }

        final sink = uploadFile.openWrite();
        try {
          await sink.addStream(encryptedChunks());
          await sink.flush();
        } finally {
          await sink.close();
        }
        uploadSize = await uploadFile.length();
        if (uploadSize != actualSize + _aesGcmTagLengthBytes) {
          throw XmppMessageException(MessageError.fileUploadFailure);
        }
        plaintextSize = actualSize;
        encryptionKey = base64Encode(key);
        encryptionIV = base64Encode(iv);
        conversationsAesGcmAnchor = _hexEncodeAttachmentKeyMaterial(keyAndIv);
      }
      _requireAttachmentSession(operationEpoch);
      final uploadContentType = encryptForLegacyOmemo
          ? 'application/octet-stream'
          : contentType;
      final slot = await _requestHttpUploadSlot(
        uploadManager: uploadManager,
        filename: encryptForLegacyOmemo
            ? p.basename(uploadFile.path)
            : filename,
        sizeBytes: uploadSize,
        contentType: uploadContentType,
      );
      _requireAttachmentSession(operationEpoch);
      final getUrl = slot.getUrl;
      String? conversationsAesGcmUrl;
      if (conversationsAesGcmAnchor != null) {
        final getUri = Uri.tryParse(getUrl);
        if (getUri == null || getUri.scheme.toLowerCase() != 'https') {
          throw XmppUploadMisconfiguredException(
            'Encrypted HTTP upload requires an HTTPS download URL.',
          );
        }
        conversationsAesGcmUrl = getUri
            .replace(scheme: 'aesgcm', fragment: conversationsAesGcmAnchor)
            .toString();
      }
      final metadata = FileMetadataData(
        id: _resolvedFileMetadataId(attachment.metadataId),
        filename: filename,
        path: file.path,
        mimeType: contentType,
        sizeBytes: plaintextSize,
        width: attachment.width,
        height: attachment.height,
        sourceUrls: [getUrl],
        encryptionKey: encryptionKey,
        encryptionIV: encryptionIV,
        encryptionScheme: encryptForLegacyOmemo
            ? mox.sfsEncryptionAes256GcmNoPaddingXmlns
            : null,
      );
      retainTemporaryFile = temporaryFile;
      return XmppAttachmentUpload._(
        metadata: metadata,
        getUrl: getUrl,
        putUrl: slot.putUrl,
        headers: slot.headers,
        contentType: uploadContentType,
        sizeBytes: uploadSize,
        file: uploadFile,
        accountJid: accountJid,
        encryptionProtocol: encryptionProtocol,
        conversationsAesGcmUrl: conversationsAesGcmUrl,
        temporaryFile: temporaryFile,
      );
    } finally {
      if (temporaryFile && !retainTemporaryFile) {
        await _deleteTemporaryAttachmentUploadFileAt(uploadFile);
      }
    }
  }

  String _hexEncodeAttachmentKeyMaterial(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  Future<void> _deleteTemporaryAttachmentUploadFile(
    XmppAttachmentUpload upload,
  ) async {
    if (!upload._temporaryFile) return;
    await _deleteTemporaryAttachmentUploadFileAt(upload._file);
  }

  Future<void> _deleteTemporaryAttachmentUploadFileAt(File file) async {
    try {
      final deleted = await deleteAppOwnedFile(
        file: file,
        expectedPath: file.path,
      );
      if (!deleted) {
        _log.warning('Refused to delete an unexpected encrypted upload file.');
      }
    } on FileSystemException catch (error, stackTrace) {
      _log.warning(
        'Failed to remove an encrypted upload temporary file.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _uploadAttachmentFile({
    required XmppAttachmentUpload upload,
    required FileMetadataData metadata,
    required Message? message,
    required bool shouldStore,
    required int operationEpoch,
  }) async {
    _requireAttachmentSession(operationEpoch);
    _log.fine(_attachmentUploadStartLog);
    try {
      await _uploadFileToSlot(upload, operationEpoch: operationEpoch);
      _log.fine(_attachmentUploadCompleteLog);
    } catch (error, stackTrace) {
      _requireAttachmentSession(operationEpoch);
      _log.warning(_attachmentUploadFailedLog, error, stackTrace);
      if (shouldStore) {
        if (message == null) {
          throw StateError('Stored uploads require their owning message.');
        }
        await _dbOp<XmppDatabase>(
          (db) => db.saveMessageError(
            chatId: message.chatId,
            messageId: message.stanzaID,
            error: MessageError.fileUploadFailure,
          ),
        );
      }
      throw XmppMessageException(MessageError.fileUploadFailure);
    }
  }

  mox.StatelessFileSharingData _sfsDataForAttachment({
    required FileMetadataData metadata,
    required String url,
  }) {
    final sfsMetadata = mox.FileMetadataData(
      thumbnails: const [],
      mediaType: metadata.mimeType,
      width: metadata.width,
      height: metadata.height,
      name: metadata.filename,
      size: metadata.sizeBytes,
      hashes: metadata.plainTextHashes ?? const {},
    );
    return mox.StatelessFileSharingData(sfsMetadata, [
      mox.StatelessFileSharingUrlSource(url),
    ]);
  }

  Future<XmppUploadSlot> _requestHttpUploadSlot({
    required XmppHttpFileUploadManager uploadManager,
    required String filename,
    required int sizeBytes,
    required String contentType,
  }) async {
    try {
      _log.fine(_uploadSlotRequestLog);
      final slot = await uploadManager.requestUploadSlot(
        filename,
        sizeBytes,
        contentType: contentType,
      );
      await _validateHttpUploadSlotUrls(
        putUrl: slot.putUrl,
        getUrl: slot.getUrl,
      );
      return slot;
    } on TimeoutException {
      _log.warning(
        'HTTP upload slot request timed out after '
        '${_httpUploadSlotTimeout.inSeconds}s.',
      );
      throw XmppUploadUnavailableException();
    } on XmppUploadUnavailableException {
      _log.severe('HTTP upload service unavailable; request failed.');
      rethrow;
    } on XmppUploadNotSupportedException {
      _log.warning('HTTP upload service not supported on this server.');
      rethrow;
    } on XmppUploadMisconfiguredException {
      _log.warning('HTTP upload service misconfigured or unavailable.');
      rethrow;
    } on XmppFileTooBigException {
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.warning(_uploadSlotRequestFailedLog, error, stackTrace);
      throw XmppMessageException(MessageError.fileUploadFailure);
    }
  }

  bool get canUsePersonalCalendarSync {
    return isPersonalCalendarSyncAccount(myJid);
  }

  Future<void> _validateHttpUploadSlotUrls({
    required String putUrl,
    required String getUrl,
  }) async {
    final putUri = Uri.tryParse(putUrl);
    final getUri = Uri.tryParse(getUrl);
    if (putUri == null || getUri == null) {
      throw XmppUploadMisconfiguredException('Upload slot URL invalid.');
    }
    const allowInsecure = !kReleaseMode && kAllowInsecureXmppHttpUploadSlots;
    final putIsHttps = putUri.scheme.toLowerCase() == 'https';
    final getIsHttps = getUri.scheme.toLowerCase() == 'https';
    if (putIsHttps && getIsHttps) {
    } else if (allowInsecure) {
      _log.warning(
        'Using non-HTTPS upload slot URLs '
        '(development override enabled).',
      );
    } else {
      throw XmppUploadMisconfiguredException(
        'Upload slot URLs must use HTTPS.',
      );
    }
    if (putUri.userInfo.trim().isNotEmpty ||
        getUri.userInfo.trim().isNotEmpty) {
      throw XmppUploadMisconfiguredException('Upload slot URL invalid.');
    }
    final putHost = putUri.host.trim();
    final getHost = getUri.host.trim();
    if (putHost.isEmpty || getHost.isEmpty) {
      throw XmppUploadMisconfiguredException('Upload slot URL invalid.');
    }
    if (!allowInsecure) {
      final putSafe = await isSafeHostForRemoteConnection(putHost);
      final getSafe = await isSafeHostForRemoteConnection(getHost);
      if (!putSafe || !getSafe) {
        throw XmppUploadMisconfiguredException('Upload slot host not allowed.');
      }
    }
  }

  Future<void> _uploadFileToSlot(
    XmppAttachmentUpload upload, {
    required int operationEpoch,
  }) async {
    final client = HttpClient()..connectionTimeout = _httpUploadPutTimeout;
    final uploadLength = upload._sizeBytes;
    final stopwatch = Stopwatch()..start();
    final uri = Uri.parse(upload._putUrl);
    try {
      final request = await client.openUrl('PUT', uri)
        ..followRedirects = false
        ..maxRedirects = 0;
      _requireAttachmentSession(operationEpoch);
      final expiresValues = <String>[];
      final cookies = <String>[];
      try {
        for (final header in upload._headers) {
          if (header.name.toLowerCase() == HttpHeaders.cookieHeader) {
            cookies.add(header.value);
            continue;
          }
          request.headers
            ..add(header.name, header.value)
            ..noFolding(header.name);
          if (header.name.toLowerCase() == HttpHeaders.expiresHeader) {
            expiresValues.add(header.value);
          }
        }
        if (cookies.isNotEmpty) {
          request.headers.set(HttpHeaders.cookieHeader, cookies.join('; '));
        }
      } on FormatException {
        request.abort();
        throw XmppUploadMisconfiguredException('Invalid HTTP upload header.');
      }
      if (expiresValues.length > 1) {
        request.headers.forEach((name, values) {
          if (name == HttpHeaders.expiresHeader) {
            values.replaceRange(0, values.length, expiresValues);
          }
        });
      }
      request.headers.contentType = ContentType.parse(upload._contentType);
      request.headers.contentLength = uploadLength;
      final safeHeaders = <String>{
        ...upload._headers
            .map((header) => header.name.toLowerCase())
            .where(_safeHttpUploadLogHeaders.contains),
        ..._safeHttpUploadLogHeaders,
      }.toList()..sort();
      final redactedHeaders = upload._headers
          .where(
            (header) =>
                !_safeHttpUploadLogHeaders.contains(header.name.toLowerCase()),
          )
          .length;
      final headerSuffix = redactedHeaders > 0
          ? ' (+$redactedHeaders redacted)'
          : '';
      _log.finer(
        'HTTP upload PUT started len=$uploadLength '
        'headers=${safeHeaders.join(',')}$headerSuffix',
      );
      await upload._file
          .openRead()
          .timeout(_httpUploadPutTimeout)
          .forEach(request.add);
      _log.finer(
        'HTTP upload PUT stream sent in ${stopwatch.elapsedMilliseconds}ms '
        'len=$uploadLength',
      );
      _requireAttachmentSession(operationEpoch);
      final response = await request.close().timeout(_httpUploadPutTimeout);
      final statusCode = response.statusCode;
      _log.finer(
        'HTTP upload PUT received status $statusCode '
        'after ${stopwatch.elapsedMilliseconds}ms',
      );
      final bodyBytes = await response
          .timeout(_httpUploadPutTimeout)
          .fold<List<int>>(<int>[], (buffer, data) {
            buffer.addAll(data);
            return buffer;
          });
      final success = statusCode >= 200 && statusCode < 300;
      if (!success) {
        _log.warning(
          'HTTP upload failed with status $statusCode '
          '(bodyLen=${bodyBytes.length})',
        );
        throw XmppMessageException();
      }
      _log.finer(
        'HTTP upload PUT completed with $statusCode '
        'in ${stopwatch.elapsedMilliseconds}ms '
        'bodyLen=${bodyBytes.length}',
      );
    } on TimeoutException {
      _log.warning(
        'HTTP upload timed out after ${_httpUploadPutTimeout.inSeconds}s',
      );
      throw XmppUploadUnavailableException();
    } catch (error, stackTrace) {
      _log.warning('HTTP upload failed.', error, stackTrace);
      rethrow;
    } finally {
      client.close();
      stopwatch.stop();
    }
  }

  Future<bool> reactToMessageLocally({
    required String chatId,
    required String messageId,
    required String emoji,
  }) async {
    final normalizedEmoji = emoji.trim();
    if (normalizedEmoji.isEmpty) return false;
    if (!isWithinUtf8ByteLimit(
      normalizedEmoji,
      maxBytes: maxReactionEmojiBytes,
    )) {
      return false;
    }
    final sender = myJid;
    if (sender == null) return false;
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(messageId, chatId: chatId),
    );
    if (message == null) return false;
    final existing = await _dbOpReturning<XmppDatabase, List<Reaction>>(
      (db) => db.getReactionsForMessageSender(
        messageId: message.stanzaID,
        senderJid: sender,
        chatId: message.chatId,
      ),
    );
    final emojis = existing.map((reaction) => reaction.emoji).toList();
    if (emojis.contains(normalizedEmoji)) {
      emojis.remove(normalizedEmoji);
    } else {
      if (emojis.length >= maxReactionEmojisPerMessage) {
        throw XmppReactionLimitException();
      }
      emojis.add(normalizedEmoji);
    }
    final sanitizedEmojis = emojis.clampReactionEmojis();
    await _dbOp<XmppDatabase>(
      (db) => db.replaceReactions(
        messageId: message.stanzaID,
        senderJid: sender,
        emojis: sanitizedEmojis,
        updatedAt: DateTime.timestamp(),
        identityVerified: true,
        chatId: message.chatId,
      ),
    );
    return true;
  }

  Future<bool> reactToMessage({
    required String chatId,
    required String messageId,
    required String emoji,
  }) async {
    final normalizedEmoji = emoji.trim();
    if (normalizedEmoji.isEmpty) return false;
    if (!isWithinUtf8ByteLimit(
      normalizedEmoji,
      maxBytes: maxReactionEmojiBytes,
    )) {
      return false;
    }
    final context = await _resolveXmppChatSendContext(chatId);
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(messageId, chatId: chatId),
    );
    if (message == null ||
        message.chatId != context.chatId ||
        message.isEmailBacked) {
      return false;
    }
    final resolvedChatType = context.chat.type;
    final sender = context.accountJid;
    final isGroupChat = resolvedChatType == ChatType.groupChat;
    final existing = await _dbOpReturning<XmppDatabase, List<Reaction>>(
      (db) => db.getReactionsForMessageSender(
        messageId: message.stanzaID,
        senderJid: sender,
        chatId: message.chatId,
      ),
    );
    final emojis = existing.map((reaction) => reaction.emoji).toList();
    final previousEmojis = List<String>.from(emojis);
    if (emojis.contains(normalizedEmoji)) {
      emojis.remove(normalizedEmoji);
    } else {
      if (emojis.length >= maxReactionEmojisPerMessage) {
        throw XmppReactionLimitException();
      }
      emojis.add(normalizedEmoji);
    }
    final sanitizedEmojis = emojis.clampReactionEmojis();
    if (isGroupChat && !message.hasMucReference) {
      return false;
    }
    await _sendReactionUpdate(
      message: message,
      emojis: sanitizedEmojis,
      previousEmojis: previousEmojis,
      chatType: resolvedChatType,
      context: context,
    );
    return true;
  }

  Future<Message?> loadMessageByStanzaId(
    String stanzaId, {
    required String chatId,
  }) async {
    return await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(stanzaId, chatId: chatId),
    );
  }

  Future<Message?> loadMessageByProtocolReferenceId(
    String messageId, {
    required String chatId,
  }) async {
    return await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByProtocolReferenceId(messageId, chatId: chatId),
    );
  }

  Future<Chat?> loadDraftQuoteSourceChat(
    DraftQuoteSnapshot snapshot, {
    String? chatId,
  }) async {
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => chatId == null
          ? db.getAccountChat(
              accountJid: snapshot.sourceAccountJid,
              peerJid: snapshot.sourcePeerJid,
            )
          : db.getChat(chatId),
    );
    if (chat == null || !snapshot.isFromChat(chat)) return null;
    return chat;
  }

  Future<Message?> loadMessageByDraftQuoteTarget(
    DraftQuoteTarget target, {
    String? chatId,
  }) async {
    final snapshot = target.snapshot;
    final String? sourceChatId;
    if (snapshot == null) {
      sourceChatId = chatId;
    } else {
      final chat = await loadDraftQuoteSourceChat(snapshot, chatId: chatId);
      if (chat == null) return null;
      sourceChatId = chat.chatId;
    }
    final emailMessageId = target.emailMessageId;
    final emailAccountJid = target.emailAccountJid;
    if (emailMessageId != null && emailAccountJid != null) {
      final message = await _dbOpReturning<XmppDatabase, Message?>(
        (db) => db.getEmailMessageByWireIdentity(
          accountJid: emailAccountJid,
          emailMessageId: emailMessageId,
        ),
      );
      final normalizedChatId = sourceChatId?.trim();
      if (message == null ||
          !target.matchesSource(message) ||
          (normalizedChatId != null &&
              normalizedChatId.isNotEmpty &&
              message.chatId != normalizedChatId)) {
        return null;
      }
      return message;
    }
    final xmppReferenceId = target.xmppReferenceId;
    if (xmppReferenceId == null) {
      return null;
    }
    if (sourceChatId == null || sourceChatId.isEmpty) {
      return null;
    }
    final candidates = await _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getMessagesByProtocolReferenceIds([
        xmppReferenceId,
      ], chatId: sourceChatId!),
    );
    return candidates.where(target.matchesSource).singleOrNull;
  }

  Future<DraftQuoteTarget?> loadDraftQuoteTarget(
    DraftQuoteTarget target, {
    String? chatId,
  }) async {
    if (target.snapshot != null) return target;
    final message = await loadMessageByDraftQuoteTarget(target, chatId: chatId);
    if (message == null || message.retracted) return null;
    final chat = await loadChat(message.chatId);
    if (chat == null) return null;
    return DraftQuoteTarget.fromMessage(message: message, owningChat: chat);
  }

  Future<Message?> loadMessageByDeltaId(
    int deltaMessageId, {
    String? chatId,
  }) async {
    return _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByDeltaId(deltaMessageId, chatId: chatId),
    );
  }

  Future<List<Message>> loadMessagesByProtocolReferenceIds(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    return _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getMessagesByProtocolReferenceIds(messageIds, chatId: chatId),
    );
  }

  Stream<List<Message>> messagesByProtocolReferenceIdsStream(
    Iterable<String> messageIds, {
    required String chatId,
  }) => createSingleItemStream<List<Message>, XmppDatabase>(
    watchFunction: (db) async =>
        db.watchMessagesByProtocolReferenceIds(messageIds, chatId: chatId),
  );

  Future<List<Message>> loadEmailMessagesByRfcGroup(Message message) async {
    final originId = message.originID?.trim();
    if (originId == null || originId.isEmpty || !message.isEmailBacked) {
      return [message];
    }
    final messages = await _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getEmailMessagesByRfcGroup(
        chatId: message.chatId,
        originID: originId,
      ),
    );
    final groupedMessages = messages
        .where(message.hasSameEmailRfcGroup)
        .toList(growable: false);
    if (groupedMessages.isEmpty) {
      return [message];
    }
    return groupedMessages;
  }

  Future<List<PinnedMessageAggregate>> loadPinnedMessages(String chatId) async {
    final normalizedChat = _normalizedChatId(chatId);
    final selfPinnerJid = _selfPinnerJid();
    if (normalizedChat == null || selfPinnerJid == null) {
      return const <PinnedMessageAggregate>[];
    }
    await _ensureLegacyPinnedMessagesMigrated(selfPinnerJid);
    return _dbOpReturning<XmppDatabase, List<PinnedMessageAggregate>>(
      (db) => db.getPinnedMessageAggregates(
        chatId: normalizedChat,
        selfPinnerJid: selfPinnerJid,
      ),
    );
  }

  Future<void> markMessagesDisplayedLocally({
    required Iterable<Message> messages,
    required String chatId,
    String? selfJid,
    String? emailSelfJid,
  }) async {
    await _markMessagesDisplayedLocallyAndCount(
      messages: messages,
      chatId: chatId,
      selfJid: selfJid,
      emailSelfJid: emailSelfJid,
    );
  }

  Future<int> _markMessagesDisplayedLocallyAndCount({
    required Iterable<Message> messages,
    required String chatId,
    String? selfJid,
    String? emailSelfJid,
    bool includeEmailBacked = true,
  }) async {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) {
      SafeLogging.profileTrace(
        'chat.displayedMark',
        'skip',
        fields: <String, Object?>{'reason': 'emptyChatJid'},
      );
      return 0;
    }
    final messageList = messages.toList(growable: false);
    final messageIds = messageList
        .map((message) => message.stanzaID)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (messageIds.isEmpty) {
      SafeLogging.profileTrace(
        'chat.displayedMark',
        'skip',
        fields: <String, Object?>{
          'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
          'candidateCount': messageList.length,
          'reason': 'emptyMessageIds',
        },
      );
      return 0;
    }
    final stopwatch = Stopwatch()..start();
    var path = 'unknown';
    SafeLogging.profileTrace(
      'chat.displayedMark',
      'start',
      fields: <String, Object?>{
        'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
        'candidateCount': messageList.length,
        'messageCount': messageIds.length,
        'candidateHash': SafeLogging.profileFingerprint(jsonEncode(messageIds)),
      },
    );
    var updatedRows = 0;
    var repairRequested = false;
    await _dbOp<XmppDatabase>((db) async {
      if (db is XmppDrift) {
        path = 'driftUpdate';
        final query = db.update(db.messages)
          ..where(
            (tbl) =>
                tbl.chatId.equals(normalizedChatId) &
                tbl.stanzaID.isIn(messageIds) &
                tbl.displayed.equals(false),
          );
        if (!includeEmailBacked) {
          query.where(
            (tbl) => tbl.deltaChatId.isNull() & tbl.deltaMsgId.isNull(),
          );
        }
        updatedRows = await query.write(
          const MessagesCompanion(displayed: Value(true)),
        );
      } else {
        path = 'database';
        updatedRows = messageList.any((message) => !message.displayed) ? 1 : 0;
        for (final id in messageIds) {
          await db.markMessageDisplayed(id, chatId: normalizedChatId);
        }
      }
      repairRequested = true;
      await db.repairUnreadCountForChat(normalizedChatId);
    });
    SafeLogging.profileTrace(
      'chat.displayedMark',
      'end',
      fields: <String, Object?>{
        'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
        'path': path,
        'candidateCount': messageList.length,
        'messageCount': messageIds.length,
        'updatedRows': updatedRows,
        'repairRequested': repairRequested,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    return updatedRows;
  }

  Future<XmppDisplayedThroughResult> markVisibleXmppMessagesDisplayed({
    required Iterable<Message> messages,
    required String chatId,
    required ChatType chatType,
    required XmppDisplayedMarkerPolicy markerPolicy,
    String? myOccupantJid,
  }) async {
    final normalizedChatId = chatId.trim();
    final messageList = messages.toList(growable: false);
    if (normalizedChatId.isEmpty) {
      return const XmppDisplayedThroughResult(
        anchorId: null,
        updatedRows: 0,
        markerStatus: XmppReadMarkerSyncStatus.skipped,
      );
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(normalizedChatId),
    );
    final accountJid = normalizedBareAddressValue(chat?.accountJid);
    final peerJid = normalizedBareAddressValue(chat?.peerJid);
    if (accountJid == null || peerJid == null) {
      return const XmppDisplayedThroughResult(
        anchorId: null,
        updatedRows: 0,
        markerStatus: XmppReadMarkerSyncStatus.skipped,
      );
    }
    if (chatType == ChatType.groupChat) {
      final stopwatch = Stopwatch()..start();
      final updatedRows = await _markMessagesDisplayedLocallyAndCount(
        messages: _visibleIncomingXmppMessages(
          messages: messageList,
          chatId: normalizedChatId,
          chatType: chatType,
          accountJid: accountJid,
          peerJid: peerJid,
          myOccupantJid: myOccupantJid,
        ),
        chatId: normalizedChatId,
        selfJid: accountJid,
        includeEmailBacked: false,
      );
      SafeLogging.profileTrace(
        'chat.xmppDisplayedThrough',
        'end',
        fields: <String, Object?>{
          'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
          'candidateCount': messageList.length,
          'anchorHash': null,
          'updatedRows': updatedRows,
          'markerStatus': XmppReadMarkerSyncStatus.skipped.name,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return XmppDisplayedThroughResult(
        anchorId: null,
        updatedRows: updatedRows,
        markerStatus: XmppReadMarkerSyncStatus.skipped,
      );
    }
    final anchor = await _newestVisibleIncomingXmppAnchor(
      messages: messageList,
      chatId: normalizedChatId,
      chatType: chatType,
      accountJid: accountJid,
      peerJid: peerJid,
      myOccupantJid: myOccupantJid,
    );
    if (anchor == null) {
      return const XmppDisplayedThroughResult(
        anchorId: null,
        updatedRows: 0,
        markerStatus: XmppReadMarkerSyncStatus.skipped,
      );
    }
    final anchorId = anchor.stanzaID;
    final markerId = anchor.markerId(isGroupChat: false);
    if (markerPolicy == XmppDisplayedMarkerPolicy.defer) {
      SafeLogging.profileTrace(
        'chat.xmppDisplayedThrough',
        'end',
        fields: <String, Object?>{
          'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
          'candidateCount': messageList.length,
          'anchorHash': SafeLogging.profileFingerprint(anchorId),
          'updatedRows': 0,
          'markerStatus': XmppReadMarkerSyncStatus.notRequested.name,
          'deferred': true,
          'elapsedMs': 0,
        },
      );
      return XmppDisplayedThroughResult(
        anchorId: anchorId,
        updatedRows: 0,
        markerStatus: XmppReadMarkerSyncStatus.notRequested,
      );
    }
    final stopwatch = Stopwatch()..start();
    final updatedRows = await _dbOpReturning<XmppDatabase, int>((db) {
      return db.markMessagesStatusThrough(
        messageId: anchorId,
        chatId: normalizedChatId,
        senderJid: anchor.senderJid,
        acked: true,
        received: true,
        displayed: true,
        includeEmailBacked: false,
      );
    });
    if (updatedRows > 0) {
      await _updateUnreadCountForChat(normalizedChatId);
      if (sameBareAddress(accountJid, myJid)) {
        fireAndForget(
          () => _publishMdsDisplayedForChat(normalizedChatId),
          operationName: 'MessageService.publishMdsDisplayedForVisibleMessages',
        );
      }
    }
    final markerStatus =
        updatedRows > 0 &&
            markerId != null &&
            markerPolicy == XmppDisplayedMarkerPolicy.sendOrQueue
        ? await _sendReadMarkerForDisplayedThrough(
            chatId: normalizedChatId,
            stanzaId: markerId,
          )
        : XmppReadMarkerSyncStatus.notRequested;
    SafeLogging.profileTrace(
      'chat.xmppDisplayedThrough',
      'end',
      fields: <String, Object?>{
        'chatHash': SafeLogging.profileFingerprint(normalizedChatId),
        'candidateCount': messageList.length,
        'anchorHash': SafeLogging.profileFingerprint(anchorId),
        'updatedRows': updatedRows,
        'markerStatus': markerStatus.name,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    return XmppDisplayedThroughResult(
      anchorId: anchorId,
      updatedRows: updatedRows,
      markerStatus: markerStatus,
    );
  }

  Future<void> _repairMdsDisplayedSnapshot({
    required Map<String, MdsDisplayedPayload> remoteByPeer,
    required MdsDisplayedPubSubManager manager,
  }) async {
    final accountJid = myJid;
    if (accountJid == null) {
      return;
    }
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(),
    );
    for (final chat in chats) {
      if (chat.archived ||
          chat.isDetachedArchive ||
          chat.type != ChatType.chat ||
          !chat.ownsXmppAccount(accountJid)) {
        continue;
      }
      final local =
          await _dbOpReturning<
            XmppDatabase,
            ({MdsDisplayedPayload payload, Message message})?
          >((db) async {
            final frontier = await _localMdsPublishFrontierForChat(db, chat);
            if (frontier == null ||
                await _isStoredMdsCursorStrictlyAheadOfLocalFrontier(
                  db,
                  frontier,
                )) {
              return null;
            }
            return frontier;
          });
      if (local == null) {
        continue;
      }
      var remote = remoteByPeer[local.payload.itemId];
      if (remote == null) {
        final check = await manager.readItem(local.payload.itemId);
        if (myJid != accountJid || !check.success) continue;
        remote = check.item;
      }
      if (remote != null &&
          !await _isLocalMdsDisplayedCursorNewerThanRemote(
            remote: remote,
            local: local,
          )) {
        continue;
      }
      final published = await manager.publishDisplayed(local.payload);
      if (published) {
        await _saveMdsDisplayedCursor(local);
      }
    }
  }

  Future<void> _publishMdsDisplayedForChat(String chatId) async {
    try {
      final normalizedChatId = chatId.trim();
      final accountJid = myJid;
      if (normalizedChatId.isEmpty ||
          !_connection.hasConnectionSettings ||
          accountJid == null) {
        return;
      }
      final local =
          await _dbOpReturning<
            XmppDatabase,
            ({MdsDisplayedPayload payload, Message message})?
          >((db) async {
            final chat = await db.getChat(normalizedChatId);
            if (chat == null ||
                chat.archived ||
                chat.isDetachedArchive ||
                chat.type != ChatType.chat ||
                !chat.ownsXmppAccount(accountJid)) {
              return null;
            }
            final frontier = await _localMdsPublishFrontierForChat(db, chat);
            if (frontier == null ||
                await _isStoredMdsCursorAtOrAheadOfLocalFrontier(
                  db,
                  frontier,
                )) {
              return null;
            }
            return frontier;
          });
      if (local == null) {
        return;
      }
      final manager = _mdsDisplayedManager;
      if (manager == null) {
        return;
      }
      await manager.ensureNode();
      await manager.subscribe();
      final remote = manager.cache[local.payload.itemId];
      if (remote != null &&
          !await _isLocalMdsDisplayedCursorNewerThanRemote(
            remote: remote,
            local: local,
          )) {
        return;
      }
      final published = await manager.publishDisplayed(local.payload);
      if (!published) {
        return;
      }
      await _saveMdsDisplayedCursor(local);
    } on XmppAbortedException {
      return;
    }
  }

  Future<void> _applyMdsDisplayedPayload(MdsDisplayedPayload payload) async {
    final accountJid = myJid;
    if (accountJid == null) return;
    if (isInternalArchiveStorageJid(payload.itemId)) {
      await _mdsDisplayedManager?.retractDisplayed(payload.itemId);
      return;
    }
    final normalized = _normalizedMdsDisplayedPayload(payload);
    if (normalized == null) return;
    final peerJid = normalized.itemId;
    final result =
        await _dbOpReturning<
          XmppDatabase,
          ({bool resolved, String? updatedChatId})
        >((db) async {
          final chat = await db.getAccountChat(
            accountJid: accountJid,
            peerJid: peerJid,
          );
          if (chat == null) {
            return (resolved: false, updatedChatId: null);
          }
          if (chat.type != ChatType.chat ||
              chat.isDetachedArchive ||
              !chat.ownsXmppAccount(accountJid)) {
            return (resolved: true, updatedChatId: null);
          }
          final target = await db.getMessageByServerStanzaId(
            chatId: chat.chatId,
            serverStanzaId: normalized.serverStanzaId,
            serverStanzaBy: normalized.serverStanzaBy,
          );
          if (target == null) {
            return (resolved: false, updatedChatId: null);
          }
          final local = await _effectiveMdsDisplayedCursorForChat(db, chat);
          if (local != null) {
            final comparison = await db.compareChatMessageTimelineOrder(
              chatId: chat.chatId,
              leftMessageId: target.stanzaID,
              rightMessageId: local.stanzaID,
            );
            if (comparison == null || comparison <= 0) {
              return (resolved: true, updatedChatId: null);
            }
          }
          final updatedRows = await db.markMessagesStatusThrough(
            messageId: target.stanzaID,
            chatId: chat.chatId,
            senderJid: peerJid,
            displayed: true,
            includeEmailBacked: false,
          );
          await db.upsertMdsDisplayedCursor(
            chatId: chat.chatId,
            serverStanzaId: normalized.serverStanzaId,
            serverStanzaBy: normalized.serverStanzaBy,
            messageStanzaId: target.stanzaID,
          );
          return (
            resolved: true,
            updatedChatId: updatedRows > 0 ? chat.chatId : null,
          );
        });
    if (!result.resolved) {
      _pendingMdsDisplayedByPeer[peerJid] = normalized;
      return;
    }
    _pendingMdsDisplayedByPeer.remove(peerJid);
    if (result.updatedChatId case final chatId?) {
      await _updateUnreadCountForChat(chatId);
    }
  }

  Future<void> _applyPendingMdsDisplayedForChat(Chat chat) async {
    if (_pendingMdsDisplayedByPeer.isEmpty ||
        chat.type != ChatType.chat ||
        chat.isDetachedArchive) {
      return;
    }
    final peerJid = MessageTransport.xmpp.addressKey(chat.peerJid);
    if (peerJid == null) return;
    final pending = _pendingMdsDisplayedByPeer[peerJid];
    if (pending == null) return;
    final account = myJid;
    if (!protocolActionsReady ||
        account == null ||
        !chat.ownsXmppAccount(account)) {
      return;
    }
    final target = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByServerStanzaId(
        chatId: chat.chatId,
        serverStanzaId: pending.serverStanzaId,
        serverStanzaBy: pending.serverStanzaBy,
      ),
    );
    if (target == null ||
        myJid != account ||
        !identical(_pendingMdsDisplayedByPeer[peerJid], pending)) {
      return;
    }
    final read = await _mdsDisplayedManager?.readItem(pending.itemId);
    if (myJid != account ||
        read == null ||
        !read.success ||
        !identical(_pendingMdsDisplayedByPeer[peerJid], pending)) {
      return;
    }
    _pendingMdsDisplayedByPeer.remove(peerJid);
    if (read.item case final current?) await _applyMdsDisplayedPayload(current);
  }

  Future<bool> _isLocalMdsDisplayedCursorNewerThanRemote({
    required MdsDisplayedPayload remote,
    required ({MdsDisplayedPayload payload, Message message}) local,
  }) async {
    final normalizedRemote = _normalizedMdsDisplayedPayload(remote);
    if (normalizedRemote == null) {
      return true;
    }
    if (normalizedRemote.itemId != local.payload.itemId) return false;
    final result = await _dbOpReturning<XmppDatabase, bool>((db) async {
      final remoteTarget = await db.getMessageByServerStanzaId(
        chatId: local.message.chatId,
        serverStanzaId: normalizedRemote.serverStanzaId,
        serverStanzaBy: normalizedRemote.serverStanzaBy,
      );
      if (remoteTarget == null) {
        _pendingMdsDisplayedByPeer[normalizedRemote.itemId] = normalizedRemote;
        return false;
      }
      final comparison = await db.compareChatMessageTimelineOrder(
        chatId: local.message.chatId,
        leftMessageId: local.message.stanzaID,
        rightMessageId: remoteTarget.stanzaID,
      );
      return comparison == 1;
    });
    return result;
  }

  Future<void> _saveMdsDisplayedCursor(
    ({MdsDisplayedPayload payload, Message message}) local,
  ) async {
    final normalized = _normalizedMdsDisplayedPayload(local.payload);
    if (normalized == null) {
      return;
    }
    await _dbOp<XmppDatabase>(
      (db) => db.upsertMdsDisplayedCursor(
        chatId: local.message.chatId,
        serverStanzaId: normalized.serverStanzaId,
        serverStanzaBy: normalized.serverStanzaBy,
        messageStanzaId: local.message.stanzaID,
      ),
    );
  }

  Future<bool> _isStoredMdsCursorAtOrAheadOfLocalFrontier(
    XmppDatabase db,
    ({MdsDisplayedPayload payload, Message message}) local,
  ) async {
    final comparison = await _compareStoredMdsCursorToLocalFrontier(db, local);
    return comparison == null || comparison >= 0;
  }

  Future<bool> _isStoredMdsCursorStrictlyAheadOfLocalFrontier(
    XmppDatabase db,
    ({MdsDisplayedPayload payload, Message message}) local,
  ) async {
    final comparison = await _compareStoredMdsCursorToLocalFrontier(db, local);
    return comparison == null || comparison > 0;
  }

  Future<int?> _compareStoredMdsCursorToLocalFrontier(
    XmppDatabase db,
    ({MdsDisplayedPayload payload, Message message}) local,
  ) async {
    final stored = await _storedMdsDisplayedMessage(db, local.message.chatId);
    if (stored == null) return -1;
    return db.compareChatMessageTimelineOrder(
      chatId: local.message.chatId,
      leftMessageId: stored.stanzaID,
      rightMessageId: local.message.stanzaID,
    );
  }

  Future<({MdsDisplayedPayload payload, Message message})?>
  _localMdsPublishFrontierForChat(XmppDatabase db, Chat chat) async {
    final accountJid = myJid;
    if (accountJid == null ||
        chat.type != ChatType.chat ||
        !chat.ownsXmppAccount(accountJid)) {
      return null;
    }
    final peerJid = MessageTransport.xmpp.addressKey(chat.peerJid);
    if (peerJid == null) return null;
    final inbound = await db.getLatestDisplayedInboundMdsFrontier(
      chatId: chat.chatId,
      senderJid: peerJid,
    );
    if (inbound == null) return null;
    final payload = _mdsDisplayedPayloadForMessage(peerJid, inbound);
    if (payload == null) return null;
    return (payload: payload, message: inbound);
  }

  Future<Message?> _effectiveMdsDisplayedCursorForChat(
    XmppDatabase db,
    Chat chat,
  ) async {
    final stored = await _storedMdsDisplayedMessage(db, chat.chatId);
    final inbound = await _localMdsPublishFrontierForChat(db, chat);
    if (stored == null) return inbound?.message;
    if (inbound == null) return stored;
    final comparison = await db.compareChatMessageTimelineOrder(
      chatId: chat.chatId,
      leftMessageId: stored.stanzaID,
      rightMessageId: inbound.message.stanzaID,
    );
    return comparison == null || comparison >= 0 ? stored : inbound.message;
  }

  Future<Message?> _storedMdsDisplayedMessage(
    XmppDatabase db,
    String chatId,
  ) async {
    final stored = await db.getMdsDisplayedCursor(chatId);
    if (stored == null ||
        stored.serverStanzaId.trim().isEmpty ||
        !sameBareAddress(stored.serverStanzaBy, myJid)) {
      return null;
    }
    return stored.message;
  }

  MdsDisplayedPayload? _mdsDisplayedPayloadForMessage(
    String peerJid,
    Message message,
  ) {
    final serverStanzaId = message.serverStanzaId?.trim();
    final serverStanzaBy = message.serverStanzaBy?.trim();
    if (serverStanzaId == null ||
        serverStanzaId.isEmpty ||
        serverStanzaBy == null ||
        serverStanzaBy.isEmpty) {
      return null;
    }
    return _normalizedMdsDisplayedPayload(
      MdsDisplayedPayload(
        chatId: peerJid,
        serverStanzaId: serverStanzaId,
        serverStanzaBy: serverStanzaBy,
      ),
    );
  }

  MdsDisplayedPayload? _normalizedMdsDisplayedPayload(
    MdsDisplayedPayload payload,
  ) {
    final accountJid = myJid;
    if (accountJid == null || accountJid.isEmpty) {
      return null;
    }
    if (isInternalArchiveStorageJid(payload.itemId)) {
      return null;
    }
    final peerJid = MessageTransport.xmpp.addressKey(payload.itemId);
    final serverStanzaBy = MessageTransport.xmpp.addressKey(
      payload.serverStanzaBy,
    );
    final serverStanzaId = payload.serverStanzaId.trim();
    if (peerJid == null ||
        serverStanzaId.isEmpty ||
        serverStanzaBy == null ||
        !sameNormalizedAddressValue(serverStanzaBy, accountJid)) {
      return null;
    }
    return MdsDisplayedPayload(
      chatId: peerJid,
      serverStanzaId: serverStanzaId,
      serverStanzaBy: serverStanzaBy,
    );
  }

  Future<Message?> _newestVisibleIncomingXmppAnchor({
    required Iterable<Message> messages,
    required String chatId,
    required ChatType chatType,
    required String accountJid,
    required String peerJid,
    required String? myOccupantJid,
  }) async {
    final candidates = _visibleIncomingXmppMessages(
      messages: messages,
      chatId: chatId,
      chatType: chatType,
      accountJid: accountJid,
      peerJid: peerJid,
      myOccupantJid: myOccupantJid,
    ).toList(growable: false);
    if (candidates.isEmpty) {
      return null;
    }
    return _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getNewestChatMessageByReferenceIds(
        chatId: chatId,
        referenceIds: candidates.expand((message) => message.referenceIds),
        includeEmailBacked: false,
      ),
    );
  }

  Iterable<Message> _visibleIncomingXmppMessages({
    required Iterable<Message> messages,
    required String chatId,
    required ChatType chatType,
    required String accountJid,
    required String peerJid,
    required String? myOccupantJid,
  }) sync* {
    for (final message in messages) {
      if (message.trimmedStanzaId == null ||
          message.isEmailBacked ||
          message.chatId != chatId ||
          !message.countsTowardUnread(
            accountJid: accountJid,
            peerJid: peerJid,
            isGroupChat: chatType == ChatType.groupChat,
            myOccupantJid: myOccupantJid,
          )) {
        continue;
      }
      yield message;
    }
  }

  Future<void> markMessageManualSendAgain({
    required String chatId,
    required String stanzaId,
    required String sendAgainStanzaId,
  }) async {
    final normalizedStanzaId = stanzaId.trim();
    final normalizedSendAgainStanzaId = sendAgainStanzaId.trim();
    if (normalizedStanzaId.isEmpty || normalizedSendAgainStanzaId.isEmpty) {
      return;
    }
    await _dbOp<XmppDatabase>(
      (db) => db.markMessageManualSendAgain(
        stanzaId: normalizedStanzaId,
        sendAgainStanzaId: normalizedSendAgainStanzaId,
        chatId: chatId,
      ),
    );
  }

  Future<bool> resendMessage(
    String messageId, {
    required String chatId,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final chat = await _requireWritableXmppChat(chatId);
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByStanzaID(messageId, chatId: chatId),
    );
    final normalizedHtml = message?.normalizedHtmlBody;
    final messageBody = message?.plainText ?? '';
    if (message == null ||
        message.chatId != chat.chatId ||
        message.manualSendAgainStanzaID != null) {
      return false;
    }
    Message? quoted;
    final storedReplyId = message.storedReplyId;
    if (storedReplyId != null) {
      quoted = await loadMessageByProtocolReferenceId(
        storedReplyId,
        chatId: message.chatId,
      );
    }
    if (messageBody.isEmpty &&
        message.subject?.trim().isNotEmpty != true &&
        normalizedHtml == null &&
        quoted == null) {
      return false;
    }
    String? retryOfStanzaId;
    if (!message.error.isNone &&
        chat.type == ChatType.chat &&
        !message.isEmailBacked &&
        message.pseudoMessageType == null &&
        message.fileMetadataID == null &&
        (await loadMessageAttachments(
          message.stanzaID,
          chatId: chat.chatId,
        )).isEmpty) {
      if (message.senderJid != chat.accountJid || message.retracted) {
        return false;
      }
      retryOfStanzaId = message.stanzaID;
    }
    final context = await _resolveXmppChatSendContext(chat.chatId);
    await _sendOutboundMessageWithContext(
      context: context,
      stanzaId: context.connection.generateId(),
      retryOfStanzaId: retryOfStanzaId,
      noStore: message.noStore,
      text: messageBody,
      subject: message.subject,
      htmlBody: normalizedHtml,
      quotedMessage: quoted,
      forwarded: message.isForwarded,
      forwardedFromJid: message.forwardedFromJid,
      forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
      onLocalMessageStored: onLocalMessageStored,
    );
    return true;
  }

  Future<bool> _canSendChatMarkers({
    required String to,
    required String accountJid,
    required ChatType chatType,
  }) async {
    if (isInternalArchiveStorageJid(to)) return false;
    if (chatType == ChatType.groupChat) return false;
    if (sameNormalizedAddressValue(to, accountJid)) return false;
    return true;
  }

  Future<void> sendReadMarker({
    required String chatId,
    required String stanzaId,
  }) async {
    await _sendReadMarkerForDisplayedThrough(
      chatId: chatId,
      stanzaId: stanzaId,
    );
  }

  Future<XmppReadMarkerSyncStatus> _sendReadMarkerForDisplayedThrough({
    required String chatId,
    required String stanzaId,
  }) async {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) return XmppReadMarkerSyncStatus.skipped;
    final chat = await _requireWritableXmppChat(normalizedChatId);
    final requestChat = await applyStoredChatSettings(chat);
    if (requestChat == null ||
        requestChat.isMessageRequest ||
        requestChat.spam) {
      return XmppReadMarkerSyncStatus.skipped;
    }
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    if (accountJid == null || peerJid == null) {
      return XmppReadMarkerSyncStatus.skipped;
    }
    if (!await _canSendChatMarkers(
      to: peerJid,
      accountJid: accountJid,
      chatType: chat.type,
    )) {
      return XmppReadMarkerSyncStatus.skipped;
    }
    final normalizedStanzaId = stanzaId.trim();
    if (normalizedStanzaId.isEmpty) {
      return XmppReadMarkerSyncStatus.skipped;
    }
    final pending = _PendingReadMarker(
      chatId: normalizedChatId,
      stanzaId: normalizedStanzaId,
    );
    final queuedBeforeSend = _pendingReadMarkersByChat[normalizedChatId];
    if (await _sendReadMarkerNow(pending)) {
      if (queuedBeforeSend != null &&
          identical(
            _pendingReadMarkersByChat[normalizedChatId],
            queuedBeforeSend,
          )) {
        _pendingReadMarkersByChat.remove(normalizedChatId);
      }
      return XmppReadMarkerSyncStatus.sent;
    }
    _queuePendingReadMarker(pending);
    return XmppReadMarkerSyncStatus.queued;
  }

  Future<bool> _sendReadMarkerNow(_PendingReadMarker pending) async {
    try {
      final chat = await loadChat(pending.chatId);
      if (chat == null || chat.isMessageRequest || chat.spam) return true;
      final context = await _resolveXmppChatSendContext(pending.chatId);
      return await context.connection.sendChatMarker(
        to: context.peerJid,
        stanzaID: pending.stanzaId,
        marker: mox.ChatMarker.displayed,
        messageType: _messageTypeChat,
        store: true,
      );
    } on XmppMessageException {
      return false;
    }
  }

  void _queuePendingReadMarker(_PendingReadMarker pending) {
    _pendingReadMarkersByChat[pending.chatId] = pending;
  }

  Future<void> _flushPendingReadMarkers({String? accountJid}) async {
    final entries = _pendingReadMarkersByChat.entries.toList(growable: false);
    for (final entry in entries) {
      final pending = entry.value;
      if (accountJid != null) {
        final pendingAccountJid = await _dbOpReturning<XmppDatabase, String?>(
          (db) async => normalizedBareAddressValue(
            (await db.getChat(pending.chatId))?.accountJid,
          ),
        );
        if (pendingAccountJid != accountJid) {
          continue;
        }
      }
      if (!await _sendReadMarkerNow(pending)) {
        continue;
      }
      if (identical(_pendingReadMarkersByChat[entry.key], pending)) {
        _pendingReadMarkersByChat.remove(entry.key);
      }
    }
  }

  Future<MamPageResult> fetchLatestFromArchive({
    required String jid,
    int pageSize = 50,
    bool isMuc = false,
  }) async =>
      _fetchMamPage(jid: jid, before: '', pageSize: pageSize, isMuc: isMuc);

  bool get isMamGlobalSyncInFlight => _mamGlobalSyncInFlight;

  String createChatArchiveSession() {
    final sessionId = const Uuid().v4();
    _chatMamSessions.putIfAbsent(sessionId, _newChatMamSession);
    return sessionId;
  }

  void disposeChatArchiveSession(String sessionId) {
    _chatMamSessions.remove(sessionId);
  }

  void resetChatArchiveSession({required String sessionId, Chat? chat}) {
    _chatMamSessions[sessionId] = _newChatMamSession(
      chatId: chat?.chatId.trim(),
    );
  }

  void _clearMamNegotiationState() {
    if (_hasMamNegotiatedStream ||
        _mamNegotiationResumed ||
        _mamGlobalSyncCompletedSinceConnect ||
        _mamGlobalSyncInFlight) {
      _log.info(
        'Clearing MAM negotiation state: '
        'negotiated=$_hasMamNegotiatedStream '
        'resumed=$_mamNegotiationResumed '
        'globalInFlight=$_mamGlobalSyncInFlight '
        'completedSinceConnect=$_mamGlobalSyncCompletedSinceConnect.',
      );
      _mamGlobalSyncOwner = null;
    }
    _hasMamNegotiatedStream = false;
    final abortWaiters = _mamStreamAbortWaiters.toList(growable: false);
    _mamStreamAbortWaiters.clear();
    for (final abortWaiter in abortWaiters) {
      if (!abortWaiter.isCompleted) {
        abortWaiter.completeError(XmppDisconnectedException());
      }
    }
    _mamNegotiationResumed = false;
    _mamGlobalSyncCompletedSinceConnect = false;
    _mamGlobalCalendarProcessingFailed = false;
    _mamGlobalArchiveReplayInterrupted = false;
  }

  bool _shouldSkipInitialMamSyncForChat(Chat chat) {
    if (chat.type != ChatType.chat) return false;
    if (!_hasMamNegotiatedStream) return false;
    return _mamGlobalSyncCompletedSinceConnect;
  }

  bool _shouldCatchUpFromMamOnConnect(Chat chat) {
    if (_mamPeerJid(chat) == null) return false;
    if (!_hasMamNegotiatedStream) return false;
    if (_mamNegotiationResumed) return false;
    return !_shouldSkipInitialMamSyncForChat(chat);
  }

  Future<bool> _canFetchMamForChat(Chat chat) async {
    final jid = _mamPeerJid(chat);
    if (jid == null) return false;
    return await _canFetchArchiveForChat(chatId: jid, chatType: chat.type);
  }

  Future<void> _catchUpAfterCarbons(int epoch) async {
    while (!_bootstrapRunAborted(epoch)) {
      if (!_mamCatchUpPendingCarbons ||
          !await _archiveBlocklistReady() ||
          _bootstrapRunAborted(epoch)) {
        return;
      }
      final active = _mamGlobalSyncFuture;
      if (active == null) {
        await syncGlobalMamCatchUp();
        return;
      }
      try {
        await _untilMamDisconnect(() => active);
      } on XmppDisconnectedException {
        return;
      }
    }
  }

  Future<MamGlobalSyncOutcome>? get _pendingMamBootstrap {
    final scheduled = _scheduledMamCatchUp;
    if (scheduled != null) {
      return scheduled.future
          .timeout(_mamQueryTimeout, onTimeout: () => null)
          .then<MamGlobalSyncOutcome>(
            (started) =>
                started == null ? MamGlobalSyncOutcome.failed : started.future,
          );
    }
    final active = _activeMamBootstrapResult;
    return active != null && !active.isCompleted ? active.future : null;
  }

  void _joinScheduledMamCatchUp() {
    final result = _activeMamBootstrapResult;
    if (result == null) return;
    _scheduledMamCatchUp?.complete(result);
    _scheduledMamCatchUp = null;
  }

  Future<MamGlobalSyncOutcome> syncGlobalMamCatchUpForRefresh({
    int pageSize = 50,
    Duration handoffTimeout = _mamHandoffTimeout,
  }) async {
    if (pageSize < 1) return MamGlobalSyncOutcome.failed;
    final report = XmppManualRefreshReport.current;
    final operation = report == null
        ? null
        : _mamGlobalSyncOwner ??
              (_pendingManualMamOperation ??=
                  XmppPubSubOperation.globalHistory());
    if (report != null && operation != null) {
      operation.join(report, emitXmppOperation);
    }
    report?.historyOperation = operation;
    try {
      return await _untilMamDisconnect(() {
        final sync =
            _pendingMamBootstrap ??
            _syncMamForNegotiatedStream(
              pageSize: pageSize,
              manualHandoffTimeout: handoffTimeout,
            );
        return sync.timeout(
          handoffTimeout,
          onTimeout: () {
            if (report != null) {
              report.historyOperation = operation?.waitTimeout;
            }
            return MamGlobalSyncOutcome.failed;
          },
        );
      });
    } on XmppDisconnectedException {
      return MamGlobalSyncOutcome.failed;
    } finally {
      if (report != null && identical(_pendingManualMamOperation, operation)) {
        _pendingManualMamOperation = null;
      }
    }
  }

  Future<MamGlobalSyncOutcome> _syncMamForNegotiatedStream({
    required int pageSize,
    Duration? manualHandoffTimeout,
  }) async {
    final runEpoch = _bootstrapOperationEpoch;
    if (!_hasMamNegotiatedStream || _bootstrapRunAborted(runEpoch)) {
      return MamGlobalSyncOutcome.failed;
    }
    if (!await _archiveBlocklistReady(retry: manualHandoffTimeout != null) ||
        _bootstrapRunAborted(runEpoch)) {
      return MamGlobalSyncOutcome.failed;
    }
    if (manualHandoffTimeout != null &&
        _mamNegotiationResumed &&
        _mamGlobalSyncCompletedSinceConnect &&
        !_mamCatchUpPendingCarbons &&
        !_mamGlobalSyncInFlight) {
      return MamGlobalSyncOutcome.skippedResumed;
    }
    while (_mamGlobalSyncOwner == null && _mamGlobalSyncFuture != null) {
      try {
        final previous = _mamGlobalSyncFuture!;
        await _untilMamDisconnect(
          () => manualHandoffTimeout == null
              ? previous
              : previous.timeout(manualHandoffTimeout),
        );
      } on TimeoutException {
        return MamGlobalSyncOutcome.failed;
      } on XmppException catch (error, stackTrace) {
        _log.fine('Previous stream archive sync failed.', error, stackTrace);
      }
      if (_bootstrapRunAborted(runEpoch)) return MamGlobalSyncOutcome.failed;
    }
    final active = _activeGlobalMamSync;
    if (active != null) return active;
    if (manualHandoffTimeout == null && _mamGlobalSyncCompletedSinceConnect) {
      return MamGlobalSyncOutcome.completed;
    }
    return syncGlobalMamCatchUp(pageSize: pageSize);
  }

  Future<bool> resolveMamSupport() async {
    await _resolveMamSupportForAccount();
    return !_mamSupportResolved || _mamSupported;
  }

  String? _mamPeerJid(Chat chat) {
    if (!_chatSupportsArchiveQueries(chat)) return null;
    return chat.peerJid;
  }

  Future<MamPageResult> fetchLatestFromArchiveForChat({
    required Chat chat,
    int pageSize = 50,
  }) async {
    final jid = _mamPeerJid(chat);
    if (jid == null || !await _canFetchMamForChat(chat)) {
      return const MamPageResult(complete: true);
    }
    return fetchLatestFromArchive(
      jid: jid,
      pageSize: pageSize,
      isMuc: chat.type == ChatType.groupChat,
    );
  }

  Future<void> hydrateLatestFromMamForChatSessionIfNeeded({
    required String sessionId,
    required Chat chat,
    required int desiredWindow,
    required MessageTimelineFilter filter,
    required bool visibleWindowEmpty,
    int pageSize = 50,
  }) async {
    final session = _chatMamSession(sessionId, chat: chat);
    return session.runArchiveOperation(
      () => _hydrateLatestFromMamForChatSessionIfNeeded(
        sessionId: sessionId,
        session: session,
        chat: chat,
        desiredWindow: desiredWindow,
        filter: filter,
        visibleWindowEmpty: visibleWindowEmpty,
        pageSize: pageSize,
      ),
    );
  }

  Future<void> _hydrateLatestFromMamForChatSessionIfNeeded({
    required String sessionId,
    required _ChatMamSession session,
    required Chat chat,
    required int desiredWindow,
    required MessageTimelineFilter filter,
    required bool visibleWindowEmpty,
    required int pageSize,
  }) async {
    if (!_chatMamSessionIsCurrent(sessionId, session) ||
        session.complete ||
        session.beforeId != null) {
      return;
    }
    if (!await _canFetchMamForChat(chat)) {
      return;
    }
    final jid = _mamPeerJid(chat);
    if (jid == null) {
      return;
    }
    final localCount = await countLocalMessages(
      jid: chat.chatId,
      filter: filter,
      includePseudoMessages: false,
    );
    if (!_chatMamSessionIsCurrent(sessionId, session)) return;
    if (chat.type != ChatType.groupChat &&
        !visibleWindowEmpty &&
        localCount >= desiredWindow) {
      return;
    }
    final latestResult = await _hydrateLatestFromMamForChatIfNeeded(
      chat: chat,
      currentLocalCount: localCount,
      desiredWindow: desiredWindow,
      filter: filter,
      catchUpCompleted: session.catchUpCompleted,
      pageSize: pageSize,
    );
    if (!_chatMamSessionIsCurrent(sessionId, session)) return;
    if (latestResult != null) session.applyPage(latestResult);
    session.catchUpCompleted = true;
  }

  String? _archiveIdForMessage(Chat chat, Message message) {
    if (chat.type == ChatType.groupChat) return message.trimmedMucStanzaId;
    if (!_mamSupported ||
        !sameNormalizedAddressValue(message.serverStanzaBy, chat.accountJid)) {
      return null;
    }
    return normalizeWireMessageReferenceValue(message.serverStanzaId);
  }

  Future<MamPageResult?> loadEarlierFromMamForChatSession({
    required String sessionId,
    required Chat chat,
    Message? oldestLoaded,
    int pageSize = 50,
  }) {
    final session = _chatMamSession(sessionId, chat: chat);
    return session.runArchiveOperation(() async {
      if (!_chatMamSessionIsCurrent(sessionId, session) || session.complete) {
        return null;
      }
      final jid = _mamPeerJid(chat);
      if (jid == null || !await _canFetchMamForChat(chat)) return null;
      if (!_chatMamSessionIsCurrent(sessionId, session)) return null;
      var beforeId = session.beforeId;
      DateTime? end;
      if (beforeId == null && oldestLoaded != null) {
        if (oldestLoaded.chatId != chat.chatId || oldestLoaded.isEmailBacked) {
          return null;
        }
        beforeId = _archiveIdForMessage(chat, oldestLoaded);
        if (beforeId == null) end = oldestLoaded.archiveTimestamp;
      }
      final MamPageResult result;
      if (beforeId == null) {
        result = await _fetchMamPage(
          jid: jid,
          before: '',
          end: end,
          pageSize: pageSize,
          isMuc: chat.type == ChatType.groupChat,
        );
      } else {
        result = await fetchBeforeFromArchive(
          jid: jid,
          before: beforeId,
          pageSize: pageSize,
          isMuc: chat.type == ChatType.groupChat,
        );
      }
      if (!_chatMamSessionIsCurrent(sessionId, session)) return null;
      session.applyPage(result, before: beforeId);
      return result;
    });
  }

  Future<MamPageResult> fetchSinceFromArchiveForChat({
    required Chat chat,
    required DateTime since,
    int pageSize = 50,
    String? after,
  }) async {
    final jid = _mamPeerJid(chat);
    if (jid == null || !await _canFetchMamForChat(chat)) {
      return const MamPageResult(complete: true);
    }
    return fetchSinceFromArchive(
      jid: jid,
      since: since,
      pageSize: pageSize,
      isMuc: chat.type == ChatType.groupChat,
      after: after,
    );
  }

  Future<MamPageResult> fetchWindowFromArchiveForChat({
    required Chat chat,
    required DateTime start,
    required DateTime end,
    int pageSize = 50,
    String? after,
  }) async {
    final jid = _mamPeerJid(chat);
    if (jid == null || !await _canFetchMamForChat(chat)) {
      return const MamPageResult(complete: true);
    }
    return _fetchMamPage(
      jid: jid,
      start: start,
      end: end,
      pageSize: pageSize,
      isMuc: chat.type == ChatType.groupChat,
      after: after,
    );
  }

  Future<void> verifyUnackedMessagesFromMamForChat({
    required Chat chat,
    required Iterable<Message> candidates,
    int pageSize = 50,
  }) async {
    final candidateMessages = candidates
        .where((message) => message.timestamp != null)
        .toList(growable: false);
    if (candidateMessages.isEmpty) {
      return;
    }
    DateTime oldest = candidateMessages.first.timestamp!.toUtc();
    DateTime newest = oldest;
    final candidateIds = <String>{};
    for (final message in candidateMessages) {
      final stanzaId = message.trimmedStanzaId;
      if (stanzaId != null) {
        candidateIds.add(stanzaId);
      }
      final timestamp = message.timestamp!.toUtc();
      if (timestamp.isBefore(oldest)) {
        oldest = timestamp;
      }
      if (timestamp.isAfter(newest)) {
        newest = timestamp;
      }
    }
    if (candidateIds.isEmpty) {
      return;
    }
    final start = oldest.subtract(const Duration(seconds: 30));
    final end = newest.add(const Duration(seconds: 30));
    String? afterId;
    while (true) {
      final result = await fetchWindowFromArchiveForChat(
        chat: chat,
        start: start,
        end: end,
        pageSize: pageSize,
        after: afterId,
      );
      if (result.complete) {
        return;
      }
      final nextAfterId = result.lastId ?? afterId;
      if (nextAfterId == null || nextAfterId == afterId) {
        return;
      }
      if (await _mamVerificationCandidatesResolved(
        candidateIds,
        chatId: chat.chatId,
      )) {
        return;
      }
      afterId = nextAfterId;
    }
  }

  Future<bool> _mamVerificationCandidatesResolved(
    Set<String> candidateIds, {
    required String chatId,
  }) async {
    final messages = await loadMessagesByProtocolReferenceIds(
      candidateIds,
      chatId: chatId,
    );
    if (messages.isEmpty) {
      return false;
    }
    final resolvedCandidateIds = <String>{};
    for (final message in messages) {
      final stanzaId = message.trimmedStanzaId;
      if (stanzaId == null || !candidateIds.contains(stanzaId)) {
        continue;
      }
      if (message.acked || message.received || message.displayed) {
        resolvedCandidateIds.add(stanzaId);
      }
    }
    return resolvedCandidateIds.length == candidateIds.length;
  }

  bool canRefreshChatFromMam(Chat chat) =>
      protocolActionsReady &&
      _mamSupported &&
      chat.type == ChatType.chat &&
      _mamPeerJid(chat) != null;

  Future<void> refreshChatFromMamForSession({
    required String sessionId,
    required Chat chat,
    int pageSize = 50,
  }) {
    final session = _chatMamSession(sessionId, chat: chat);
    final epoch = _bootstrapOperationEpoch;
    bool current() =>
        _chatMamSessionIsCurrent(sessionId, session) &&
        !_bootstrapRunAborted(epoch) &&
        canRefreshChatFromMam(chat);
    return session.runArchiveOperation(() async {
      if (!current()) throw XmppAbortedException();
      final since = await _verifiedMamTimestamp();
      final cursor = since == null ? await _loadMamGlobalLastId() : null;
      final latestOnly =
          since == null &&
          cursor == null &&
          !await _dbOpReturning<XmppStateStore, bool>(
            (store) =>
                store.read(key: _mamScopedKey(_mamForwardFromStartKeyName)) ==
                true,
          );
      if (!current()) throw XmppAbortedException();
      final peer = _mamPeerJid(chat);
      if (peer == null) throw XmppAbortedException();
      Future<MamPageResult> read(String? after) => _fetchMamPage(
        jid: peer,
        pageSize: pageSize,
        start: since,
        before: latestOnly ? '' : null,
        after: after,
        confirmSaved: true,
      );
      if (latestOnly) {
        await read(null);
        if (!current()) throw XmppAbortedException();
        return;
      }
      await catchUpMamPages(read, isCurrent: current, initialAfter: cursor);
    });
  }

  Future<void> catchUpChatFromMamOnConnectForSession({
    required String sessionId,
    required Chat chat,
    int pageSize = 50,
  }) {
    final session = _chatMamSession(sessionId, chat: chat);
    return session.runArchiveOperation(() async {
      if (!_chatMamSessionIsCurrent(sessionId, session)) return;
      session.catchUpCompleted = false;
      if (_shouldCatchUpFromMamOnConnect(chat)) {
        final lastSeen = await loadArchiveCursorTimestamp(chat.chatId);
        if (!_chatMamSessionIsCurrent(sessionId, session)) return;
        if (lastSeen != null) {
          await _catchUpChatFromMam(
            chat: chat,
            since: lastSeen,
            pageSize: pageSize,
          );
        }
      }
      if (_chatMamSessionIsCurrent(sessionId, session)) {
        session.catchUpCompleted = true;
      }
    });
  }

  Future<MamPageResult?> _hydrateLatestFromMamForChatIfNeeded({
    required Chat chat,
    required int currentLocalCount,
    required int desiredWindow,
    required MessageTimelineFilter filter,
    required bool catchUpCompleted,
    int pageSize = 50,
  }) async {
    if (_shouldSkipInitialMamSyncForChat(chat)) {
      return null;
    }
    if (!await _canFetchMamForChat(chat)) {
      return null;
    }
    if (chat.type != ChatType.groupChat && currentLocalCount >= desiredWindow) {
      return null;
    }
    final jid = _mamPeerJid(chat);
    if (jid == null) {
      return null;
    }

    final lastSeen = await loadArchiveCursorTimestamp(chat.chatId);
    if (lastSeen != null && currentLocalCount > 0 && !catchUpCompleted) {
      await _catchUpChatFromMam(
        chat: chat,
        since: lastSeen,
        pageSize: pageSize,
      );
      final refreshedCount = await countLocalMessages(
        jid: chat.chatId,
        filter: filter,
        includePseudoMessages: false,
      );
      if (chat.type != ChatType.groupChat && refreshedCount >= desiredWindow) {
        return null;
      }
    }

    return fetchLatestFromArchiveForChat(chat: chat, pageSize: pageSize);
  }

  Future<void> ensureArchiveWindowFromMamForChatSession({
    required String sessionId,
    required Chat chat,
    required int desiredWindow,
    required MessageTimelineFilter filter,
    required bool visibleWindowEmpty,
    Message? oldestLoaded,
    int pageSize = 50,
  }) async {
    final session = _chatMamSession(sessionId, chat: chat);
    if (!await _canFetchMamForChat(chat)) {
      return;
    }
    if (!_chatMamSessionIsCurrent(sessionId, session)) return;
    if (session.beforeId == null && visibleWindowEmpty) {
      await hydrateLatestFromMamForChatSessionIfNeeded(
        sessionId: sessionId,
        chat: chat,
        desiredWindow: desiredWindow,
        filter: filter,
        visibleWindowEmpty: visibleWindowEmpty,
        pageSize: pageSize,
      );
    }
    while (!session.complete && _chatMamSessionIsCurrent(sessionId, session)) {
      final page = await loadEarlierFromMamForChatSession(
        sessionId: sessionId,
        chat: chat,
        oldestLoaded: oldestLoaded,
        pageSize: pageSize,
      );
      if (page == null || page.complete) break;
      final localCount = await countLocalMessages(
        jid: chat.chatId,
        filter: filter,
        includePseudoMessages: false,
      );
      if (localCount >= desiredWindow) break;
    }
  }

  Future<Message?> ensureMessageAvailableFromMamForChatSession({
    required String sessionId,
    required Chat chat,
    required String messageId,
    required MessageTimelineFilter filter,
    required bool visibleWindowEmpty,
    Message? oldestLoaded,
    int pageSize = 50,
  }) async {
    var target = await loadMessageByProtocolReferenceId(
      messageId,
      chatId: chat.chatId,
    );
    if (target != null) {
      return target;
    }
    if (!await _canFetchMamForChat(chat)) {
      return null;
    }
    final session = _chatMamSession(sessionId, chat: chat);
    if (session.beforeId == null && visibleWindowEmpty) {
      await hydrateLatestFromMamForChatSessionIfNeeded(
        sessionId: sessionId,
        chat: chat,
        desiredWindow: pageSize,
        filter: filter,
        visibleWindowEmpty: visibleWindowEmpty,
        pageSize: pageSize,
      );
      target = await loadMessageByProtocolReferenceId(
        messageId,
        chatId: chat.chatId,
      );
      if (!_chatMamSessionIsCurrent(sessionId, session)) return target;
      if (target != null) {
        return target;
      }
    }
    while (!session.complete && _chatMamSessionIsCurrent(sessionId, session)) {
      final page = await loadEarlierFromMamForChatSession(
        sessionId: sessionId,
        chat: chat,
        oldestLoaded: oldestLoaded,
        pageSize: pageSize,
      );
      if (page == null || !_chatMamSessionIsCurrent(sessionId, session)) {
        return null;
      }
      target = await loadMessageByProtocolReferenceId(
        messageId,
        chatId: chat.chatId,
      );
      if (target != null) return target;
    }
    return null;
  }

  Future<MamPageResult> fetchBeforeFromArchive({
    required String jid,
    required String before,
    int pageSize = 50,
    bool isMuc = false,
  }) async =>
      _fetchMamPage(jid: jid, before: before, pageSize: pageSize, isMuc: isMuc);

  Future<MamPageResult> fetchSinceFromArchive({
    required String jid,
    required DateTime since,
    int pageSize = 50,
    bool isMuc = false,
    String? after,
  }) async => _fetchMamPage(
    jid: jid,
    start: since,
    pageSize: pageSize,
    isMuc: isMuc,
    after: after,
  );

  Future<void> _catchUpChatFromMam({
    required Chat chat,
    required DateTime since,
    int pageSize = 50,
  }) => catchUpMamPages(
    (after) => fetchSinceFromArchiveForChat(
      chat: chat,
      since: since,
      pageSize: pageSize,
      after: after,
    ),
  );

  _ChatMamSession _chatMamSession(String sessionId, {Chat? chat}) {
    final existing = _chatMamSessions[sessionId];
    final normalizedChat = chat?.chatId.trim();
    if (existing == null) {
      final session = _newChatMamSession(chatId: normalizedChat);
      _chatMamSessions[sessionId] = session;
      return session;
    }
    if (normalizedChat != null &&
        normalizedChat.isNotEmpty &&
        existing.chatId != normalizedChat) {
      final replacement = _newChatMamSession(chatId: normalizedChat);
      _chatMamSessions[sessionId] = replacement;
      return replacement;
    }
    return existing;
  }

  _ChatMamSession _newChatMamSession({String? chatId}) =>
      _ChatMamSession(chatId: chatId);

  bool _chatMamSessionIsCurrent(String sessionId, _ChatMamSession session) =>
      identical(_chatMamSessions[sessionId], session);

  Future<MamPageResult> _fetchMamPage({
    required String jid,
    String? before,
    String? after,
    DateTime? start,
    DateTime? end,
    int pageSize = 50,
    bool isMuc = false,
    bool confirmSaved = false,
  }) async {
    if (!await _canFetchArchiveForChat(
      chatId: jid,
      chatType: isMuc ? ChatType.groupChat : ChatType.chat,
    )) {
      return const MamPageResult(complete: true);
    }
    final queryId = 'axi-mam-${uuid.v4()}';
    final receipt = confirmSaved
        ? _PrincipalHistoryPage(null, historical: false)
        : null;
    var success = false;
    emitXmppOperation(_mamFetchStartEvent);
    try {
      final mamManager = _connection.getManager<mox.MAMManager>();
      if (mamManager == null) {
        _log.warning('MAM manager unavailable; ensure it is registered.');
        throw XmppMessageException();
      }
      final peerJid = mox.JID.fromString(jid);
      if (receipt != null) _manualHistoryQueries[queryId] = receipt;
      final options = mox.MAMQueryOptions(
        withJid: isMuc ? null : peerJid,
        start: start,
        end: end,
        formType: mox.mamXmlns,
        forceForm: true,
        queryId: queryId,
      );
      final result = await _queryMamArchive(
        mamManager: mamManager,
        to: isMuc ? peerJid : null,
        options: options,
        rsm: mox.ResultSetManagement(
          before: before,
          after: after,
          max: pageSize,
        ),
      );
      if (result == null) {
        _log.warning('MAM query failed.');
        throw XmppMessageException();
      }
      await _waitForCalendarSyncMamResults(queryId: queryId, result: result);
      if (receipt != null) await _confirmPrincipalPage(result, receipt);
      final rsm = result.rsm;
      success = true;
      return MamPageResult(
        complete: result.complete,
        firstId: rsm?.first,
        lastId: rsm?.last,
        count: rsm?.count,
      );
    } finally {
      if (receipt != null) _manualHistoryQueries.remove(queryId);
      emitXmppOperation(
        success ? _mamFetchSuccessEvent : _mamFetchFailureEvent,
      );
    }
  }

  Future<T> _untilMamDisconnect<T>(Future<T> Function() operation) async {
    final abort = Completer<Never>();
    _mamStreamAbortWaiters.add(abort);
    try {
      return await Future.any<T>([operation(), abort.future]);
    } finally {
      _mamStreamAbortWaiters.remove(abort);
    }
  }

  Future<AccountMamPage?> _queryMamArchive({
    required mox.MAMManager mamManager,
    required mox.JID? to,
    required mox.MAMQueryOptions options,
    required mox.ResultSetManagement rsm,
  }) async {
    final hardTimeout = _mamQueryTimeout + _mamQueryFallbackTimeout;
    if (!_hasMamNegotiatedStream) {
      throw XmppDisconnectedException();
    }
    final queryId = options.queryId;
    final gate = _connection.getManagerById<AccountMamQueryGate>(
      AccountMamQueryGate.managerId,
    );
    final limit = rsm.max;
    if (queryId == null || gate == null || limit == null || limit < 0) {
      throw XmppMessageException();
    }
    final omemoManager = _connection.getManager<LegacyOmemoManager>();
    omemoManager?.beginArchiveQuery(queryId);
    try {
      return await gate.query(
        queryId,
        limit: limit,
        room: to,
        fetch: () => _untilMamDisconnect(
          () => mamManager
              .queryArchive(
                to: to,
                options: options,
                rsm: rsm,
                timeout: _mamQueryTimeout,
              )
              .timeout(hardTimeout),
        ),
      );
    } on MamPageFailure catch (reason) {
      if (reason == MamPageFailure.expiredCursor) throw _MamCursorExpired();
      throw XmppMessageException(reason);
    } on mox.StanzaError catch (error) {
      throw XmppMessageException(error);
    } on TimeoutException catch (error, stackTrace) {
      _log.warning(_mamQueryHardTimeoutLog, error, stackTrace);
      rethrow;
    } finally {
      omemoManager?.finishArchiveQuery(queryId);
    }
  }

  Future<void> deleteFileMetadata(String id) async {
    final String trimmed = id.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _dbOp<XmppDatabase>((db) => db.deleteFileMetadata(trimmed));
  }

  Future<void> _handleMessageSendFailure(
    String messageId, {
    required String chatId,
    MessageError error = MessageError.unknown,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.saveMessageError(
        error: error,
        messageId: messageId,
        chatId: chatId,
      ),
    );
  }

  Future<void> _ensureCapabilityCacheLoaded() async {
    if (_capabilityCacheLoaded) return;
    await _dbOp<XmppStateStore>((ss) {
      final stored =
          (ss.read(key: _capabilityCacheKey) as Map<dynamic, dynamic>?) ?? {};
      _capabilityCache
        ..clear()
        ..addAll(
          stored.map(
            (key, value) => MapEntry(
              key as String,
              _PeerCapabilities.fromJson(value as Map<dynamic, dynamic>),
            ),
          ),
        );
    }, awaitDatabase: true);
    _capabilityCacheLoaded = true;
  }

  Future<void> _persistCapabilityCache() async {
    if (!_capabilityCacheLoaded) return;
    await _dbOp<XmppStateStore>(
      (ss) => ss.write(
        key: _capabilityCacheKey,
        value: _capabilityCache.map(
          (key, value) => MapEntry(key, value.toJson()),
        ),
      ),
      awaitDatabase: true,
    );
  }

  bool _isSameDomainPeerJidForCapabilities(String jid) {
    final accountDomain = _myJid?.domain.trim().toLowerCase();
    if (accountDomain == null || accountDomain.isEmpty) {
      return false;
    }
    final parsed = parseJid(jid);
    if (parsed == null || parsed.local.trim().isEmpty) {
      return false;
    }
    return parsed.domain.trim().toLowerCase() == accountDomain;
  }

  bool _isAxiPeerJidForCapabilities(String jid) {
    final parsed = parseJid(jid);
    final parsedDomain = parsed?.domain.trim();
    if (parsedDomain != null && parsedDomain.isNotEmpty) {
      return _isAxiCapabilityDomain(parsedDomain);
    }
    return _isAxiCapabilityDomain(jid);
  }

  bool _isAxiCapabilityDomain(String domain) {
    final normalized = domain.trim().toLowerCase();
    if (normalized.isEmpty) {
      return false;
    }
    final axiDomain = EndpointConfig.axiImDomain;
    return normalized == axiDomain || normalized.endsWith('.$axiDomain');
  }

  bool _isTrustedPeerJidForCapabilities(String jid) {
    return _isSameDomainPeerJidForCapabilities(jid) ||
        _isAxiPeerJidForCapabilities(jid);
  }

  Set<String> _assumedCapabilityFeatures(String jid) {
    return const <String>{};
  }

  _PeerCapabilities _withCapabilityAssumptions({
    required String jid,
    required _PeerCapabilities capabilities,
  }) {
    final assumedFeatures = _assumedCapabilityFeatures(jid);
    if (assumedFeatures.isEmpty) {
      return capabilities;
    }
    final isBareMucRoom = assumedFeatures.isNotEmpty;
    final supportsMarkers =
        capabilities.supportsMarkers ||
        assumedFeatures.contains(mox.chatMarkersXmlns);
    final supportsReceipts =
        capabilities.supportsReceipts ||
        assumedFeatures.contains(mox.deliveryXmlns);
    final features = <String>{
      ...capabilities.features,
      ...assumedFeatures,
    }.toList()..sort();
    final capabilitiesResolvedAt =
        capabilities.capabilitiesResolvedAt ??
        (isBareMucRoom ? DateTime.now() : null);
    if (supportsMarkers == capabilities.supportsMarkers &&
        supportsReceipts == capabilities.supportsReceipts &&
        listEquals(features, capabilities.features) &&
        capabilitiesResolvedAt == capabilities.capabilitiesResolvedAt) {
      return capabilities;
    }
    return _PeerCapabilities(
      supportsMarkers: supportsMarkers,
      supportsReceipts: supportsReceipts,
      features: features,
      assumeAllFeatures: capabilities.assumeAllFeatures,
      capabilitiesResolvedAt: capabilitiesResolvedAt,
    );
  }

  bool _samePeerCapabilities(_PeerCapabilities a, _PeerCapabilities b) {
    return a.supportsMarkers == b.supportsMarkers &&
        a.supportsReceipts == b.supportsReceipts &&
        listEquals(a.features, b.features) &&
        a.assumeAllFeatures == b.assumeAllFeatures &&
        a.capabilitiesResolvedAt == b.capabilitiesResolvedAt;
  }

  Future<void> _cachePeerCapabilities({
    required String jid,
    required _PeerCapabilities capabilities,
  }) async {
    final cached = _capabilityCache[jid];
    if (cached != null && _samePeerCapabilities(cached, capabilities)) {
      return;
    }
    _capabilityCache[jid] = capabilities;
    await _persistCapabilityCache();
  }

  _PeerCapabilities? _capabilitiesWithoutDisco(
    String jid, {
    _PeerCapabilities? cached,
  }) {
    final isBareMucRoom = _assumedCapabilityFeatures(jid).isNotEmpty;
    final isTrustedPeer = _isTrustedPeerJidForCapabilities(jid);
    final shouldReuseTimestamp =
        cached != null &&
        cached.capabilitiesResolvedAt != null &&
        !_isCapabilityStale(cached);
    if (isTrustedPeer) {
      return _PeerCapabilities(
        supportsMarkers: true,
        supportsReceipts: true,
        features: cached?.features ?? const <String>[],
        assumeAllFeatures: true,
        capabilitiesResolvedAt: shouldReuseTimestamp
            ? cached.capabilitiesResolvedAt
            : DateTime.now(),
      );
    }
    if (!isBareMucRoom) {
      return null;
    }
    final baseline = _PeerCapabilities(
      supportsMarkers: false,
      supportsReceipts: false,
      features: const <String>[],
      capabilitiesResolvedAt: shouldReuseTimestamp
          ? cached.capabilitiesResolvedAt
          : DateTime.now(),
    );
    return _withCapabilityAssumptions(jid: jid, capabilities: baseline);
  }

  Future<_PeerCapabilities> _capabilitiesFor(
    String jid, {
    bool forceRefresh = false,
  }) async {
    await _ensureCapabilityCacheLoaded();
    if (demoOfflineMode) {
      final capabilities = _withCapabilityAssumptions(
        jid: jid,
        capabilities: _demoPeerCapabilities(),
      );
      _capabilityCache[jid] = capabilities;
      return capabilities;
    }
    var cached = _capabilityCache[jid];
    if (cached?.assumeAllFeatures == true &&
        !_isTrustedPeerJidForCapabilities(jid)) {
      _capabilityCache.remove(jid);
      await _persistCapabilityCache();
      cached = null;
    }
    final capabilitiesWithoutDisco = forceRefresh
        ? null
        : _capabilitiesWithoutDisco(jid, cached: cached);
    if (capabilitiesWithoutDisco != null) {
      await _cachePeerCapabilities(
        jid: jid,
        capabilities: capabilitiesWithoutDisco,
      );
      return capabilitiesWithoutDisco;
    }
    if (!forceRefresh && cached != null && !_isCapabilityStale(cached)) {
      final capabilities = _withCapabilityAssumptions(
        jid: jid,
        capabilities: cached,
      );
      if (!identical(capabilities, cached)) {
        await _cachePeerCapabilities(jid: jid, capabilities: capabilities);
      }
      return capabilities;
    }

    if (_capabilityRequests[jid] case final Future<_PeerCapabilities> pending) {
      return pending;
    }

    final Future<_PeerCapabilities> request = () async {
      if (!forceRefresh) {
        final parsed = parseJid(jid);
        final capsManager = _connection
            .getManager<mox.EntityCapabilitiesManager>();
        if (parsed != null && capsManager != null) {
          final cachedInfo = await capsManager.getCachedDiscoInfoFromJid(
            parsed,
          );
          if (cachedInfo != null) {
            final capabilities = _withCapabilityAssumptions(
              jid: jid,
              capabilities: _peerCapabilitiesFromInfo(cachedInfo),
            );
            await _cachePeerCapabilities(jid: jid, capabilities: capabilities);
            return capabilities;
          }
        }
      }

      final result = await _connection.discoInfoQuery(jid);
      if (result == null || result.isType<mox.StanzaError>()) {
        final fallback = _withCapabilityAssumptions(
          jid: jid,
          capabilities: cached ?? _PeerCapabilities.empty,
        );
        if (cached == null || !identical(fallback, cached)) {
          await _cachePeerCapabilities(jid: jid, capabilities: fallback);
        }
        return fallback;
      }

      final info = result.get<mox.DiscoInfo>();
      final capabilities = _withCapabilityAssumptions(
        jid: jid,
        capabilities: _peerCapabilitiesFromInfo(info),
      );
      await _cachePeerCapabilities(jid: jid, capabilities: capabilities);
      return capabilities;
    }();

    _capabilityRequests[jid] = request;
    try {
      return await request;
    } finally {
      _capabilityRequests.remove(jid);
    }
  }

  Future<XmppPeerCapabilities> resolvePeerCapabilities({
    required String jid,
    bool forceRefresh = false,
  }) async {
    final capabilities = await _capabilitiesFor(
      jid,
      forceRefresh: forceRefresh,
    );
    return XmppPeerCapabilities(
      features: capabilities.features,
      assumeAllFeatures: capabilities.assumeAllFeatures,
      capabilitiesResolvedAt: capabilities.capabilitiesResolvedAt,
    );
  }

  Future<XmppPeerCapabilities> resolvePeerCapabilitiesForChat({
    required String chatId,
    bool forceRefresh = false,
  }) async {
    final context = await _resolveXmppChatSendContext(chatId);
    if (sameBareAddress(context.accountJid, myJid)) {
      return resolvePeerCapabilities(
        jid: context.peerJid,
        forceRefresh: forceRefresh,
      );
    }
    final info = await _peerDiscoInfo(
      connection: context.connection,
      peerJid: context.peerJid,
      forceRefresh: forceRefresh,
    );
    return XmppPeerCapabilities(
      features: info?.features ?? const <String>[],
      assumeAllFeatures: info == null,
      capabilitiesResolvedAt: info == null ? null : DateTime.timestamp(),
    );
  }

  Future<mox.DiscoInfo?> _peerDiscoInfo({
    required XmppConnection connection,
    required String peerJid,
    required bool forceRefresh,
  }) async {
    final barePeer = mox.JID.fromString(peerJid).toBare();
    final resource = connection
        .getPresenceManager()
        ?.resourceManager
        .getBestResource(barePeer);
    if (resource == null || resource.trim().isEmpty) {
      return null;
    }
    final peer = barePeer.withResource(resource);
    final entityCapabilitiesManager = connection
        .getManager<mox.EntityCapabilitiesManager>();
    if (!forceRefresh) {
      final cached = await entityCapabilitiesManager?.getCachedDiscoInfoFromJid(
        peer,
      );
      if (cached != null) return cached;
    }
    final discoManager = connection.getManager<mox.DiscoManager>();
    if (discoManager == null) return null;
    final result = await discoManager.discoInfoQuery(peer);
    return result.isType<mox.DiscoInfo>() ? result.get<mox.DiscoInfo>() : null;
  }

  bool _isCapabilityStale(_PeerCapabilities capabilities) {
    final capabilitiesResolvedAt = capabilities.capabilitiesResolvedAt;
    if (capabilitiesResolvedAt == null) return true;
    const ttl = Duration(days: 7);
    return DateTime.now().difference(capabilitiesResolvedAt) > ttl;
  }

  _PeerCapabilities _peerCapabilitiesFromInfo(mox.DiscoInfo info) {
    final featureList = List<String>.from(info.features)..sort();
    return _PeerCapabilities(
      supportsMarkers: featureList.contains(mox.chatMarkersXmlns),
      supportsReceipts: featureList.contains(mox.deliveryXmlns),
      features: featureList,
      capabilitiesResolvedAt: DateTime.now(),
    );
  }

  Future<CapabilityDecision> _featureDecision({
    required String jid,
    required String feature,
  }) async {
    if (demoOfflineMode) {
      return const CapabilityDecision(CapabilityDecisionKind.allowed);
    }
    if (_isTrustedPeerJidForCapabilities(jid)) {
      return const CapabilityDecision(CapabilityDecisionKind.allowed);
    }
    try {
      final capabilities = await _capabilitiesFor(jid);
      if (capabilities.assumeAllFeatures ||
          capabilities.features.contains(feature)) {
        return const CapabilityDecision(CapabilityDecisionKind.allowed);
      }
      if (capabilities.capabilitiesResolvedAt == null) {
        return const CapabilityDecision(CapabilityDecisionKind.unknown);
      }
      return const CapabilityDecision(CapabilityDecisionKind.unsupported);
    } on Exception catch (error, stackTrace) {
      return CapabilityDecision(
        CapabilityDecisionKind.error,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<CapabilityDecision> _omemoDecision({
    required String peerJid,
    required LegacyOmemoManager? manager,
  }) async {
    if (manager == null || !manager.isInitialized) {
      return const CapabilityDecision(CapabilityDecisionKind.unsupported);
    }
    try {
      await manager.requireOwnDeviceReady();
      await manager.prepareSessions(peerJid);
      return const CapabilityDecision(CapabilityDecisionKind.allowed);
    } on LegacyOmemoException catch (error, stackTrace) {
      return CapabilityDecision(
        CapabilityDecisionKind.error,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  MessageError _messageErrorForOmemoDecision(CapabilityDecision decision) {
    final error = decision.error;
    return error is LegacyOmemoException
        ? MessageError.fromOmemo(error)
        : MessageError.omemoUnsupported;
  }

  void _logCapabilityDecision({
    required String featureLabel,
    required String jid,
    required CapabilityDecision decision,
  }) {
    if (decision.isAllowed) return;
    if (decision.isError) {
      _log.warning(
        'Failed to resolve $featureLabel capability for $jid',
        decision.error,
        decision.stackTrace,
      );
      return;
    }
    if (decision.isUnknown) {
      _log.fine('Skipping $featureLabel for $jid (capabilities unknown).');
      return;
    }
    _log.fine('Skipping $featureLabel for $jid (unsupported).');
  }

  @override
  Future<CapabilityDecision> decideFeatureSupport({
    required String jid,
    required String feature,
    required String featureLabel,
  }) async {
    const decision = CapabilityDecision(CapabilityDecisionKind.allowed);
    _logCapabilityDecision(
      featureLabel: featureLabel,
      jid: jid,
      decision: decision,
    );
    return decision;
  }

  Future<void> _sendChatState({
    required String chatId,
    required mox.ChatState state,
  }) async {
    final context = await _resolveXmppChatSendContext(chatId);
    await _sendOutboundChatStateForContext(context: context, state: state);
  }

  Future<void> _resolveMamSupportForAccount() async {
    if (_mamSupportOverride != null) {
      await _updateMamSupport(_mamSupportOverride!);
      return;
    }
    final accountJid = myJid;
    if (accountJid == null) {
      return;
    }
    final decision = await _featureDecision(
      jid: accountJid,
      feature: mox.mamXmlns,
    );
    if (decision.isAllowed) {
      await _updateMamSupport(true);
      return;
    }
    if (decision.isUnsupported) {
      await _updateMamSupport(false);
      return;
    }
    if (decision.isError) {
      _log.fine(
        'Failed to resolve MAM support.',
        decision.error,
        decision.stackTrace,
      );
    }
  }

  Future<void> _verifyMamSupportOnLogin() async {
    final accountJid = myJid;
    if (accountJid != null) {
      final decision = await _featureDecision(
        jid: accountJid,
        feature: mox.mamXmlns,
      );
      if (decision.isAllowed) {
        await _updateMamSupport(true);
      } else if (decision.isUnsupported) {
        _log.warning(
          'Archive queries may be limited: server did not advertise MAM v2.',
        );
        await _updateMamSupport(false);
      } else if (decision.isError) {
        _log.fine(
          'Failed to verify MAM support on login.',
          decision.error,
          decision.stackTrace,
        );
      }
    }

    if (!isDatabaseReady || connectionState != ConnectionState.connected) {
      return;
    }

    List<Chat> chats;
    try {
      chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChats(start: 0, end: _mamDiscoChatLimit),
      );
    } on XmppAbortedException {
      return;
    }

    final mucChats = chats
        .where(
          (chat) =>
              chat.type == ChatType.groupChat &&
              !chat.archived &&
              !chat.isDetachedArchive &&
              chat.peerJid != null,
        )
        .toList();
    if (mucChats.isEmpty) return;

    final unsupportedRooms = <String>{};
    for (final chat in mucChats) {
      final protocolJid = chat.peerJid!;
      final decision = await _featureDecision(
        jid: protocolJid,
        feature: mox.mamXmlns,
      );
      if (decision.isUnsupported) {
        unsupportedRooms.add(
          mox.JID.fromString(protocolJid).toBare().toString(),
        );
        continue;
      }
      if (decision.isError) {
        _log.fine(
          'MAM disco for a group chat failed.',
          decision.error,
          decision.stackTrace,
        );
        continue;
      }
    }
    _updateUnsupportedArchiveChats(unsupportedRooms);
    if (unsupportedRooms.isNotEmpty) {
      _log.warning(
        'Archive backfill may be incomplete: one or more group chats did not advertise MAM v2.',
      );
    }
  }

  String? _trimmedIncomingMessageStanzaId(mox.MessageEvent event) {
    final stanzaId = event.id?.trim();
    if (stanzaId == null || stanzaId.isEmpty) {
      return null;
    }
    return stanzaId;
  }

  String? _trimmedIncomingMessageOriginId(mox.MessageEvent event) {
    final originId = event.extensions.get<mox.StableIdData>()?.originId?.trim();
    if (originId == null || originId.isEmpty) {
      return null;
    }
    return originId;
  }

  String? _trimmedIncomingMessageMucStanzaId(
    mox.MessageEvent event, {
    required String chatId,
  }) {
    final stanzaIds = event.extensions.get<mox.StableIdData>()?.stanzaIds;
    if (stanzaIds == null || stanzaIds.isEmpty) {
      return null;
    }
    for (final stanzaId in stanzaIds) {
      if (!sameNormalizedAddressValue(
        stanzaId.by.toBare().toString(),
        chatId,
      )) {
        continue;
      }
      final resolvedId = stanzaId.id.trim();
      if (resolvedId.isNotEmpty) {
        return resolvedId;
      }
    }
    return null;
  }

  Iterable<String> _incomingMessageReferenceIds(
    mox.MessageEvent event, {
    required String chatId,
  }) sync* {
    if (event.type == _messageTypeGroupchat) {
      final mucStanzaId = _trimmedIncomingMessageMucStanzaId(
        event,
        chatId: chatId,
      );
      if (mucStanzaId != null) {
        yield mucStanzaId;
      }
    }
    final stanzaId = _trimmedIncomingMessageStanzaId(event);
    if (stanzaId != null) {
      yield stanzaId;
    }
    final originId = _trimmedIncomingMessageOriginId(event);
    if (originId != null) {
      yield originId;
    }
  }

  Future<Message?> _resolveIncomingReferencedMessage(
    mox.MessageEvent event, {
    required String chatId,
  }) async {
    for (final referenceId in _incomingMessageReferenceIds(
      event,
      chatId: chatId,
    )) {
      final message = await _dbOpReturning<XmppDatabase, Message?>(
        (db) => db.getMessageByProtocolReferenceId(referenceId, chatId: chatId),
      );
      if (message != null) {
        return message;
      }
    }
    return null;
  }

  bool _chatMarkerCountsAsDisplayed(mox.ChatMarker type) {
    return type == mox.ChatMarker.displayed;
  }

  bool _chatMarkerCountsAsReceived(mox.ChatMarker type) {
    return _chatMarkerCountsAsDisplayed(type) ||
        type == mox.ChatMarker.acknowledged ||
        type == mox.ChatMarker.received;
  }

  Future<void> _recordObservedPeerCapabilities({
    required String jid,
    bool supportsMarkers = false,
    bool supportsReceipts = false,
  }) async {
    final normalizedJid = normalizedBareAddressValue(jid);
    if (normalizedJid == null || !supportsMarkers && !supportsReceipts) {
      return;
    }
    await _ensureCapabilityCacheLoaded();
    final cached = _capabilityCache[normalizedJid] ?? _PeerCapabilities.empty;
    final next = _withCapabilityAssumptions(
      jid: normalizedJid,
      capabilities: _PeerCapabilities(
        supportsMarkers: cached.supportsMarkers || supportsMarkers,
        supportsReceipts: cached.supportsReceipts || supportsReceipts,
        features: <String>{
          ...cached.features,
          if (supportsMarkers) mox.chatMarkersXmlns,
          if (supportsReceipts) mox.deliveryXmlns,
        }.toList()..sort(),
        assumeAllFeatures: cached.assumeAllFeatures,
        capabilitiesResolvedAt: cached.capabilitiesResolvedAt ?? DateTime.now(),
      ),
    );
    await _cachePeerCapabilities(jid: normalizedJid, capabilities: next);
  }

  Future<void> _updateUnreadCountForChat(String chatId) async {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) return;
    await _dbOp<XmppDatabase>((db) async {
      final chat = await db.getChat(normalizedChatId);
      if (chat == null) {
        return;
      }
      await db.repairUnreadCountForChat(normalizedChatId);
    });
  }

  void _queuePendingOutboundMessageStatus({
    required String chatId,
    required String messageId,
    required bool acked,
    required bool received,
    required bool displayed,
    required bool applyThrough,
  }) {
    final normalizedChatId = chatId.trim();
    final normalizedMessageId = messageId.trim();
    if (normalizedChatId.isEmpty ||
        normalizedMessageId.isEmpty ||
        !acked && !received && !displayed) {
      return;
    }
    final pendingById = _pendingOutboundMessageStatusesByChat.putIfAbsent(
      normalizedChatId,
      () => <String, _PendingOutboundMessageStatus>{},
    );
    final current =
        pendingById[normalizedMessageId] ??
        const _PendingOutboundMessageStatus();
    pendingById[normalizedMessageId] = current.merge(
      acked: acked,
      received: received,
      displayed: displayed,
      applyThrough: applyThrough,
    );
  }

  Future<void> _applyPendingOutboundMessageStatusesForChat(
    String chatId,
  ) async {
    final normalizedChatId = chatId.trim();
    final pendingById = _pendingOutboundMessageStatusesByChat[normalizedChatId];
    if (pendingById == null || pendingById.isEmpty) {
      return;
    }
    for (final entry in pendingById.entries.toList(growable: false)) {
      final applied = await _applyPeerOutboundMessageStatus(
        chatId: normalizedChatId,
        id: entry.key,
        acked: entry.value.acked,
        received: entry.value.received,
        displayed: entry.value.displayed,
        applyThrough: entry.value.applyThrough,
        allowQueue: false,
      );
      if (applied && identical(pendingById[entry.key], entry.value)) {
        pendingById.remove(entry.key);
      }
    }
    if (pendingById.isEmpty) {
      _pendingOutboundMessageStatusesByChat.remove(normalizedChatId);
    }
  }

  Future<bool> _applyPeerOutboundMessageStatus({
    required String chatId,
    required String id,
    required bool acked,
    required bool received,
    required bool displayed,
    required bool applyThrough,
    bool allowQueue = true,
  }) async {
    final normalizedChatId = chatId.trim();
    final normalizedId = id.trim();
    if (normalizedChatId.isEmpty ||
        normalizedId.isEmpty ||
        !acked && !received && !displayed) {
      return false;
    }
    final resolved = await _dbOpReturning<XmppDatabase, bool>((db) async {
      final chat = await db.getChat(normalizedChatId);
      final accountJid = normalizedBareAddressValue(chat?.accountJid);
      if (accountJid == null) return false;
      final targets = await db.getMessagesByProtocolReferenceIds(
        [normalizedId],
        chatId: normalizedChatId,
        senderJid: accountJid,
      );
      if (targets.length != 1) {
        return false;
      }
      await _applyOutboundMessageStatus(
        db,
        target: targets.single,
        accountJid: accountJid,
        acked: acked,
        received: received,
        displayed: displayed,
        applyThrough: applyThrough,
      );
      return true;
    });
    if (!resolved) {
      if (allowQueue) {
        _queuePendingOutboundMessageStatus(
          chatId: normalizedChatId,
          messageId: normalizedId,
          acked: acked,
          received: received,
          displayed: displayed,
          applyThrough: applyThrough,
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _applySelfDisplayedChatMarker(
    XmppTransportChatMarkerEvent event, {
    required String accountJid,
  }) async {
    if (!_chatMarkerCountsAsDisplayed(event.type) ||
        event.thread?.trim().isNotEmpty == true) {
      return;
    }
    final peerJid = normalizedBareAddressValue(event.to.toString());
    final referenceId = event.id.trim();
    if (peerJid == null || peerJid == accountJid || referenceId.isEmpty) return;

    _pendingSelfDisplayedMarkersByChat
        .putIfAbsent((
          accountJid: accountJid,
          peerJid: peerJid,
        ), () => <String>{})
        .add(referenceId);
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getDirectChat(accountJid: accountJid, peerJid: peerJid),
    );
    if (chat != null) {
      await _applyPendingSelfDisplayedMarkersForChat(chat, [referenceId]);
    }
  }

  Future<void> _applyPendingSelfDisplayedMarkersForChat(
    Chat chat,
    Iterable<String> references,
  ) async {
    if (chat.type != ChatType.chat ||
        !chat.defaultTransport.isXmpp ||
        chat.isDetachedArchive) {
      return;
    }
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    if (accountJid == null || peerJid == null) return;
    final key = (accountJid: accountJid, peerJid: peerJid);
    final pending = _pendingSelfDisplayedMarkersByChat[key];
    if (pending == null) return;
    final epoch = lifecycleEpoch;
    var changed = false;
    for (final referenceId in references) {
      if (!pending.contains(referenceId)) continue;
      if (epoch != lifecycleEpoch) return;
      final applied = await _dbOpReturning<XmppDatabase, bool>((db) async {
        final target = await db.getMessageByProtocolReferenceId(
          referenceId,
          chatId: chat.chatId,
          senderJid: peerJid,
        );
        if (target == null) return false;
        await db.markMessagesStatusThrough(
          messageId: target.stanzaID,
          chatId: chat.chatId,
          senderJid: peerJid,
          displayed: true,
        );
        return true;
      });
      if (applied) {
        pending.remove(referenceId);
        changed = true;
      }
    }
    if (epoch != lifecycleEpoch || !changed) return;
    if (pending.isEmpty &&
        identical(_pendingSelfDisplayedMarkersByChat[key], pending)) {
      _pendingSelfDisplayedMarkersByChat.remove(key);
    }
    await _updateUnreadCountForChat(chat.chatId);
    if (epoch == lifecycleEpoch && sameBareAddress(accountJid, myJid)) {
      fireAndForget(
        () => _publishMdsDisplayedForChat(chat.chatId),
        operationName: 'MessageService.publishMdsDisplayedForSelfMarker',
      );
    }
  }

  Future<({bool acked, bool received})> _acknowledgeMessage(
    mox.MessageEvent event, {
    String? chatId,
  }) async {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) {
      return (acked: false, received: false);
    }
    return _acknowledgeMessageOnAccount(
      event,
      accountJid: accountJid,
      connection: _connection,
      chatId: chatId,
    );
  }

  Future<({bool acked, bool received})> _acknowledgeMessageOnAccount(
    mox.MessageEvent event, {
    required String accountJid,
    required XmppConnection connection,
    String? chatId,
  }) async {
    if (event.isCarbon) return (acked: false, received: false);
    final bool isDelayed =
        event.extensions.get<mox.DelayedDeliveryData>() != null;
    final isArchived = event.isFromMAM || isDelayed;
    if (isArchived) {
      return (acked: false, received: false);
    }

    final markable =
        event.extensions.get<mox.MarkableData>()?.isMarkable ?? false;
    final deliveryReceiptRequested =
        event.extensions
            .get<mox.MessageDeliveryReceiptData>()
            ?.receiptRequested ??
        false;

    if (!markable && !deliveryReceiptRequested) {
      return (acked: false, received: false);
    }

    final peerBare = event.from.toBare().toString();
    if (sameNormalizedAddressValue(peerBare, accountJid)) {
      return (acked: false, received: false);
    }
    if (!_connectionBelongsToAccount(connection, accountJid)) {
      return (acked: false, received: false);
    }
    final peerJid = _peerJidForEvent(event, accountJid: accountJid);
    if (peerJid == null) {
      return (acked: false, received: false);
    }
    final localChatId = await _inboundChatIdForAccountPeer(
      chatId: chatId,
      accountJid: accountJid,
      peerJid: peerJid,
    );
    final isMuc = event.type == 'groupchat';
    final trackedMessage = isMuc && localChatId != null
        ? await _resolveIncomingReferencedMessage(event, chatId: localChatId)
        : null;
    if (isMuc) {
      if (trackedMessage == null) {
        return (acked: false, received: false);
      }
      await _dbOp<XmppDatabase>((db) async {
        await db.markMessageReceived(
          trackedMessage.stanzaID,
          chatId: trackedMessage.chatId,
        );
        await db.markMessageAcked(
          trackedMessage.stanzaID,
          chatId: trackedMessage.chatId,
        );
      });
      return (acked: true, received: true);
    }
    final directStanzaId = _trimmedIncomingMessageStanzaId(event);
    if (directStanzaId == null) {
      _log.fine('Skipping IM acknowledgement for message without stanza id.');
      return (acked: false, received: false);
    }
    final pending = _PendingInboundAcknowledgement(
      accountJid: accountJid,
      target: event.from.toString(),
      chatId: localChatId,
      stanzaId: directStanzaId,
      chatMarker: markable,
      deliveryReceipt: deliveryReceiptRequested,
    );
    final sent = await _sendInboundAcknowledgementNow(
      pending,
      connection: connection,
    );
    final acknowledged = sent.chatMarker || sent.deliveryReceipt;
    final unsent = pending.copyWith(
      chatMarker: pending.chatMarker && !sent.chatMarker,
      deliveryReceipt: pending.deliveryReceipt && !sent.deliveryReceipt,
    );
    if (unsent.hasWork) {
      _queuePendingInboundAcknowledgement(unsent);
    }
    if (!acknowledged) {
      return (acked: false, received: false);
    }
    if (localChatId != null) {
      await _markIncomingMessageAcknowledged(
        stanzaId: directStanzaId,
        chatId: localChatId,
      );
    }
    return (acked: true, received: true);
  }

  Future<({bool chatMarker, bool deliveryReceipt})>
  _sendInboundAcknowledgementNow(
    _PendingInboundAcknowledgement pending, {
    XmppConnection? connection,
  }) async {
    final XmppConnection? resolvedConnection;
    if (connection != null) {
      resolvedConnection = connection;
    } else {
      resolvedConnection = _connectionForAccount(pending.accountJid);
    }
    if (resolvedConnection == null ||
        !_connectionBelongsToAccount(resolvedConnection, pending.accountJid)) {
      return (chatMarker: false, deliveryReceipt: false);
    }
    var sentChatMarker = false;
    if (pending.chatMarker) {
      sentChatMarker = await resolvedConnection.sendChatMarker(
        to: pending.target,
        stanzaID: pending.stanzaId,
        marker: mox.ChatMarker.received,
        messageType: _messageTypeChat,
      );
    }

    var sentDeliveryReceipt = false;
    if (pending.deliveryReceipt) {
      sentDeliveryReceipt = await resolvedConnection.sendMessage(
        mox.MessageEvent(
          mox.JID.fromString(pending.accountJid),
          mox.JID.fromString(pending.target),
          false,
          mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
            mox.MessageDeliveryReceivedData(pending.stanzaId),
          ]),
          type: _messageTypeChat,
        ),
      );
    }

    return (chatMarker: sentChatMarker, deliveryReceipt: sentDeliveryReceipt);
  }

  void _queuePendingInboundAcknowledgement(
    _PendingInboundAcknowledgement pending,
  ) {
    if (!pending.hasWork) return;
    final normalizedTargetKey = normalizedBareAddressValue(pending.target);
    if (normalizedTargetKey == null || pending.stanzaId.trim().isEmpty) {
      return;
    }
    final routeKey = '${pending.accountJid}\u0000$normalizedTargetKey';
    final pendingById = _pendingInboundAcknowledgementsByTarget.putIfAbsent(
      routeKey,
      () => <String, _PendingInboundAcknowledgement>{},
    );
    pendingById.update(
      pending.stanzaId,
      (current) => current.merge(pending),
      ifAbsent: () => pending,
    );
  }

  Future<void> _flushPendingInboundAcknowledgements({
    String? accountJid,
  }) async {
    final targetEntries = _pendingInboundAcknowledgementsByTarget.entries
        .toList(growable: false);
    for (final targetEntry in targetEntries) {
      final pendingEntries = targetEntry.value.entries.toList(growable: false);
      for (final pendingEntry in pendingEntries) {
        final pending = pendingEntry.value;
        if (accountJid != null && pending.accountJid != accountJid) {
          continue;
        }
        final sent = await _sendInboundAcknowledgementNow(pending);
        final acknowledged = sent.chatMarker || sent.deliveryReceipt;
        if (acknowledged && pending.chatId != null) {
          await _markIncomingMessageAcknowledged(
            stanzaId: pending.stanzaId,
            chatId: pending.chatId!,
          );
        }

        final currentById =
            _pendingInboundAcknowledgementsByTarget[targetEntry.key];
        final current = currentById?[pending.stanzaId];
        if (!identical(current, pending)) {
          continue;
        }
        final unsent = pending.copyWith(
          chatMarker: pending.chatMarker && !sent.chatMarker,
          deliveryReceipt: pending.deliveryReceipt && !sent.deliveryReceipt,
        );
        if (unsent.hasWork) {
          currentById![pending.stanzaId] = unsent;
          continue;
        }
        currentById?.remove(pending.stanzaId);
        if (currentById?.isEmpty ?? false) {
          _pendingInboundAcknowledgementsByTarget.remove(targetEntry.key);
        }
      }
    }
  }

  Future<void> _markIncomingMessageAcknowledged({
    required String stanzaId,
    required String chatId,
  }) async {
    await _dbOp<XmppDatabase>((db) async {
      final message = await db.getMessageByProtocolReferenceId(
        stanzaId,
        chatId: chatId,
      );
      if (message == null) return;
      await db.markMessageReceived(message.stanzaID, chatId: message.chatId);
      await db.markMessageAcked(message.stanzaID, chatId: message.chatId);
    });
  }

  Future<void> _flushPendingReceiptRetries() async {
    await _flushPendingReadMarkers();
    await _flushPendingInboundAcknowledgements();
  }

  Future<void> retryPendingXmppAcknowledgementsForAccount(
    String accountJid,
  ) async {
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    if (normalizedAccountJid == null) return;
    await _flushPendingReadMarkers(accountJid: normalizedAccountJid);
    await _flushPendingInboundAcknowledgements(
      accountJid: normalizedAccountJid,
    );
  }

  Future<void> _applyOutboundMessageStatus(
    XmppDatabase db, {
    required Message target,
    required String accountJid,
    required bool acked,
    required bool received,
    required bool displayed,
    bool applyThrough = true,
  }) async {
    final normalizedChatId = target.chatId;
    final normalizedDisplayed = displayed;
    final normalizedReceived = normalizedDisplayed || received;
    final normalizedAcked = normalizedReceived || acked;
    if (!normalizedAcked && !normalizedReceived && !normalizedDisplayed) {
      return;
    }
    final normalizedAccountJid = accountJid.trim();
    if (applyThrough && normalizedAccountJid.isNotEmpty) {
      await db.markMessagesStatusThrough(
        messageId: target.stanzaID,
        chatId: normalizedChatId,
        senderJid: normalizedAccountJid,
        acked: normalizedAcked,
        received: normalizedReceived,
        displayed: normalizedDisplayed,
      );
    }
    if (normalizedDisplayed) {
      await db.markMessageDisplayed(target.stanzaID, chatId: target.chatId);
    }
    if (normalizedReceived) {
      await db.markMessageReceived(target.stanzaID, chatId: target.chatId);
    }
    if (normalizedAcked) {
      await db.markMessageAcked(target.stanzaID, chatId: target.chatId);
    }
  }

  @override
  Future<void> _reset() async {
    principalHistoryImports.clear();
    _messageCollectionPublicationTimer?.cancel();
    _messageCollectionPublicationTimer = null;
    await _messageDeletionOperations.pending;
    final abort = XmppAbortedException();
    final abortStackTrace = StackTrace.current;
    await _abortCalendarSyncQueue(abort, abortStackTrace);
    _abortPendingCalendarSyncDispatches(abort, abortStackTrace);
    await _draftWithdrawalSubscription?.cancel();
    _draftWithdrawalSubscription = null;
    _draftSourceId = null;
    _draftSyncOperations = AsyncQueue();
    _draftSnapshotTask = null;
    _olderDraftPage = null;
    _recentDraftReads = AsyncQueue();
    _publishingDraftContentId = null;
    _scheduledDraftSyncIds = <String>{};
    await super._reset();

    await _resetMessageStreams();
    _mamGlobalSyncFuture = null;
    _mdsDisplayedSnapshotInFlight = false;
    _clearMamNegotiationState();
    _mamGlobalDeniedUntil = null;
    _mamGlobalDeniedUntilScope = null;
    _mamGlobalDeniedUntilLoaded = false;
    _calendarMamSessions.clear();
    _resetStableKeyCache();
    _archiveCursorKeys.clear();
    _capabilityCache.clear();
    _capabilityRequests.clear();
    _capabilityCacheLoaded = false;
    _pendingOutboundMessageStatusesByChat.clear();
    _pendingMdsDisplayedByPeer.clear();
    _pendingSelfDisplayedMarkersByChat.clear();
    _pendingReadMarkersByChat.clear();
    _pendingInboundAcknowledgementsByTarget.clear();
    _pendingInboundReactionsByChatAndReference.clear();
    _pendingInboundPinMutationsByChatAndReference.clear();
    _outboundMessageSummaries.clear();
    _outboundReactionMutationsByStanzaId.clear();
    _outboundPinMutationsByStanzaId.clear();
    _activePinSyncChats.clear();
    _inboundAttachmentDownloads.clear();
    _inboundAttachmentAutoDownloadGlobalLimiter.reset();
    _inboundAttachmentAutoDownloadChatLimiter.reset();
    _attachmentDirectory = null;
    _attachmentCacheSessionPrefix = null;
    _attachmentCacheBytes = null;
    _pinChatSyncSessions.clear();
    _pendingCalendarSyncDispatches.clear();
    _chatMamSessions.clear();
    _pendingPinSyncLoaded = false;
  }

  Future<void> _resetMessageStreams() async {
    if (_messageStream.isClosed) {
      _messageStream = StreamController<Message>.broadcast();
    }
    if (_calendarSyncDispatchController.isClosed) {
      _calendarSyncDispatchController =
          StreamController<CalendarSyncDispatch>.broadcast();
    }
    if (_calendarSyncWarningController.isClosed) {
      _calendarSyncWarningController =
          StreamController<CalendarSyncWarning>.broadcast();
    }
    if (_mamSupportController.isClosed) {
      _mamSupportController = StreamController<bool>.broadcast();
    }
  }

  MessageError _resolveMessageError(mox.StanzaError? stanzaError) {
    return switch (stanzaError) {
      mox.ServiceUnavailableError _ => MessageError.serviceUnavailable,
      mox.RemoteServerNotFoundError _ => MessageError.serverNotFound,
      mox.RemoteServerTimeoutError _ => MessageError.serverTimeout,
      _ => MessageError.unknown,
    };
  }

  Future<bool> _handleError(
    mox.MessageEvent event, {
    required String accountJid,
  }) async {
    if (event.encryptionError != null) return false;
    if (event.type != _messageTypeError) return false;

    _log.info('Handling error message...');
    final stanzaId = event.id;
    if (stanzaId == null) return true;
    final expectedAccountJid = normalizedBareAddressValue(accountJid);
    if (expectedAccountJid == null) return true;

    final stanzaError = event.error;
    final MessageError error = _resolveMessageError(stanzaError);
    final StanzaErrorConditionData? errorCondition = event.extensions
        .get<StanzaErrorConditionData>();
    if (sameBareAddress(expectedAccountJid, myJid)) {
      _takeOutboundPinMutation(stanzaId);
    }
    final reactionCandidate = _outboundReactionMutationsByStanzaId[stanzaId];
    final _OutboundReactionMutation? outboundReaction =
        reactionCandidate != null &&
            sameBareAddress(reactionCandidate.senderJid, expectedAccountJid)
        ? _outboundReactionMutationsByStanzaId.remove(stanzaId)
        : null;
    final summaryCandidate = _outboundMessageSummaries[stanzaId];
    final _OutboundMessageSummary? summary =
        summaryCandidate != null &&
            sameBareAddress(summaryCandidate.accountJid, expectedAccountJid)
        ? _outboundMessageSummaries.remove(stanzaId)
        : null;
    final bool summaryDisplayable =
        (summary?.hasBody ?? false) ||
        (summary?.hasHtml ?? false) ||
        (summary?.flags.contains(_OutboundMessageFlag.sfs) ?? false) ||
        (summary?.flags.contains(_OutboundMessageFlag.oob) ?? false) ||
        (summary?.flags.contains(_OutboundMessageFlag.uploadNotification) ??
            false);
    Message? persistedMessage;
    try {
      persistedMessage = await _dbOpReturning<XmppDatabase, Message?>((
        db,
      ) async {
        final message = await db.getMessageByAccountStanzaId(
          accountJid: expectedAccountJid,
          stanzaId: stanzaId,
        );
        if (message == null ||
            message.isEmailBacked ||
            !message.isFromAccount(expectedAccountJid)) {
          return null;
        }
        final chat = await db.getChat(message.chatId);
        return sameBareAddress(chat?.accountJid, expectedAccountJid)
            ? message
            : null;
      });
    } on XmppException {
      if (_manualHistoryQueries.containsKey(
        event.get<mox.MAMContextData>()?.queryId,
      )) {
        rethrow;
      }
      persistedMessage = null;
    }
    final bool isChatStateOnlyError =
        persistedMessage == null &&
        event.extensions.get<mox.ChatState>() != null &&
        !summaryDisplayable &&
        !event.displayable;
    final bool shouldPersistError = persistedMessage != null;

    if (outboundReaction != null) {
      await _dbOp<XmppDatabase>(
        (db) => db.replaceReactions(
          chatId: outboundReaction.chatId,
          messageId: outboundReaction.messageId,
          senderJid: outboundReaction.senderJid,
          emojis: outboundReaction.previousEmojis,
          updatedAt: DateTime.timestamp().toUtc(),
          identityVerified: true,
        ),
      );
    }

    if (shouldPersistError) {
      await _dbOp<XmppDatabase>(
        (db) => db.saveMessageError(
          chatId: persistedMessage!.chatId,
          messageId: persistedMessage.stanzaID,
          error: error,
        ),
      );
    }
    if (!sameBareAddress(expectedAccountJid, myJid) &&
        summary == null &&
        outboundReaction == null &&
        !shouldPersistError) {
      return true;
    }
    await _eventManager.executeHandlers(
      OutboundMessageErrorEvent(
        stanzaEvent: event,
        stanzaId: stanzaId,
        summaryChatType: summary?.chatType,
        summaryChatId: summary?.chatId,
        shouldPersistError: shouldPersistError,
        errorCondition: errorCondition,
      ),
    );
    if (summary == null) {
      if (shouldPersistError) {
        _log.info(_outboundMessageRejectedMissingSummaryLog);
      }
      return true;
    }
    if (isChatStateOnlyError) {
      return true;
    }
    final String errorName = stanzaError == null
        ? _outboundSummaryUnknownType
        : stanzaError.runtimeType.toString();
    _log.info(
      '$_outboundMessageRejectedLog$_outboundSummaryPrefixSeparator'
      '${summary.toLogPayload(errorName: errorName)}',
    );
    return true;
  }

  Future<void> _handleChatState(
    mox.MessageEvent event, {
    required String chatId,
    required String accountJid,
  }) async {
    if (_isArchivedOrOfflineMessage(event)) {
      return;
    }
    if (event.type != _messageTypeGroupchat &&
        sameBareAddress(event.from.toString(), accountJid)) {
      return;
    }
    if (event.extensions.get<mox.ChatState>() case final state?) {
      final participantId = event.type == _messageTypeGroupchat
          ? event.from.toString()
          : event.from.toBare().toString();
      await _eventManager.executeHandlers(
        InboundChatStateEvent(
          chatId: chatId,
          participantId: participantId,
          state: state,
        ),
      );
      await _dbOp<XmppDatabase>(
        (db) => db.updateChatState(chatId: chatId, state: state),
      );
    }
  }

  bool _messageAuthorizedForMutation({
    required Message message,
    required mox.MessageEvent event,
    required String targetId,
    required String? actorRealJid,
  }) {
    if (message.authorizedForMutation(
      from: event.from,
      actorRealJid: actorRealJid,
    )) {
      return true;
    }
    if (event.type != _messageTypeGroupchat ||
        !_isArchivedOrOfflineMessage(event)) {
      return false;
    }
    final targetMucStanzaId = targetId.trim();
    final messageMucStanzaId = message.trimmedMucStanzaId;
    if (targetMucStanzaId.isEmpty ||
        messageMucStanzaId == null ||
        targetMucStanzaId != messageMucStanzaId) {
      return false;
    }
    return message.senderJid.trim() == event.from.toString();
  }

  Future<_InboundMutationDisposition> _savePendingXmppMutation({
    required mox.MessageEvent event,
    required String accountJid,
    required String chatId,
    required String referenceId,
    required LinkedXmppPendingMutationKind kind,
    String? body,
    String? subject,
    String? omemoFingerprint,
    List<String>? emojis,
  }) async {
    final principalJid = normalizedBareAddressValue(myJid);
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    final senderJid = normalizedBareAddressValue(event.from.toString());
    final normalizedChatId = chatId.trim();
    final normalizedReferenceId = referenceId.trim();
    if (principalJid == null ||
        normalizedAccountJid == null ||
        senderJid == null ||
        normalizedChatId.isEmpty ||
        normalizedReferenceId.isEmpty) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    final delayedAt = event.extensions
        .get<mox.DelayedDeliveryData>()
        ?.timestamp
        .toUtc();
    final stableEventId =
        <String?>[
          event.extensions.get<mox.MAMContextData>()?.mamId,
          event.id,
          _stableKeyForEvent(event),
        ].firstWhere(
          (value) => value?.trim().isNotEmpty == true,
          orElse: () => null,
        );
    final mutationMaterial = <String>[
      normalizedAccountJid,
      normalizedChatId,
      kind.name,
      normalizedReferenceId,
      senderJid,
      stableEventId?.trim() ?? '',
      delayedAt?.toIso8601String() ?? '',
      body ?? '',
      subject == null ? 'subject:absent' : 'subject:$subject',
      omemoFingerprint ?? '',
      ...?emojis,
    ].join('\u0000');
    final mutationId = crypto.sha256
        .convert(utf8.encode(mutationMaterial))
        .toString();
    final occurredAt = delayedAt ?? DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.saveLinkedXmppPendingMutation(
        LinkedXmppPendingMutation(
          principalJid: principalJid,
          accountJid: normalizedAccountJid,
          chatId: normalizedChatId,
          mutationId: mutationId,
          stanzaId: normalizeWireMessageReferenceValue(event.id),
          referenceId: normalizedReferenceId,
          senderJid: senderJid,
          kind: kind,
          body: body,
          subject: subject,
          omemoFingerprint: omemoFingerprint,
          emojisJson: emojis == null ? null : jsonEncode(emojis),
          occurredAt: occurredAt,
          delayedAt: delayedAt,
        ),
        maxRetainedForAccount: _maxLinkedXmppPendingMutationsPerAccount,
      ),
    );
    return _InboundMutationDisposition.durablyQueued;
  }

  Future<_InboundMutationDisposition> _handleCorrection(
    mox.MessageEvent event, {
    required String accountJid,
    required String chatId,
    required int? archiveEpoch,
  }) async {
    final correction = event.extensions.get<mox.LastMessageCorrectionData>();
    if (correction == null) return _InboundMutationDisposition.notMutation;
    if (normalizeWireMessageReferenceValue(correction.id) == null) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    final rawCorrectedBody = event.extensions.get<mox.MessageBodyData>()?.body;
    final declaredSubject = event.encrypted
        ? null
        : event.extensions.get<MessageSubjectData>();
    final corrected = ChatSubjectCodec.splitDisplayBody(
      body: rawCorrectedBody,
      subject: declaredSubject?.subject,
    );
    final correctedBody = rawCorrectedBody == null ? null : corrected.body;
    final String? correctedSubject;
    if (declaredSubject != null) {
      correctedSubject = declaredSubject.subject;
    } else if (rawCorrectedBody != null && corrected.body != rawCorrectedBody) {
      correctedSubject = corrected.subject ?? '';
    } else {
      correctedSubject = null;
    }
    final correctionFingerprint = _legacyOmemoFingerprintForEvent(event);
    if (correctedBody == null ||
        event.encryptionError != null ||
        event.encrypted != (correctionFingerprint != null)) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    if (!_isInboundMessageMutationAuthorized(event)) {
      _log.warning(_mucMutationRejectedLog);
      return _InboundMutationDisposition.permanentlyRejected;
    }

    final isPrincipalAccount = sameBareAddress(accountJid, myJid);
    final actorRealJid = _senderRealJidForInboundMessageEvent(
      event,
      chatType: event.type == _messageTypeGroupchat
          ? ChatType.groupChat
          : ChatType.chat,
    );
    final disposition =
        await _dbOpReturning<XmppDatabase, _InboundMutationDisposition>((
          db,
        ) async {
          final message = await _messageByDirectionalReference(
            db: db,
            chatId: chatId,
            referenceId: correction.id,
            preferredSenderJid: event.from.toBare().toString(),
            allowUniqueFallback: false,
          );
          if (await db.isDeletedMessageReference(
            chatId: chatId,
            senderJid: event.type == _messageTypeGroupchat
                ? event.from.toString()
                : event.from.toBare().toString(),
            referenceId: correction.id,
          )) {
            return _InboundMutationDisposition.permanentlyRejected;
          }
          if (message != null) {
            if (!_messageAuthorizedForMutation(
              message: message,
              event: event,
              targetId: correction.id,
              actorRealJid: actorRealJid,
            )) {
              return isPrincipalAccount
                  ? _InboundMutationDisposition.unresolved
                  : _InboundMutationDisposition.permanentlyRejected;
            }
            if (message.retracted) {
              return _InboundMutationDisposition.permanentlyRejected;
            }
            if (!_correctionEncryptionIdentityMatches(
                  message: message,
                  correctionFingerprint: correctionFingerprint,
                ) ||
                !message.editable) {
              return isPrincipalAccount
                  ? _InboundMutationDisposition.unresolved
                  : _InboundMutationDisposition.permanentlyRejected;
            }
            await db.saveMessageEdit(
              messageId: message.stanzaID,
              body: correctedBody,
              subject: correctedSubject == null
                  ? const Value.absent()
                  : Value(correctedSubject),
              correctionStanzaId: normalizeWireMessageReferenceValue(event.id),
              encryptionProtocol: event.encrypted
                  ? EncryptionProtocol.omemo
                  : EncryptionProtocol.none,
              chatId: message.chatId,
            );
            await _resyncLinkMediaAfterCorrection(
              archiveEpoch: archiveEpoch,
              db: db,
              message: message,
              body: correctedBody,
            );
            return _InboundMutationDisposition.applied;
          }
          if (event.type == _messageTypeGroupchat) {
            final candidates = await db.getMessagesByProtocolReferenceIds([
              correction.id,
            ], chatId: chatId);
            Message? authorizedTarget;
            for (final candidate in candidates) {
              if (!_messageAuthorizedForMutation(
                message: candidate,
                event: event,
                targetId: correction.id,
                actorRealJid: actorRealJid,
              )) {
                continue;
              }
              if (authorizedTarget != null) {
                return _InboundMutationDisposition.unresolved;
              }
              authorizedTarget = candidate;
            }
            if (authorizedTarget?.retracted == true) {
              return _InboundMutationDisposition.permanentlyRejected;
            }
          }
          return _InboundMutationDisposition.unresolved;
        });
    if (disposition != _InboundMutationDisposition.unresolved ||
        isPrincipalAccount) {
      return disposition;
    }
    return _savePendingXmppMutation(
      event: event,
      accountJid: accountJid,
      chatId: chatId,
      referenceId: correction.id,
      kind: LinkedXmppPendingMutationKind.correction,
      body: correctedBody,
      subject: correctedSubject,
      omemoFingerprint: correctionFingerprint,
    );
  }

  String? _legacyOmemoFingerprintForEvent(mox.MessageEvent event) {
    final fingerprint = event.extensions
        .get<LegacyOmemoData>()
        ?.fingerprint
        .trim();
    return fingerprint == null || fingerprint.isEmpty ? null : fingerprint;
  }

  bool _correctionEncryptionIdentityMatches({
    required Message message,
    required String? correctionFingerprint,
  }) {
    final storedFingerprint = message.omemoFingerprint?.trim();
    final normalizedStoredFingerprint =
        storedFingerprint == null || storedFingerprint.isEmpty
        ? null
        : storedFingerprint;
    return normalizedStoredFingerprint == null ||
        normalizedStoredFingerprint == correctionFingerprint;
  }

  Future<void> _resyncLinkMediaAfterCorrection({
    int? archiveEpoch,
    required XmppDatabase db,
    required Message message,
    required String? body,
  }) async {
    final metadataId = message.fileMetadataID;
    if (metadataId != null && !isLinkMediaFileMetadata(metadataId)) return;
    if (isLinkMediaFileMetadata(metadataId)) {
      await db.clearMessageAttachment(message.stanzaID, chatId: message.chatId);
    }
    final metadata = _linkMediaFileMetadata(body);
    if (metadata == null) {
      _scheduleStoredLinkMediaResolution(
        archiveEpoch: archiveEpoch,
        messageId: message.stanzaID,
        chatId: message.chatId,
        body: body,
        rateLimit: true,
      );
      return;
    }
    await db.updateMessageAttachment(
      messageId: message.stanzaID,
      metadata: metadata,
      chatId: message.chatId,
    );
  }

  Message _applyArchivedSelfAcknowledgement(
    Message message,
    mox.MessageEvent event, {
    required String accountJid,
    required ChatType chatType,
  }) {
    if (!event.isCarbon && !event.isFromMAM) return message;
    if (chatType == ChatType.groupChat) {
      if (accountJid != myJid ||
          !_isSelfArchivedMessageEvent(event: event, chatType: chatType)) {
        return message;
      }
    } else if (!sameBareAddress(event.from.toString(), accountJid)) {
      return message;
    }
    return message.copyWith(acked: true);
  }

  Future<List<String>?> _roomRetractionFeatures(String roomJid) async => null;

  bool _isCurrentRoomSelfOccupant(mox.JID from) => false;

  _RetractionTarget _roomRetractionAuthor({
    required Message original,
    required mox.JID from,
    required String? occupantId,
    required String? realJid,
    required bool nonAnonymous,
  }) {
    if (from.resource.isEmpty ||
        !sameBareAddress(original.senderJid, from.toBare().toString())) {
      return _RetractionTarget.wrongAuthor;
    }
    if (original.conflictsWithRoomAuthor(
      occupantId: occupantId,
      realJid: realJid,
    )) {
      return _RetractionTarget.wrongAuthor;
    }
    if (nonAnonymous) {
      return original.senderJid == from.toString()
          ? _RetractionTarget.authorized
          : _RetractionTarget.wrongAuthor;
    }
    return occupantId != null &&
            occupantId.isNotEmpty &&
            original.occupantID == occupantId
        ? _RetractionTarget.authorized
        : _RetractionTarget.unresolved;
  }

  _RetractionTarget _resolveRetractionTarget(
    Message original,
    PendingMessageRetraction request,
    ChatType type,
  ) {
    if (original.isEmailBacked || original.chatId != request.chatId) {
      return _RetractionTarget.unresolved;
    }
    final sender = mox.JID.fromString(request.senderJid);
    if (type != ChatType.groupChat) {
      final reference = request.legacyOrigin
          ? original.trimmedOriginId
          : original.stanzaID;
      if (reference != request.referenceId) return _RetractionTarget.unresolved;
      if (original.authorizedForMutation(from: sender)) {
        return _RetractionTarget.authorized;
      }
      return request.legacyOrigin
          ? _RetractionTarget.unresolved
          : _RetractionTarget.wrongAuthor;
    }
    final roomId = original.trimmedMucStanzaId;
    final reference = request.legacyOrigin ? original.trimmedOriginId : roomId;
    if (reference != request.referenceId) {
      return _RetractionTarget.unresolved;
    }
    final author = _roomRetractionAuthor(
      original: original,
      from: sender,
      occupantId: request.occupantId,
      realJid: request.senderRealJid,
      nonAnonymous: request.nonAnonymous,
    );
    if (author == _RetractionTarget.wrongAuthor && request.legacyOrigin) {
      return _RetractionTarget.unresolved;
    }
    return author;
  }

  Future<void> _applyPendingRetractions(
    XmppDatabase db,
    Message original,
    ChatType type,
  ) async {
    for (final request in await db.pendingMessageRetractionsFor(original)) {
      if (request.awaitsRoomDiscovery) continue;
      final target = _resolveRetractionTarget(original, request, type);
      if (target == _RetractionTarget.unresolved) continue;
      if (target == _RetractionTarget.authorized) {
        await db.markMessageRetracted(
          original.stanzaID,
          chatId: original.chatId,
        );
      }
      await db.deletePendingMessageRetraction(request);
    }
  }

  _RetractionTarget _archivedTombstoneAuthor({
    required Chat chat,
    required Message stored,
    required Message tombstone,
    required mox.MessageEvent event,
    required String? actorRealJid,
    required List<String>? roomFeatures,
  }) {
    if (chat.type != ChatType.groupChat) {
      return event.type != _messageTypeGroupchat &&
              stored.authorizedForMutation(
                from: event.from,
                actorRealJid: actorRealJid,
              )
          ? _RetractionTarget.authorized
          : _RetractionTarget.wrongAuthor;
    }
    final roomId = tombstone.trimmedMucStanzaId;
    final occupantId = event.get<RoomOccupantIdData>()?.id;
    if ((roomId != null &&
            stored.trimmedMucStanzaId != null &&
            roomId != stored.trimmedMucStanzaId) ||
        stored.conflictsWithRoomAuthor(
          occupantId: occupantId,
          realJid: actorRealJid,
        )) {
      return _RetractionTarget.wrongAuthor;
    }
    if (roomId != null &&
        stored.trimmedMucStanzaId == roomId &&
        stored.senderJid == event.from.toString()) {
      return _RetractionTarget.authorized;
    }
    if (roomFeatures == null) return _RetractionTarget.unresolved;
    return _roomRetractionAuthor(
      original: stored,
      from: event.from,
      occupantId: roomFeatures.contains(mox.occupantIdXmlns)
          ? occupantId
          : null,
      realJid: actorRealJid,
      nonAnonymous: roomFeatures.contains('muc_nonanonymous'),
    );
  }

  Future<bool> _handleArchivedRetractionTombstone(
    mox.MessageEvent event, {
    required String accountJid,
    required Chat chat,
  }) async {
    final tombstone = event.extensions.get<MessageRetractionTombstoneData>();
    if (tombstone == null ||
        !event.isFromMAM ||
        normalizeWireMessageReferenceValue(event.id) == null) {
      return false;
    }
    if (chat.type == ChatType.groupChat &&
        (event.type != _messageTypeGroupchat ||
            event.from.toBare().toString() != chat.peerJid ||
            event.get<RoomOccupantIdData>()?.valid == false ||
            !resolveRoomStanzaId(
              event.get<mox.StableIdData>()?.stanzaIds,
              event.from.toBare().toString(),
            ).valid)) {
      return false;
    }
    final actorRealJid = _senderRealJidForInboundMessageEvent(
      event,
      chatType: chat.type,
    );
    var message = _applyArchivedSelfAcknowledgement(
      Message.fromMox(
        event,
        chatId: chat.chatId,
        accountJid: accountJid,
        senderRealJid: actorRealJid,
      ),
      event,
      accountJid: accountJid,
      chatType: chat.type,
    ).retractedCopy;
    final legacyOriginId = tombstone.legacyOriginId;
    if (legacyOriginId != null) {
      if (message.originID != null && message.originID != legacyOriginId) {
        return false;
      }
      message = message.copyWith(originID: legacyOriginId);
    }
    Future<bool?> persist(
      List<String>? roomFeatures,
    ) => _dbOpReturning<XmppDatabase, bool?>(
      (db) => db.transaction(() async {
        if (await db.isMessageDeleted(message, chat: chat)) return true;
        final existing = chat.type == ChatType.groupChat
            ? await db.getMessageByStanzaID(
                message.stanzaID,
                chatId: chat.chatId,
              )
            : await _storedXmppDuplicate(db: db, message: message);
        if (existing != null) {
          final author = _archivedTombstoneAuthor(
            tombstone: message,
            chat: chat,
            stored: existing,
            event: event,
            actorRealJid: actorRealJid,
            roomFeatures: roomFeatures,
          );
          if (author == _RetractionTarget.unresolved && roomFeatures == null) {
            return null;
          }
          if (author != _RetractionTarget.authorized) return false;
          await db.markMessageRetracted(existing.stanzaID, chatId: chat.chatId);
          if (message.acked && !existing.acked) {
            await db.markMessageAcked(existing.stanzaID, chatId: chat.chatId);
          }
        } else {
          await db.saveMessage(
            message,
            chatType: chat.type,
            selfJid: accountJid,
          );
        }
        return true;
      }),
    );
    final result = await persist(null);
    if (result != null) return result;
    if (accountJid != myJid) return false;
    final features = await _roomRetractionFeatures(
      event.from.toBare().toString(),
    );
    if (features == null) return false;
    return await persist(features) == true;
  }

  Future<_InboundMutationDisposition> _handleRetraction(
    mox.MessageEvent event, {
    required String accountJid,
    required String chatId,
  }) async {
    final retraction = event.extensions.get<mox.MessageRetractionData>();
    if (retraction == null) return _InboundMutationDisposition.notMutation;
    if (normalizeWireMessageReferenceValue(retraction.id) == null) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    if (!_isInboundMessageMutationAuthorized(event)) {
      _log.warning(_mucMutationRejectedLog);
      return _InboundMutationDisposition.permanentlyRejected;
    }

    final actorRealJid = _senderRealJidForInboundMessageEvent(
      event,
      chatType: event.type == _messageTypeGroupchat
          ? ChatType.groupChat
          : ChatType.chat,
    );
    final isRoom = event.type == _messageTypeGroupchat;
    final sender = isRoom
        ? event.from.toString()
        : event.from.toBare().toString();
    final evidence = event.get<RoomOccupantIdData>();
    if (isRoom &&
        (accountJid != myJid ||
            event.from.resource.isEmpty ||
            evidence?.valid == false)) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    final epoch = lifecycleEpoch;
    final features = isRoom
        ? await _roomRetractionFeatures(event.from.toBare().toString())
        : null;
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final request = _retractionEvidence(
      chatId: chatId,
      referenceId: retraction.id,
      sender: sender,
      realJid: actorRealJid,
      wireOccupant: evidence?.id,
      legacyWire: event.get<LegacyOriginRetraction>() != null,
      room: isRoom,
      features: features,
    );
    return _dbOpReturning<XmppDatabase, _InboundMutationDisposition>(
      (db) => db.transaction(
        () => _storeRetraction(
          db,
          request,
          isRoom ? ChatType.groupChat : ChatType.chat,
        ),
      ),
    );
  }

  PendingMessageRetraction _retractionEvidence({
    required String chatId,
    required String referenceId,
    required String sender,
    required String? realJid,
    required String? wireOccupant,
    required bool legacyWire,
    required bool room,
    required List<String>? features,
  }) {
    final awaiting = room && features == null;
    final occupant = awaiting || features?.contains(mox.occupantIdXmlns) == true
        ? wireOccupant
        : null;
    final nonAnonymous = features?.contains('muc_nonanonymous') == true;
    final legacyOrigin =
        legacyWire ||
        (features != null && !features.contains(mox.stableIdXmlns));
    final evidence = jsonEncode([
      sender,
      occupant,
      realJid,
      nonAnonymous,
      legacyOrigin,
    ]);
    return PendingMessageRetraction(
      chatId: chatId,
      referenceId: referenceId,
      senderJid: sender,
      occupantId: occupant,
      senderRealJid: realJid,
      nonAnonymous: nonAnonymous,
      legacyOrigin: legacyOrigin,
      authorEvidence: awaiting
          ? '${PendingRetractionEvidence.discoveryPrefix}$evidence'
          : evidence,
    );
  }

  Future<void> _retryRoomRetractions(int epoch) async {
    if (_bootstrapRunAborted(epoch) || !protocolActionsReady) return;
    final account = myJid;
    if (account == null) return;
    final db = await database;
    final requests = await db.roomRetractionsAwaitingDiscovery(account);
    final byRoom = <String, List<PendingMessageRetraction>>{};
    for (final request in requests) {
      final room = mox.JID.fromString(request.senderJid).toBare().toString();
      (byRoom[room] ??= []).add(request);
    }
    for (final entry in byRoom.entries) {
      if (_bootstrapRunAborted(epoch) || !protocolActionsReady) return;
      final features = await _roomRetractionFeatures(entry.key);
      if (features == null) continue;
      for (final raw in entry.value) {
        if (_bootstrapRunAborted(epoch) || !protocolActionsReady) return;
        await db.transaction(() async {
          if (!await db.deletePendingMessageRetraction(raw)) return;
          final chat = await db.getChat(raw.chatId);
          if (chat == null ||
              chat.accountJid != account ||
              chat.peerJid != entry.key ||
              chat.type != ChatType.groupChat) {
            return;
          }
          final verified = _retractionEvidence(
            chatId: raw.chatId,
            referenceId: raw.referenceId,
            sender: raw.senderJid,
            realJid: raw.senderRealJid,
            wireOccupant: raw.occupantId,
            legacyWire: raw.legacyOrigin,
            room: true,
            features: features,
          );
          await _storeRetraction(db, verified, ChatType.groupChat);
        });
      }
    }
  }

  Future<_InboundMutationDisposition> _storeRetraction(
    XmppDatabase db,
    PendingMessageRetraction request,
    ChatType type,
  ) async {
    if (type == ChatType.groupChat &&
        !request.awaitsRoomDiscovery &&
        !request.nonAnonymous &&
        (request.occupantId == null || request.occupantId!.isEmpty)) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    if (await db.isDeletedMessageReference(
      chatId: request.chatId,
      senderJid: request.senderJid,
      referenceId: request.referenceId,
    )) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    final candidates = request.awaitsRoomDiscovery
        ? const <Message>[]
        : await db.getMessagesByProtocolReferenceIds([
            request.referenceId,
          ], chatId: request.chatId);
    Message? matched;
    var wrongAuthor = false;
    for (final message in candidates) {
      switch (_resolveRetractionTarget(message, request, type)) {
        case _RetractionTarget.authorized:
          if (matched != null) {
            return _InboundMutationDisposition.permanentlyRejected;
          }
          matched = message;
        case _RetractionTarget.wrongAuthor:
          wrongAuthor = true;
        case _RetractionTarget.unresolved:
          break;
      }
    }
    if (matched != null) {
      await db.markMessageRetracted(matched.stanzaID, chatId: request.chatId);
      await db.deletePendingMessageRetraction(request);
      return _InboundMutationDisposition.applied;
    }
    if (wrongAuthor) {
      await db.deletePendingMessageRetraction(request);
      return _InboundMutationDisposition.permanentlyRejected;
    }
    if (utf8ByteLength(request.authorEvidence) > 16384 ||
        utf8ByteLength(request.referenceId) > 4096) {
      return _InboundMutationDisposition.permanentlyRejected;
    }
    await db.savePendingMessageRetraction(request);
    return _InboundMutationDisposition.durablyQueued;
  }

  Future<bool> _handlePinMessageMutation(mox.MessageEvent event) async {
    final mutation = event.get<PinMessageMutationData>();
    if (mutation == null) {
      return false;
    }
    if (!_isInboundPinMutationAuthorized(event)) {
      _log.warning(_mucMutationRejectedLog);
      return true;
    }
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) {
      return true;
    }
    final peerJid = _peerJidForEvent(event, accountJid: accountJid);
    if (peerJid == null) {
      return true;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getAccountChat(accountJid: accountJid, peerJid: peerJid),
    );
    if (chat == null) {
      return true;
    }
    final normalizedChat = _normalizedChatId(chat.chatId);
    if (normalizedChat == null) {
      return true;
    }
    final isGroupChat = event.type == _messageTypeGroupchat;
    final fromSelf = _isSelfMutationEvent(event);
    final senderJid = isGroupChat
        ? event.from.toString()
        : event.from.toBare().toString();
    final pinnerIdentity = _resolveInboundPinSenderIdentity(
      senderJid: senderJid,
      senderRealJid: _senderRealJidForInboundMutationEvent(
        event,
        isGroupChat: isGroupChat,
      ),
      chatId: normalizedChat,
      isGroupChat: isGroupChat,
      isArchived: _isArchivedOrOfflineMessage(event),
    );
    if (pinnerIdentity == null || pinnerIdentity.pinnerJid.trim().isEmpty) {
      return true;
    }
    if (mutation.scope == PinMessageMutationScope.all) {
      if (mutation.pinned || !await _isInboundPinClearAllAuthorized(event)) {
        return true;
      }
    }
    final outboundMutation = fromSelf
        ? _takeOutboundPinMutation(event.id)
        : null;
    final chatType = isGroupChat ? ChatType.groupChat : ChatType.chat;
    final reference = await _normalizePinMessageReferenceForChat(
      chatId: normalizedChat,
      chatType: chatType,
      messageReferenceId: mutation.messageId,
    );
    if (reference == null) {
      return true;
    }
    final pendingMutation = _PendingInboundPinMutation(
      messageReferenceId: reference,
      chatType: chatType,
      pinnerJid: pinnerIdentity.pinnerJid,
      identityVerified: pinnerIdentity.identityVerified,
      pinned: mutation.pinned,
      scope: mutation.scope,
      timestamp: mutation.timestamp,
      event: event,
    );
    if (mutation.scope == PinMessageMutationScope.all) {
      await _applyInboundPinMutation(
        chatId: normalizedChat,
        mutation: pendingMutation,
      );
      if (fromSelf) {
        _dropOutboundPinMutationByAction(
          chatId: normalizedChat,
          messageStanzaId: reference,
          pinned: mutation.pinned,
          scope: outboundMutation?.scope ?? mutation.scope,
        );
        await _clearPendingPinMutation(
          chatId: normalizedChat,
          messageStanzaId: reference,
          pinned: mutation.pinned,
          scope: outboundMutation?.scope ?? mutation.scope,
        );
      }
      try {
        await _acknowledgeMessage(event, chatId: normalizedChat);
      } catch (error, stackTrace) {
        _log.fine(_pinMutationAckFailedLog, error, stackTrace);
      }
      return true;
    }
    var message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) =>
          db.getMessageByProtocolReferenceId(reference, chatId: normalizedChat),
    );
    if (message == null) {
      _queuePendingInboundPinMutation(
        chatId: normalizedChat,
        messageReferenceId: reference,
        mutation: pendingMutation,
      );
      message = await _hydrateMissingPinMutationTargetFromArchive(
        chatId: normalizedChat,
        chatType: chatType,
        messageReferenceId: reference,
      );
      if (message == null) {
        return true;
      }
    }
    if (!_pinReferenceMatchesMessage(
      message: message,
      chatType: chatType,
      messageReferenceId: reference,
    )) {
      return true;
    }
    final resolvedMutation = _canonicalizeInboundPinMutationForTarget(
      chatId: normalizedChat,
      chatType: chatType,
      message: message,
      mutation: pendingMutation,
    );
    if (!await _isInboundPinSenderAuthorized(
      chatId: normalizedChat,
      chatType: chatType,
      mutation: resolvedMutation,
    )) {
      return true;
    }
    await _applyInboundPinMutation(
      chatId: normalizedChat,
      mutation: resolvedMutation,
    );
    if (fromSelf) {
      _dropOutboundPinMutationByAction(
        chatId: normalizedChat,
        messageStanzaId: reference,
        pinned: mutation.pinned,
        scope: outboundMutation?.scope ?? mutation.scope,
      );
      await _clearPendingPinMutation(
        chatId: normalizedChat,
        messageStanzaId: reference,
        pinned: mutation.pinned,
        scope: outboundMutation?.scope ?? mutation.scope,
      );
    }
    try {
      await _acknowledgeMessage(event, chatId: normalizedChat);
    } catch (error, stackTrace) {
      _log.fine(_pinMutationAckFailedLog, error, stackTrace);
    }
    return true;
  }

  Future<Message?> _hydrateMissingPinMutationTargetFromArchive({
    required String chatId,
    required ChatType chatType,
    required String messageReferenceId,
  }) async {
    final syncSession = _pinSyncSession(chatId);
    if (syncSession.archiveBootstrapInFlight) {
      return null;
    }
    final referenceId = messageReferenceId.trim();
    if (referenceId.isEmpty ||
        !syncSession.hydratingMissingReferences.add(referenceId)) {
      return null;
    }
    try {
      if (!await _canFetchArchiveForChat(chatId: chatId, chatType: chatType)) {
        return null;
      }
      final storedChat = await _loadPinChat(chatId);
      if (storedChat == null) return null;
      final chat = storedChat.copyWith(
        type: chatType,
        transport: MessageTransport.xmpp,
      );
      final sessionId = const Uuid().v4();
      try {
        return await ensureMessageAvailableFromMamForChatSession(
          sessionId: sessionId,
          chat: chat,
          messageId: referenceId,
          filter: MessageTimelineFilter.allWithContact,
          visibleWindowEmpty: true,
          pageSize: _sharedPinBootstrapPageSize,
        );
      } on TimeoutException {
        return null;
      } on XmppMessageException {
        return null;
      } finally {
        disposeChatArchiveSession(sessionId);
      }
    } finally {
      syncSession.hydratingMissingReferences.remove(referenceId);
    }
  }

  void _queuePendingInboundPinMutation({
    required String chatId,
    required String messageReferenceId,
    required _PendingInboundPinMutation mutation,
  }) {
    final normalizedChat = chatId.trim();
    final normalizedReference = messageReferenceId.trim();
    if (normalizedChat.isEmpty || normalizedReference.isEmpty) {
      return;
    }
    final pendingByReference = _pendingInboundPinMutationsByChatAndReference
        .putIfAbsent(
          normalizedChat,
          () => <String, List<_PendingInboundPinMutation>>{},
        );
    pendingByReference
        .putIfAbsent(normalizedReference, () => <_PendingInboundPinMutation>[])
        .add(mutation);
  }

  Future<void> _applyPendingInboundPinMutationsForMessage(
    Message message,
  ) async {
    final pendingByReference =
        _pendingInboundPinMutationsByChatAndReference[message.chatId];
    if (pendingByReference == null || pendingByReference.isEmpty) {
      return;
    }
    final drained = <_PendingInboundPinMutation>[];
    for (final referenceId in message.referenceIds) {
      final pending = pendingByReference.remove(referenceId);
      if (pending != null) {
        drained.addAll(pending);
      }
    }
    if (pendingByReference.isEmpty) {
      _pendingInboundPinMutationsByChatAndReference.remove(message.chatId);
    }
    for (final mutation in drained) {
      if (!_pinReferenceMatchesMessage(
        message: message,
        chatType: mutation.chatType,
        messageReferenceId: mutation.messageReferenceId,
      )) {
        continue;
      }
      final resolvedMutation = _canonicalizeInboundPinMutationForTarget(
        chatId: message.chatId,
        chatType: mutation.chatType,
        message: message,
        mutation: mutation,
      );
      if (!await _isInboundPinSenderAuthorized(
        chatId: message.chatId,
        chatType: mutation.chatType,
        mutation: resolvedMutation,
      )) {
        continue;
      }
      await _applyInboundPinMutation(
        chatId: message.chatId,
        mutation: resolvedMutation,
      );
    }
  }

  Future<void> _applyInboundPinMutation({
    required String chatId,
    required _PendingInboundPinMutation mutation,
  }) async {
    if (mutation.scope == PinMessageMutationScope.all) {
      await _dbOp<XmppDatabase>(
        (db) => db.clearMessagePins(
          chatId: chatId,
          messageReferenceId: mutation.messageReferenceId,
          pinnedAt: mutation.timestamp,
        ),
      );
      return;
    }
    if (mutation.pinned) {
      final selfPinnerJid = _selfPinnerJid();
      if (selfPinnerJid == null) {
        return;
      }
      final activeAggregate = await _activePinnedAggregateForReference(
        chatId: chatId,
        messageReferenceId: mutation.messageReferenceId,
        selfPinnerJid: selfPinnerJid,
      );
      if (activeAggregate != null) {
        return;
      }
    }
    await _dbOp<XmppDatabase>((db) async {
      final referencedMessage = await db.getMessageByProtocolReferenceId(
        mutation.messageReferenceId,
        chatId: chatId,
      );
      await db.applyMessagePinMutation(
        chatId: chatId,
        messageReferenceId: mutation.messageReferenceId,
        messageStanzaId: referencedMessage?.trimmedStanzaId,
        messageOriginId: referencedMessage?.trimmedOriginId,
        messageMucStanzaId: referencedMessage?.trimmedMucStanzaId,
        pinnerJid: mutation.pinnerJid,
        pinnedAt: mutation.timestamp,
        active: mutation.pinned,
        identityVerified: mutation.identityVerified,
      );
    });
  }

  Future<_InboundMutationDisposition> _handleReactions(
    mox.MessageEvent event, {
    required String accountJid,
    required String chatId,
  }) async {
    final reactions = event.extensions.get<mox.MessageReactionsData>();
    if (reactions == null) return _InboundMutationDisposition.notMutation;
    if (!_isInboundMessageMutationAuthorized(event)) {
      _log.warning(_mucMutationRejectedLog);
      return _InboundMutationDisposition.permanentlyRejected;
    }
    final sanitizedEmojis = reactions.emojis.clampReactionEmojis();
    if (reactions.emojis.isNotEmpty && sanitizedEmojis.isEmpty) {
      _log.fine('Dropping reactions with no valid emoji payload');
      return event.displayable
          ? _InboundMutationDisposition.notMutation
          : _InboundMutationDisposition.permanentlyRejected;
    }
    final isPrincipalAccount = sameBareAddress(accountJid, myJid);
    final referenceId = reactions.messageId.trim();
    if (referenceId.isEmpty) {
      return event.displayable
          ? _InboundMutationDisposition.notMutation
          : _InboundMutationDisposition.permanentlyRejected;
    }
    final bool isGroupChat = event.type == _messageTypeGroupchat;
    final rawSenderJid = isGroupChat
        ? event.from.toString()
        : event.from.toBare().toString();
    final senderRealJid = _senderRealJidForInboundMutationEvent(
      event,
      isGroupChat: isGroupChat,
    );
    final delayedAt = event.extensions
        .get<mox.DelayedDeliveryData>()
        ?.timestamp
        .toUtc();
    final updatedAt = _reactionUpdateTimestamp(event);
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => _messageByDirectionalReference(
        db: db,
        chatId: chatId,
        referenceId: referenceId,
        preferredSenderJid: null,
      ),
    );
    if (message == null) {
      _log.fine(
        'Queueing reaction chat=$chatId from=$rawSenderJid '
        'target=$referenceId fromMam=${event.isFromMAM} emojis=$sanitizedEmojis',
      );
      final disposition = isPrincipalAccount
          ? _InboundMutationDisposition.applied
          : await _savePendingXmppMutation(
              event: event,
              accountJid: accountJid,
              chatId: chatId,
              referenceId: referenceId,
              kind: LinkedXmppPendingMutationKind.reaction,
              emojis: sanitizedEmojis,
            );
      if (isPrincipalAccount) {
        _queuePendingInboundReaction(
          chatId: chatId,
          referenceId: referenceId,
          rawSenderJid: rawSenderJid,
          senderRealJid: senderRealJid,
          isGroupChat: isGroupChat,
          isArchived: _isArchivedOrOfflineMessage(event),
          emojis: sanitizedEmojis,
          updatedAt: updatedAt,
          delayedAt: delayedAt,
        );
      }
      return event.displayable
          ? _InboundMutationDisposition.notMutation
          : disposition;
    }
    _log.fine(
      'Applying reaction chat=$chatId from=$rawSenderJid '
      'target=$referenceId resolved=${message.stanzaID} '
      'fromMam=${event.isFromMAM} emojis=$sanitizedEmojis',
    );
    await _applyInboundReactionMutation(
      message: message,
      rawSenderJid: rawSenderJid,
      senderRealJid: senderRealJid,
      isGroupChat: isGroupChat,
      isArchived: _isArchivedOrOfflineMessage(event),
      emojis: sanitizedEmojis,
      updatedAt: updatedAt,
      delayedAt: delayedAt,
    );
    return event.displayable
        ? _InboundMutationDisposition.notMutation
        : _InboundMutationDisposition.applied;
  }

  void _queuePendingInboundReaction({
    required String chatId,
    required String referenceId,
    required String rawSenderJid,
    required String? senderRealJid,
    required bool isGroupChat,
    required bool isArchived,
    required List<String> emojis,
    required DateTime updatedAt,
    required DateTime? delayedAt,
  }) {
    final normalizedChatId = chatId.trim();
    final normalizedReferenceId = referenceId.trim();
    final normalizedSenderJid = rawSenderJid.trim();
    final normalizedSenderRealJid = bareAddress(senderRealJid)?.trim();
    if (normalizedChatId.isEmpty ||
        normalizedReferenceId.isEmpty ||
        normalizedSenderJid.isEmpty) {
      return;
    }
    final senderKey = normalizedSenderJid;
    final pendingByReference = _pendingInboundReactionsByChatAndReference
        .putIfAbsent(
          normalizedChatId,
          () => <String, Map<String, _PendingInboundReaction>>{},
        );
    final pendingBySender = pendingByReference.putIfAbsent(
      normalizedReferenceId,
      () => <String, _PendingInboundReaction>{},
    );
    final next = _PendingInboundReaction(
      rawSenderJid: normalizedSenderJid,
      senderRealJid:
          normalizedSenderRealJid == null || normalizedSenderRealJid.isEmpty
          ? null
          : normalizedSenderRealJid,
      isGroupChat: isGroupChat,
      isArchived: isArchived,
      emojis: List<String>.unmodifiable(emojis),
      updatedAt: updatedAt.toUtc(),
      delayedAt: delayedAt,
    );
    final existing = pendingBySender[senderKey];
    if (existing == null || !existing.updatedAt.isAfter(next.updatedAt)) {
      pendingBySender[senderKey] = next;
    }
  }

  Future<void> _applyPendingInboundReactionsForMessage(Message message) async {
    final chatId = message.chatId.trim();
    if (chatId.isEmpty) {
      return;
    }
    final pendingByReference =
        _pendingInboundReactionsByChatAndReference[chatId];
    if (pendingByReference == null || pendingByReference.isEmpty) {
      return;
    }
    final drained = <_PendingInboundReaction>[];
    for (final referenceId in _reactionReferenceIdsForMessage(message)) {
      final pendingBySender = pendingByReference.remove(referenceId);
      if (pendingBySender != null) {
        drained.addAll(pendingBySender.values);
      }
    }
    if (pendingByReference.isEmpty) {
      _pendingInboundReactionsByChatAndReference.remove(chatId);
    }
    for (final pending in drained) {
      await _applyInboundReactionMutation(
        message: message,
        rawSenderJid: pending.rawSenderJid,
        senderRealJid: pending.senderRealJid,
        isGroupChat: pending.isGroupChat,
        isArchived: pending.isArchived,
        emojis: pending.emojis,
        updatedAt: pending.updatedAt,
        delayedAt: pending.delayedAt,
      );
    }
  }

  Set<String> _reactionReferenceIdsForMessage(Message message) {
    final ids = <String>{};
    void addId(String? value) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) {
        return;
      }
      ids.add(trimmed);
    }

    addId(message.stanzaID);
    addId(message.originID);
    addId(message.mucStanzaId);
    return ids;
  }

  Future<void> _applyInboundReactionMutation({
    required Message message,
    required String rawSenderJid,
    required String? senderRealJid,
    required bool isGroupChat,
    required bool isArchived,
    required List<String> emojis,
    required DateTime updatedAt,
    required DateTime? delayedAt,
  }) async {
    final senderIdentity = _resolveInboundReactionSenderIdentity(
      senderJid: rawSenderJid,
      senderRealJid: senderRealJid,
      chatId: message.chatId,
      isGroupChat: isGroupChat,
      isArchived: isArchived,
    );
    if (senderIdentity == null) {
      _log.warning('Rejected direct reaction with invalid sender identity');
      return;
    }
    final chat = isGroupChat
        ? null
        : await _dbOpReturning<XmppDatabase, Chat?>(
            (db) => db.getChat(message.chatId),
          );
    if (!isGroupChat &&
        !_isDirectReactionSenderAuthorized(
          senderJid: senderIdentity.senderJid,
          accountJid: chat?.accountJid,
          peerJid: chat?.peerJid,
        )) {
      _log.warning('Rejected direct reaction from unauthorized sender');
      return;
    }
    final senderAliases = _reactionSenderAliases(
      rawSenderJid: rawSenderJid,
      senderJid: senderIdentity.senderJid,
      isGroupChat: isGroupChat,
    );
    final existingState = await _existingReactionStateForSender(
      messageId: message.stanzaID,
      senderJid: senderIdentity.senderJid,
      aliasSenderJids: senderAliases,
      chatId: message.chatId,
    );
    if (_isStaleDelayedReactionUpdate(
      delayedAt: delayedAt,
      existingState: existingState,
    )) {
      _log.fine('Dropped stale delayed reaction update');
      return;
    }
    await _dbOp<XmppDatabase>((db) async {
      for (final senderAlias in senderAliases) {
        await db.clearReactionsForMessageSender(
          messageId: message.stanzaID,
          senderJid: senderAlias,
          chatId: message.chatId,
        );
      }
      await db.replaceReactions(
        messageId: message.stanzaID,
        senderJid: senderIdentity.senderJid,
        emojis: emojis,
        updatedAt: updatedAt,
        identityVerified: senderIdentity.identityVerified,
        chatId: message.chatId,
      );
    });
  }

  Set<String> _reactionSenderAliases({
    required String rawSenderJid,
    required String senderJid,
    required bool isGroupChat,
  }) {
    if (!isGroupChat) {
      return const <String>{};
    }
    final normalizedRawSenderJid = rawSenderJid.trim();
    final normalizedSenderJid = senderJid.trim();
    if (normalizedSenderJid.isEmpty) {
      return const <String>{};
    }
    final aliases = <String>{};
    for (final candidate in <String?>[normalizedRawSenderJid]) {
      if (candidate == null || candidate.isEmpty) {
        continue;
      }
      if (candidate != normalizedSenderJid) {
        aliases.add(candidate);
      }
    }
    return aliases;
  }

  Future<ReactionState?> _existingReactionStateForSender({
    required String chatId,
    required String messageId,
    required String senderJid,
    required Set<String> aliasSenderJids,
  }) async {
    final canonicalState = await _dbOpReturning<XmppDatabase, ReactionState?>(
      (db) => db.getReactionState(
        messageId: messageId,
        senderJid: senderJid,
        chatId: chatId,
      ),
    );
    if (aliasSenderJids.isEmpty) {
      return canonicalState;
    }
    var newestState = canonicalState;
    for (final aliasSenderJid in aliasSenderJids) {
      final aliasState = await _dbOpReturning<XmppDatabase, ReactionState?>(
        (db) => db.getReactionState(
          messageId: messageId,
          senderJid: aliasSenderJid,
          chatId: chatId,
        ),
      );
      if (aliasState == null) {
        continue;
      }
      if (newestState == null ||
          aliasState.updatedAt.isAfter(newestState.updatedAt)) {
        newestState = aliasState;
      }
    }
    return newestState;
  }

  void _enqueueCalendarSyncWork({
    required CalendarSyncMessage syncMessage,
    required mox.MessageEvent event,
    required FileMetadataData? metadata,
    required String chatId,
  }) {
    _ensureCalendarSyncQueueWorker();
    _calendarSyncQueue.add(
      _CalendarSyncWork(
        syncMessage: syncMessage,
        event: event,
        metadata: metadata,
        chatId: chatId,
      ),
    );
  }

  void _ensureCalendarSyncQueueWorker() {
    if (_calendarSyncQueue.isClosed) {
      _calendarSyncQueue = StreamController<_CalendarSyncWork>();
    }
    if (_calendarSyncQueueSubscription != null) {
      return;
    }
    late final StreamSubscription<void> subscription;
    subscription = _calendarSyncQueue.stream
        .asyncMap(_runCalendarSyncWork)
        .listen(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            _log.warning(
              'Calendar sync queue worker failed.',
              error,
              stackTrace,
            );
          },
          onDone: () {
            if (identical(_calendarSyncQueueSubscription, subscription)) {
              _calendarSyncQueueSubscription = null;
            }
          },
        );
    _calendarSyncQueueSubscription = subscription;
  }

  Future<void> _runCalendarSyncWork(_CalendarSyncWork work) async {
    Object? completionError;
    StackTrace? completionStackTrace;
    try {
      await _processQueuedCalendarSyncWork(work);
    } on XmppAbortedException catch (error, stackTrace) {
      completionError = error;
      completionStackTrace = stackTrace;
    } on Exception catch (error, stackTrace) {
      _log.warning('Queued calendar sync work failed.', error, stackTrace);
      try {
        await _recordCalendarSyncWorkFailure(work);
      } on XmppAbortedException catch (abortError, abortStackTrace) {
        completionError = abortError;
        completionStackTrace = abortStackTrace;
      }
    } finally {
      _calendarSyncWorkCompletions++;
      _completeCalendarSyncMamWork(
        work,
        error: completionError,
        stackTrace: completionStackTrace,
      );
    }
  }

  Future<void> _abortCalendarSyncQueue(
    Object error,
    StackTrace stackTrace,
  ) async {
    final abortSignal = _calendarSyncAbortSignal;
    _calendarSyncAbortSignal = Completer<void>();
    if (!abortSignal.isCompleted) {
      abortSignal.complete();
    }

    final subscription = _calendarSyncQueueSubscription;
    final queue = _calendarSyncQueue;
    _calendarSyncQueueSubscription = null;
    _calendarSyncQueue = StreamController<_CalendarSyncWork>();
    final cancel = subscription?.cancel();
    if (cancel != null) {
      unawaited(
        cancel.catchError((Object error, StackTrace stackTrace) {
          _log.fine('Failed to cancel calendar sync queue.', error, stackTrace);
        }),
      );
    }
    if (!queue.isClosed) {
      unawaited(
        queue.close().catchError((Object error, StackTrace stackTrace) {
          _log.fine('Failed to close calendar sync queue.', error, stackTrace);
        }),
      );
    }

    final waiters = Map<({String mamId, String queryId}), Completer<void>>.of(
      _calendarSyncMamWorkWaiters,
    );
    _calendarSyncMamWorkWaiters.clear();
    _calendarSyncMamWorkOutcomes.clear();
    _calendarSyncMamWorkOutcomeOrder.clear();
    for (final waiter in waiters.values) {
      if (!waiter.isCompleted) {
        waiter.completeError(error, stackTrace);
      }
    }
  }

  Future<T> _awaitCalendarSyncQueueWork<T>(Future<T> future) async {
    final abort = _calendarSyncAbortSignal.future.then<T>(
      (_) => throw XmppAbortedException(),
    );
    while (true) {
      final progressMark = _calendarSyncWorkCompletions;
      try {
        return await Future.any<T>([
          future.timeout(_calendarSyncDispatchTimeout),
          abort,
        ]);
      } on TimeoutException {
        if (_calendarSyncWorkCompletions == progressMark) {
          rethrow;
        }
      }
    }
  }

  Future<void> _waitForCalendarSyncMamResults({
    required String queryId,
    required AccountMamPage result,
  }) async {
    final resolvedQueryId = _resolvedCalendarSyncMamQueryId(
      queryId: queryId,
      result: result,
    );
    if (resolvedQueryId == null) {
      return;
    }
    final keys = _calendarSyncMamWorkKeysForResult(
      queryId: resolvedQueryId,
      result: result,
    ).toSet();
    if (keys.isEmpty) {
      return;
    }
    final waits = <Future<void>>[];
    for (final key in keys) {
      final outcome = _calendarSyncMamWorkOutcomes[key];
      if (outcome != null) {
        final error = outcome.error;
        if (error != null) {
          return Future<void>.error(
            error,
            outcome.stackTrace ?? StackTrace.current,
          );
        }
        continue;
      }
      final waiter = _calendarSyncMamWorkWaiters.putIfAbsent(
        key,
        Completer<void>.new,
      );
      waits.add(waiter.future);
    }
    if (waits.isNotEmpty) {
      await awaitAllWithIdleTimeout(
        waits: waits,
        idleTimeout: _calendarSyncMamPageIdleTimeout,
      );
    }
  }

  @visibleForTesting
  void setCalendarMamPageIdleTimeoutOverride(Duration? timeout) {
    _calendarSyncMamPageIdleTimeout = timeout ?? _calendarSyncDispatchTimeout;
  }

  String? _resolvedCalendarSyncMamQueryId({
    required String queryId,
    required AccountMamPage result,
  }) {
    final resultQueryId = result.queryId?.trim();
    if (resultQueryId != null && resultQueryId.isNotEmpty) {
      return resultQueryId;
    }
    final fallbackQueryId = queryId.trim();
    return fallbackQueryId.isEmpty ? null : fallbackQueryId;
  }

  Iterable<({String mamId, String queryId})> _calendarSyncMamWorkKeysForResult({
    required String queryId,
    required AccountMamPage result,
  }) sync* {
    for (final message in result.entries) {
      final mamId = message.id;
      if (mamId.isEmpty) {
        continue;
      }
      final body = message.message?.firstTag('body')?.innerText();
      if (body == null || body.isEmpty) {
        continue;
      }
      if (!CalendarSyncMessage.isCalendarSyncEnvelope(body)) {
        continue;
      }
      yield (queryId: queryId, mamId: mamId);
    }
  }

  ({String mamId, String queryId})? _calendarSyncMamWorkKeyForEvent(
    mox.MessageEvent event,
  ) {
    final mamContext = event.get<mox.MAMContextData>();
    final queryId = mamContext?.queryId?.trim();
    final mamId = mamContext?.mamId;
    if (queryId == null || queryId.isEmpty || mamId == null || mamId.isEmpty) {
      return null;
    }
    return (queryId: queryId, mamId: mamId);
  }

  Future<void> _rejectCalendarSyncMamEvent(mox.MessageEvent event) async {
    final key = _calendarSyncMamWorkKeyForEvent(event);
    final body = event.extensions.get<mox.MessageBodyData>()?.body;
    final text = body != null && body.isNotEmpty ? body : event.text;
    if (key == null || !CalendarSyncMessage.isCalendarSyncEnvelope(text)) {
      return;
    }
    if (await _legacyPersonalCalendarChat(event) == null) {
      _completeCalendarSyncMamWorkKey(key);
      return;
    }
    if (_manualHistoryQueries.containsKey(key.queryId)) {
      try {
        await _markCalendarMamCoverageIncomplete();
      } on Exception catch (error, stackTrace) {
        final failure = XmppMessageException(error);
        _completeCalendarSyncMamWorkKey(
          key,
          error: failure,
          stackTrace: stackTrace,
        );
        throw failure;
      }
      _completeCalendarSyncMamWorkKey(key);
    } else {
      _completeCalendarSyncMamWorkKey(key, error: XmppMessageException());
    }
  }

  void _completeCalendarSyncMamWork(
    _CalendarSyncWork work, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    final key = _calendarSyncMamWorkKeyForEvent(work.event);
    if (key == null) {
      return;
    }
    _completeCalendarSyncMamWorkKey(key, error: error, stackTrace: stackTrace);
  }

  void _completeCalendarSyncMamWorkKey(
    ({String mamId, String queryId}) key, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    final waiter = _calendarSyncMamWorkWaiters.remove(key);
    if (waiter != null) {
      if (waiter.isCompleted) {
        return;
      }
      if (error == null) {
        waiter.complete();
      } else {
        waiter.completeError(error, stackTrace ?? StackTrace.current);
      }
      return;
    }
    _rememberCalendarSyncMamWorkOutcome(
      key,
      error: error,
      stackTrace: stackTrace,
    );
  }

  void _rememberCalendarSyncMamWorkOutcome(
    ({String mamId, String queryId}) key, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!_calendarSyncMamWorkOutcomes.containsKey(key)) {
      _calendarSyncMamWorkOutcomeOrder.add(key);
    }
    _calendarSyncMamWorkOutcomes[key] = (error: error, stackTrace: stackTrace);
    while (_calendarSyncMamWorkOutcomeOrder.length >
        _calendarSyncMamWorkOutcomeLimit) {
      _calendarSyncMamWorkOutcomes.remove(
        _calendarSyncMamWorkOutcomeOrder.removeFirst(),
      );
    }
  }

  Future<void> _recordCalendarSyncWorkFailure(_CalendarSyncWork work) async {
    try {
      await _recordCalendarMamEnvelopeFailure(
        mamSession: _calendarMamSessionFor(work.chatId),
        event: work.event,
      );
    } on XmppAbortedException {
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.fine(
        'Failed to record calendar sync work failure.',
        error,
        stackTrace,
      );
    }
  }

  void _markCalendarArchiveReplayInterrupted() {
    _mamGlobalSyncCompletedSinceConnect = false;
    if (_mamGlobalSyncInFlight) {
      _log.info('Global MAM archive replay marked interrupted.');
      _mamGlobalSyncOwner = null;
      _mamGlobalArchiveReplayInterrupted = true;
      _mamGlobalCalendarProcessingFailed = true;
    }
    for (final session in _calendarMamSessions.values) {
      if (session.inFlight) {
        session.recordPageProcessingFailure();
      }
    }
  }

  bool _handleMailPushHint(mox.MessageEvent event) {
    final hint = event.extensions.get<MailPushHintData>();
    if (hint == null) {
      return false;
    }
    final accountJid = myJid?.trim();
    if (accountJid == null ||
        accountJid.isEmpty ||
        !_mailPushHintMatchesAccount(hint, accountJid)) {
      return false;
    }
    if (event.isFromMAM || event.isCarbon) {
      return true;
    }
    emitMailPushHint(
      XmppMailPushHint(
        fromJid: hint.fromJid,
        toJid: hint.toJid,
        stanzaId: hint.stanzaId,
      ),
    );
    return true;
  }

  bool _mailPushHintMatchesAccount(MailPushHintData hint, String accountJid) {
    final fromJid = bareAddress(hint.fromJid);
    final normalizedAccountJid = bareAddress(accountJid);
    if (fromJid == null || normalizedAccountJid == null) {
      return false;
    }
    final fromDomain = addressDomainPart(fromJid)?.toLowerCase();
    final accountDomain = addressDomainPart(
      normalizedAccountJid,
    )?.toLowerCase();
    if (accountDomain == null || fromDomain != accountDomain) {
      return false;
    }
    final toJid = hint.toJid?.trim();
    if (toJid != null &&
        toJid.isNotEmpty &&
        !sameBareAddress(toJid, accountJid)) {
      return false;
    }
    return true;
  }

  Future<bool> _handleCalendarSync(
    mox.MessageEvent event, {
    FileMetadataData? metadata,
  }) async {
    final messageText = event.text;
    if (messageText.isEmpty) return false;
    final syncMessage = CalendarSyncMessage.tryParseEnvelope(messageText);
    if (syncMessage == null) {
      return false;
    }
    if (!isWithinUtf8ByteLimit(
      messageText,
      maxBytes: CalendarSyncMessage.maxEnvelopeLength,
    )) {
      _log.warning('Dropped calendar sync message exceeding size limits');
      await _rejectCalendarSyncMamEvent(event);
      await _acknowledgeMessage(event);
      return true;
    }

    final chatId = await _legacyPersonalCalendarChat(event);
    if (chatId == null) {
      final mamWorkKey = _calendarSyncMamWorkKeyForEvent(event);
      if (mamWorkKey != null) {
        _completeCalendarSyncMamWorkKey(mamWorkKey);
      }
      await _acknowledgeMessage(event);
      return true;
    }

    _enqueueCalendarSyncWork(
      syncMessage: syncMessage,
      event: event,
      metadata: metadata,
      chatId: chatId,
    );

    return true;
  }

  Future<void> _processQueuedCalendarSyncWork(_CalendarSyncWork work) async {
    final syncMessage = work.syncMessage;
    final event = work.event;
    final chatId = work.chatId;
    final calendarMamSession = _calendarMamSessionFor(chatId);

    if (await _isBlockedInboundSender(event, myJid)) {
      if (event.isFromMAM) {
        await _recordRejectedCalendarEnvelope(
          syncMessage: syncMessage,
          event: event,
        );
        await _recordCalendarMamEnvelopeResult(
          mamSession: calendarMamSession,
          event: event,
          inbound: _calendarSyncInbound(syncMessage, event, null),
        );
      }
      return;
    }

    if (!canUsePersonalCalendarSync) {
      _log.info('Dropped calendar sync envelope for unsupported sync scope');
      if (event.isFromMAM) {
        await _recordRejectedCalendarEnvelope(
          syncMessage: syncMessage,
          event: event,
        );
        await _recordCalendarMamEnvelopeResult(
          mamSession: calendarMamSession,
          event: event,
          inbound: _calendarSyncInbound(syncMessage, event, null),
        );
      }
      return;
    }

    if (event.isFromMAM) {
      _log.fine('Received calendar sync message type: ${syncMessage.type}');
    } else {
      _log.info('Received calendar sync message type: ${syncMessage.type}');
    }
    if (_isSnapshotCalendarMessage(syncMessage)) {
      final applied = await _handleCalendarSnapshot(
        syncMessage,
        event,
        metadata: work.metadata,
        allowRemoteDownload: true,
        allowSelfDownloadOverrides: true,
        mamSession: calendarMamSession,
        onMessageDecoded: (fullMessage, decodedEvent, snapshotResult) async {
          final outcome = await _invokeCalendarCallback(
            fullMessage,
            decodedEvent,
            snapshotResult,
          );
          return outcome == true;
        },
      );
      if (event.isFromMAM && !applied) {
        await _recordCalendarMamEnvelopeFailure(
          mamSession: calendarMamSession,
          event: event,
        );
      } else {
        await _recordCalendarMamEnvelopeResult(
          mamSession: calendarMamSession,
          event: event,
          inbound: _calendarSyncInbound(syncMessage, event, null),
        );
      }
      return;
    }

    final outcome = await _invokeCalendarCallback(syncMessage, event, null);
    if (event.isFromMAM && outcome == null) {
      await _recordCalendarMamEnvelopeFailure(
        mamSession: calendarMamSession,
        event: event,
      );
      return;
    }
    await _recordCalendarMamEnvelopeResult(
      mamSession: calendarMamSession,
      event: event,
      inbound: _calendarSyncInbound(syncMessage, event, null),
    );
  }

  bool _isSnapshotCalendarMessage(CalendarSyncMessage message) {
    if (message.type == CalendarSyncType.snapshot) {
      return true;
    }
    if (message.isSnapshot) {
      return true;
    }
    final url = message.snapshotUrl;
    if (url == null) {
      return false;
    }
    return url.trim().isNotEmpty;
  }

  Future<bool> _handleCalendarSnapshot(
    CalendarSyncMessage syncMessage,
    mox.MessageEvent event, {
    FileMetadataData? metadata,
    required bool allowRemoteDownload,
    required bool allowSelfDownloadOverrides,
    required _CalendarMamSession mamSession,
    required Future<bool> Function(
      CalendarSyncMessage fullMessage,
      mox.MessageEvent event,
      CalendarSnapshotResult? snapshotResult,
    )
    onMessageDecoded,
  }) async {
    final url = syncMessage.snapshotUrl;
    final hasUrl = url != null && url.trim().isNotEmpty;
    final inlineData = syncMessage.data;
    final hasInlineData = inlineData != null && inlineData.isNotEmpty;
    if (!hasUrl && metadata == null && hasInlineData) {
      final snapshotChecksum =
          syncMessage.snapshotChecksum ?? syncMessage.checksum;
      final inlineMessage = syncMessage.copyWith(
        type: CalendarSyncType.snapshot,
        isSnapshot: true,
        snapshotChecksum: snapshotChecksum,
      );
      try {
        final applied = await onMessageDecoded(inlineMessage, event, null);
        if (applied && mamSession.inFlight) {
          mamSession.snapshotSeen = true;
        }
        return applied;
      } on Exception catch (e) {
        _log.warning('Failed to process calendar snapshot: $e');
      }
      return false;
    }
    if (!hasUrl && metadata == null) {
      _log.warning('Snapshot message missing URL');
      await _maybeNotifySnapshotUnavailable(event, mamSession: mamSession);
      return false;
    }

    try {
      final bool? allowSelfOverride = allowSelfDownloadOverrides
          ? allowSelfDownloadOverrides
          : null;
      final decoded = await _decodeSnapshotFromAttachment(
        url ?? '',
        metadata: metadata,
        allowHttpOverride: allowSelfOverride,
        allowInsecureHostsOverride: allowSelfOverride,
        allowRemoteDownload: allowRemoteDownload,
      );
      if (decoded == null) {
        _log.warning(_calendarSnapshotDecodeFailedMessage);
        await _maybeNotifySnapshotUnavailable(event, mamSession: mamSession);
        return false;
      }

      if ((syncMessage.snapshotChecksum != null &&
              syncMessage.snapshotChecksum != decoded.checksum) ||
          (syncMessage.checksum != null &&
              syncMessage.checksum != decoded.checksum) ||
          (syncMessage.snapshotVersion != null &&
              syncMessage.snapshotVersion != decoded.version)) {
        _log.warning(_calendarSnapshotMetadataMismatchMessage);
        await _maybeNotifySnapshotUnavailable(event, mamSession: mamSession);
        return false;
      }

      final fullMessage = CalendarSyncMessage(
        type: CalendarSyncType.snapshot,
        checksum: decoded.checksum,
        timestamp: syncMessage.timestamp,
        isSnapshot: true,
        snapshotChecksum: decoded.checksum,
        snapshotVersion: decoded.version,
        snapshotUrl: url ?? metadata?.sourceUrls?.first,
      );

      final applied = await onMessageDecoded(fullMessage, event, decoded);
      if (applied && mamSession.inFlight) {
        mamSession.snapshotSeen = true;
      }
      return applied;
    } on Exception catch (e) {
      _log.warning('Failed to process calendar snapshot: $e');
    }
    return false;
  }

  Future<CalendarSnapshotResult?> _decodeSnapshotFromAttachment(
    String url, {
    FileMetadataData? metadata,
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
    required bool allowRemoteDownload,
  }) async {
    if (metadata != null) {
      final decoded = await _decodeSnapshotFromMetadata(
        metadata,
        allowHttpOverride: allowHttpOverride,
        allowInsecureHostsOverride: allowInsecureHostsOverride,
        allowRemoteDownload: allowRemoteDownload,
      );
      if (decoded != null) {
        return decoded;
      }
    }
    if (!allowRemoteDownload) {
      return null;
    }
    return _downloadAndDecodeSnapshot(
      url,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
    );
  }

  Future<CalendarSnapshotResult?> _decodeSnapshotFromMetadata(
    FileMetadataData metadata, {
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
    required bool allowRemoteDownload,
  }) async {
    await _dbOp<XmppDatabase>((db) => db.saveFileMetadata(metadata));
    final existingPath = metadata.path?.trim();
    final existingFile = existingPath == null || existingPath.isEmpty
        ? null
        : File(existingPath);
    if (existingFile?.existsSync() ?? false) {
      return _decodeSnapshotFile(existingFile!);
    }
    if (!allowRemoteDownload) {
      return null;
    }
    final path = await downloadInboundAttachment(
      metadataId: metadata.id,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
      maxBytesOverride: CalendarSnapshotCodec.maxCompressedBytes,
    );
    if (path == null) return null;
    final file = File(path);
    return _decodeSnapshotFile(file);
  }

  Future<CalendarSnapshotResult?> _downloadAndDecodeSnapshot(
    String url, {
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
  }) async {
    final bytes = await _downloadSnapshotAssetBytes(
      url,
      maxBytes: _calendarSnapshotDownloadMaxBytes,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
    );
    if (bytes == null) {
      return null;
    }
    return _decodeSnapshotBytes(bytes);
  }

  Future<CalendarSnapshotResult?> _decodeSnapshotFile(File file) =>
      CalendarSnapshotCodec.decodeFile(file);

  Future<CalendarSnapshotResult?> _decodeSnapshotBytes(Uint8List bytes) =>
      CalendarSnapshotCodec.decodeAsync(bytes);

  Future<Uint8List?> _downloadSnapshotAssetBytes(
    String url, {
    required int maxBytes,
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
  }) async {
    final operationEpoch = lifecycleEpoch;
    void requireSession() {
      if (operationEpoch != lifecycleEpoch || myJid == null) {
        throw XmppAbortedException();
      }
    }

    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;

    File? tmpFile;
    try {
      final directory = await _attachmentCacheDirectory();
      final fileName = '.snapshot_${DateTime.now().millisecondsSinceEpoch}.tmp';
      tmpFile = File(p.join(directory.path, fileName));

      const allowInsecureDownloads =
          !kReleaseMode && kAllowInsecureXmppAttachmentDownloads;
      final allowHttpOverrideEnabled = allowHttpOverride == true;
      final allowInsecureHostsOverrideEnabled =
          allowInsecureHostsOverride == true;
      final allowHttp =
          !kReleaseMode && (allowHttpOverrideEnabled || allowInsecureDownloads);
      final allowInsecureHosts =
          !kReleaseMode &&
          (allowInsecureHostsOverrideEnabled || allowInsecureDownloads);
      await _downloadUrlToFile(
        uri: uri,
        destination: tmpFile,
        maxBytes: maxBytes,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
        requireSession: requireSession,
      );

      return await tmpFile.readAsBytes();
    } finally {
      if (tmpFile != null && await tmpFile.exists()) {
        await tmpFile.delete();
      }
    }
  }

  Future<bool?> _invokeCalendarCallback(
    CalendarSyncMessage syncMessage,
    mox.MessageEvent event,
    CalendarSnapshotResult? snapshotResult,
  ) async {
    final inbound = _calendarSyncInbound(syncMessage, event, snapshotResult);
    final dispatch = CalendarSyncDispatch(inbound: inbound);
    if (!_calendarSyncDispatchController.hasListener) {
      _log.info('No calendar sync listeners registered - queuing for bloc');
      _observeQueuedCalendarDispatch(
        dispatch,
        event,
        acknowledge: !event.isFromMAM,
      );
      _pendingCalendarSyncDispatches.add(dispatch);
      return null;
    }
    _calendarSyncDispatchController.add(dispatch);
    try {
      final outcome = await _awaitCalendarSyncQueueWork(dispatch.result);
      try {
        await _acknowledgeMessage(event);
      } catch (error, stackTrace) {
        _log.fine(_calendarSyncAckFailedLog, error, stackTrace);
      }
      return outcome;
    } on XmppAbortedException {
      rethrow;
    } on TimeoutException catch (error, stackTrace) {
      _log.warning('Calendar sync handler timed out.', error, stackTrace);
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.warning('Calendar sync handler failed.', error, stackTrace);
      return null;
    }
  }

  void _observeQueuedCalendarDispatch(
    CalendarSyncDispatch dispatch,
    mox.MessageEvent event, {
    required bool acknowledge,
  }) {
    unawaited(() async {
      try {
        await dispatch.result;
        if (acknowledge) {
          await _acknowledgeMessage(event);
        }
      } on Exception catch (error, stackTrace) {
        _log.fine(_calendarSyncAckFailedLog, error, stackTrace);
      }
    }());
  }

  void _abortPendingCalendarSyncDispatches(
    Object error,
    StackTrace stackTrace,
  ) {
    while (_pendingCalendarSyncDispatches.isNotEmpty) {
      _pendingCalendarSyncDispatches.removeFirst().completeError(
        error,
        stackTrace,
      );
    }
  }

  void _flushPendingCalendarSyncDispatches() {
    while (_calendarSyncDispatchController.hasListener &&
        _pendingCalendarSyncDispatches.isNotEmpty) {
      _calendarSyncDispatchController.add(
        _pendingCalendarSyncDispatches.removeFirst(),
      );
    }
  }

  Future<void> _maybeNotifySnapshotUnavailable(
    mox.MessageEvent event, {
    required _CalendarMamSession mamSession,
  }) async {
    if (!mamSession.inFlight && !event.isFromMAM) {
      return;
    }
    if (mamSession.snapshotUnavailableNotified) {
      return;
    }
    mamSession.snapshotUnavailableNotified = true;
    await _emitCalendarSnapshotWarning();
  }

  Future<void> _emitCalendarSnapshotWarning() async {
    const warning = CalendarSyncWarning(
      type: CalendarSyncWarningType.snapshotUnavailable,
    );
    await _emitCalendarSyncWarning(warning);
  }

  Future<void> _emitCalendarArchiveIncompleteWarning() async {
    const warning = CalendarSyncWarning(
      type: CalendarSyncWarningType.archiveIncomplete,
    );
    await _emitCalendarSyncWarning(warning);
  }

  Future<void> _emitCalendarSyncWarning(CalendarSyncWarning warning) async {
    if (!_calendarSyncWarningController.hasListener) {
      _log.info('No calendar sync warning listeners registered');
      await _storePendingCalendarSyncWarning(warning);
      return;
    }
    try {
      _calendarSyncWarningController.add(warning);
    } catch (e) {
      _log.warning('Calendar sync warning dispatch failed: $e');
      await _storePendingCalendarSyncWarning(warning);
    }
  }

  Future<void> _storePendingCalendarSyncWarning(
    CalendarSyncWarning warning,
  ) async {
    final storage = _calendarSyncWarningStorage();
    if (storage == null) {
      return;
    }
    try {
      await storage.write(_calendarSyncWarningStorageKey, warning.type.name);
    } on Exception catch (error, stackTrace) {
      _log.fine('Failed to persist calendar sync warning.', error, stackTrace);
    }
  }

  Storage? _calendarSyncWarningStorage() {
    try {
      return HydratedBloc.storage;
    } on StorageNotFound {
      return null;
    }
  }

  String get _calendarSyncWarningStorageKey =>
      '$authStoragePrefix$_calendarSyncWarningStorageKeyName';

  CalendarSyncWarning? _calendarSyncWarningFromWire(String value) {
    for (final type in CalendarSyncWarningType.values) {
      if (type.name == value) {
        return CalendarSyncWarning(type: type);
      }
    }
    return null;
  }

  CalendarState? _readDirectPersonalCalendarState() {
    final Object? raw;
    try {
      raw = HydratedBloc.storage.read(authStoragePrefix);
    } on StorageNotFound {
      return null;
    }
    if (raw is Map) {
      final decoded = CalendarStateStorageCodec.decode(
        Map<String, dynamic>.from(raw),
      );
      if (decoded != null) {
        return decoded;
      }
    }
    return null;
  }

  CalendarSyncState _readPersonalCalendarSyncState() {
    final store = const PersonalCalendarSyncStateStore();
    final stored = store.readStored();
    if (stored != null) {
      return stored;
    }
    final state = _readDirectPersonalCalendarState();
    if (state?.model.hasCalendarData != true) {
      return const CalendarSyncState();
    }
    return CalendarSyncState.readLegacy();
  }

  Future<void> _writePersonalCalendarSyncState(CalendarSyncState state) async {
    await const PersonalCalendarSyncStateStore().write(state);
  }

  Future<void> _writePersonalCalendarSyncStateForMamGlobal(
    CalendarSyncState state, {
    required Object syncOwner,
    required int operationEpoch,
  }) async {
    _throwIfMamGlobalSyncOwnerChanged(
      operationEpoch: operationEpoch,
      syncOwner: syncOwner,
    );
    await const PersonalCalendarSyncStateStore().write(state);
    _throwIfMamGlobalSyncOwnerChanged(
      operationEpoch: operationEpoch,
      syncOwner: syncOwner,
    );
  }

  Future<void> _ensurePersonalCalendarSyncStateStored(
    CalendarSyncState state,
  ) async {
    if (state == const CalendarSyncState()) {
      return;
    }
    final store = const PersonalCalendarSyncStateStore();
    if (store.readStored() != null) {
      return;
    }
    await store.write(state);
  }

  CalendarSyncInbound _calendarSyncInbound(
    CalendarSyncMessage syncMessage,
    mox.MessageEvent event,
    CalendarSnapshotResult? snapshotResult,
  ) {
    return CalendarSyncInbound(
      message: syncMessage,
      stanzaId: _calendarSyncStanzaId(event),
      receivedAt: _calendarSyncTimestamp(event),
      isFromMam: event.isFromMAM,
      snapshotResult: snapshotResult,
    );
  }

  Future<void> _recordRejectedCalendarEnvelope({
    required CalendarSyncMessage syncMessage,
    required mox.MessageEvent event,
  }) async {
    final inbound = _calendarSyncInbound(syncMessage, event, null);
    final state = _readPersonalCalendarSyncState().markHandled(inbound);
    await _writePersonalCalendarSyncState(state);
  }

  Future<void> _recordCalendarMamEnvelopeResult({
    required _CalendarMamSession mamSession,
    required mox.MessageEvent event,
    required CalendarSyncInbound inbound,
  }) async {
    if (!event.isFromMAM) {
      return;
    }
    final handled = _calendarSyncStateCoversInbound(inbound: inbound);
    if (handled) {
      return;
    }
    await _recordCalendarMamEnvelopeFailure(
      mamSession: mamSession,
      event: event,
    );
  }

  Future<void> _recordCalendarMamEnvelopeFailure({
    required _CalendarMamSession mamSession,
    required mox.MessageEvent event,
  }) async {
    if (!event.isFromMAM) {
      return;
    }
    if (mamSession.inFlight) {
      mamSession.recordPageProcessingFailure();
    }
    if (!_mamGlobalSyncInFlight || mamSession.inFlight) {
      return;
    }
    await _markCalendarMamCoverageIncomplete();
  }

  Future<void> _markCalendarMamCoverageIncomplete() async {
    _mamGlobalCalendarProcessingFailed = true;
    await _writePersonalCalendarSyncState(
      _readPersonalCalendarSyncState().markCoverageIncomplete(),
    );
    if (_readPersonalCalendarSyncState().hasCompleteCoverage) {
      throw XmppMessageException();
    }
  }

  bool _calendarSyncStateCoversInbound({required CalendarSyncInbound inbound}) {
    final state = _readPersonalCalendarSyncState();
    final inboundId = inbound.stanzaId?.trim();
    if (inboundId != null &&
        inboundId.isNotEmpty &&
        (state.lastHandledStanzaId == inboundId ||
            state.lastAppliedStanzaId == inboundId)) {
      return true;
    }
    final inboundTimestamp = inbound.receivedAt?.toUtc();
    final cursorTimestamp =
        state.lastHandledTimestamp ?? state.lastAppliedTimestamp;
    if (inboundTimestamp == null || cursorTimestamp == null) {
      return false;
    }
    final cursor = cursorTimestamp.toUtc();
    if (cursor.isAfter(inboundTimestamp)) {
      return true;
    }
    return cursor.isAtSameMomentAs(inboundTimestamp) &&
        (inboundId == null || inboundId.isEmpty);
  }

  String? _calendarSyncStanzaId(mox.MessageEvent event) {
    final stableIdData = event.extensions.get<mox.StableIdData>();
    final stanzaIds = stableIdData?.stanzaIds;
    if (stanzaIds != null && stanzaIds.isNotEmpty) {
      return stanzaIds.first.id;
    }
    return event.id;
  }

  DateTime? _calendarSyncTimestamp(mox.MessageEvent event) {
    final DateTime? timestamp = event.extensions
        .get<mox.DelayedDeliveryData>()
        ?.timestamp;
    return timestamp?.toUtc();
  }

  _CalendarMamSession _calendarMamSessionFor(String chatId) {
    final normalizedJid = bareAddress(chatId);
    if (normalizedJid == null) {
      throw StateError('Calendar MAM requires a valid chat JID.');
    }
    final scope = 'personal:$normalizedJid';
    return _calendarMamSessions.putIfAbsent(scope, _CalendarMamSession.new);
  }

  Future<String?> _legacyPersonalCalendarChat(mox.MessageEvent event) async {
    final account = myJid;
    if (!event.isFromMAM ||
        account == null ||
        event.type == _messageTypeGroupchat) {
      return null;
    }
    final to = event.to.toBare().toString();
    if (!sameBareAddress(event.from.toBare().toString(), account) ||
        !sameBareAddress(to, account) ||
        await _isPersonalCalendarPubSubMigrationComplete()) {
      return null;
    }
    return to;
  }

  Future<void> _ensureSharedPinArchiveBootstrapped(Chat chat) async {
    final peerJid = _mamPeerJid(chat);
    if (peerJid == null ||
        await _sharedPinArchiveBootstrapComplete(chat.chatId)) {
      return;
    }
    if (!await _canFetchArchiveForChat(chatId: peerJid, chatType: chat.type)) {
      return;
    }
    final isMuc = chat.type == ChatType.groupChat;
    final syncSession = _pinSyncSession(chat.chatId);
    if (!syncSession.markArchiveBootstrapInFlight()) {
      return;
    }
    try {
      var before = '';
      var completed = false;
      while (true) {
        final result = before.isEmpty
            ? await fetchLatestFromArchive(
                jid: peerJid,
                pageSize: _sharedPinBootstrapPageSize,
                isMuc: isMuc,
              )
            : await fetchBeforeFromArchive(
                jid: peerJid,
                before: before,
                pageSize: _sharedPinBootstrapPageSize,
                isMuc: isMuc,
              );
        final nextBefore = result.firstId;
        if (result.complete || nextBefore == null) {
          completed = true;
          break;
        }
        if (nextBefore == before) {
          break;
        }
        before = nextBefore;
      }
      if (completed) {
        await _markSharedPinArchiveBootstrapComplete(chat.chatId);
      }
    } finally {
      syncSession.archiveBootstrapInFlight = false;
    }
  }

  Future<CalendarMamOutcome> rehydrateCalendarFromMam() async {
    final selfJid = myJid;
    if (selfJid == null) {
      _log.warning('Cannot rehydrate calendar: no self JID available');
      await _emitCalendarArchiveIncompleteWarning();
      return CalendarMamOutcome.skippedUnauthorized;
    }
    final session = _calendarMamSessionFor(selfJid);
    if (session.inFlight) {
      return CalendarMamOutcome.skippedInFlight;
    }

    _log.info('Starting calendar rehydration from MAM');

    try {
      session.inFlight = true;
      session.resetRun();
      final mamSupported = await resolveMamSupport();
      if (!mamSupported) {
        _log.info('MAM not supported, skipping calendar rehydration');
        return CalendarMamOutcome.skippedUnsupported;
      }
      final state = _readPersonalCalendarSyncState();
      final storedCalendarState = _readDirectPersonalCalendarState();
      if (state.hasCompleteCoverage &&
          _mamGlobalSyncCompletedSinceConnect &&
          storedCalendarState != null &&
          state.hasVerifiedRecoveryBoundary) {
        await _ensurePersonalCalendarSyncStateStored(state);
        _log.info('Calendar rehydration skipped; global MAM covered calendar');
        return CalendarMamOutcome.skippedCoveredByGlobal;
      }
      final recoveryTimestamp = state.recoveryTimestamp;
      if (recoveryTimestamp != null && state.canUseRecoveryCursor) {
        final completed = await _catchUpCalendarFromArchive(
          jid: selfJid,
          since: recoveryTimestamp,
          isMuc: false,
          after: _calendarMamResumeAfter(state, archiveJid: selfJid),
          mamSession: session,
          recordResumeId: (resumeId) =>
              _writePersonalCalendarArchiveResumeState(
                resumeId: resumeId,
                calendarJid: selfJid,
                archiveJid: selfJid,
              ),
        );
        await _writePersonalCalendarCoverageState(
          complete: completed,
          calendarJid: selfJid,
          archiveJid: selfJid,
        );
        _log.info('Calendar rehydration catch-up complete');
        if (!completed) {
          await _emitCalendarArchiveIncompleteWarning();
        }
        return completed
            ? CalendarMamOutcome.completed
            : CalendarMamOutcome.incomplete;
      }

      final completed = await _backfillCalendarFromArchive(
        jid: selfJid,
        isMuc: false,
        mamSession: session,
        recordResumeId: (resumeId) => _writePersonalCalendarArchiveResumeState(
          resumeId: resumeId,
          calendarJid: selfJid,
          archiveJid: selfJid,
        ),
      );
      final complete = _isPersonalBackfillComplete(
        completed: completed,
        snapshotSeen: session.snapshotSeen,
      );
      await _writePersonalCalendarBackfillCoverageState(
        complete: complete,
        snapshotSeen: session.snapshotSeen,
        calendarJid: selfJid,
        archiveJid: selfJid,
      );
      _log.info('Calendar rehydration query complete');
      if (!complete) {
        await _emitCalendarArchiveIncompleteWarning();
      }
      return complete
          ? CalendarMamOutcome.completed
          : CalendarMamOutcome.incomplete;
    } on Exception catch (e) {
      _log.warning('Calendar rehydration failed: $e');
      await _writePersonalCalendarFailedCoverageState();
      await _emitCalendarArchiveIncompleteWarning();
      return CalendarMamOutcome.failed;
    } finally {
      session.inFlight = false;
      session.resetRun();
    }
  }

  Future<void> _writePersonalCalendarCoverageState({
    required bool complete,
    required String calendarJid,
    required String archiveJid,
  }) async {
    final state = complete
        ? _readPersonalCalendarSyncState().markCoverageComplete(
            calendarJid: bareAddress(calendarJid) ?? calendarJid,
            archiveJid: bareAddress(archiveJid) ?? archiveJid,
          )
        : _readPersonalCalendarSyncState().markCoverageIncomplete();
    await _writePersonalCalendarSyncState(state);
  }

  Future<void> _writePersonalCalendarFailedCoverageState() async {
    final current = _readPersonalCalendarSyncState();
    final state = current.hasVerifiedRecoveryBoundary
        ? current.markCoverageIncomplete()
        : current.markCoverageIncomplete().markRecoveryCursorUnverified();
    await _writePersonalCalendarSyncState(state);
  }

  bool _isPersonalBackfillComplete({
    required bool completed,
    required bool snapshotSeen,
  }) {
    if (!completed) {
      return false;
    }
    if (!snapshotSeen) {
      return true;
    }
    return _readPersonalCalendarSyncState().snapshotCoverageStatus ==
        CalendarSnapshotCoverageStatus.verified;
  }

  Future<void> _writePersonalCalendarBackfillCoverageState({
    required bool complete,
    required bool snapshotSeen,
    required String calendarJid,
    required String archiveJid,
  }) async {
    if (!complete) {
      final state = _readPersonalCalendarSyncState()
          .markCoverageIncomplete()
          .markRecoveryCursorUnverified();
      await _writePersonalCalendarSyncState(state);
      return;
    }
    var state = _readPersonalCalendarSyncState().markCoverageComplete(
      calendarJid: bareAddress(calendarJid) ?? calendarJid,
      archiveJid: bareAddress(archiveJid) ?? archiveJid,
    );
    if (!snapshotSeen) {
      state = state.markArchiveCompleteWithoutSnapshot();
    }
    await _writePersonalCalendarSyncState(state);
  }

  Future<void> _writePersonalCalendarArchiveResumeState({
    required String resumeId,
    required String calendarJid,
    required String archiveJid,
  }) async {
    final state = _readPersonalCalendarSyncState().markArchivePageHandled(
      resumeId: resumeId,
      calendarJid: bareAddress(calendarJid) ?? calendarJid,
      archiveJid: bareAddress(archiveJid) ?? archiveJid,
    );
    await _writePersonalCalendarSyncState(state);
  }

  Future<bool> _catchUpCalendarFromArchive({
    required String jid,
    required DateTime since,
    required bool isMuc,
    required _CalendarMamSession mamSession,
    required Future<void> Function(String resumeId) recordResumeId,
    String? after,
  }) async {
    final trimmedAfter = after?.trim();
    String? afterId = trimmedAfter == null || trimmedAfter.isEmpty
        ? null
        : trimmedAfter;
    while (true) {
      mamSession.beginPage();
      final result = await fetchSinceFromArchive(
        jid: jid,
        since: since,
        pageSize: _calendarMamPageSize,
        isMuc: isMuc,
        after: afterId,
      );
      if (mamSession.pageHadProcessingFailure) {
        return false;
      }
      final pageResumeId = result.lastId;
      if (pageResumeId != null && pageResumeId.isNotEmpty) {
        await recordResumeId(pageResumeId);
      }
      final nextAfter = result.lastId ?? afterId;
      if (result.complete) {
        return true;
      }
      if (nextAfter == null || nextAfter == afterId) {
        return false;
      }
      afterId = nextAfter;
    }
  }

  String? _calendarMamResumeAfter(
    CalendarSyncState state, {
    required String archiveJid,
  }) {
    final stateArchiveJid = state.archiveJid?.trim();
    if (stateArchiveJid != null &&
        stateArchiveJid.isNotEmpty &&
        !sameBareAddress(stateArchiveJid, archiveJid)) {
      return null;
    }
    final candidate =
        state.lastArchiveResumeId ??
        state.lastHandledStanzaId ??
        state.lastAppliedStanzaId;
    final trimmed = candidate?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Future<bool> _backfillCalendarFromArchive({
    required String jid,
    required bool isMuc,
    required _CalendarMamSession mamSession,
    required Future<void> Function(String resumeId) recordResumeId,
  }) async {
    String? beforeId;
    while (true) {
      mamSession.beginPage();
      final result = beforeId == null
          ? await fetchLatestFromArchive(
              jid: jid,
              pageSize: _calendarMamPageSize,
              isMuc: isMuc,
            )
          : await fetchBeforeFromArchive(
              jid: jid,
              before: beforeId,
              pageSize: _calendarMamPageSize,
              isMuc: isMuc,
            );
      if (mamSession.pageHadProcessingFailure) {
        return false;
      }
      final newestResumeId = result.lastId;
      if (beforeId == null &&
          newestResumeId != null &&
          newestResumeId.isNotEmpty) {
        mamSession.newestArchiveResumeId = newestResumeId;
      }
      if (mamSession.snapshotSeen || result.complete) {
        final resumeId = mamSession.newestArchiveResumeId;
        if (resumeId != null) {
          await recordResumeId(resumeId);
        }
        return true;
      }
      final nextBefore = result.firstId;
      if (nextBefore == null || nextBefore == beforeId) {
        return false;
      }
      beforeId = nextBefore;
    }
  }

  Future<void> _handleFile(mox.MessageEvent event, String jid) async {}

  Stream<List<Message>> _combineMessageAndReactionStreams({
    required String accountJid,
    required ChatType chatType,
    required Stream<List<Message>> messageStream,
    required List<Message> initialMessages,
    required List<Reaction> initialReactions,
    required Stream<List<Reaction>> Function(Iterable<String> messageIds)
    reactionStreamFactory,
    required Future<List<Reaction>> Function(Iterable<String> messageIds)
    reactionSnapshotLoader,
  }) {
    final controller = StreamController<List<Message>>.broadcast();
    StreamSubscription<List<Message>>? messageSubscription;
    StreamSubscription<List<Reaction>>? reactionSubscription;
    var listeners = 0;
    var closed = false;
    var currentMessages = initialMessages;
    var currentReactions = initialReactions;
    var currentMessageIds = initialMessages
        .map((message) => message.stanzaID)
        .toSet();
    var reactionReset = Future.value();
    var reactionGeneration = 0;

    void emit() {
      if (!controller.hasListener) return;
      controller.add(
        _applyReactionPreviews(
          currentMessages,
          currentReactions,
          accountJid: accountJid,
          chatType: chatType,
        ),
      );
    }

    bool matchesIds(Set<String> nextIds) {
      if (nextIds.length != currentMessageIds.length) return false;
      for (final id in nextIds) {
        if (!currentMessageIds.contains(id)) return false;
      }
      return true;
    }

    Future<void> resetReactions(Set<String> nextIds) async {
      reactionGeneration += 1;
      final generation = reactionGeneration;
      await reactionSubscription?.cancel();
      reactionSubscription = null;
      if (nextIds.isEmpty) {
        currentReactions = const <Reaction>[];
        emit();
        return;
      }
      final snapshot = await reactionSnapshotLoader(nextIds);
      if (closed || generation != reactionGeneration) {
        return;
      }
      currentReactions = snapshot;
      emit();
      reactionSubscription = reactionStreamFactory(nextIds).listen((reactions) {
        currentReactions = reactions;
        emit();
      });
    }

    Future<void> queueReactionReset(Set<String> nextIds) async {
      await reactionReset;
      await resetReactions(nextIds);
    }

    void start() {
      emit();
      if (currentMessageIds.isNotEmpty) {
        reactionSubscription = reactionStreamFactory(currentMessageIds).listen((
          reactions,
        ) {
          currentReactions = reactions;
          emit();
        });
      }
      messageSubscription = messageStream.listen((messages) {
        currentMessages = messages;
        final nextIds = messages.map((message) => message.stanzaID).toSet();
        if (!matchesIds(nextIds)) {
          currentMessageIds = nextIds;
          reactionReset = queueReactionReset(nextIds);
        }
        emit();
      });
    }

    Future<void> stop() async {
      if (closed) return;
      closed = true;
      await reactionReset;
      await messageSubscription?.cancel();
      await reactionSubscription?.cancel();
      await controller.close();
    }

    controller.onListen = () {
      listeners++;
      if (listeners == 1) {
        start();
      } else {
        emit();
      }
    };

    controller.onCancel = () async {
      listeners--;
      if (listeners <= 0) {
        await stop();
      }
    };

    return controller.stream;
  }

  List<Message> _applyReactionPreviews(
    List<Message> messages,
    List<Reaction> reactions, {
    required String accountJid,
    required ChatType chatType,
  }) {
    if (messages.isEmpty) return messages;
    if (reactions.isEmpty) {
      return messages
          .map(
            (message) => message.reactionsPreview.isEmpty
                ? message
                : message.copyWith(reactionsPreview: const []),
          )
          .toList();
    }
    final grouped = <String, Map<String, _ReactionBucket>>{};
    final messagesById = <String, Message>{
      for (final message in messages) message.stanzaID: message,
    };
    for (final reaction in reactions) {
      final message = messagesById[reaction.messageID];
      if (message == null) {
        continue;
      }
      final canonicalSenderJid = _canonicalReactionSenderJid(
        senderJid: reaction.senderJid,
        chatId: message.chatId,
        isGroupChat: chatType == ChatType.groupChat,
      );
      if (canonicalSenderJid == null) {
        continue;
      }
      final buckets = grouped.putIfAbsent(
        reaction.messageID,
        () => <String, _ReactionBucket>{},
      );
      final bucket = buckets.putIfAbsent(
        reaction.emoji,
        () => _ReactionBucket(reaction.emoji),
      );
      bucket.add(canonicalSenderJid, accountJid);
    }
    return messages.map((message) {
      final id = message.stanzaID;
      final buckets = grouped[id];
      if (buckets == null || buckets.isEmpty) {
        return message.reactionsPreview.isEmpty
            ? message
            : message.copyWith(reactionsPreview: const []);
      }
      final previews =
          buckets.values.map((bucket) => bucket.toPreview()).toList()
            ..sort((a, b) {
              final countCompare = b.count.compareTo(a.count);
              if (countCompare != 0) return countCompare;
              return a.emoji.compareTo(b.emoji);
            });
      if (listEquals(message.reactionsPreview, previews)) {
        return message;
      }
      return message.copyWith(reactionsPreview: previews);
    }).toList();
  }

  String? _canonicalReactionSenderJid({
    required String senderJid,
    required String chatId,
    required bool isGroupChat,
  }) => _resolveInboundReactionSenderIdentity(
    senderJid: senderJid,
    senderRealJid: null,
    chatId: chatId,
    isGroupChat: isGroupChat,
    isArchived: true,
  )?.senderJid;

  bool _isDirectReactionSenderAuthorized({
    required String senderJid,
    required String? accountJid,
    required String? peerJid,
  }) {
    if (accountJid != null &&
        sameNormalizedAddressValue(senderJid, accountJid)) {
      return true;
    }
    return peerJid != null && sameNormalizedAddressValue(senderJid, peerJid);
  }

  DateTime _reactionUpdateTimestamp(mox.MessageEvent event) =>
      (event.extensions.get<mox.DelayedDeliveryData>()?.timestamp ??
              DateTime.timestamp())
          .toUtc();

  bool _isStaleDelayedReactionUpdate({
    required DateTime? delayedAt,
    required ReactionState? existingState,
  }) {
    if (delayedAt == null) {
      return false;
    }
    final previous = existingState?.updatedAt.toUtc();
    if (previous == null) {
      return false;
    }
    return previous.isAfter(delayedAt);
  }

  FileMetadataData? _extractFileMetadata(mox.MessageEvent event) {
    final fun = event.extensions.get<mox.FileUploadNotificationData>();
    final statelessData = event.extensions.get<mox.StatelessFileSharingData>();
    final oob = event.extensions.get<mox.OOBData>();
    final oobUrl = _sanitizeAttachmentUrl(oob?.url);
    final oobDesc = oob?.desc?.trim();
    final oobName = oobDesc?.isNotEmpty == true
        ? _sanitizeAttachmentFilename(oobDesc!)
        : null;
    if (statelessData == null || statelessData.sources.isEmpty) {
      final conversationsEncrypted = _conversationsAesGcmFileMetadata(
        oob?.url ?? event.text,
        filename: oobName ?? fun?.metadata.name,
        mimeType: fun?.metadata.mediaType,
        sizeBytes: fun?.metadata.size,
        width: fun?.metadata.width,
        height: fun?.metadata.height,
        plainTextHashes: fun?.metadata.hashes,
      );
      if (conversationsEncrypted != null) {
        return conversationsEncrypted;
      }
      if (fun != null) {
        final name = fun.metadata.name;
        final fallbackName =
            oobName ?? (oobUrl == null ? null : _filenameFromUrl(oobUrl));
        final sanitizedName = _sanitizeAttachmentFilename(
          name ?? fallbackName ?? _attachmentFallbackName,
        );
        final mimeType = _sanitizeAttachmentMimeType(fun.metadata.mediaType);
        return FileMetadataData(
          id: uuid.v4(),
          sourceUrls: oobUrl == null ? null : [oobUrl],
          filename: sanitizedName,
          mimeType: mimeType,
          sizeBytes: fun.metadata.size,
          width: fun.metadata.width,
          height: fun.metadata.height,
          plainTextHashes: fun.metadata.hashes,
        );
      }
      if (oobUrl != null) {
        return FileMetadataData(
          id: uuid.v4(),
          sourceUrls: [oobUrl],
          filename: _sanitizeAttachmentFilename(
            oobName ?? _filenameFromUrl(oobUrl),
          ),
        );
      }
      return null;
    }
    final encryptedSources = statelessData.sources
        .whereType<mox.StatelessFileSharingEncryptedSource>()
        .toList(growable: false);
    if (encryptedSources.isNotEmpty) {
      String? encryptedUrl;
      mox.StatelessFileSharingEncryptedSource? encryptedSource;
      for (final source in encryptedSources) {
        final sanitizedUrl = _sanitizeAttachmentUrl(source.source.url);
        if (sanitizedUrl == null) {
          continue;
        }
        encryptedUrl = sanitizedUrl;
        encryptedSource = source;
        break;
      }
      if (encryptedUrl != null && encryptedSource != null) {
        final sanitizedName = _sanitizeAttachmentFilename(
          statelessData.metadata.name ?? p.basename(encryptedUrl),
        );
        final mimeType = _sanitizeAttachmentMimeType(
          statelessData.metadata.mediaType,
        );
        return FileMetadataData(
          id: uuid.v4(),
          sourceUrls: [encryptedUrl],
          filename: sanitizedName,
          mimeType: mimeType,
          encryptionKey: base64Encode(encryptedSource.key),
          encryptionIV: base64Encode(encryptedSource.iv),
          encryptionScheme: encryptedSource.encryption.toNamespace(),
          cipherTextHashes: encryptedSource.hashes,
          plainTextHashes: statelessData.metadata.hashes,
          sizeBytes: statelessData.metadata.size,
          width: statelessData.metadata.width,
          height: statelessData.metadata.height,
        );
      }
    }
    final urls = <String>[];
    var exceededSourceLimit = false;
    for (final source
        in statelessData.sources
            .whereType<mox.StatelessFileSharingUrlSource>()) {
      if (urls.length >= _attachmentSourceMaxCount) {
        exceededSourceLimit = true;
        break;
      }
      final sanitizedUrl = _sanitizeAttachmentUrl(source.url);
      if (sanitizedUrl == null) {
        continue;
      }
      urls.add(sanitizedUrl);
    }
    if (exceededSourceLimit) {
      _log.warning('Attachment source list exceeded safe limits');
    }
    if (urls.isNotEmpty) {
      final sanitizedName = _sanitizeAttachmentFilename(
        statelessData.metadata.name ?? p.basename(urls.first),
      );
      final mimeType = _sanitizeAttachmentMimeType(
        statelessData.metadata.mediaType,
      );
      return FileMetadataData(
        id: uuid.v4(),
        sourceUrls: urls,
        filename: sanitizedName,
        mimeType: mimeType,
        sizeBytes: statelessData.metadata.size,
        width: statelessData.metadata.width,
        height: statelessData.metadata.height,
        plainTextHashes: statelessData.metadata.hashes,
      );
    }
    if (oobUrl != null) {
      return FileMetadataData(
        id: uuid.v4(),
        sourceUrls: [oobUrl],
        filename: _sanitizeAttachmentFilename(
          oobName ?? _filenameFromUrl(oobUrl),
        ),
      );
    }
    return null;
  }

  FileMetadataData? _conversationsAesGcmFileMetadata(
    String? value, {
    String? filename,
    String? mimeType,
    int? sizeBytes,
    int? width,
    int? height,
    Map<mox.HashFunction, String>? plainTextHashes,
  }) {
    final firstLine = value?.trim().split('\n').firstOrNull?.trim();
    if (firstLine == null || firstLine.isEmpty) {
      return null;
    }
    final link = parseXmppEncryptedFileLink(firstLine);
    if (link == null) return null;
    final downloadUrl = _sanitizeAttachmentUrl(link.downloadUrl);
    if (downloadUrl == null) {
      return null;
    }
    final resolvedFilename = filename?.trim();
    return FileMetadataData(
      id: uuid.v4(),
      sourceUrls: <String>[downloadUrl],
      filename: _sanitizeAttachmentFilename(
        resolvedFilename == null || resolvedFilename.isEmpty
            ? _filenameFromUrl(downloadUrl)
            : resolvedFilename,
      ),
      mimeType: _sanitizeAttachmentMimeType(mimeType),
      sizeBytes: sizeBytes,
      width: width,
      height: height,
      encryptionKey: link.key,
      encryptionIV: link.iv,
      encryptionScheme: mox.sfsEncryptionAes256GcmNoPaddingXmlns,
      plainTextHashes: plainTextHashes,
    );
  }

  FileMetadataData? _linkMediaFileMetadata(String? body) {
    final media = firstMediaLinkInText(body);
    if (media == null) return null;
    final url = _sanitizeAttachmentUrl(media.url);
    if (url == null) return null;
    return _linkMediaFileMetadataData(
      url: url,
      filename: media.filename,
      mimeType: media.mimeType,
    );
  }

  @visibleForTesting
  Future<FileMetadataData?> resolveLinkMediaFileMetadataForTest(
    String? body, {
    bool allowHttp = false,
    bool allowInsecureHosts = false,
  }) => _resolveLinkMediaFileMetadata(
    body,
    allowHttp: allowHttp,
    allowInsecureHosts: allowInsecureHosts,
  );

  Future<FileMetadataData?> _resolveLinkMediaFileMetadata(
    String? body, {
    bool allowHttp = false,
    bool allowInsecureHosts = false,
  }) async {
    final direct = _linkMediaFileMetadata(body);
    if (direct != null) return direct;
    var probedCandidates = 0;
    for (final url in safeMessageAttachmentLinksInText(
      body,
      allowHttp: allowHttp,
    )) {
      if (_hasRecentFailedLinkMediaResolution(url)) continue;
      if (probedCandidates >= _linkMediaProbeMaxCandidatesPerMessage) break;
      probedCandidates++;
      final uri = Uri.tryParse(url);
      if (uri == null) continue;
      final media = await _resolveRemoteLinkMedia(
        uri,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
      );
      if (media == null) {
        _rememberFailedLinkMediaResolution(url);
        continue;
      }
      _failedLinkMediaResolutions.remove(url);
      return _linkMediaFileMetadataData(
        url: media.url,
        filename: media.filename,
        mimeType: media.mimeType,
        sizeBytes: media.sizeBytes,
      );
    }
    return null;
  }

  FileMetadataData _linkMediaFileMetadataData({
    required String url,
    required String filename,
    required String? mimeType,
    int? sizeBytes,
  }) {
    return FileMetadataData(
      id: linkMediaFileMetadataId(uuid.v4()),
      sourceUrls: [url],
      filename: _sanitizeAttachmentFilename(filename),
      mimeType: _sanitizeAttachmentMimeType(mimeType),
      sizeBytes: sizeBytes,
    );
  }

  bool _hasRecentFailedLinkMediaResolution(String url) {
    final failedAt = _failedLinkMediaResolutions[url];
    if (failedAt == null) return false;
    if (DateTime.now().difference(failedAt) < _linkMediaNegativeResolutionTtl) {
      return true;
    }
    _failedLinkMediaResolutions.remove(url);
    return false;
  }

  void _rememberFailedLinkMediaResolution(String url) {
    final now = DateTime.now();
    _pruneFailedLinkMediaResolutions(now);
    _failedLinkMediaResolutions[url] = now;
    while (_failedLinkMediaResolutions.length >
        _linkMediaNegativeResolutionMaxEntries) {
      _failedLinkMediaResolutions.remove(
        _failedLinkMediaResolutions.keys.first,
      );
    }
  }

  void _pruneFailedLinkMediaResolutions(DateTime now) {
    final expired = _failedLinkMediaResolutions.entries
        .where(
          (entry) =>
              now.difference(entry.value) >= _linkMediaNegativeResolutionTtl,
        )
        .map((entry) => entry.key)
        .toList();
    for (final url in expired) {
      _failedLinkMediaResolutions.remove(url);
    }
  }

  @visibleForTesting
  bool scheduleStoredLinkMediaResolutionForTest({
    required String messageId,
    required String chatId,
    required String? body,
    required bool rateLimit,
  }) => _scheduleStoredLinkMediaResolution(
    messageId: messageId,
    chatId: chatId,
    body: body,
    rateLimit: rateLimit,
  );

  bool _scheduleStoredLinkMediaResolution({
    int? archiveEpoch,
    required String messageId,
    required String chatId,
    required String? body,
    required bool rateLimit,
  }) {
    final normalizedMessageId = messageId.trim();
    if (normalizedMessageId.isEmpty || _linkMediaFileMetadata(body) != null) {
      return false;
    }
    if (safeHttpsMessageLinksInText(body).isEmpty) return false;
    final key = (chatId: chatId, messageId: normalizedMessageId, body: body);
    if (!_pendingLinkMediaResolutionKeys.add(key)) return false;
    fireAndForget(() async {
      try {
        await _resolveAndAttachStoredLinkMedia(
          archiveEpoch: archiveEpoch,
          messageId: normalizedMessageId,
          chatId: chatId,
          body: body,
          rateLimit: rateLimit,
        );
      } finally {
        _pendingLinkMediaResolutionKeys.remove(key);
      }
    }, operationName: 'MessageService.resolveStoredLinkMedia');
    return true;
  }

  Future<void> _resolveAndAttachStoredLinkMedia({
    int? archiveEpoch,
    required String messageId,
    required String chatId,
    required String? body,
    required bool rateLimit,
  }) async {
    final storedMessage = await _dbOpReturning<XmppDatabase, Message?>((
      db,
    ) async {
      final current = await db.getMessageByStanzaID(messageId, chatId: chatId);
      if (current == null ||
          current.body != body ||
          current.pseudoMessageType != null) {
        return null;
      }
      final existingMetadataId = current.fileMetadataID?.trim();
      if (existingMetadataId != null && existingMetadataId.isNotEmpty) {
        return null;
      }
      return current;
    });
    if (storedMessage == null) return;
    if (archiveEpoch != null &&
        !await _archiveMediaSettingsReady(archiveEpoch)) {
      return;
    }
    if (!await _allowRemoteLinkMediaResolution(storedMessage)) return;
    if (archiveEpoch != null && _bootstrapRunAborted(archiveEpoch)) return;
    if (rateLimit && !_allowLinkMediaProbeResolution(chatId)) return;
    final metadata = await _resolveLinkMediaFileMetadata(body);
    if (metadata == null) return;
    var attached = false;
    await _dbOp<XmppDatabase>((db) async {
      final current = await db.getMessageByStanzaID(messageId, chatId: chatId);
      if (current == null ||
          current.body != body ||
          current.pseudoMessageType != null) {
        return;
      }
      final existingMetadataId = current.fileMetadataID?.trim();
      if (existingMetadataId != null && existingMetadataId.isNotEmpty) {
        return;
      }
      await db.updateMessageAttachment(
        messageId: messageId,
        metadata: metadata,
        chatId: chatId,
      );
      attached = true;
    });
    if (!attached) return;
    if (_allowInboundAttachmentAutoDownload(chatId)) {
      fireAndForget(
        () => _autoDownloadTrustedInboundAttachment(
          archiveEpoch: archiveEpoch,
          message: storedMessage.copyWith(fileMetadataID: metadata.id),
          metadataId: metadata.id,
        ),
        operationName: 'MessageService.autoDownloadResolvedLinkMedia',
      );
    }
  }

  Future<bool> _allowRemoteLinkMediaResolution(Message message) async {
    final chat = await loadChat(message.chatId);
    if (chat?.archived == true || chat?.isDetachedArchive == true) {
      return false;
    }
    if (chat == null ||
        chat.spam ||
        chat.isMessageRequest ||
        message.providerSpam) {
      return false;
    }
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null ||
        peerJid == null ||
        normalizedBareAddressValue(accountJid) != accountJid ||
        normalizedBareAddressValue(peerJid) != peerJid) {
      return false;
    }
    if (message.isFromAccount(accountJid)) return true;
    if (await isXmppPeerBlocked(accountJid, peerJid)) {
      return false;
    }
    return switch (chat.attachmentAutoDownload) {
      AttachmentAutoDownload.allowed => true,
      AttachmentAutoDownload.blocked => false,
      null => autoDownloadImages && autoDownloadVideos,
    };
  }

  @visibleForTesting
  Future<bool> allowRemoteLinkMediaResolutionForTest(Message message) =>
      _allowRemoteLinkMediaResolution(message);

  Future<_ResolvedLinkMedia?> _resolveRemoteLinkMedia(
    Uri uri, {
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    final direct = await _resolveRemoteMediaCandidate(
      uri,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
    if (direct != null) return direct;
    return _resolveLinkMediaFromPageContext(
      uri,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
  }

  Future<_ResolvedLinkMedia?> _resolveLinkMediaFromPageContext(
    Uri uri, {
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    var probedCandidates = 0;
    for (final candidate in _linkMediaQueryUriCandidates(
      uri,
      allowHttp: allowHttp,
    )) {
      if (probedCandidates >= _linkMediaHtmlCandidateProbeMaxCount) break;
      probedCandidates++;
      final media = await _resolveRemoteMediaCandidate(
        candidate,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
      );
      if (media != null) return media;
    }
    return _resolveLinkMediaFromHtmlPage(
      uri,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
  }

  Iterable<Uri> _linkMediaQueryUriCandidates(
    Uri uri, {
    required bool allowHttp,
  }) sync* {
    if (uri.query.isEmpty) return;
    final seen = <String>{};
    for (final part in uri.query.split('&')) {
      final separator = part.indexOf('=');
      if (separator < 0) continue;
      final String value;
      try {
        value = Uri.decodeQueryComponent(part.substring(separator + 1));
      } on FormatException {
        continue;
      }
      final parsed = Uri.tryParse(value.trim());
      if (parsed == null || !parsed.hasScheme) continue;
      final candidate = _safeResolvedLinkMediaUri(
        uri,
        value,
        allowHttp: allowHttp,
      );
      if (candidate == null) continue;
      if (seen.add(candidate.toString())) yield candidate;
    }
  }

  Future<_ResolvedLinkMedia?> _resolveLinkMediaFromHtmlPage(
    Uri uri, {
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    final page = await _tryProbeLinkMediaUrl(
      uri,
      method: _LinkMediaProbeMethod.get,
      bodyByteLimit: _linkMediaHtmlProbeMaxBytes,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
    if (page == null ||
        !_isLinkMediaHtmlMimeType(page.mimeType) ||
        page.bodyBytes.isEmpty) {
      return null;
    }
    var probedCandidates = 0;
    for (final candidate in _linkMediaCandidateUrisFromHtml(
      page,
      allowHttp: allowHttp,
    )) {
      if (probedCandidates >= _linkMediaHtmlCandidateProbeMaxCount) break;
      probedCandidates++;
      final media = await _resolveRemoteMediaCandidate(
        candidate,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
      );
      if (media != null) return media;
    }
    return null;
  }

  Future<_ResolvedLinkMedia?> _resolveRemoteMediaCandidate(
    Uri uri, {
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    final head = await _tryProbeLinkMediaUrl(
      uri,
      method: _LinkMediaProbeMethod.head,
      bodyByteLimit: 0,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
    final headMedia = _resolvedLinkMediaFromProbe(head);
    if (headMedia != null) return headMedia;
    final get = await _tryProbeLinkMediaUrl(
      uri,
      method: _LinkMediaProbeMethod.get,
      bodyByteLimit: 0,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
    return _resolvedLinkMediaFromProbe(get);
  }

  _ResolvedLinkMedia? _resolvedLinkMediaFromProbe(
    _LinkMediaProbeResponse? response,
  ) {
    if (response == null) return null;
    final mimeType = _normalizedLinkMediaMimeType(response.mimeType);
    if (!_isLinkMediaPreviewMimeType(mimeType)) return null;
    final sizeBytes = response.contentLength;
    if (sizeBytes != null && sizeBytes > maxAttachmentAutoDownloadBytes) {
      return null;
    }
    return _ResolvedLinkMedia(
      url: response.requestUrl,
      filename: _linkMediaFilename(
        contentDisposition: response.contentDisposition,
        uri: response.finalUri,
        mimeType: mimeType!,
      ),
      mimeType: mimeType,
      sizeBytes: sizeBytes,
    );
  }

  Future<_LinkMediaProbeResponse?> _tryProbeLinkMediaUrl(
    Uri uri, {
    required _LinkMediaProbeMethod method,
    required int bodyByteLimit,
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    try {
      return await _probeLinkMediaUrl(
        uri,
        method: method,
        bodyByteLimit: bodyByteLimit,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
      );
    } on XmppException {
      return null;
    } on TimeoutException {
      return null;
    } on SocketException {
      return null;
    } on TlsException {
      return null;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<_LinkMediaProbeResponse> _probeLinkMediaUrl(
    Uri uri, {
    required _LinkMediaProbeMethod method,
    required int bodyByteLimit,
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    final client = HttpClient()..connectionTimeout = _linkMediaResolveTimeout;
    try {
      var redirects = 0;
      var current = uri;
      while (true) {
        await _validateInboundAttachmentDownloadUri(
          current,
          allowHttp: allowHttp,
          allowInsecureHosts: allowInsecureHosts,
        );
        final request = await (switch (method) {
          _LinkMediaProbeMethod.head => client.headUrl(current),
          _LinkMediaProbeMethod.get => client.getUrl(current),
        }).timeout(_linkMediaResolveTimeout);
        request
          ..followRedirects = false
          ..maxRedirects = 0;
        request.headers.set(
          HttpHeaders.acceptHeader,
          'image/*,video/*,text/html;q=0.8,*/*;q=0.1',
        );
        if (method == _LinkMediaProbeMethod.get && bodyByteLimit > 0) {
          request.headers.set(
            HttpHeaders.rangeHeader,
            'bytes=0-${bodyByteLimit - 1}',
          );
        }
        final response = await request.close().timeout(
          _linkMediaResolveTimeout,
        );
        final statusCode = response.statusCode;
        if (_isHttpRedirectStatusCode(statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.listen((_) {}).cancel();
          if (location == null || location.trim().isEmpty) {
            throw XmppMessageException();
          }
          if (redirects >= _xmppAttachmentDownloadMaxRedirects) {
            throw XmppMessageException();
          }
          final redirected = current.resolve(location.trim());
          if (current.scheme.toLowerCase() == 'https' &&
              redirected.scheme.toLowerCase() == 'http') {
            throw XmppMessageException();
          }
          current = redirected;
          redirects += 1;
          continue;
        }
        if (statusCode < 200 || statusCode >= 300) {
          await response.listen((_) {}).cancel();
          throw XmppMessageException();
        }
        final contentLength = response.contentLength < 0
            ? null
            : response.contentLength;
        final readBody =
            method == _LinkMediaProbeMethod.get && bodyByteLimit > 0;
        final bodyBytes = readBody
            ? await _readLinkMediaProbeBytes(response, bodyByteLimit)
            : <int>[];
        if (!readBody) {
          await response.listen((_) {}).cancel();
        }
        return _LinkMediaProbeResponse(
          requestUrl: uri.toString(),
          finalUri: current,
          mimeType: response.headers.contentType?.mimeType,
          contentLength: contentLength,
          contentDisposition: response.headers.value('content-disposition'),
          bodyBytes: bodyBytes,
        );
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<List<int>> _readLinkMediaProbeBytes(
    HttpClientResponse response,
    int maxBytes,
  ) async {
    final bytes = <int>[];
    final stopwatch = Stopwatch()..start();
    await for (final chunk in response.timeout(_linkMediaResolveTimeout)) {
      if (stopwatch.elapsed > _linkMediaResolveTimeout) break;
      final remaining = maxBytes - bytes.length;
      if (remaining <= 0) break;
      if (chunk.length <= remaining) {
        bytes.addAll(chunk);
      } else {
        bytes.addAll(chunk.take(remaining));
        break;
      }
    }
    return bytes;
  }

  Iterable<Uri> _linkMediaCandidateUrisFromHtml(
    _LinkMediaProbeResponse response, {
    required bool allowHttp,
  }) sync* {
    final document = HtmlContentCodec.parseDocument(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    final seen = <String>{};
    final candidates = <Uri>[];
    void addCandidate(String? value) {
      final candidate = _safeResolvedLinkMediaUri(
        response.finalUri,
        value,
        allowHttp: allowHttp,
      );
      if (candidate == null) return;
      if (seen.add(candidate.toString())) candidates.add(candidate);
    }

    for (final element in document.querySelectorAll('meta')) {
      final key = (element.attributes['property'] ?? element.attributes['name'])
          ?.trim()
          .toLowerCase();
      if (!_isLinkMediaMetaKey(key)) continue;
      addCandidate(element.attributes['content']);
    }
    for (final element in document.querySelectorAll('link')) {
      final rel = element.attributes['rel']?.trim().toLowerCase();
      if (rel == null || !rel.split(RegExp(r'\s+')).contains('image_src')) {
        continue;
      }
      addCandidate(element.attributes['href']);
    }
    yield* candidates.take(_linkMediaHtmlCandidateMaxCount);
  }

  Uri? _safeResolvedLinkMediaUri(
    Uri base,
    String? value, {
    required bool allowHttp,
  }) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return null;
    final resolved = parsed.hasScheme ? parsed : base.resolve(trimmed);
    if (!isSafeAttachmentUri(resolved)) return null;
    if (resolved.scheme != 'https' &&
        !(allowHttp && resolved.scheme == 'http')) {
      return null;
    }
    return resolved;
  }

  bool _isLinkMediaMetaKey(String? key) {
    return switch (key) {
      'og:image' ||
      'og:image:url' ||
      'og:image:secure_url' ||
      'twitter:image' ||
      'twitter:image:src' ||
      'og:video' ||
      'og:video:url' ||
      'og:video:secure_url' ||
      'twitter:player:stream' => true,
      _ => false,
    };
  }

  String? _normalizedLinkMediaMimeType(String? value) {
    final normalized = value?.split(';').first.trim().toLowerCase();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  bool _isLinkMediaPreviewMimeType(String? mimeType) {
    if (mimeType == null || mimeType == 'image/svg+xml') return false;
    return mimeType.startsWith('image/') || mimeType.startsWith('video/');
  }

  bool _isLinkMediaHtmlMimeType(String? mimeType) {
    final normalized = _normalizedLinkMediaMimeType(mimeType);
    return normalized == 'text/html' || normalized == 'application/xhtml+xml';
  }

  String _linkMediaFilename({
    required String? contentDisposition,
    required Uri uri,
    required String mimeType,
  }) {
    final candidate =
        _filenameFromContentDisposition(contentDisposition) ??
        p.basename(uri.path);
    final trimmed = candidate.trim();
    final fallback = _fallbackLinkMediaFilename(mimeType);
    if (trimmed.isEmpty || trimmed == '/' || trimmed == '.') return fallback;
    if (p.extension(trimmed).isEmpty) {
      return '$trimmed${_fallbackLinkMediaExtension(mimeType)}';
    }
    return trimmed;
  }

  String _fallbackLinkMediaFilename(String mimeType) {
    final prefix = mimeType.startsWith('video/') ? 'video' : 'image';
    return '$prefix${_fallbackLinkMediaExtension(mimeType)}';
  }

  String _fallbackLinkMediaExtension(String mimeType) {
    return switch (mimeType) {
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/png' => '.png',
      'image/gif' => '.gif',
      'image/webp' => '.webp',
      'video/mp4' => '.mp4',
      'video/quicktime' => '.mov',
      'video/webm' => '.webm',
      _ when mimeType.startsWith('video/') => '.mp4',
      _ => '.jpg',
    };
  }

  String? _filenameFromContentDisposition(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final encoded = RegExp(
      r'''filename\*=([^;]+)''',
      caseSensitive: false,
    ).firstMatch(value);
    if (encoded != null) {
      return _decodeContentDispositionFilename(encoded.group(1));
    }
    final plain = RegExp(
      r'''filename=([^;]+)''',
      caseSensitive: false,
    ).firstMatch(value);
    return plain == null ? null : _unquoteHeaderValue(plain.group(1));
  }

  String? _decodeContentDispositionFilename(String? value) {
    final unquoted = _unquoteHeaderValue(value);
    if (unquoted == null || unquoted.isEmpty) return null;
    final parts = unquoted.split("''");
    final encoded = parts.length == 2 ? parts.last : unquoted;
    try {
      return Uri.decodeFull(encoded);
    } on FormatException {
      return encoded;
    }
  }

  String? _unquoteHeaderValue(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length >= 2 &&
        trimmed.startsWith('"') &&
        trimmed.endsWith('"')) {
      return trimmed.substring(1, trimmed.length - 1);
    }
    return trimmed;
  }

  String _filenameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final segments = uri?.pathSegments;
    final candidate = segments != null && segments.isNotEmpty
        ? segments.last
        : p.basename(url);
    final normalized = p.basename(candidate).trim();
    return normalized.isEmpty ? _attachmentFallbackName : normalized;
  }

  Stream<FileMetadataData?> fileMetadataStream(String id) =>
      createSingleItemStream<FileMetadataData?, XmppDatabase>(
        watchFunction: (db) async {
          final stream = db.watchFileMetadata(id);
          final initial = await db.getFileMetadata(id);
          return stream.startWith(initial);
        },
      );

  Future<FileMetadataData?> loadFileMetadata(String id) async {
    return _dbOpReturning<XmppDatabase, FileMetadataData?>(
      (db) => db.getFileMetadata(id),
    );
  }

  Future<FileMetadataData?> refreshGalleryFileMetadata(String id) =>
      _dbOpReturning<XmppDatabase, FileMetadataData?>((db) async {
        final metadata = await db.getFileMetadata(id);
        if (metadata == null) return null;
        final verified = await metadata.withVerifiedLocalPath();
        if (verified.path == null && db is XmppDrift) {
          db.markTablesUpdated({db.fileMetadata});
        }
        return verified;
      });

  Future<List<FileMetadataData>> loadFileMetadataByIds(
    Iterable<String> ids,
  ) async {
    return _dbOpReturning<XmppDatabase, List<FileMetadataData>>(
      (db) => db.getFileMetadataForIds(ids),
    );
  }

  Future<DraftForwardedBlock> pendingEmailForward(
    Message message,
    Chat chat,
  ) async {
    if (!message.isEmailBacked ||
        message.retracted ||
        chat.isDetachedArchive ||
        message.chatId != chat.chatId) {
      throw const FormatException('Forwarded email source is unavailable.');
    }
    final wireId = genuineEmailMessageId(message.originID);
    final source = DraftForwardSource.parse({
      'account': chat.accountJid,
      'peer': chat.peerJid,
      'wireId': ?wireId,
      'device': await _ensureDraftSourceId(),
    });
    if (source == null) {
      throw const FormatException('Invalid forwarded email identity.');
    }
    return DraftForwardedBlock(
      blockId: uuid.v4(),
      sourceMessageId: message.stanzaID,
      senderJid: message.senderJid,
      senderLabel:
          message.resolveForwardedOriginalSenderLabel() ?? message.senderJid,
      timestamp: message.timestamp,
      originalSubject: message.displaySubject,
      originalPlainText: '',
      pendingSource: source,
      sourceAccount: source.account,
    );
  }

  Future<EmailMessageView?> loadPendingForward(
    DraftForwardedBlock block,
  ) async {
    final source = block.pendingSource!;
    final localSource =
        source.device != null && source.device == await _ensureDraftSourceId();
    if (!localSource && source.wireId == null) return null;
    return _dbOpReturning<XmppDatabase, EmailMessageView?>((db) async {
      final chat = await db.getDirectChat(
        accountJid: source.account,
        peerJid: source.peer,
      );
      if (chat == null) return null;
      final wireId = source.wireId;
      final Message? message;
      if (localSource) {
        message = await db.getMessageByStanzaID(
          block.sourceMessageId,
          chatId: chat.chatId,
        );
      } else {
        final candidates =
            (await db.getEmailMessagesByRfcGroup(
                  chatId: chat.chatId,
                  originID: wireId!,
                ))
                .where(
                  (row) =>
                      row.isEmailBacked &&
                      row.senderJid == block.senderJid &&
                      genuineEmailMessageId(row.originID) == wireId,
                )
                .toList();
        final matching = emailPartsForSubject(
          candidates,
          block.originalSubject,
        );
        if (matching.isEmpty ||
            matching.any(
              (row) =>
                  row.retracted ||
                  row.deltaAccountId != matching.first.deltaAccountId ||
                  row.deltaChatId != matching.first.deltaChatId,
            )) {
          return null;
        }
        final subject = block.originalSubject?.trim().toLowerCase();
        message = matching
            .where((row) => row.displaySubject?.trim().toLowerCase() == subject)
            .firstOrNull;
      }
      if (message == null ||
          !message.isEmailBacked ||
          message.retracted ||
          message.chatId != chat.chatId ||
          message.senderJid != block.senderJid) {
        return null;
      }
      final view = await db
          .watchEmailMessage(chatId: chat.chatId, stanzaId: message.stanzaID)
          .first;
      if (view == null ||
          view.message.senderJid != block.senderJid ||
          view.message.retracted ||
          (wireId != null &&
              genuineEmailMessageId(view.message.originID) != wireId)) {
        return null;
      }
      return view;
    });
  }

  Future<List<String>> loadForwardAttachmentIds(Message message) async {
    final metadataIds = <String>[];
    final messageId = message.stanzaID;
    if (messageId.isNotEmpty) {
      var attachments = await loadMessageAttachments(
        messageId,
        chatId: message.chatId,
      );
      if (attachments.isNotEmpty) {
        final transportGroupId = attachments.first.transportGroupId?.trim();
        if (transportGroupId != null && transportGroupId.isNotEmpty) {
          attachments = await loadMessageAttachmentsForGroup(
            transportGroupId,
            chatId: message.chatId,
          );
        }
        final ordered = List<MessageAttachmentData>.from(attachments)
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        for (final attachment in ordered) {
          metadataIds.add(attachment.fileMetadataId);
        }
      }
    }
    if (metadataIds.isEmpty) {
      final fallbackId = message.fileMetadataID;
      if (fallbackId != null && fallbackId.isNotEmpty) {
        metadataIds.add(fallbackId);
      }
    }
    return metadataIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && !isLinkMediaFileMetadata(id))
        .toSet()
        .toList(growable: false);
  }

  Future<List<MessageAttachmentData>> loadMessageAttachments(
    String messageId, {
    required String chatId,
  }) async {
    return _dbOpReturning<XmppDatabase, List<MessageAttachmentData>>(
      (db) => db.getMessageAttachments(messageId, chatId: chatId),
    );
  }

  Future<Map<String, List<MessageAttachmentData>>>
  loadMessageAttachmentsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    return _dbOpReturning<
      XmppDatabase,
      Map<String, List<MessageAttachmentData>>
    >((db) => db.getMessageAttachmentsForMessages(messageIds, chatId: chatId));
  }

  Future<List<MessageAttachmentData>> loadMessageAttachmentsForGroup(
    String transportGroupId, {
    required String chatId,
  }) async {
    return _dbOpReturning<XmppDatabase, List<MessageAttachmentData>>(
      (db) =>
          db.getMessageAttachmentsForGroup(transportGroupId, chatId: chatId),
    );
  }

  Stream<Map<String, FileMetadataData?>> fileMetadataByIdsStream(
    Set<String> ids,
  ) => createSingleItemStream<Map<String, FileMetadataData?>, XmppDatabase>(
    watchFunction: (db) async {
      final normalizedIds = <String>{
        for (final id in ids)
          if (id.trim().isNotEmpty) id.trim(),
      };
      if (normalizedIds.isEmpty) {
        return Stream.value(const <String, FileMetadataData?>{});
      }
      final orderedIds = normalizedIds.toList(growable: false);
      final initialRows = await db.getFileMetadataForIds(orderedIds);
      final initialById = <String, FileMetadataData?>{
        for (final id in orderedIds) id: null,
        for (final metadata in initialRows) metadata.id: metadata,
      };
      if (db is! XmppDrift) {
        return Stream.value(initialById);
      }
      final stream = db.fileMetadataAccessor
          .watchForIds(orderedIds)
          .map(
            (rows) => <String, FileMetadataData?>{
              for (final id in orderedIds) id: null,
              for (final metadata in rows) metadata.id: metadata,
            },
          );
      return stream.startWith(initialById);
    },
  );

  Future<String?> downloadInboundAttachment({
    required String metadataId,
    bool draftSource = false,
    ({String chatId, String stanzaId})? messageKey,
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
    int? maxBytesOverride,
  }) async {
    final file = await _loadInboundAttachmentFile(
      metadataId: metadataId,
      draftSource: draftSource,
      messageKey: messageKey,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
      maxBytesOverride: maxBytesOverride,
    );
    return file?.path;
  }

  Future<({String path, bool fromDraftCopy})?> _loadInboundAttachmentFile({
    required String metadataId,
    bool draftSource = false,
    ({String chatId, String stanzaId})? messageKey,
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
    int? maxBytesOverride,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final key = (
      operationEpoch: operationEpoch,
      metadataId: metadataId,
      draftSource: draftSource,
      messageKey: messageKey,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
      maxBytesOverride: maxBytesOverride,
    );
    final existing = _inboundAttachmentDownloads[key];
    if (existing != null) return await existing;
    final future = _downloadInboundAttachment(
      operationEpoch: operationEpoch,
      metadataId: metadataId,
      draftSource: draftSource,
      messageKey: messageKey,
      allowHttpOverride: allowHttpOverride,
      allowInsecureHostsOverride: allowInsecureHostsOverride,
      maxBytesOverride: maxBytesOverride,
    );
    _inboundAttachmentDownloads[key] = future;
    try {
      return await future;
    } finally {
      if (_inboundAttachmentDownloads[key] == future) {
        _inboundAttachmentDownloads.remove(key);
      }
    }
  }

  Future<({String path, bool fromDraftCopy})?> _downloadInboundAttachment({
    required int operationEpoch,
    required String metadataId,
    bool draftSource = false,
    ({String chatId, String stanzaId})? messageKey,
    bool? allowHttpOverride,
    bool? allowInsecureHostsOverride,
    int? maxBytesOverride,
  }) async {
    void requireSession() {
      if (operationEpoch != lifecycleEpoch || myJid == null) {
        throw XmppAbortedException();
      }
    }

    XmppDatabase? downloadDatabase;
    File? tmpFile;
    File? decryptedTmp;
    try {
      requireSession();
      final storagePrefix = _resolveAttachmentCachePrefix();
      final original = await _dbOpReturning<XmppDatabase, FileMetadataData?>((
        db,
      ) {
        requireSession();
        downloadDatabase = db;
        return db.getFileMetadata(metadataId);
      });
      final metadata = draftSource ? original?.draftDownloadMetadata : original;
      requireSession();
      if (metadata == null) return null;

      final existingPath = metadata.path?.trim();
      if (existingPath != null && existingPath.isNotEmpty) {
        final existingFile = File(existingPath);
        final exists = await existingFile.exists();
        requireSession();
        if (exists) return (path: existingFile.path, fromDraftCopy: false);
      }

      final urls = metadata.sourceUrls;
      final url = urls == null || urls.isEmpty ? null : urls.first.trim();
      if (url == null || url.isEmpty) {
        throw XmppMessageException();
      }

      final uri = Uri.tryParse(url);
      if (uri == null) {
        throw XmppMessageException();
      }
      final scheme = uri.scheme.toLowerCase();
      if (scheme != 'http' && scheme != 'https') {
        throw XmppMessageException();
      }
      if (uri.userInfo.trim().isNotEmpty) {
        throw XmppMessageException();
      }
      if (uri.host.trim().isEmpty) {
        throw XmppMessageException();
      }

      final encrypted = metadata.encryptionScheme?.isNotEmpty == true;
      const allowInsecureDownloads =
          !kReleaseMode && kAllowInsecureXmppAttachmentDownloads;
      final allowHttpOverrideEnabled = allowHttpOverride == true;
      final allowInsecureHostsOverrideEnabled =
          allowInsecureHostsOverride == true;
      final allowHttp =
          !kReleaseMode && (allowHttpOverrideEnabled || allowInsecureDownloads);
      final allowInsecureHosts =
          !kReleaseMode &&
          (allowInsecureHostsOverrideEnabled || allowInsecureDownloads);

      final directory = await appOwnedAttachmentStorageDirectory(
        normalizeAttachmentStoragePrefix(storagePrefix),
      );
      requireSession();
      final isolateDraft =
          draftSource && original!.hasEncryptedSource && !encrypted;
      final safeFileName = isolateDraft
          ? _draftAttachmentFileName(original)
          : _attachmentFileName(metadata);
      final finalFile = File(p.join(directory.path, safeFileName));
      if (isolateDraft && await finalFile.exists()) {
        requireSession();
        return (path: finalFile.path, fromDraftCopy: isolateDraft);
      }
      await _validateInboundAttachmentDownloadUri(
        uri,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
      );
      requireSession();
      final downloadId = uuid.v4();
      tmpFile = File(
        p.join(directory.path, '.${metadata.id}.$downloadId.download'),
      );
      final maxBytes = maxBytesOverride ?? maxAttachmentAutoDownloadBytes;
      final expectedSize = metadata.sizeBytes;
      if (expectedSize != null && expectedSize > 0 && expectedSize > maxBytes) {
        throw XmppFileTooBigException(maxBytes);
      }
      var responseMimeType = await _downloadUrlToFile(
        uri: uri,
        destination: tmpFile,
        maxBytes: maxBytes,
        allowHttp: allowHttp,
        allowInsecureHosts: allowInsecureHosts,
        requireSession: requireSession,
      );
      requireSession();
      if (isLinkMediaFileMetadata(metadata.id)) {
        responseMimeType = await _ensureLinkMediaDownloadIsMedia(
          uri: uri,
          destination: tmpFile,
          responseMimeType: responseMimeType,
          maxBytes: maxBytes,
          allowHttp: allowHttp,
          allowInsecureHosts: allowInsecureHosts,
          requireSession: requireSession,
        );
      }
      requireSession();

      late final int fileSizeBytes;
      if (encrypted) {
        final cipherBytes = await tmpFile.readAsBytes();
        await _verifySha256Hash(
          expected: metadata.cipherTextHashes,
          bytes: cipherBytes,
        );
        final plainBytes = await _decryptAttachmentBytes(
          metadata: metadata,
          cipherBytes: cipherBytes,
        );
        await _verifySha256Hash(
          expected: metadata.plainTextHashes,
          bytes: plainBytes,
        );
        fileSizeBytes = plainBytes.length;
        requireSession();
        decryptedTmp = File(
          p.join(directory.path, '.${metadata.id}.$downloadId.decrypted'),
        );
        await decryptedTmp.writeAsBytes(plainBytes, flush: true);
      } else {
        await _verifySha256HashForFile(
          expected: metadata.plainTextHashes,
          file: tmpFile,
        );
        fileSizeBytes = await tmpFile.length();
      }

      final declaredMimeType = metadata.mimeType?.trim().isNotEmpty == true
          ? metadata.mimeType
          : null;
      final resolvedMimeType = responseMimeType?.trim().isNotEmpty == true
          ? responseMimeType
          : null;
      final downloadMimeType = isLinkMediaFileMetadata(metadata.id)
          ? (resolvedMimeType ?? declaredMimeType)
          : (declaredMimeType ?? resolvedMimeType);
      final updatedMetadata = original!
          .withLocalPath(finalFile.path)
          .copyWith(mimeType: downloadMimeType, sizeBytes: fileSizeBytes);
      requireSession();
      await _dbOpReturning<XmppDatabase, void>((db) async {
        requireSession();
        if (!identical(db, downloadDatabase)) {
          throw XmppAbortedException();
        }
        try {
          if (encrypted) {
            await _replaceFile(source: decryptedTmp!, destination: finalFile);
            decryptedTmp = null;
          } else {
            await _replaceFile(source: tmpFile!, destination: finalFile);
            tmpFile = null;
          }
        } on FileSystemException catch (error) {
          throw XmppMessageException(error);
        }
        if (!isolateDraft) await db.saveFileMetadata(updatedMetadata);
      });
      requireSession();
      fireAndForget(
        () => _enforceAttachmentCacheLimit(
          database: downloadDatabase,
          directory: directory,
          operationEpoch: operationEpoch,
          exemptPaths: {finalFile.path},
          addedBytes: fileSizeBytes,
        ),
        operationName: 'MessageService.enforceAttachmentCacheLimit',
      );
      return (path: finalFile.path, fromDraftCopy: isolateDraft);
    } on XmppAbortedException {
      return null;
    } on XmppException catch (_) {
      if (operationEpoch != lifecycleEpoch || myJid == null) return null;
      await _saveInboundAttachmentDownloadFailure(
        database: downloadDatabase,
        operationEpoch: operationEpoch,
        metadataId: metadataId,
        messageKey: messageKey,
      );
      rethrow;
    } on Exception {
      if (operationEpoch != lifecycleEpoch || myJid == null) return null;
      await _saveInboundAttachmentDownloadFailure(
        database: downloadDatabase,
        operationEpoch: operationEpoch,
        metadataId: metadataId,
        messageKey: messageKey,
      );
      throw XmppMessageException();
    } finally {
      try {
        await tmpFile?.delete();
      } on Exception {
        // Ignore cleanup failures.
      }
      try {
        await decryptedTmp?.delete();
      } on Exception {
        // Ignore cleanup failures.
      }
    }
  }

  Future<void> _saveInboundAttachmentDownloadFailure({
    required XmppDatabase? database,
    required int operationEpoch,
    required String metadataId,
    required ({String chatId, String stanzaId})? messageKey,
  }) async {
    final normalizedMessageId = messageKey?.stanzaId.trim();
    if (database == null ||
        operationEpoch != lifecycleEpoch ||
        normalizedMessageId == null ||
        normalizedMessageId.isEmpty ||
        isLinkMediaFileMetadata(metadataId)) {
      return;
    }
    await _dbOp<XmppDatabase>((db) async {
      if (operationEpoch != lifecycleEpoch || !identical(db, database)) {
        return;
      }
      await db.saveMessageError(
        chatId: messageKey!.chatId,
        messageId: normalizedMessageId,
        error: MessageError.fileDownloadFailure,
      );
    }, awaitDatabase: true);
  }

  String _resolveAttachmentCachePrefix() {
    final prefix = _databasePrefix?.trim();
    if (prefix != null && prefix.isNotEmpty) {
      return prefix;
    }
    final cached = _attachmentCacheSessionPrefix;
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    final generated = [
      _attachmentCacheSessionPrefixLabel,
      uuid.v4(),
    ].join(_attachmentCacheSessionPrefixSeparator);
    _attachmentCacheSessionPrefix = generated;
    return generated;
  }

  Future<Directory> _attachmentCacheDirectory() async {
    final cached = _attachmentDirectory;
    if (cached != null && await cached.exists()) {
      return cached;
    }
    final prefix = _resolveAttachmentCachePrefix();
    final directory = await appOwnedAttachmentStorageDirectory(
      normalizeAttachmentStoragePrefix(prefix),
    );
    _attachmentDirectory = directory;
    return directory;
  }

  Future<Directory> _composerAttachmentCommitDirectory() async {
    final prefix = _resolveAttachmentCachePrefix();
    try {
      return await appOwnedAttachmentStorageDirectory(
        normalizeAttachmentStoragePrefix(prefix),
        childDirectoryName: composerAttachmentCommittedDirectoryName,
      );
    } on FileSystemException catch (error) {
      throw ComposerAttachmentStagingException(error);
    } on MissingPluginException catch (error) {
      throw ComposerAttachmentStagingException(error);
    } on PlatformException catch (error) {
      throw ComposerAttachmentStagingException(error);
    }
  }

  Future<void> _enforceAttachmentCacheLimit({
    required XmppDatabase? database,
    required Directory directory,
    required int operationEpoch,
    Set<String> exemptPaths = const <String>{},
    int? addedBytes,
  }) async {
    if (operationEpoch != lifecycleEpoch ||
        _attachmentCacheMaxBytes <= _attachmentCacheEmptyByteCount) {
      return;
    }
    final cachedBytes = _attachmentCacheBytes;
    if (cachedBytes != null && addedBytes != null) {
      final updatedBytes = cachedBytes + addedBytes;
      _attachmentCacheBytes = updatedBytes;
      if (updatedBytes <= _attachmentCacheMaxBytes) {
        return;
      }
    }
    if (!await directory.exists()) {
      return;
    }
    final normalizedExempt = <String>{}
      ..addAll(
        exemptPaths
            .map((path) => p.normalize(path.trim()))
            .where((path) => path.isNotEmpty),
      );
    final entries = <_AttachmentCacheEntry>[];
    var totalBytes = _attachmentCacheEmptyByteCount;
    await for (final entity in directory.list(
      followLinks: _attachmentCacheFollowLinks,
    )) {
      if (operationEpoch != lifecycleEpoch) return;
      if (entity is! File) continue;
      final path = p.normalize(entity.path);
      if (normalizedExempt.contains(path)) {
        continue;
      }
      final baseName = p.basename(path);
      if (baseName.startsWith(_attachmentCacheTempPrefix)) {
        continue;
      }
      FileStat stat;
      try {
        stat = await entity.stat();
      } on Exception {
        continue;
      }
      final size = stat.size;
      if (size <= _attachmentCacheEmptyByteCount) {
        continue;
      }
      totalBytes += size;
      entries.add(
        _AttachmentCacheEntry(
          file: entity,
          sizeBytes: size,
          lastModified: stat.modified,
        ),
      );
    }
    if (operationEpoch != lifecycleEpoch) return;
    if (totalBytes <= _attachmentCacheMaxBytes) {
      _attachmentCacheBytes = totalBytes;
      return;
    }
    entries.sort((a, b) => a.lastModified.compareTo(b.lastModified));
    var remainingBytes = totalBytes;
    for (final entry in entries) {
      if (operationEpoch != lifecycleEpoch) return;
      if (remainingBytes <= _attachmentCacheMaxBytes) {
        break;
      }
      try {
        await entry.file.delete();
        remainingBytes -= entry.sizeBytes;
      } on Exception {
        continue;
      }
    }
    if (operationEpoch == lifecycleEpoch) {
      _attachmentCacheBytes = remainingBytes;
      if (remainingBytes < totalBytes && database is XmppDrift) {
        database.markTablesUpdated({database.fileMetadata});
      }
    }
  }

  String _draftAttachmentFileName(FileMetadataData metadata) {
    final digest = crypto.sha256.convert(
      utf8.encode(
        jsonEncode([
          metadata.id,
          metadata.draftSourceUrls,
          metadata.plainTextHashes?[mox.HashFunction.sha256],
        ]),
      ),
    );
    return 'draft-$digest';
  }

  String _attachmentFileName(FileMetadataData metadata) {
    final sanitized = _sanitizeAttachmentFilename(metadata.filename);
    return '${metadata.id}_$sanitized';
  }

  @visibleForTesting
  String sanitizeAttachmentFilenameForTest(String filename) =>
      _sanitizeAttachmentFilename(filename);

  @visibleForTesting
  String buildAttachmentFileNameForTest(FileMetadataData metadata) =>
      _attachmentFileName(metadata);

  String _sanitizeAttachmentFilename(String filename) {
    final base = p.basename(filename).trim();
    if (base.isEmpty) return _attachmentFallbackName;
    final strippedSeparators = base.replaceAll(RegExp(r'[\\/]'), '_');
    final collapsedWhitespace = strippedSeparators
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (collapsedWhitespace.isEmpty) return _attachmentFallbackName;
    final safe = collapsedWhitespace.replaceAll(
      RegExp(r'[^a-zA-Z0-9._() \[\]-]'),
      '_',
    );
    final normalized = safe.trim();
    if (normalized.isEmpty) return _attachmentFallbackName;
    if (normalized.length <= _attachmentMaxFilenameLength) return normalized;
    final extension = p.extension(normalized);
    final baseName = p.basenameWithoutExtension(normalized);
    final maxBase = _attachmentMaxFilenameLength - extension.length;
    if (maxBase <= 0) {
      return normalized.substring(0, _attachmentMaxFilenameLength);
    }
    return '${baseName.substring(0, maxBase)}$extension';
  }

  String? _sanitizeAttachmentMimeType(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > _attachmentMaxMimeTypeLength) {
      return null;
    }
    return trimmed;
  }

  String? _sanitizeAttachmentUrl(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > _attachmentMaxUrlLength) {
      return null;
    }
    return trimmed;
  }

  Future<void> _replaceFile({
    required File source,
    required File destination,
  }) async {
    if (await destination.exists()) {
      await destination.delete();
    }
    await source.rename(destination.path);
  }

  Future<String?> _ensureLinkMediaDownloadIsMedia({
    required Uri uri,
    required File destination,
    required String? responseMimeType,
    required int maxBytes,
    required bool allowHttp,
    required bool allowInsecureHosts,
    required void Function() requireSession,
  }) async {
    final normalized = _normalizedLinkMediaMimeType(responseMimeType);
    if (normalized == null || _isLinkMediaPreviewMimeType(normalized)) {
      return normalized;
    }
    if (!_isLinkMediaHtmlMimeType(normalized)) {
      throw XmppMessageException();
    }
    final media = await _resolveLinkMediaFromPageContext(
      uri,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
    );
    final resolvedUri = media == null ? null : Uri.tryParse(media.url);
    requireSession();
    if (resolvedUri == null) {
      throw XmppMessageException();
    }
    final resolvedMimeType = await _downloadUrlToFile(
      uri: resolvedUri,
      destination: destination,
      maxBytes: maxBytes,
      allowHttp: allowHttp,
      allowInsecureHosts: allowInsecureHosts,
      requireSession: requireSession,
    );
    final resolvedNormalized = _normalizedLinkMediaMimeType(resolvedMimeType);
    if (resolvedNormalized != null &&
        !_isLinkMediaPreviewMimeType(resolvedNormalized)) {
      throw XmppMessageException();
    }
    return resolvedNormalized ?? media!.mimeType;
  }

  Future<String?> _downloadUrlToFile({
    required Uri uri,
    required File destination,
    required int maxBytes,
    required bool allowHttp,
    required bool allowInsecureHosts,
    required void Function() requireSession,
  }) async {
    final client = HttpClient()..connectionTimeout = _httpAttachmentGetTimeout;
    try {
      var redirects = 0;
      var current = uri;
      while (true) {
        requireSession();
        await _validateInboundAttachmentDownloadUri(
          current,
          allowHttp: allowHttp,
          allowInsecureHosts: allowInsecureHosts,
        );
        requireSession();
        final request =
            await client.getUrl(current).timeout(_httpAttachmentGetTimeout)
              ..followRedirects = false
              ..maxRedirects = 0;
        requireSession();
        final response = await request.close().timeout(
          _httpAttachmentGetTimeout,
        );
        requireSession();
        final statusCode = response.statusCode;

        if (_isHttpRedirectStatusCode(statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.listen((_) {}).cancel();
          if (location == null || location.trim().isEmpty) {
            throw XmppMessageException();
          }
          if (redirects >= _xmppAttachmentDownloadMaxRedirects) {
            throw XmppMessageException();
          }
          final redirected = current.resolve(location.trim());
          final redirectedScheme = redirected.scheme.toLowerCase();
          if (current.scheme.toLowerCase() == 'https' &&
              redirectedScheme == 'http') {
            throw XmppMessageException();
          }
          current = redirected;
          redirects += 1;
          continue;
        }

        final success = statusCode >= 200 && statusCode < 300;
        if (!success) {
          throw XmppMessageException();
        }

        final mimeType = response.headers.contentType?.mimeType;
        final responseLength = response.contentLength;
        if (responseLength != -1 && responseLength > maxBytes) {
          throw XmppFileTooBigException(maxBytes);
        }
        final sink = destination.openWrite();
        var received = 0;
        try {
          await for (final chunk in response.timeout(
            _httpAttachmentGetTimeout,
          )) {
            requireSession();
            received += chunk.length;
            if (received > maxBytes) {
              throw XmppFileTooBigException(maxBytes);
            }
            sink.add(chunk);
          }
        } finally {
          await sink.close();
        }
        return mimeType;
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _validateInboundAttachmentDownloadUri(
    Uri uri, {
    required bool allowHttp,
    required bool allowInsecureHosts,
  }) async {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw XmppMessageException();
    }
    if (scheme == 'http' && !allowHttp) {
      throw XmppMessageException();
    }
    if (uri.userInfo.trim().isNotEmpty) {
      throw XmppMessageException();
    }
    final host = uri.host.trim();
    if (host.isEmpty) {
      throw XmppMessageException();
    }
    if (!allowInsecureHosts) {
      final safe = await isSafeHostForRemoteConnection(
        host,
      ).timeout(_httpAttachmentGetTimeout);
      if (!safe) {
        throw XmppMessageException();
      }
    }
  }

  bool _isHttpRedirectStatusCode(int statusCode) => switch (statusCode) {
    HttpStatus.movedPermanently ||
    HttpStatus.found ||
    HttpStatus.seeOther ||
    HttpStatus.temporaryRedirect ||
    HttpStatus.permanentRedirect => true,
    _ => false,
  };

  Future<Uint8List> _decryptAttachmentBytes({
    required FileMetadataData metadata,
    required List<int> cipherBytes,
  }) async {
    final scheme = metadata.encryptionScheme?.trim();
    final keyEncoded = metadata.encryptionKey?.trim();
    final ivEncoded = metadata.encryptionIV?.trim();
    if (scheme == null ||
        scheme.isEmpty ||
        keyEncoded == null ||
        keyEncoded.isEmpty ||
        ivEncoded == null ||
        ivEncoded.isEmpty) {
      throw XmppMessageException();
    }
    late final List<int> keyBytes;
    late final List<int> ivBytes;
    try {
      keyBytes = base64Decode(keyEncoded);
      ivBytes = base64Decode(ivEncoded);
    } on FormatException {
      throw XmppMessageException();
    }
    switch (scheme) {
      case mox.sfsEncryptionAes128GcmNoPaddingXmlns:
      case mox.sfsEncryptionAes256GcmNoPaddingXmlns:
        final expectedKeyLength =
            scheme == mox.sfsEncryptionAes128GcmNoPaddingXmlns ? 16 : 32;
        if (keyBytes.length != expectedKeyLength ||
            (ivBytes.length != 12 && ivBytes.length != 16) ||
            cipherBytes.length < _aesGcmTagLengthBytes) {
          throw XmppMessageException();
        }
        final macBytes = cipherBytes.sublist(
          cipherBytes.length - _aesGcmTagLengthBytes,
        );
        final body = cipherBytes.sublist(
          0,
          cipherBytes.length - _aesGcmTagLengthBytes,
        );
        final secretBox = SecretBox(body, nonce: ivBytes, mac: Mac(macBytes));
        final algorithm = scheme == mox.sfsEncryptionAes128GcmNoPaddingXmlns
            ? AesGcm.with128bits(nonceLength: ivBytes.length)
            : AesGcm.with256bits(nonceLength: ivBytes.length);
        final decrypted = await algorithm.decrypt(
          secretBox,
          secretKey: SecretKey(keyBytes),
        );
        return Uint8List.fromList(decrypted);
      case mox.sfsEncryptionAes256CbcPkcs7Xmlns:
        final algorithm = AesCbc.with256bits(macAlgorithm: MacAlgorithm.empty);
        final secretBox = SecretBox(
          cipherBytes,
          nonce: ivBytes,
          mac: Mac.empty,
        );
        final decrypted = await algorithm.decrypt(
          secretBox,
          secretKey: SecretKey(keyBytes),
        );
        return Uint8List.fromList(decrypted);
    }
    throw XmppMessageException();
  }

  Future<void> _verifySha256Hash({
    required Map<mox.HashFunction, String>? expected,
    required List<int> bytes,
  }) async {
    if (expected == null || expected.isEmpty) return;
    final hashValue = expected[mox.HashFunction.sha256];
    if (hashValue == null || hashValue.trim().isEmpty) return;
    final expectedBytes = _decodeSha256Expected(hashValue);
    if (expectedBytes == null) {
      throw XmppMessageException();
    }
    final computed = sha256.convert(bytes).bytes;
    if (!_constantTimeBytesEqual(computed, expectedBytes)) {
      throw XmppMessageException();
    }
  }

  Future<void> _verifySha256HashForFile({
    required Map<mox.HashFunction, String>? expected,
    required File file,
  }) async {
    if (expected == null || expected.isEmpty) return;
    final hashValue = expected[mox.HashFunction.sha256];
    if (hashValue == null || hashValue.trim().isEmpty) return;
    final expectedBytes = _decodeSha256Expected(hashValue);
    if (expectedBytes == null) {
      throw XmppMessageException();
    }
    final digest = await sha256.bind(file.openRead()).first;
    if (!_constantTimeBytesEqual(digest.bytes, expectedBytes)) {
      throw XmppMessageException();
    }
  }

  Uint8List? _decodeSha256Expected(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final looksLikeHex =
        trimmed.length == 64 && RegExp(r'^[0-9a-fA-F]+$').hasMatch(trimmed);
    if (looksLikeHex) {
      try {
        final bytes = <int>[];
        for (var index = 0; index < trimmed.length; index += 2) {
          bytes.add(int.parse(trimmed.substring(index, index + 2), radix: 16));
        }
        return Uint8List.fromList(bytes);
      } on Exception {
        return null;
      }
    }
    final normalized = _normalizeBase64(trimmed);
    try {
      final decoded = base64Decode(normalized);
      return decoded.length == 32 ? Uint8List.fromList(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _queuePinPublish(String chatId, String messageStanzaId) async {
    await _ensurePendingPinSyncLoaded();
    _pinSyncSession(chatId).queuePublish(messageStanzaId);
    _dropOutboundPinMutationByAction(
      chatId: chatId,
      messageStanzaId: messageStanzaId,
      pinned: false,
    );
    await _persistPendingPinSync();
  }

  Future<void> _queuePinRetraction(
    String chatId,
    String messageStanzaId,
  ) async {
    await _ensurePendingPinSyncLoaded();
    _pinSyncSession(chatId).queueRetraction(messageStanzaId);
    _dropOutboundPinMutationByAction(
      chatId: chatId,
      messageStanzaId: messageStanzaId,
      pinned: true,
    );
    await _persistPendingPinSync();
  }

  Future<void> _queuePinClearAllRetraction(
    String chatId,
    String messageStanzaId,
  ) async {
    await _ensurePendingPinSyncLoaded();
    _pinSyncSession(chatId).queueClearAllRetraction(messageStanzaId);
    _dropOutboundPinMutationByAction(
      chatId: chatId,
      messageStanzaId: messageStanzaId,
      pinned: true,
    );
    await _persistPendingPinSync();
  }

  Map<String, Set<String>> _decodePendingPinMap(Object? raw) {
    final decoded = <String, Set<String>>{};
    if (raw is! Map) {
      return decoded;
    }
    for (final entry in raw.entries) {
      final key = entry.key;
      if (key is! String) continue;
      final value = entry.value;
      if (value is! Iterable) continue;
      final normalized = value
          .whereType<String>()
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toSet();
      if (normalized.isEmpty) continue;
      decoded[key] = normalized;
    }
    return decoded;
  }

  Future<void> _ensurePendingPinSyncLoaded() async {
    if (_pendingPinSyncLoaded) {
      return;
    }
    final rawPublishes = await _dbOpReturning<XmppStateStore, Object?>(
      (ss) => ss.read(key: _pinPendingPublishesKey),
    );
    final rawRetractions = await _dbOpReturning<XmppStateStore, Object?>(
      (ss) => ss.read(key: _pinPendingRetractionsKey),
    );
    final rawClearAllRetractions =
        await _dbOpReturning<XmppStateStore, Object?>(
          (ss) => ss.read(key: _pinPendingClearAllRetractionsKey),
        );
    for (final session in _pinChatSyncSessions.values) {
      session.clearPendingMutations();
    }
    for (final entry in _decodePendingPinMap(rawPublishes).entries) {
      _pinSyncSession(entry.key).replacePendingPublishes(entry.value);
    }
    for (final entry in _decodePendingPinMap(rawRetractions).entries) {
      _pinSyncSession(entry.key).replacePendingRetractions(entry.value);
    }
    for (final entry in _decodePendingPinMap(rawClearAllRetractions).entries) {
      _pinSyncSession(entry.key).replacePendingClearAllRetractions(entry.value);
    }
    _pendingPinSyncLoaded = true;
  }

  Future<void> _persistPendingPinSync() async {
    if (!_pendingPinSyncLoaded) {
      return;
    }
    final publishes = <String, List<String>>{};
    final retractions = <String, List<String>>{};
    final clearAllRetractions = <String, List<String>>{};
    for (final entry in _pinChatSyncSessions.entries) {
      if (entry.value.pendingPublishes.isNotEmpty) {
        publishes[entry.key] = entry.value.pendingPublishesSnapshot();
      }
      if (entry.value.pendingRetractions.isNotEmpty) {
        retractions[entry.key] = entry.value.pendingRetractionsSnapshot();
      }
      if (entry.value.pendingClearAllRetractions.isNotEmpty) {
        clearAllRetractions[entry.key] = entry.value
            .pendingClearAllRetractionsSnapshot();
      }
    }
    await _dbOp<XmppStateStore>((ss) async {
      if (publishes.isEmpty) {
        await ss.delete(key: _pinPendingPublishesKey);
      } else {
        await ss.write(key: _pinPendingPublishesKey, value: publishes);
      }
      if (retractions.isEmpty) {
        await ss.delete(key: _pinPendingRetractionsKey);
      } else {
        await ss.write(key: _pinPendingRetractionsKey, value: retractions);
      }
      if (clearAllRetractions.isEmpty) {
        await ss.delete(key: _pinPendingClearAllRetractionsKey);
      } else {
        await ss.write(
          key: _pinPendingClearAllRetractionsKey,
          value: clearAllRetractions,
        );
      }
    }, awaitDatabase: true);
  }

  Future<void> _flushPendingPinSync() async {
    if (!_connection.hasConnectionSettings) {
      return;
    }
    await _ensurePendingPinSyncLoaded();
    final chatIds = <String>{
      for (final entry in _pinChatSyncSessions.entries)
        if (entry.value.hasPendingMutations) entry.key,
    };
    if (chatIds.isEmpty) {
      return;
    }
    for (final chatId in chatIds) {
      await _flushPendingPinSyncForActiveChat(chatId);
    }
  }

  Future<void> _flushPendingPinSyncForActiveChat(String chatId) async {
    if (!_connection.hasConnectionSettings) {
      return;
    }
    await _ensurePendingPinSyncLoaded();
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    if (!_isPinSyncActiveForChat(normalizedChat)) {
      return;
    }
    await _flushPendingPinSyncForNormalizedChat(normalizedChat);
  }

  Future<void> _flushPendingPinSyncForExplicitChat(String chatId) async {
    if (!_connection.hasConnectionSettings) {
      return;
    }
    await _ensurePendingPinSyncLoaded();
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    await _flushPendingPinSyncForNormalizedChat(normalizedChat);
  }

  Future<void> _flushPendingPinSyncForNormalizedChat(
    String normalizedChat,
  ) async {
    final syncSession = _pinSyncSession(normalizedChat);
    if (!syncSession.markSyncInFlight()) {
      return;
    }
    try {
      await _flushPendingSharedPinMutationsForChat(chatId: normalizedChat);
    } finally {
      syncSession.syncInFlight = false;
    }
  }

  Future<void> _flushPendingSharedPinMutationsForChat({
    required String chatId,
  }) async {
    final syncSession = _pinSyncSession(chatId);
    final selfPinnerJid = _selfPinnerJid();
    if (selfPinnerJid == null) {
      return;
    }
    final pendingClearAllRetractions = syncSession
        .pendingClearAllRetractionsSnapshot();
    final pendingRetractions = syncSession.pendingRetractionsSnapshot();
    final pendingPublishes = syncSession.pendingPublishesSnapshot();
    var pendingChanged = false;
    for (final messageId in pendingClearAllRetractions) {
      final trimmed = messageId.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final canonicalMessageId = await _normalizePinReferenceForChat(
        chatId: chatId,
        messageId: trimmed,
      );
      if (canonicalMessageId == null) {
        continue;
      }
      if (_hasOutboundPinMutationInFlight(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinned: false,
        scope: PinMessageMutationScope.all,
      )) {
        continue;
      }
      var pinnedAt = await _dbOpReturning<XmppDatabase, DateTime?>(
        (db) => db.getPinnedMessageClearAllTimestamp(
          chatId: chatId,
          messageReferenceId: canonicalMessageId,
        ),
      );
      if (pinnedAt == null) {
        final record = await _dbOpReturning<XmppDatabase, PinnedMessageEntry?>(
          (db) => db.getPinnedMessage(
            chatId: chatId,
            messageStanzaId: canonicalMessageId,
          ),
        );
        if (record == null || record.active) {
          pendingChanged =
              syncSession.removePendingClearAllRetraction(canonicalMessageId) ||
              pendingChanged;
          continue;
        }
        pinnedAt = record.pinnedAt;
      }
      final success = await _sendPinMutationToChat(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinnedAt: pinnedAt,
        pinned: false,
        scope: PinMessageMutationScope.all,
      );
      if (!success) {
        continue;
      }
      pendingChanged =
          syncSession.removePendingClearAllRetraction(canonicalMessageId) ||
          pendingChanged;
    }
    for (final messageId in pendingRetractions) {
      final trimmed = messageId.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final canonicalMessageId = await _normalizePinReferenceForChat(
        chatId: chatId,
        messageId: trimmed,
      );
      if (canonicalMessageId == null) {
        continue;
      }
      if (_hasOutboundPinMutationInFlight(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinned: false,
        scope: PinMessageMutationScope.own,
      )) {
        continue;
      }
      final record = await _dbOpReturning<XmppDatabase, PinEntry?>(
        (db) => db.getMessagePin(
          chatId: chatId,
          messageReferenceId: canonicalMessageId,
          pinnerJid: selfPinnerJid,
        ),
      );
      if (record == null || record.active) {
        pendingChanged =
            syncSession.removePendingRetraction(canonicalMessageId) ||
            pendingChanged;
        continue;
      }
      final success = await _sendPinMutationToChat(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinnedAt: record.pinnedAt,
        pinned: false,
        scope: PinMessageMutationScope.own,
      );
      if (!success) {
        continue;
      }
      pendingChanged =
          syncSession.removePendingRetraction(canonicalMessageId) ||
          pendingChanged;
    }
    for (final messageId in pendingPublishes) {
      final trimmed = messageId.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final canonicalMessageId = await _normalizePinReferenceForChat(
        chatId: chatId,
        messageId: trimmed,
      );
      if (canonicalMessageId == null) {
        continue;
      }
      if (_hasOutboundPinMutationInFlight(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinned: true,
        scope: PinMessageMutationScope.own,
      )) {
        continue;
      }
      final record = await _dbOpReturning<XmppDatabase, PinEntry?>(
        (db) => db.getMessagePin(
          chatId: chatId,
          messageReferenceId: canonicalMessageId,
          pinnerJid: selfPinnerJid,
        ),
      );
      if (record == null || !record.active) {
        pendingChanged =
            syncSession.removePendingPublish(canonicalMessageId) ||
            pendingChanged;
        continue;
      }
      final success = await _sendPinMutationToChat(
        chatId: chatId,
        messageStanzaId: canonicalMessageId,
        pinnedAt: record.pinnedAt,
        pinned: true,
        scope: PinMessageMutationScope.own,
      );
      if (!success) {
        continue;
      }
      pendingChanged =
          syncSession.removePendingPublish(canonicalMessageId) ||
          pendingChanged;
    }
    if (pendingChanged) {
      await _persistPendingPinSync();
    }
  }

  Future<bool> _sendPinMutationToChat({
    required String chatId,
    required String messageStanzaId,
    required DateTime pinnedAt,
    required bool pinned,
    PinMessageMutationScope scope = PinMessageMutationScope.own,
  }) async {
    final _XmppChatSendContext context;
    try {
      context = await _resolveXmppChatSendContext(chatId);
    } on XmppException {
      return false;
    }
    final accountJid = context.accountJid;
    final chatType = context.chat.type;
    if (!await _canPinInChat(chatId: chatId, chatType: chatType)) {
      return false;
    }
    final isGroupChat = chatType == ChatType.groupChat;
    if (isGroupChat) {
      try {
        await _prepareOutboundChatSend(chatId: chatId, chatType: chatType);
      } on Exception {
        return false;
      }
    }
    final outboundMessageId = await _resolveOutboundPinMessageId(
      chatId: chatId,
      messageId: messageStanzaId,
      isGroupChat: isGroupChat,
    );
    if (outboundMessageId == null) {
      return false;
    }
    final stanzaId = context.connection.generateId();
    final senderJid = _outboundMessageIdentityForChat(
      chatId: chatId,
      accountJid: accountJid,
      chatType: chatType,
    ).senderJid;
    final targetJid = mox.JID.fromString(context.peerJid);
    final extensions = <mox.StanzaHandlerExtension>[
      mox.MessageIdData(stanzaId),
      const mox.MessageProcessingHintData([mox.MessageProcessingHint.store]),
      PinMessageMutationData(
        messageId: outboundMessageId,
        pinned: pinned,
        scope: scope,
        timestamp: pinnedAt.toUtc(),
      ),
    ];
    try {
      final stanza = mox.MessageEvent(
        mox.JID.fromString(senderJid),
        isGroupChat ? targetJid.toBare() : targetJid,
        false,
        mox.TypedMap<mox.StanzaHandlerExtension>.fromList(extensions),
        id: stanzaId,
        type: isGroupChat ? _messageTypeGroupchat : 'chat',
      );
      final sent = await context.connection.sendMessage(stanza);
      if (!sent) {
        if (isGroupChat) {
          await _eventManager.executeHandlers(
            OutboundGroupchatStanzaRejectedEvent(stanzaId: stanzaId),
          );
        }
        return false;
      }
      _trackOutboundMessageSummary(
        stanza: stanza,
        accountJid: accountJid,
        chatType: chatType,
        kind: _OutboundMessageKind.message,
        chatId: chatId,
      );
      _trackOutboundPinMutation(
        stanzaId: stanzaId,
        chatId: chatId,
        messageStanzaId: messageStanzaId,
        pinned: pinned,
        scope: scope,
      );
      return true;
    } on Exception {
      if (isGroupChat) {
        await _eventManager.executeHandlers(
          OutboundGroupchatStanzaRejectedEvent(stanzaId: stanzaId),
        );
      }
      return false;
    }
  }

  Future<void> _clearPendingPinMutation({
    required String chatId,
    required String messageStanzaId,
    required bool pinned,
    PinMessageMutationScope scope = PinMessageMutationScope.own,
  }) async {
    await _ensurePendingPinSyncLoaded();
    final trimmed = messageStanzaId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final session = _existingPinSyncSession(chatId);
    final changed = scope == PinMessageMutationScope.all
        ? session?.removePendingClearAllRetraction(trimmed) == true
        : session?.removePendingMutation(
                messageStanzaId: trimmed,
                pinned: pinned,
              ) ==
              true;
    if (changed) {
      await _persistPendingPinSync();
    }
  }

  Set<String> _pinMessageAliases(Message message) {
    final aliases = <String>{};
    final directReference = message.pinId(isGroupChat: false);
    if (directReference != null) {
      aliases.add(directReference);
    }
    final groupReference = message.pinId(isGroupChat: true);
    if (groupReference != null) {
      aliases.add(groupReference);
    }
    return aliases;
  }

  Future<void> _normalizeActivePinnedMessageAliasesForChat(
    String chatId,
  ) async {
    final normalizedChat = _normalizedChatId(chatId);
    if (normalizedChat == null) {
      return;
    }
    final pinnedEntries =
        await _dbOpReturning<XmppDatabase, List<PinnedMessageEntry>>(
          (db) => db.getPinnedMessages(normalizedChat),
        );
    for (final entry in pinnedEntries) {
      await _normalizePinReferenceForChat(
        chatId: normalizedChat,
        messageId: entry.messageStanzaId,
      );
    }
  }

  Future<String?> _normalizePinReferenceForChat({
    required String chatId,
    required String messageId,
  }) async {
    final trimmed = messageId.trim();
    final normalizedChat = _normalizedChatId(chatId);
    if (trimmed.isEmpty ||
        isLegacyWireMessageReferenceValue(trimmed) ||
        normalizedChat == null) {
      return null;
    }
    final identity = await _pinReferenceIdentityForMessageId(
      trimmed,
      chatId: normalizedChat,
    );
    final canonicalId = identity.canonicalId.trim();
    if (canonicalId.isEmpty || isLegacyWireMessageReferenceValue(canonicalId)) {
      return null;
    }
    await _normalizePinAliasState(
      chatId: normalizedChat,
      canonicalMessageStanzaId: canonicalId,
      aliases: identity.aliases,
    );
    return canonicalId;
  }

  Future<String?> _normalizePinMessageReferenceForChat({
    required String chatId,
    required ChatType chatType,
    required String messageReferenceId,
  }) async {
    final rawValue = messageReferenceId.trim();
    if (rawValue.isEmpty) {
      return null;
    }
    final referencedMessage = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByProtocolReferenceId(rawValue, chatId: chatId),
    );
    if (referencedMessage != null &&
        !_pinReferenceMatchesMessage(
          message: referencedMessage,
          chatType: chatType,
          messageReferenceId: rawValue,
        )) {
      return null;
    }
    final messageId = await _normalizePinReferenceForChat(
      chatId: chatId,
      messageId: rawValue,
    );
    if (messageId == null) {
      return null;
    }
    return messageId;
  }

  bool _pinReferenceMatchesMessage({
    required Message message,
    required ChatType chatType,
    required String messageReferenceId,
  }) {
    final expected = message.pinId(isGroupChat: chatType == ChatType.groupChat);
    return expected == messageReferenceId;
  }

  Future<({String canonicalId, Set<String> aliases})>
  _pinReferenceIdentityForMessageId(
    String messageId, {
    required String chatId,
  }) async {
    final trimmed = messageId.trim();
    if (trimmed.isEmpty) {
      return (canonicalId: '', aliases: const <String>{});
    }
    final message = await _dbOpReturning<XmppDatabase, Message?>(
      (db) => db.getMessageByProtocolReferenceId(trimmed, chatId: chatId),
    );
    if (message == null) {
      return (canonicalId: trimmed, aliases: <String>{trimmed});
    }
    final aliases = _pinMessageAliases(message)..add(trimmed);
    final canonicalId = _pinMessageReferenceId(message);
    if (canonicalId == null) {
      return (canonicalId: trimmed, aliases: aliases);
    }
    return (canonicalId: canonicalId, aliases: aliases);
  }

  Future<void> _normalizePinAliasState({
    required String chatId,
    required String canonicalMessageStanzaId,
    required Set<String> aliases,
  }) async {
    final normalizedChat = _normalizedChatId(chatId);
    final canonicalId = canonicalMessageStanzaId.trim();
    if (normalizedChat == null || canonicalId.isEmpty) {
      return;
    }
    final normalizedAliases = <String>{
      canonicalId,
      for (final alias in aliases)
        if (alias.trim().isNotEmpty) alias.trim(),
    };
    await _dbOp<XmppDatabase>(
      (db) => db.normalizePinnedMessageAliases(
        chatId: normalizedChat,
        canonicalMessageStanzaId: canonicalId,
        aliases: normalizedAliases,
      ),
    );
    await _rewritePendingPinAliases(
      chatId: normalizedChat,
      canonicalMessageStanzaId: canonicalId,
      aliases: normalizedAliases,
    );
  }

  Future<void> _rewritePendingPinAliases({
    required String chatId,
    required String canonicalMessageStanzaId,
    required Set<String> aliases,
  }) async {
    await _ensurePendingPinSyncLoaded();
    final normalizedChat = _normalizedChatId(chatId);
    final canonicalId = canonicalMessageStanzaId.trim();
    if (normalizedChat == null || canonicalId.isEmpty) {
      return;
    }
    final aliasIds = aliases
        .map((alias) => alias.trim())
        .where((alias) => alias.isNotEmpty && alias != canonicalId)
        .toSet();
    if (aliasIds.isEmpty) {
      return;
    }

    final syncSession = _pinSyncSession(normalizedChat);

    var changed = false;
    var movedPublish = false;
    var movedRetraction = false;
    for (final aliasId in aliasIds) {
      if (syncSession.removePendingPublish(aliasId)) {
        movedPublish = true;
        changed = true;
      }
      if (syncSession.removePendingRetraction(aliasId)) {
        movedRetraction = true;
        changed = true;
      }
    }
    if (movedPublish) {
      syncSession.pendingPublishes.add(canonicalId);
    }
    if (movedRetraction) {
      syncSession.pendingRetractions.add(canonicalId);
    }
    if (syncSession.pendingPublishes.contains(canonicalId) &&
        syncSession.pendingRetractions.contains(canonicalId)) {
      final record = await _dbOpReturning<XmppDatabase, PinnedMessageEntry?>(
        (db) => db.getPinnedMessage(
          chatId: normalizedChat,
          messageStanzaId: canonicalId,
        ),
      );
      if (record?.active == true) {
        changed = syncSession.removePendingRetraction(canonicalId) || changed;
      } else {
        changed = syncSession.removePendingPublish(canonicalId) || changed;
      }
    }
    if (changed) {
      await _persistPendingPinSync();
    }

    final updatedOutboundMutations = <String, _OutboundPinMutation>{};
    for (final entry in _outboundPinMutationsByStanzaId.entries) {
      final mutation = entry.value;
      if (mutation.chatId != normalizedChat ||
          !aliasIds.contains(mutation.messageStanzaId)) {
        continue;
      }
      updatedOutboundMutations[entry.key] = _OutboundPinMutation(
        chatId: mutation.chatId,
        messageStanzaId: canonicalId,
        pinned: mutation.pinned,
        scope: mutation.scope,
      );
    }
    if (updatedOutboundMutations.isNotEmpty) {
      _outboundPinMutationsByStanzaId.addAll(updatedOutboundMutations);
    }
  }

  String? _pinMessageReferenceId(Message message) {
    return message.pinId(isGroupChat: message.trimmedMucStanzaId != null);
  }

  String _normalizeBase64(String input) {
    final sanitized = input.replaceAll('-', '+').replaceAll('_', '/');
    final padding = sanitized.length % 4;
    if (padding == 0) return sanitized;
    return '$sanitized${'=' * (4 - padding)}';
  }

  bool _constantTimeBytesEqual(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    var result = 0;
    for (var index = 0; index < left.length; index++) {
      result |= left[index] ^ right[index];
    }
    return result == 0;
  }

  bool _allowInboundAttachmentAutoDownload(String chatId) {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) {
      return true;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final chatAllowed = _inboundAttachmentAutoDownloadChatLimiter.allowEvent(
      normalizedChatId,
      nowMs: nowMs,
    );
    if (!chatAllowed) {
      return false;
    }
    return _inboundAttachmentAutoDownloadGlobalLimiter.allowEvent(nowMs: nowMs);
  }

  bool _allowLinkMediaProbeResolution(String chatId) {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) {
      return true;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final chatAllowed = _linkMediaProbeChatLimiter.allowEvent(
      normalizedChatId,
      nowMs: nowMs,
    );
    if (!chatAllowed) {
      return false;
    }
    return _linkMediaProbeGlobalLimiter.allowEvent(nowMs: nowMs);
  }

  @visibleForTesting
  bool consumeInboundAttachmentAutoDownloadSlotForTest(String chatId) =>
      _allowInboundAttachmentAutoDownload(chatId);

  @visibleForTesting
  bool consumeLinkMediaProbeSlotForTest(String chatId) =>
      _allowLinkMediaProbeResolution(chatId);

  Future<void> _autoDownloadTrustedInboundAttachment({
    int? archiveEpoch,
    required Message message,
    required String metadataId,
  }) async {
    final trimmedMetadataId = metadataId.trim();
    if (trimmedMetadataId.isEmpty) return;
    final messageId = message.stanzaID.trim();
    if (messageId.isEmpty) return;
    try {
      final metadata = await _dbOpReturning<XmppDatabase, FileMetadataData?>(
        (db) => db.getFileMetadata(trimmedMetadataId),
      );
      if (metadata == null) return;
      if (archiveEpoch != null &&
          !await _archiveMediaSettingsReady(archiveEpoch)) {
        return;
      }
      final chat = await loadChat(message.chatId);
      if (chat == null || chat.archived || chat.isDetachedArchive) return;
      final accountJid = chat.accountJid;
      final peerJid = chat.peerJid;
      if (accountJid == null ||
          peerJid == null ||
          normalizedBareAddressValue(accountJid) != accountJid ||
          normalizedBareAddressValue(peerJid) != peerJid) {
        return;
      }
      final blocked = await isXmppPeerBlocked(accountJid, peerJid);
      final allowed = allowsAttachmentAutoDownload(
        chat: chat,
        metadata: metadata,
        imagesEnabled: autoDownloadImages,
        videosEnabled: autoDownloadVideos,
        documentsEnabled: autoDownloadDocuments,
        archivesEnabled: autoDownloadArchives,
        chatBlocked: blocked,
        requireKnownSize: false,
        maxBytes: maxAttachmentAutoDownloadBytes,
      );
      if (!allowed ||
          (archiveEpoch != null && _bootstrapRunAborted(archiveEpoch))) {
        return;
      }
      await downloadInboundAttachment(
        metadataId: trimmedMetadataId,
        messageKey: (chatId: message.chatId, stanzaId: messageId),
        maxBytesOverride: maxAttachmentAutoDownloadBytes,
      );
    } on Exception {
      // Best-effort: real attachment errors are reflected on the message.
    }
  }

  //   if (!(await Permission.storage.status).isGranted) return false;
  //   if ((await _connection.getConnectionState()) !=
  //       mox.XmppConnectionState.connected) return false;
  //   var allowed = false;
  //   await _dbOp<XmppDatabase>((db) async {
  //   });
  //   return allowed;
  // }
}

final class _AttachmentCacheEntry {
  const _AttachmentCacheEntry({
    required this.file,
    required this.sizeBytes,
    required this.lastModified,
  });

  final File file;
  final int sizeBytes;
  final DateTime lastModified;
}

class _PendingInboundReaction {
  const _PendingInboundReaction({
    required this.rawSenderJid,
    required this.senderRealJid,
    required this.isGroupChat,
    required this.isArchived,
    required this.emojis,
    required this.updatedAt,
    required this.delayedAt,
  });

  final String rawSenderJid;
  final String? senderRealJid;
  final bool isGroupChat;
  final bool isArchived;
  final List<String> emojis;
  final DateTime updatedAt;
  final DateTime? delayedAt;
}

class _PendingInboundPinMutation {
  const _PendingInboundPinMutation({
    required this.messageReferenceId,
    required this.chatType,
    required this.pinnerJid,
    required this.identityVerified,
    required this.pinned,
    required this.scope,
    required this.timestamp,
    required this.event,
  });

  final String messageReferenceId;
  final ChatType chatType;
  final String pinnerJid;
  final bool identityVerified;
  final bool pinned;
  final PinMessageMutationScope scope;
  final DateTime timestamp;
  final mox.MessageEvent event;

  _PendingInboundPinMutation withPinner({
    required String pinnerJid,
    required bool identityVerified,
  }) {
    return _PendingInboundPinMutation(
      messageReferenceId: messageReferenceId,
      chatType: chatType,
      pinnerJid: pinnerJid,
      identityVerified: identityVerified,
      pinned: pinned,
      scope: scope,
      timestamp: timestamp,
      event: event,
    );
  }
}

class _ReactionBucket {
  _ReactionBucket(this.emoji);

  final String emoji;
  var count = 0;
  var reactedBySelf = false;

  void add(String senderJid, String? selfJid) {
    count += 1;
    if (!reactedBySelf && senderJid == selfJid) {
      reactedBySelf = true;
    }
  }

  ReactionPreview toPreview() =>
      ReactionPreview(emoji: emoji, count: count, reactedBySelf: reactedBySelf);
}
