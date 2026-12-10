// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/attachment_import_source.dart';
import 'package:axichat/src/common/bloc_cache.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart'
    as composer_attachment_staging;
import 'package:axichat/src/common/draft_forwarded_content.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart'
    show ComposeDraftSeed;
import 'package:axichat/src/draft/draft_recipient_service.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/service/attachment_bundle.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:uuid/uuid.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'draft_state.dart';

enum DraftSortOrder {
  newestFirst,
  oldestFirst;

  bool get isNewestFirst => this == DraftSortOrder.newestFirst;

  int compare(Draft first, Draft second) {
    final updatedAt = first.draftUpdatedAt.compareTo(second.draftUpdatedAt);
    final byId = first.id.compareTo(second.id);
    if (isNewestFirst) {
      return updatedAt == 0 ? -byId : -updatedAt;
    }
    return updatedAt == 0 ? byId : updatedAt;
  }
}

class DraftSearchSnapshot extends Equatable {
  const DraftSearchSnapshot({
    required this.query,
    required this.filterAttachmentsOnly,
    required this.sortOrder,
    this.accountJid,
  });

  final String query;
  final bool filterAttachmentsOnly;
  final DraftSortOrder sortOrder;
  final String? accountJid;

  @override
  List<Object?> get props => [
    query,
    filterAttachmentsOnly,
    sortOrder,
    accountJid,
  ];
}

enum DraftSendFailureType {
  noRecipients,
  noContent,
  forwardDownloadRequired,
  xmppContentTooLong,
  emailSubjectTooLong,
  externalSendingUnavailable,
  draftConflict,
  sendInProgress,
  sendFailed,
}

enum DraftAttachmentAppendException implements Exception {
  draftUnavailable,
  sourceAttachmentUnavailable,
}

final class DraftSendOutcome {
  DraftSendOutcome._({
    required this.status,
    required this.failureType,
    this.draftCheckpoint,
    this.localPersistenceFailed = false,
    Set<ComposerRecipientKey> incompleteRecipients = const {},
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const {},
    Map<ComposerRecipientKey, FanOutRecipientState>
        latestEmailRecipientStatuses =
        const {},
  }) : incompleteRecipients = Set.unmodifiable(incompleteRecipients),
       recipientOutcomes = Map.unmodifiable(recipientOutcomes),
       latestEmailRecipientStatuses = Map.unmodifiable(
         latestEmailRecipientStatuses,
       );

  factory DraftSendOutcome.completed({
    bool localPersistenceFailed = false,
    DraftSendCheckpoint? draftCheckpoint,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const {},
    Map<ComposerRecipientKey, FanOutRecipientState>
        latestEmailRecipientStatuses =
        const {},
  }) => DraftSendOutcome._(
    localPersistenceFailed: localPersistenceFailed,
    status: ComposerSendOutcomeStatus.completed,
    failureType: null,
    draftCheckpoint: draftCheckpoint,
    recipientOutcomes: recipientOutcomes,
    latestEmailRecipientStatuses: latestEmailRecipientStatuses,
  );

  factory DraftSendOutcome.blocked({
    bool localPersistenceFailed = false,
    required DraftSendFailureType failureType,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const {},
    Map<ComposerRecipientKey, FanOutRecipientState>
        latestEmailRecipientStatuses =
        const {},
  }) => DraftSendOutcome._(
    localPersistenceFailed: localPersistenceFailed,
    status: ComposerSendOutcomeStatus.blocked,
    failureType: failureType,
    recipientOutcomes: recipientOutcomes,
    latestEmailRecipientStatuses: latestEmailRecipientStatuses,
  );

  factory DraftSendOutcome.incomplete({
    bool localPersistenceFailed = false,
    required DraftSendFailureType failureType,
    required Set<ComposerRecipientKey> incompleteRecipients,
    DraftSendCheckpoint? draftCheckpoint,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const {},
    Map<ComposerRecipientKey, FanOutRecipientState>
        latestEmailRecipientStatuses =
        const {},
  }) => DraftSendOutcome._(
    localPersistenceFailed: localPersistenceFailed,
    status: ComposerSendOutcomeStatus.incomplete,
    failureType: failureType,
    draftCheckpoint: draftCheckpoint,
    incompleteRecipients: incompleteRecipients,
    recipientOutcomes: recipientOutcomes,
    latestEmailRecipientStatuses: latestEmailRecipientStatuses,
  );

  final ComposerSendOutcomeStatus status;
  final DraftSendFailureType? failureType;
  final DraftSendCheckpoint? draftCheckpoint;
  final bool localPersistenceFailed;
  final Set<ComposerRecipientKey> incompleteRecipients;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
  final Map<ComposerRecipientKey, FanOutRecipientState>
  latestEmailRecipientStatuses;

  Draft? get remainingDraft => draftCheckpoint?.draft;

  bool get succeeded => status == ComposerSendOutcomeStatus.completed;
  bool get blocked => status == ComposerSendOutcomeStatus.blocked;
  bool get incomplete => status == ComposerSendOutcomeStatus.incomplete;

  DraftSendOutcome withDraftCheckpoint(
    DraftSendCheckpoint? checkpoint, {
    DraftSendFailureType? failureType,
  }) => DraftSendOutcome._(
    status: status,
    failureType: failureType ?? this.failureType,
    draftCheckpoint: checkpoint,
    localPersistenceFailed: localPersistenceFailed,
    incompleteRecipients: incompleteRecipients,
    recipientOutcomes: recipientOutcomes,
    latestEmailRecipientStatuses: latestEmailRecipientStatuses,
  );
}

final class _DraftEmailSendResult {
  const _DraftEmailSendResult({
    required this.completedRecipientKeys,
    required this.latestRecipientStatuses,
    required this.localPersistenceFailed,
    required this.accessDenied,
  });

  final Set<ComposerRecipientKey> completedRecipientKeys;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestRecipientStatuses;

  final bool localPersistenceFailed;
  final bool accessDenied;

  bool get hasFailures =>
      latestRecipientStatuses.values.any((status) => !status.isSubmitted);
}

sealed class DraftSendValidationException implements Exception {
  const DraftSendValidationException();

  @override
  String toString() => runtimeType.toString();
}

final class DraftSendNoRecipientsException
    extends DraftSendValidationException {
  const DraftSendNoRecipientsException();
}

final class DraftSendNoContentException extends DraftSendValidationException {
  const DraftSendNoContentException();
}

final class DraftSendContentTooLongException
    extends DraftSendValidationException {
  const DraftSendContentTooLongException();
}

final class DraftSendFailedException extends DraftSendValidationException {
  const DraftSendFailedException();
}

enum _DraftSendStateOwner { transport, composer }

class DraftCubit extends Cubit<DraftState> with BlocCache<DraftState> {
  static const String itemsCacheKey = 'items';
  static const String visibleItemsCacheKey = 'visibleItems';
  static const int _emailAttachmentBundleMinimumCount = 2;

  DraftCubit({
    required MessageService messageService,
    EmailService? emailService,
  }) : _messageService = messageService,
       _emailService = emailService,
       super(
         DraftsAvailable(
           items: null,
           visibleItems: null,
           syncIssues: const <DraftSyncIssueEntry>[],
           sendingDraftIds: messageService.sendingDraftIds,
         ),
       ) {
    _draftsSubscription = _messageService.draftsStream().listen((items) {
      emit(_stateForItems(items));
    });
    _draftSyncIssuesSubscription = _messageService
        .draftSyncIssuesStream()
        .listen((issues) {
          _syncIssues = issues;
          emit(_currentLifecycleState());
        });
    _sendingDraftIdsSubscription = _messageService
        .sendingDraftIdsStream()
        .listen((_) {
          if (state.sendingDraftIds != _messageService.sendingDraftIds) {
            emit(_currentLifecycleState());
          }
        });
  }

  final MessageService _messageService;
  final Object _draftOperationOwner = Object();
  EmailService? _emailService;
  List<Draft>? _items;
  List<DraftSyncIssueEntry> _syncIssues = const [];
  final Map<
    (String, int),
    ({DraftSyncIssueEntry issue, Completer<bool> completion})
  >
  _syncRetries = {};
  final Set<String> _sendingOwnerIds = <String>{};

  Set<(String, int)> get _retryingSyncItems =>
      Set<(String, int)>.unmodifiable(_syncRetries.keys);

  List<DraftSyncIssueEntry> get _visibleSyncIssues {
    if (_syncIssues.isEmpty && _syncRetries.isEmpty) return const [];
    final draftsById = {
      for (final draft in _items ?? const <Draft>[]) draft.id: draft,
    };
    final issues =
        <String, DraftSyncIssueEntry>{
            for (final retry in _syncRetries.values)
              retry.issue.value.itemId: retry.issue,
            for (final issue in _syncIssues) issue.value.itemId: issue,
          }.values.where((issue) {
            if (issue.editableDraftId case final draftId?) {
              final draft = draftsById[draftId];
              return draft != null &&
                  draft.draftSyncId == issue.value.draftSyncId &&
                  draft.draftHeadItemIds.singleOrNull == issue.value.itemId &&
                  draft.draftCausalContext.counters[issue.value.actorId] ==
                      issue.value.counter &&
                  _matchesAccountFilter(draft.recipients.values);
            }
            if (searchingDrafts ||
                (_searchSnapshot.filterAttachmentsOnly &&
                    issue.value.document?.hasAttachments != true)) {
              return false;
            }
            return _matchesAccountFilter(
              issue.value.document?.authoritativeRecipients ??
                  const <DraftRecipientData>[],
            );
          }).toList()
          ..sort((first, second) {
            final byDate = second.value.createdAt.compareTo(
              first.value.createdAt,
            );
            return byDate == 0
                ? first.value.itemId.compareTo(second.value.itemId)
                : byDate;
          });
    return List<DraftSyncIssueEntry>.unmodifiable(issues);
  }

  int _searchGeneration = 0;
  DraftSearchSnapshot _searchSnapshot = const DraftSearchSnapshot(
    query: '',
    filterAttachmentsOnly: false,
    sortOrder: DraftSortOrder.newestFirst,
  );

  late final StreamSubscription<List<Draft>> _draftsSubscription;
  late final StreamSubscription<List<DraftSyncIssueEntry>>
  _draftSyncIssuesSubscription;
  late final StreamSubscription<Set<int>> _sendingDraftIdsSubscription;

  Set<String> get _sendingOwnerSnapshot =>
      Set<String>.unmodifiable(_sendingOwnerIds);

  bool isSendOwnerActive(String ownerId) => _sendingOwnerIds.contains(ownerId);

  bool isDraftSending(int draftId) =>
      _messageService.sendingDraftIds.contains(draftId);

  ({String principalJid, int generation})? get sessionIdentity {
    final principalJid = validatedBareAddress(_messageService.myJid);
    if (principalJid == null) return null;
    return (
      principalJid: principalJid,
      generation: _messageService.lifecycleEpoch,
    );
  }

  void updateEmailService(EmailService? emailService) {
    _emailService = emailService;
  }

  @override
  void onChange(Change<DraftState> change) {
    super.onChange(change);
    final next = change.nextState;
    if (next is DraftsAvailable) {
      cache[itemsCacheKey] = next.items;
      cache[visibleItemsCacheKey] = next.visibleItems;
      _items = next.items;
    }
  }

  @override
  Future<void> close() async {
    _searchGeneration++;
    await Future.wait(
      _syncRetries.values.map((retry) async {
        try {
          await retry.completion.future;
        } on XmppException {
        }
      }),
    );
    await _messageService.settleDraftMutations(owner: _draftOperationOwner);
    await _draftsSubscription.cancel();
    await _draftSyncIssuesSubscription.cancel();
    await _sendingDraftIdsSubscription.cancel();
    return super.close();
  }

  void updateSearchSnapshot(DraftSearchSnapshot snapshot) {
    if (_searchSnapshot == snapshot) {
      return;
    }
    _searchGeneration++;
    _searchSnapshot = snapshot;
    final items = _items;
    if (items == null) return;
    emit(_stateForItems(items));
  }

  Future<({DraftForwardedBlock block, List<String> attachments})?>
  completeEmailForward(DraftForwardedBlock block) async {
    final source = await _messageService.loadPendingForward(block);
    if (source == null) return null;
    final emailService = _emailService;
    final view = emailService == null
        ? source.storedContent
        : await emailService.loadEmailContent(source);
    if (view == null) return null;
    return view.prepareForward(blockId: block.blockId, requireAllParts: true);
  }

  Future<List<Attachment>> loadDraftAttachments(
    List<String> metadataIds,
  ) async {
    if (metadataIds.isEmpty) return const [];
    return _messageService.loadDraftAttachments(metadataIds);
  }

  Future<List<FileMetadataData>> loadDraftAttachmentMetadata(
    Iterable<String> metadataIds,
  ) {
    return _messageService.loadFileMetadataByIds(metadataIds);
  }

  Future<List<String>> persistDraftAttachmentMetadata(
    List<Attachment> attachments,
  ) async {
    return _messageService.persistDraftAttachmentMetadata(attachments);
  }

  Future<composer_attachment_staging.ComposerAttachmentStage>
  stageComposerAttachment({
    required AttachmentImportSource source,
    required String sessionId,
    required String fallbackId,
  }) {
    return composer_attachment_staging.stageComposerAttachment(
      source: source,
      sessionId: sessionId,
      fallbackId: fallbackId,
    );
  }

  Future<void> deleteDraftAttachmentMetadata(String metadataId) async {
    await _messageService.deleteFileMetadata(metadataId);
  }

  Future<List<PendingAttachment>> loadDraftAttachmentSnapshots(
    List<String> metadataIds, {
    required String sessionId,
  }) async {
    final orderedIds = DraftAttachmentMetadataIds(metadataIds).values;
    final metadataById = <String, FileMetadataData>{
      for (final metadata in await loadDraftAttachmentMetadata(orderedIds))
        metadata.id: metadata,
    };
    return <PendingAttachment>[
      for (final metadataId in orderedIds)
        if (metadataById[metadataId] case final metadata?)
          await _stageDraftWorkingAttachment(
            sessionId: sessionId,
            attachment: Attachment(
              path: metadata.path ?? '',
              fileName: metadata.filename,
              sizeBytes: metadata.sizeBytes ?? 0,
              mimeType: metadata.mimeType,
              width: metadata.width,
              height: metadata.height,
              metadataId: metadata.id,
              sourceMetadata: metadata.withLocalPath(null),
            ),
          ),
    ];
  }

  Future<PendingAttachment> _stageDraftWorkingAttachment({
    required Attachment attachment,
    required String sessionId,
  }) async {
    final metadata = attachment.sourceMetadata!;
    if (attachment.path.isNotEmpty) {
      try {
        final stage = await composer_attachment_staging
            .stageExistingComposerAttachment(
              attachment: attachment,
              sessionId: sessionId,
              fallbackId: metadata.id,
            );
        return PendingAttachment(
          id: metadata.id,
          attachment: stage.attachment,
          stagedAttachment: stage.staged,
        );
      } on composer_attachment_staging.ComposerAttachmentStagingException {
      }
    }
    return PendingAttachment(
      id: metadata.id,
      attachment: attachment.copyWith(path: ''),
      status: PendingAttachmentStatus.failed,
      errorMessage: ChatMessageKey.messageErrorFileDownloadFailure,
    );
  }

  Future<List<PendingAttachment>> loadDraftWorkingAttachments({
    required List<PendingAttachment> snapshots,
    required String sessionId,
  }) async {
    final metadataIds = <String>[
      for (final snapshot in snapshots) ?snapshot.attachment.metadataId,
    ];
    final metadataById = <String, FileMetadataData>{
      for (final metadata
          in snapshots
              .map((snapshot) => snapshot.attachment.sourceMetadata)
              .whereType<FileMetadataData>())
        metadata.id: metadata,
      for (final metadata in await loadDraftAttachmentMetadata(metadataIds))
        metadata.id: metadata,
    };
    final attachmentsById = <String, Attachment>{
      for (final attachment in await loadDraftAttachments(metadataIds))
        ?attachment.metadataId: attachment,
    };
    final pending = <PendingAttachment>[];
    for (final snapshot in snapshots) {
      final metadata = metadataById[snapshot.attachment.metadataId];
      final attachment = attachmentsById[snapshot.attachment.metadataId];
      if (attachment != null && metadata != null) {
        pending.add(
          await _stageDraftWorkingAttachment(
            attachment: attachment.copyWith(
              sourceMetadata: metadata.withLocalPath(null),
            ),
            sessionId: sessionId,
          ),
        );
        continue;
      }
      pending.add(
        snapshot.copyWith(
          status: PendingAttachmentStatus.failed,
          errorMessage: ChatMessageKey.messageErrorFileDownloadFailure,
        ),
      );
    }
    return pending;
  }

  Future<List<String>> cloneDraftAttachmentMetadata(
    Iterable<String> sourceMetadataIds,
  ) {
    return _messageService.cloneDraftAttachmentMetadata(sourceMetadataIds);
  }

  bool get hasOlderDrafts => _messageService.hasOlderDrafts;
  bool get canLoadDraftHistory => _messageService.canLoadDraftHistory;
  bool get searchingDrafts => _searchSnapshot.query.isNotEmpty;

  Future<DraftHistoryLoadResult> loadOlderDrafts({
    required bool search,
    required bool Function() active,
  }) async {
    final generation = _searchGeneration;
    var result = await _messageService.loadOlderDraftsPage();
    while (result == DraftHistoryLoadResult.checked &&
        search &&
        generation == _searchGeneration &&
        active() &&
        searchingDrafts &&
        hasOlderDrafts) {
      result = await _messageService.loadOlderDraftsPage();
    }
    return result;
  }

  Future<bool> refreshSavedDrafts() async =>
      _messageService.protocolActionsReady &&
      await _messageService.syncDraftsSnapshot(recent: true);

  Future<Draft?> loadDraft(int id) => _serializeDraftMutation(
    draftId: id,
    operation: () => _messageService.loadDraft(id),
  );

  Future<ResolvedDraft?> loadResolvedDraft(int id) => _serializeDraftMutation(
    draftId: id,
    operation: () => _messageService.loadResolvedDraft(id),
  );

  Future<ResolvedDraft?> prepareDraftForEditing(int id) =>
      _serializeDraftMutation(
        draftId: id,
        operation: () => _messageService.prepareDraftForEditing(id),
      );

  Future<ResolvedDraft> resolveDraft(Draft draft) =>
      _messageService.resolveDraft(draft);

  Future<ResolvedDraft?> duplicateDraft({
    required int id,
    required DraftCausalToken causalToken,
  }) => _serializeDraftMutation(
    draftId: id,
    operation: () =>
        _messageService.duplicateDraft(id: id, causalToken: causalToken),
  );

  Future<ResolvedDraft> duplicateDraftSnapshot({
    required int? sourceDraftId,
    required DraftCausalToken? sourceCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String body,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<Attachment> attachments = const <Attachment>[],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool autosaveEnabled = false,
  }) => _serializeDraftMutation(
    draftId: sourceDraftId,
    operation: () => _messageService.duplicateDraftSnapshot(
      sourceDraftId: sourceDraftId,
      sourceCausalToken: sourceCausalToken,
      recipients: recipients,
      body: body,
      subject: subject,
      quotingStanzaId: quoteTarget?.stanzaId,
      quotingOriginId: quoteTarget?.originId,
      quotingMucStanzaId: quoteTarget?.mucStanzaId,
      quotingEmailMessageId: quoteTarget?.emailMessageId,
      quotingEmailAccountJid: quoteTarget?.emailAccountJid,
      quoteSnapshot: quoteTarget?.snapshot,
      attachments: attachments,
      preservedAttachmentMetadata: preservedAttachmentMetadata,
      forwardedBlocks: forwardedBlocks,
      autosaveEnabled: autosaveEnabled,
    ),
  );

  Future<Draft> appendClonedAttachmentToDraft({
    required int draftId,
    required DraftCausalToken causalToken,
    required String sourceMetadataId,
  }) => _serializeDraftMutation(
    draftId: draftId,
    operation: () async {
      final clonedMetadataIds = await cloneDraftAttachmentMetadata(<String>[
        sourceMetadataId,
      ]);
      var ownsClonedMetadata = true;
      try {
        if (clonedMetadataIds.length != 1) {
          throw DraftAttachmentAppendException.sourceAttachmentUnavailable;
        }
        final clonedAttachments = await loadDraftAttachments(clonedMetadataIds);
        if (clonedAttachments.length != clonedMetadataIds.length) {
          throw DraftAttachmentAppendException.sourceAttachmentUnavailable;
        }
        final updated = await _appendAttachmentToDraft(
          draftId: draftId,
          causalToken: causalToken,
          attachment: clonedAttachments.single,
        );
        ownsClonedMetadata = false;
        return updated;
      } finally {
        if (ownsClonedMetadata) {
          await _deleteDraftAttachmentMetadataIds(clonedMetadataIds);
        }
      }
    },
  );

  Future<Draft> appendAttachmentSourceToDraft({
    required int draftId,
    required DraftCausalToken causalToken,
    required AttachmentImportSource source,
  }) => _serializeDraftMutation(
    draftId: draftId,
    operation: () async {
      final staged = await stageComposerAttachment(
        source: source,
        sessionId: uuid.v4(),
        fallbackId: uuid.v4(),
      );
      try {
        return await _appendAttachmentToDraft(
          draftId: draftId,
          causalToken: causalToken,
          attachment: staged.attachment,
        );
      } finally {
        await composer_attachment_staging.deleteComposerStagedAttachment(
          staged.staged,
        );
      }
    },
  );

  Future<Message?> loadMessageByDraftQuoteTarget(
    DraftQuoteTarget target, {
    String? chatId,
  }) async {
    return _messageService.loadMessageByDraftQuoteTarget(
      target,
      chatId: chatId,
    );
  }

  Future<DraftQuoteTarget?> loadDraftQuoteTarget(
    DraftQuoteTarget target, {
    String? chatId,
  }) => _messageService.loadDraftQuoteTarget(target, chatId: chatId);

  Future<ComposeDraftSeed> prepareReplyDraft({
    required Message message,
    required Chat chat,
    required bool replyAll,
    String? emailWatermark,
  }) async {
    var owner = chat;
    if (message.chatId != chat.chatId && message.isEmailBacked) {
      final service = _emailService;
      if (service == null) throw const FormatException('Email is unavailable.');
      owner = await service.sharedSentMessageOwner(message, chat);
    }
    final quote = DraftQuoteTarget.fromMessage(
      message: message,
      owningChat: owner,
    );
    final snapshot = quote?.snapshot;
    if (quote == null ||
        snapshot == null ||
        message.retracted ||
        chat.isDetachedArchive) {
      throw const FormatException('Reply source is unavailable.');
    }
    final recipients = <ResolvedDraftRecipient>[];
    if (message.isEmailBacked) {
      final service = _emailService;
      if (service == null) throw const FormatException('Email is unavailable.');
      final addresses = await service.replyAddressesForMessage(
        message,
        replyAll: replyAll,
        viewer: chat,
      );
      for (final address in addresses) {
        if (address.isDeltaPlaceholderJid ||
            isAxiImServerAnnouncementJid(address)) {
          throw const FormatException(
            'Reply contains an unavailable recipient.',
          );
        }
        recipients.add(
          ResolvedDraftRecipient(
            recipient: DraftRecipientData.address(
              address: address,
              role: 'to',
              transport: MessageTransport.email,
            ),
            chat: null,
            availability: DraftRecipientAvailability.available,
          ),
        );
      }
    } else {
      if (chat.isXmppRoom ||
          replyAll ||
          !chat.defaultTransport.isXmpp ||
          isAxiImServerAnnouncementJid(snapshot.sourcePeerJid)) {
        throw const FormatException('Reply conversation is unavailable.');
      }
      recipients.add(
        ResolvedDraftRecipient(
          recipient: DraftRecipientData.address(
            address: snapshot.sourcePeerJid,
            role: 'to',
            transport: MessageTransport.xmpp,
          ),
          chat: chat,
          availability: DraftRecipientAvailability.available,
        ),
      );
    }
    if (recipients.isEmpty) throw const FormatException('No reply recipients.');
    return ComposeDraftSeed(
      body: message.isEmailBacked && emailWatermark != null
          ? '\n$emailWatermark'
          : '',
      resolvedRecipients: List.unmodifiable(recipients),
      jids: [for (final entry in recipients) entry.recipient.displayAddress],
      quoteTarget: quote,
    );
  }

  Future<DraftSendOutcome> sendDraft({
    required List<ComposerRecipient> recipients,
    required ComposerSendSource source,
    required String body,
    String? ownerId,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<Attachment> attachments = const [],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
  }) => _sendDraftTransport(
    recipients: recipients,
    source: source,
    body: body,
    ownerId: ownerId,
    subject: subject,
    quoteTarget: quoteTarget,
    attachments: attachments,
    forwardedBlocks: forwardedBlocks,
  );

  Future<DraftSendOutcome> sendComposerDraft({
    required int? id,
    required DraftCausalToken? causalToken,
    required Map<ComposerRecipientKey, DraftRecipientSelection>
    recipientSelections,
    required List<ComposerRecipient> recipients,
    required ComposerSendSource source,
    required String body,
    required String ownerId,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<Attachment> attachments = const <Attachment>[],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool autosaveEnabled = false,
    Completer<Draft?>? accepted,
  }) async {
    recipients = List.unmodifiable(recipients);
    recipientSelections = Map.unmodifiable(recipientSelections);
    attachments = List.unmodifiable(attachments);
    preservedAttachmentMetadata = List.unmodifiable(
      preservedAttachmentMetadata,
    );
    forwardedBlocks = List.unmodifiable(forwardedBlocks);
    try {
      return await _messageService.runDraftSend(
        draftId: id,
        owner: _draftOperationOwner,
        operation: (sendOperation) async {
          final submittedRecipientKeys = <ComposerRecipientKey>{
            ...recipients.includedRecipients.map(
              (target) => target.recipientKey,
            ),
          };
          if (submittedRecipientKeys.length != recipientSelections.length ||
              !submittedRecipientKeys.containsAll(recipientSelections.keys)) {
            throw StateError(
              'Visible send recipients do not match draft recipients.',
            );
          }
          if (forwardedBlocks.any((block) => block.pendingSource != null)) {
            return DraftSendOutcome.blocked(
              failureType: DraftSendFailureType.forwardDownloadRequired,
            );
          }
          if (submittedRecipientKeys.isEmpty ||
              (subject?.trim().isNotEmpty != true &&
                  body.trim().isEmpty &&
                  !forwardedBlocks.any((block) => block.hasContent) &&
                  attachments.isEmpty)) {
            return _sendDraftTransport(
              recipients: recipients,
              source: source,
              body: body,
              ownerId: ownerId,
              subject: subject,
              quoteTarget: quoteTarget,
              attachments: attachments,
              forwardedBlocks: forwardedBlocks,
            );
          }
          _sendingOwnerIds.add(ownerId);
          emit(
            DraftSending(
              items: _items,
              visibleItems: _visibleItems,
              syncIssues: _visibleSyncIssues,
              retryingSyncItems: _retryingSyncItems,
              sendingOwnerIds: _sendingOwnerSnapshot,
              sendingDraftIds: _messageService.sendingDraftIds,
              ownerId: ownerId,
              preparing: true,
            ),
          );
          DraftSendOutcome finishManagedSend(DraftSendOutcome outcome) {
            _sendingOwnerIds.remove(ownerId);
            final failureType = outcome.failureType;
            emit(
              failureType == null
                  ? DraftSendComplete(
                      localPersistenceFailed: outcome.localPersistenceFailed,
                      items: _items,
                      visibleItems: _visibleItems,
                      syncIssues: _visibleSyncIssues,
                      retryingSyncItems: _retryingSyncItems,
                      sendingOwnerIds: _sendingOwnerSnapshot,
                      sendingDraftIds: _messageService.sendingDraftIds,
                      ownerId: ownerId,
                      remainingDraft: accepted?.isCompleted == true
                          ? outcome.remainingDraft
                          : null,
                    )
                  : DraftFailure(
                      failureType,
                      items: _items,
                      visibleItems: _visibleItems,
                      syncIssues: _visibleSyncIssues,
                      retryingSyncItems: _retryingSyncItems,
                      sendingOwnerIds: _sendingOwnerSnapshot,
                      sendingDraftIds: _messageService.sendingDraftIds,
                      ownerId: ownerId,
                      remainingDraft: accepted?.isCompleted == true
                          ? outcome.remainingDraft
                          : null,
                      partialSend: outcome.incomplete,
                    ),
            );
            return outcome;
          }

          try {
            final DraftSendCheckpoint? preparedCheckpoint;
            try {
              preparedCheckpoint = await _messageService.prepareDraftForSend(
                sendOperation: sendOperation,
                id: id,
                baseCausalToken: causalToken,
                recipients: recipientSelections.values.toList(growable: false),
                body: body,
                subject: subject,
                quotingStanzaId: quoteTarget?.stanzaId,
                quotingOriginId: quoteTarget?.originId,
                quotingMucStanzaId: quoteTarget?.mucStanzaId,
                quotingEmailMessageId: quoteTarget?.emailMessageId,
                quotingEmailAccountJid: quoteTarget?.emailAccountJid,
                quoteSnapshot: quoteTarget?.snapshot,
                attachments: attachments,
                preservedAttachmentMetadata: preservedAttachmentMetadata,
                forwardedBlocks: forwardedBlocks,
                autosaveEnabled: autosaveEnabled,
              );
            } on DraftMutationException {
              return finishManagedSend(
                DraftSendOutcome.blocked(
                  failureType: DraftSendFailureType.draftConflict,
                ),
              );
            } on XmppException {
              return finishManagedSend(
                DraftSendOutcome.blocked(
                  failureType: DraftSendFailureType.sendFailed,
                ),
              );
            } on composer_attachment_staging.ComposerAttachmentStagingException {
              return finishManagedSend(
                DraftSendOutcome.blocked(
                  failureType: DraftSendFailureType.sendFailed,
                ),
              );
            } on FileSystemException {
              return finishManagedSend(
                DraftSendOutcome.blocked(
                  failureType: DraftSendFailureType.sendFailed,
                ),
              );
            }
            final preparedDraft = preparedCheckpoint?.draft;
            if (preparedDraft != null &&
                attachments.length !=
                    preparedDraft.attachmentMetadata.values.length) {
              return finishManagedSend(
                DraftSendOutcome.blocked(
                  failureType: DraftSendFailureType.sendFailed,
                ).withDraftCheckpoint(preparedCheckpoint),
              );
            }
            final outcome = await _sendDraftTransport(
              recipients: recipients,
              source: source,
              body: body,
              ownerId: ownerId,
              subject: subject,
              quoteTarget: quoteTarget,
              attachments: attachments,
              forwardedBlocks: forwardedBlocks,
              stateOwner: _DraftSendStateOwner.composer,
              draft: preparedDraft,
            );
            if (!outcome.succeeded) {
              return finishManagedSend(
                outcome.withDraftCheckpoint(preparedCheckpoint),
              );
            }
            accepted?.complete(preparedDraft);
            try {
              if (preparedDraft != null) {
                await _messageService.markDraftSent(
                  preparedDraft,
                  sendOperation: sendOperation,
                );
              }
              return finishManagedSend(outcome);
            } on XmppException {
              return finishManagedSend(
                outcome.withDraftCheckpoint(preparedCheckpoint),
              );
            }
          } finally {
            if (_sendingOwnerIds.remove(ownerId)) {
              emit(_currentLifecycleState());
            }
          }
        },
      );
    } on DraftMutationException catch (error) {
      if (error != DraftMutationException.sendInProgress) rethrow;
      return DraftSendOutcome.blocked(
        failureType: DraftSendFailureType.sendInProgress,
      );
    } on XmppAbortedException {
      return DraftSendOutcome.blocked(
        failureType: DraftSendFailureType.sendFailed,
      );
    } finally {
      if (accepted != null && !accepted.isCompleted) accepted.complete(null);
    }
  }

  Future<DraftSendOutcome> _sendDraftTransport({
    required List<ComposerRecipient> recipients,
    required ComposerSendSource source,
    required String body,
    String? ownerId,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<Attachment> attachments = const [],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    Draft? draft,
    _DraftSendStateOwner stateOwner = _DraftSendStateOwner.transport,
  }) async {
    recipients = List.unmodifiable(recipients);
    attachments = List.unmodifiable(attachments);
    forwardedBlocks = List.unmodifiable(forwardedBlocks);
    final submittedRecipientKeys = <ComposerRecipientKey>{
      ...recipients.includedRecipients.map((target) => target.recipientKey),
    };
    var xmppTargets = const <XmppRecipientIntent>[];
    var emailTargets = const <EmailRecipientIntent>[];
    final sendProgress = ComposerSendProgress(submittedRecipientKeys);
    final latestEmailRecipientStatuses =
        <ComposerRecipientKey, FanOutRecipientState>{};
    var emailAttempted = false;
    var localPersistenceFailed = false;
    var sendAttemptHandled = false;
    final transportOwnsState = stateOwner == _DraftSendStateOwner.transport;

    void markOwnerNotSending() {
      if (transportOwnsState && ownerId != null) {
        _sendingOwnerIds.remove(ownerId);
      }
    }

    DraftSendOutcome blockedOrIncomplete(DraftSendFailureType failureType) {
      if (emailAttempted) {
        sendProgress.markMissingAs(
          emailTargets.map((target) => target.recipientKey),
          SendRecipientOutcome.failed,
        );
      }
      final incompleteRecipients = sendProgress.incompleteKeys;
      final recipientOutcomes = sendProgress.outcomes;
      if ((failureType == DraftSendFailureType.sendFailed &&
              recipientOutcomes.values.any(
                (value) => value != SendRecipientOutcome.notAttempted,
              )) ||
          sendProgress.completedKeys.isNotEmpty) {
        return DraftSendOutcome.incomplete(
          failureType: failureType,
          incompleteRecipients: incompleteRecipients,
          recipientOutcomes: recipientOutcomes,
          latestEmailRecipientStatuses: latestEmailRecipientStatuses,
          localPersistenceFailed: localPersistenceFailed,
        );
      }
      return DraftSendOutcome.blocked(
        failureType: failureType,
        recipientOutcomes: recipientOutcomes,
        latestEmailRecipientStatuses: latestEmailRecipientStatuses,
      );
    }

    DraftSendOutcome finishWithFailure(DraftSendFailureType failureType) {
      sendAttemptHandled = true;
      markOwnerNotSending();
      if (transportOwnsState) {
        emit(
          DraftFailure(
            failureType,
            items: _items,
            visibleItems: _visibleItems,
            syncIssues: _visibleSyncIssues,
            retryingSyncItems: _retryingSyncItems,
            sendingOwnerIds: _sendingOwnerSnapshot,
            sendingDraftIds: _messageService.sendingDraftIds,
            ownerId: ownerId,
          ),
        );
      }
      return blockedOrIncomplete(failureType);
    }

    if (forwardedBlocks.any((block) => block.pendingSource != null)) {
      return finishWithFailure(DraftSendFailureType.forwardDownloadRequired);
    }
    if (submittedRecipientKeys.isEmpty) {
      return finishWithFailure(DraftSendFailureType.noRecipients);
    }
    final hasSubject = subject?.trim().isNotEmpty == true;
    final hasBody =
        body.trim().isNotEmpty ||
        forwardedBlocks.any((block) => block.hasContent);
    if (!hasSubject && !hasBody && attachments.isEmpty) {
      return finishWithFailure(DraftSendFailureType.noContent);
    }

    if (ownerId != null) {
      _sendingOwnerIds.add(ownerId);
    }
    emit(
      DraftSending(
        items: _items,
        visibleItems: _visibleItems,
        syncIssues: _visibleSyncIssues,
        retryingSyncItems: _retryingSyncItems,
        sendingOwnerIds: _sendingOwnerSnapshot,
        sendingDraftIds: _messageService.sendingDraftIds,
        ownerId: ownerId,
      ),
    );

    try {
      final resolved = await _messageService.resolveSendRecipients(
        recipients: recipients,
        source: source,
        emailService: _emailService,
      );
      final partition = resolved.sendPartition;
      if (!partition.isSendable) throw const DraftSendFailedException();
      xmppTargets = partition.xmpp;
      emailTargets = partition.email;
      late final EmailSubmissionSession emailSession;
      if (emailTargets.isNotEmpty) {
        final emailService = _emailService;
        if (emailService == null) throw const DraftSendFailedException();
        emailSession = await emailService.beginComposerSend(source);
      }
      final emailContent = emailTargets.isEmpty
          ? null
          : await _prepareEmailDraftContent(
              targets: emailTargets,
              body: body,
              subject: subject,
              quoteTarget: quoteTarget,
              attachments: attachments,
              forwardedBlocks: forwardedBlocks,
            );
      if (emailContent != null &&
          !isEmailSubjectWithinLimit(
            stripSyntheticForwardSubjectMarker(emailContent.subject),
          )) {
        return finishWithFailure(DraftSendFailureType.emailSubjectTooLong);
      }
      if (xmppTargets.isNotEmpty) {
        final succeeded = await _sendXmppDraft(
          progress: sendProgress,
          draft: draft,
          targets: xmppTargets,
          body: body,
          subject: subject,
          quoteTarget: quoteTarget,
          attachments: attachments,
          forwardedBlocks: forwardedBlocks,
        );
        if (!succeeded) {
          throw const DraftSendFailedException();
        }
      }
      if (emailTargets.isNotEmpty) {
        emailAttempted = true;
        final emailResult = await _sendEmailDraft(
          source: source,
          sendSession: emailSession,
          targets: emailTargets,
          content: emailContent!,
          attachments: attachments,
        );
        localPersistenceFailed = emailResult.localPersistenceFailed;
        latestEmailRecipientStatuses.addAll(
          emailResult.latestRecipientStatuses,
        );
        for (final target in emailTargets) {
          if (emailResult.completedRecipientKeys.contains(
            target.recipientKey,
          )) {
            sendProgress.markCompleted(target.recipientKey);
          } else if (latestEmailRecipientStatuses[target.recipientKey] ==
              FanOutRecipientState.unknown) {
            sendProgress.markUnknown(target.recipientKey);
          } else if (latestEmailRecipientStatuses[target.recipientKey] ==
              FanOutRecipientState.notSubmitted) {
            sendProgress.markFailed(target.recipientKey);
          }
        }
        if (emailResult.hasFailures) {
          if (emailResult.accessDenied) {
            return finishWithFailure(
              DraftSendFailureType.externalSendingUnavailable,
            );
          }
          throw const DraftSendFailedException();
        }
      }
      sendAttemptHandled = true;
    } on DraftSendValidationException catch (error) {
      return finishWithFailure(_failureTypeFor(error));
    } on FanOutValidationException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on EmailAttachmentBundleException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on EmailProvisioningException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on EmailServiceSubjectTooLongException {
      return finishWithFailure(DraftSendFailureType.emailSubjectTooLong);
    } on EmailServiceExternalSendingUnavailableException {
      return finishWithFailure(DraftSendFailureType.externalSendingUnavailable);
    } on EmailServiceException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on XmppException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on composer_attachment_staging.ComposerAttachmentStagingException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } on FileSystemException {
      return finishWithFailure(DraftSendFailureType.sendFailed);
    } finally {
      if (!sendAttemptHandled) {
        markOwnerNotSending();
        emit(_currentLifecycleState());
      }
    }
    if (transportOwnsState) {
      markOwnerNotSending();
      emit(
        DraftSendComplete(
          items: _items,
          visibleItems: _visibleItems,
          syncIssues: _visibleSyncIssues,
          retryingSyncItems: _retryingSyncItems,
          sendingOwnerIds: _sendingOwnerSnapshot,
          sendingDraftIds: _messageService.sendingDraftIds,
          ownerId: ownerId,
          localPersistenceFailed: localPersistenceFailed,
        ),
      );
    }
    return DraftSendOutcome.completed(
      recipientOutcomes: sendProgress.outcomes,
      latestEmailRecipientStatuses: latestEmailRecipientStatuses,
      localPersistenceFailed: localPersistenceFailed,
    );
  }

  void openDraftEditor(String ownerId, DraftCausalToken? token) =>
      _messageService.openDraftEditor(ownerId, token);

  void closeDraftEditor(String ownerId) =>
      _messageService.closeDraftEditor(ownerId);

  Future<Draft> saveDraft({
    String? editorId,
    required int? id,
    DraftCausalToken? baseCausalToken,
    required List<DraftRecipientSelection> recipients,
    required String body,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    List<Attachment> attachments = const [],
    List<FileMetadataData> preservedAttachmentMetadata =
        const <FileMetadataData>[],
    List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
    bool autoSave = false,
    String? emailWatermark,
    bool autosaveEnabled = false,
  }) => _serializeDraftMutation(
    draftId: id,
    operation: () async {
      final draft = await _messageService.saveDraft(
        editorId: editorId,
        id: id,
        baseCausalToken: baseCausalToken,
        recipients: recipients,
        body: body,
        subject: subject,
        quotingStanzaId: quoteTarget?.stanzaId,
        quotingOriginId: quoteTarget?.originId,
        quotingMucStanzaId: quoteTarget?.mucStanzaId,
        quotingEmailMessageId: quoteTarget?.emailMessageId,
        quotingEmailAccountJid: quoteTarget?.emailAccountJid,
        quoteSnapshot: quoteTarget?.snapshot,
        attachments: attachments,
        preservedAttachmentMetadata: preservedAttachmentMetadata,
        forwardedBlocks: forwardedBlocks,
        autoSave: autoSave,
        emailWatermark: emailWatermark,
        autosaveEnabled: autosaveEnabled,
      );
      emit(
        DraftSaveComplete(
          items: _items,
          visibleItems: _visibleItems,
          syncIssues: _visibleSyncIssues,
          retryingSyncItems: _retryingSyncItems,
          sendingOwnerIds: _sendingOwnerSnapshot,
          sendingDraftIds: _messageService.sendingDraftIds,
          autoSaved: autoSave,
        ),
      );
      return draft;
    },
  );

  Future<void> updateDraftAutosaveEnabled({
    required int id,
    required bool enabled,
  }) => _serializeDraftMutation(
    draftId: id,
    operation: () =>
        _messageService.updateDraftAutosaveEnabled(id: id, enabled: enabled),
  );

  Future<void> deleteDraft({
    required int id,
    DraftReplicaKind kind = DraftReplicaKind.discarded,
    DraftCausalToken? baseCausalToken,
  }) => _serializeDraftMutation(
    draftId: id,
    operation: () => _messageService.deleteDraft(
      id: id,
      kind: kind,
      baseCausalToken: baseCausalToken,
    ),
  );

  Future<List<DraftReplicaValue>> loadDraftConflictHeads(int id) =>
      _serializeDraftMutation(
        draftId: id,
        operation: () => _messageService.loadDraftConflictHeads(id),
      );

  Future<({bool resolved, Draft? draft})> resolveDraftConflict({
    required int id,
    required String selectedItemId,
    required Map<String, int> expectedHeads,
  }) => _serializeDraftMutation(
    draftId: id,
    operation: () => _messageService.resolveDraftConflict(
      id: id,
      selectedItemId: selectedItemId,
      expectedHeads: expectedHeads,
    ),
  );

  Future<bool> retryDraftReplicaSync(DraftSyncIssueEntry issue) {
    final key = issue.revision;
    final active = _syncRetries[key];
    if (active != null) return active.completion.future;
    final completion = Completer<bool>();
    _syncRetries[key] = (issue: issue, completion: completion);
    emit(_currentLifecycleState());
    completion.complete(_retryDraftReplica(issue));
    return completion.future;
  }

  Future<bool> _retryDraftReplica(DraftSyncIssueEntry issue) async {
    try {
      final synchronized = await _messageService.retryDraftReplicaSync(
        issue.value,
      );
      if (synchronized) {
        _syncIssues = _syncIssues
            .where((entry) => entry.revision != issue.revision)
            .toList(growable: false);
      } else {
        _retainFailedSyncIssue(issue);
      }
      return synchronized;
    } on XmppException {
      _retainFailedSyncIssue(issue);
      rethrow;
    } finally {
      _syncRetries.remove(issue.revision);
      emit(_currentLifecycleState());
    }
  }

  void _retainFailedSyncIssue(DraftSyncIssueEntry issue) {
    if (_syncIssues.any((entry) => entry.value.itemId == issue.value.itemId)) {
      return;
    }
    _syncIssues = [..._syncIssues, issue];
  }

  Future<Draft> _appendAttachmentToDraft({
    required int draftId,
    required DraftCausalToken causalToken,
    required Attachment attachment,
  }) async {
    final updated = await _messageService.appendDraftAttachment(
      draftId: draftId,
      causalToken: causalToken,
      attachment: attachment,
    );
    if (updated == null) {
      throw DraftAttachmentAppendException.draftUnavailable;
    }
    return updated;
  }

  Future<T> _serializeDraftMutation<T>({
    required int? draftId,
    required Future<T> Function() operation,
  }) => _messageService.runDraftMutation(
    draftId: draftId,
    owner: _draftOperationOwner,
    operation: operation,
  );

  Future<void> _deleteDraftAttachmentMetadataIds(
    Iterable<String> metadataIds,
  ) async {
    for (final metadataId in metadataIds) {
      await deleteDraftAttachmentMetadata(metadataId);
    }
  }

  Future<
    ({
      String? subject,
      String body,
      String? htmlBody,
      Message? quotedMessage,
      DraftQuoteTarget? savedEmailReply,
    })
  >
  _prepareEmailDraftContent({
    required List<EmailRecipientIntent> targets,
    required String body,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    required List<Attachment> attachments,
    required List<DraftForwardedBlock> forwardedBlocks,
  }) async {
    final emailService = _emailService;
    if (emailService == null) {
      throw StateError('EmailService unavailable for email draft send.');
    }
    if (targets.isEmpty) {
      throw const DraftSendNoRecipientsException();
    }
    final snapshot = quoteTarget?.snapshot;
    Message? quotedMessage = quoteTarget == null
        ? null
        : await _messageService.loadMessageByDraftQuoteTarget(
            quoteTarget,
            chatId:
                snapshot == null &&
                    quoteTarget.emailMessageId == null &&
                    targets.length == 1
                ? targets.single.sourceChatId
                : null,
          );
    if (quoteTarget != null && quotedMessage == null && snapshot == null) {
      throw const DraftSendFailedException();
    }
    if (snapshot?.retracted == true ||
        (snapshot == null && quotedMessage?.retracted == true)) {
      quoteTarget = null;
      quotedMessage = null;
    } else if (quotedMessage?.retracted == true) {
      quotedMessage = null;
    }
    if (snapshot != null && quotedMessage != null) {
      for (final target in targets) {
        final chatId = target.sourceChatId;
        final chat = chatId == null
            ? null
            : await _messageService.loadChat(chatId);
        if (chat == null ||
            normalizedAddressValue(chat.accountJid) !=
                snapshot.sourceAccountJid) {
          quotedMessage = null;
          break;
        }
      }
    }
    final assembled = DraftForwardedContent.compose(
      introText: body,
      forwardedBlocks: forwardedBlocks,
      quoteEmailOriginals: true,
    );
    final String? effectiveSubject;
    final String trimmedBody;
    final String? htmlBody;
    if (quoteTarget?.snapshot != null) {
      final reply = emailService.syntheticEmailDraftReplyEnvelope(
        body: assembled.plainText,
        subject: subject,
        htmlBody: assembled.htmlBody,
        quoteTarget: quoteTarget!,
        quotedMessage: quotedMessage,
      );
      effectiveSubject = reply.subject;
      trimmedBody = reply.body;
      htmlBody = reply.htmlBody;
    } else {
      final reply = emailService.syntheticEmailReplyEnvelope(
        body: assembled.plainText,
        subject: subject,
        htmlBody: assembled.htmlBody,
        quotedDraft: quotedMessage,
      );
      effectiveSubject = reply?.subject ?? subject;
      trimmedBody = reply?.body ?? assembled.plainText.trim();
      htmlBody = reply?.htmlBody ?? assembled.htmlBody;
    }
    final hasSubject = effectiveSubject?.trim().isNotEmpty == true;
    if (!hasSubject && trimmedBody.isEmpty && attachments.isEmpty) {
      throw const DraftSendNoContentException();
    }
    if (quotedMessage != null && !quotedMessage.isEmailBacked) {
      final sourceChatId = quotedMessage.chatId;
      if (quoteTarget?.mucStanzaId != null ||
          targets.every((target) => target.sourceChatId != sourceChatId)) {
        quotedMessage = null;
      }
    }
    return (
      subject: effectiveSubject,
      body: trimmedBody,
      htmlBody: htmlBody,
      quotedMessage: quotedMessage,
      savedEmailReply:
          quotedMessage == null && quoteTarget?.emailMessageId != null
          ? quoteTarget
          : null,
    );
  }

  Future<_DraftEmailSendResult> _sendEmailDraft({
    required ComposerSendSource source,
    required EmailSubmissionSession sendSession,
    required List<EmailRecipientIntent> targets,
    required ({
      String? subject,
      String body,
      String? htmlBody,
      Message? quotedMessage,
      DraftQuoteTarget? savedEmailReply,
    })
    content,
    required List<Attachment> attachments,
  }) async {
    final emailService = _emailService;
    if (emailService == null) {
      throw StateError('EmailService unavailable for email draft send.');
    }
    final effectiveSubject = content.subject;
    final trimmedBody = content.body;
    final htmlBody = content.htmlBody;
    final quotedMessage = content.quotedMessage;
    final hasAttachments = attachments.isNotEmpty;
    var localPersistenceFailed = false;
    var accessDenied = false;
    final shareId = const Uuid().v4();
    var activeTargets = targets.toList(growable: false);
    final completedRecipientKeys = <ComposerRecipientKey>{};
    final latestRecipientStatuses =
        <ComposerRecipientKey, FanOutRecipientState>{};

    Future<void> sendEmailUnit({
      String? body,
      String? htmlBody,
      Attachment? attachment,
      String? htmlCaption,
    }) async {
      if (activeTargets.isEmpty) {
        return;
      }
      final report = await emailService.fanOutSend(
        allowAutomaticThreading: false,
        savedEmailReply: content.savedEmailReply,
        source: source,
        sendSession: sendSession,
        targets: activeTargets,
        body: body,
        htmlBody: htmlBody,
        attachment: attachment,
        htmlCaption: htmlCaption,
        subject: effectiveSubject,
        quotedMessage: quotedMessage,
        shareId: shareId,
      );
      localPersistenceFailed =
          localPersistenceFailed || report.hasLocalPersistenceFailures;
      accessDenied =
          accessDenied ||
          report.statuses.any(
            (status) =>
                status.error is EmailServiceExternalSendingUnavailableException,
          );
      final statuses = report.statusesByTargetKey(activeTargets);
      for (final target in activeTargets) {
        final status =
            statuses[target.recipientKey] ?? FanOutRecipientState.notSubmitted;
        latestRecipientStatuses[target.recipientKey] = status;
      }
      activeTargets = activeTargets
          .where((target) => statuses[target.recipientKey]?.isSubmitted == true)
          .toList(growable: false);
    }

    final shouldSendBodyOnly =
        (trimmedBody.isNotEmpty ||
            (effectiveSubject != null && effectiveSubject.isNotEmpty)) &&
        !hasAttachments;
    if (shouldSendBodyOnly) {
      await sendEmailUnit(body: trimmedBody, htmlBody: htmlBody);
    }
    final caption = trimmedBody.isNotEmpty ? trimmedBody : null;
    final htmlCaption = caption == null ? null : htmlBody;
    if (attachments.isNotEmpty) {
      final bool shouldBundle =
          attachments.length >= _emailAttachmentBundleMinimumCount;
      final attachmentsToSend = await _bundleEmailAttachments(
        attachments: attachments,
        caption: caption,
      );
      try {
        for (var index = 0; index < attachmentsToSend.length; index += 1) {
          final attachment = attachmentsToSend[index];
          final shouldApplyCaption = index == 0 && caption != null;
          final captionedAttachment = shouldApplyCaption
              ? attachment.copyWith(caption: caption)
              : attachment;
          await sendEmailUnit(
            attachment: captionedAttachment,
            htmlCaption: shouldApplyCaption ? htmlCaption : null,
          );
        }
      } finally {
        if (shouldBundle) {
          for (final attachment in attachmentsToSend) {
            EmailAttachmentBundler.scheduleCleanup(attachment);
          }
        }
      }
    }
    for (final target in activeTargets) {
      completedRecipientKeys.add(target.recipientKey);
    }
    return _DraftEmailSendResult(
      completedRecipientKeys: completedRecipientKeys,
      latestRecipientStatuses: latestRecipientStatuses,
      localPersistenceFailed: localPersistenceFailed,
      accessDenied: accessDenied,
    );
  }

  Future<bool> _sendXmppDraft({
    required ComposerSendProgress progress,
    required Draft? draft,
    required List<XmppRecipientIntent> targets,
    required String body,
    String? subject,
    DraftQuoteTarget? quoteTarget,
    required List<Attachment> attachments,
    required List<DraftForwardedBlock> forwardedBlocks,
  }) async {
    final assembled = DraftForwardedContent.compose(
      introText: body,
      forwardedBlocks: forwardedBlocks,
      subject: subject,
    );
    final trimmedBody = ChatSubjectCodec.composeXmppBody(
      body: assembled.plainText,
      subject: subject,
    ).trim();
    final htmlBody = assembled.htmlBody;
    final hasBody = trimmedBody.isNotEmpty;
    final List<Attachment> attachmentsForSend = attachments;
    final hasAttachments = attachmentsForSend.isNotEmpty;
    if (!hasBody && !hasAttachments) {
      throw const DraftSendNoContentException();
    }
    if (targets.isEmpty) {
      throw const DraftSendNoRecipientsException();
    }
    final uploads = List<XmppAttachmentUpload?>.filled(
      attachmentsForSend.length,
      null,
    );

    final preparedTargets =
        <String, ({Chat chat, String body, String? html, Message? quote})>{};
    for (final target in targets) {
      final chatId = target.chatId;
      final targetChat = await _messageService.loadChat(chatId);
      if (targetChat == null) {
        throw XmppMessageException();
      }
      final snapshot = quoteTarget?.snapshot;
      final sourceMessage = quoteTarget == null || snapshot?.retracted == true
          ? null
          : await _messageService.loadMessageByDraftQuoteTarget(
              quoteTarget,
              chatId:
                  (snapshot == null && quoteTarget.emailMessageId == null) ||
                      snapshot?.isFromChat(targetChat) == true
                  ? chatId
                  : null,
            );
      var quotedMessage =
          sourceMessage?.chatId == chatId &&
              sourceMessage?.retracted == false &&
              quoteTarget?.xmppReferenceId != null
          ? sourceMessage
          : null;
      if (quoteTarget != null && sourceMessage == null && snapshot == null) {
        throw XmppMessageException();
      }
      var targetBody = trimmedBody;
      var targetHtml = htmlBody;
      if (snapshot?.retracted != true &&
          (snapshot != null ||
              (sourceMessage != null &&
                  !sourceMessage.retracted &&
                  quotedMessage == null))) {
        final parts = snapshot == null
            ? sourceMessage!.replyQuoteParts
            : quoteTarget!.savedQuoteParts(sourceMessage);
        if (quotedMessage != null) {
          quotedMessage = quotedMessage.copyWith(
            body: parts.body,
            subject: parts.subject,
            htmlBody: null,
          );
        } else {
          final quotedText = syntheticReplyQuotedText(
            quotedSubject: parts.subject,
            quotedBody: parts.body,
          );
          final replyBody = composeSyntheticReplyBody(
            body: assembled.plainText,
            quotedText: quotedText,
          );
          targetBody = ChatSubjectCodec.composeXmppBody(
            body: replyBody,
            subject: subject,
          );
          if (htmlBody != null) {
            targetHtml = syntheticReplyHtmlBody(
              authoredBody: assembled.plainText,
              htmlBody: htmlBody,
              quotedText: quotedText,
            );
          }
        }
      }
      if (!isXmppMessageContentWithinLimits(
        text: targetBody,
        htmlBody: targetHtml,
        quotedBody: quotedMessage?.readableText,
      )) {
        throw const DraftSendContentTooLongException();
      }
      final separateText = targetChat.requiresSeparateAttachmentText(
        text: targetBody,
        html: targetHtml,
      );
      for (var index = 0; index < attachmentsForSend.length; index += 1) {
        final appliesCaption =
            !separateText && targetBody.isNotEmpty && index == 0;
        if (!isXmppMessageContentWithinLimits(
          text: appliesCaption
              ? targetBody
              : attachmentsForSend[index].caption?.trim() ?? '',
          htmlBody: appliesCaption ? targetHtml : null,
          quotedBody: index == 0 && !separateText
              ? quotedMessage?.readableText
              : null,
        )) {
          throw const DraftSendContentTooLongException();
        }
      }
      preparedTargets[chatId] = (
        chat: targetChat,
        body: targetBody,
        html: targetHtml,
        quote: quotedMessage,
      );
    }

    for (final entry in preparedTargets.entries) {
      final target = entry.value;
      if (target.chat.defaultTransport.isXmpp) continue;
      preparedTargets[entry.key] = (
        chat: await _messageService.prepareXmppRecipientChat(target.chat),
        body: target.body,
        html: target.html,
        quote: target.quote,
      );
    }

    final captionedSends = <String, Future<void> Function()>{};
    var reusable = const <XmppAttachmentUpload?>[];
    if (hasAttachments) {
      for (final entry in preparedTargets.entries) {
        final target = entry.value;
        if (target.chat.isAxichatWelcomeThread ||
            !target.chat.requiresSeparateAttachmentText(
              text: target.body,
              html: target.html,
            )) {
          continue;
        }
        final prepared = await _messageService.prepareCaptionedOmemoAttachments(
          chatId: entry.key,
          caption: target.body,
          draft: draft,
          attachments: attachmentsForSend,
          htmlCaption: target.html,
          quotedMessage: target.quote,
          reusableUploads: reusable,
        );
        reusable = prepared.uploads;
        captionedSends[entry.key] = prepared.send;
      }
    }

    Future<void> sendToTarget(
      XmppRecipientIntent target, {
      required bool updateUploads,
    }) async {
      final chatId = target.chatId;
      final prepared = preparedTargets[chatId]!;
      final targetChat = prepared.chat;
      final targetBody = prepared.body;
      final targetHtml = prepared.html;
      final quotedMessage = prepared.quote;
      final targetQuotedReferenceId = quotedMessage?.replyId(
        isGroupChat: targetChat.type == ChatType.groupChat,
      );
      final sendText = targetChat.isAxichatWelcomeThread
          ? _messageService.storeLocalMessage
          : _messageService.submitMessage;
      if (!hasAttachments) {
        await sendText(
          chatId: chatId,
          text: targetBody,
          htmlBody: targetHtml,
          quotedMessage: quotedMessage,
        );
        return;
      }
      final sendCaptioned = captionedSends[chatId];
      if (sendCaptioned != null) {
        await sendCaptioned();
        return;
      }
      final attachmentGroupId = attachmentsForSend.length > 1
          ? uuid.v4()
          : null;
      final groupQuotedStanzaId = attachmentGroupId == null
          ? null
          : targetQuotedReferenceId;
      for (var index = 0; index < attachmentsForSend.length; index += 1) {
        final attachment = attachmentsForSend[index];
        final shouldApplyCaption = targetBody.isNotEmpty && index == 0;
        final resolvedAttachment = shouldApplyCaption
            ? attachment.copyWith(caption: targetBody)
            : attachment;
        final sendAttachment = targetChat.isAxichatWelcomeThread
            ? _messageService.sendLocalOnlyAttachment
            : _messageService.sendAttachment;
        final resolvedUpload = await sendAttachment(
          chatId: chatId,
          attachment: resolvedAttachment,
          quotedMessage: index == 0 ? quotedMessage : null,
          groupQuotedStanzaId: groupQuotedStanzaId,
          htmlCaption: shouldApplyCaption ? targetHtml : null,
          transportGroupId: attachmentGroupId,
          attachmentOrder: index,
          upload: targetChat.isAxichatWelcomeThread ? null : uploads[index],
        );
        if (resolvedUpload == null) {
          throw XmppMessageException();
        }
        if (updateUploads && !targetChat.isAxichatWelcomeThread) {
          uploads[index] = resolvedUpload;
        }
      }
    }

    var hasFailures = false;

    Future<bool> trySendToTarget(
      XmppRecipientIntent target, {
      required bool updateUploads,
    }) async {
      try {
        await sendToTarget(target, updateUploads: updateUploads);
        progress.markCompleted(target.recipientKey);
        return true;
      } on XmppAbortedException {
        progress.markUnknown(target.recipientKey);
        if (hasAttachments) rethrow;
        hasFailures = true;
        return false;
      } on XmppException {
        progress.markFailed(target.recipientKey);
        hasFailures = true;
        return false;
      }
    }

    if (!hasAttachments) {
      await Future.wait(
        targets.map((target) => trySendToTarget(target, updateUploads: false)),
      );
      return !hasFailures;
    }

    final pendingTargets = targets.toList();
    var uploadsReady = false;
    while (pendingTargets.isNotEmpty && !uploadsReady) {
      final target = pendingTargets.removeAt(0);
      final sent = await trySendToTarget(target, updateUploads: true);
      uploadsReady =
          sent && !preparedTargets[target.chatId]!.chat.isAxichatWelcomeThread;
    }
    if (pendingTargets.isNotEmpty) {
      await Future.wait(
        pendingTargets.map(
          (target) => trySendToTarget(target, updateUploads: false),
        ),
      );
    }
    return !hasFailures;
  }

  Future<List<Attachment>> _bundleEmailAttachments({
    required List<Attachment> attachments,
    required String? caption,
  }) async {
    if (attachments.length < _emailAttachmentBundleMinimumCount) {
      return attachments;
    }
    final bundled = await EmailAttachmentBundler.bundle(
      attachments: attachments,
      caption: caption,
    );
    return [bundled];
  }

  DraftSendFailureType _failureTypeFor(DraftSendValidationException error) =>
      switch (error) {
        DraftSendNoRecipientsException() => DraftSendFailureType.noRecipients,
        DraftSendNoContentException() => DraftSendFailureType.noContent,
        DraftSendContentTooLongException() =>
          DraftSendFailureType.xmppContentTooLong,
        DraftSendFailedException() => DraftSendFailureType.sendFailed,
      };

  List<Draft> _computeVisibleItems(List<Draft> items) {
    final snapshot = _searchSnapshot;
    var visibleItems = snapshot.accountJid == null
        ? List<Draft>.of(items)
        : items
              .where((draft) => _matchesAccountFilter(draft.recipients.values))
              .toList();
    if (snapshot.filterAttachmentsOnly) {
      visibleItems = visibleItems
          .where((draft) => draft.hasAttachments)
          .toList();
    }
    final query = snapshot.query;
    if (query.isNotEmpty) {
      final lower = query.toLowerCase();
      visibleItems = visibleItems
          .where((draft) => draft.matchesSearchQuery(lower))
          .toList();
    }
    visibleItems.sort(snapshot.sortOrder.compare);
    return visibleItems;
  }

  bool _matchesAccountFilter(Iterable<DraftRecipientData> recipients) {
    final selectedAccount = _searchSnapshot.accountJid;
    if (selectedAccount == null) return true;
    return recipients.any((recipient) {
      final (transport, account) = switch (recipient.kind) {
        DraftRecipientKind.xmpp => (
          MessageTransport.xmpp,
          recipient.accountJid,
        ),
        DraftRecipientKind.email => (
          MessageTransport.email,
          recipient.accountAddress,
        ),
        DraftRecipientKind.address || DraftRecipientKind.legacy => (null, null),
      };
      if (transport == null || account == null) return false;
      final selectedKey = transport.addressKey(selectedAccount);
      return selectedKey != null &&
          transport.addressKey(account) == selectedKey;
    });
  }

  List<Draft>? get _visibleItems {
    final items = _items;
    if (items == null) return null;
    return _computeVisibleItems(items);
  }

  DraftsAvailable _currentAvailableState() {
    return DraftsAvailable(
      items: _items,
      visibleItems: _visibleItems,
      syncIssues: _visibleSyncIssues,
      retryingSyncItems: _retryingSyncItems,
      sendingOwnerIds: _sendingOwnerSnapshot,
      sendingDraftIds: _messageService.sendingDraftIds,
    );
  }

  DraftState _currentLifecycleState() {
    if (_sendingOwnerIds.isEmpty) {
      return _currentAvailableState();
    }
    return DraftSending(
      items: _items,
      visibleItems: _visibleItems,
      syncIssues: _visibleSyncIssues,
      retryingSyncItems: _retryingSyncItems,
      sendingOwnerIds: _sendingOwnerSnapshot,
      sendingDraftIds: _messageService.sendingDraftIds,
      ownerId: null,
      preparing: true,
    );
  }

  DraftState _stateForItems(List<Draft> items) {
    _items = items;
    return _currentLifecycleState();
  }
}
