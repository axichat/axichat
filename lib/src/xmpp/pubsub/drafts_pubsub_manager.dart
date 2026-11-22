// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';

import 'package:axichat/src/calendar/models/calendar_task_ics_message.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/draft_limits.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models/file_models.dart';
import 'package:axichat/src/storage/models/message_models.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:moxxmpp/moxxmpp.dart' as mox;

const String draftsPubSubNode = 'urn:axi:drafts';
const String draftsNotifyFeature = 'urn:axi:drafts+notify';

const String _draftTag = 'draft';
const String _draftSyncIdAttr = 'id';
const String _draftUpdatedAtAttr = 'updated_at';
const String _draftSourceIdAttr = 'source_id';
const String _recipientsTag = 'recipients';
const String _recipientTag = 'recipient';
const String _recipientJidAttr = 'jid';
const String _recipientRoleAttr = 'role';
const String _recipientTransportAttr = 'transport';
const String _recipientRoleDefault = 'to';
const String _subjectTag = 'subject';
const String _bodyTag = 'body';
const String _htmlTag = 'html';
const String _calendarTaskIcsTag = 'calendar_task_ics';
const String _forwardedBlocksTag = 'forwarded_blocks';
const String _forwardedBlockTag = 'forwarded_block';
const String _forwardPendingSourceTag = 'pending_email';
const String _forwardedBlockIdAttr = 'id';
const String _forwardedSourceMessageIdAttr = 'source_message_id';
const String _forwardedSenderJidAttr = 'sender_jid';
const String _forwardedSenderLabelAttr = 'sender_label';
const String _forwardedTimestampAttr = 'timestamp';
const String _forwardedConversionStateAttr = 'conversion_state';
const String _forwardedSubjectTag = 'subject';
const String _forwardedPlainTextTag = 'plain';
const String _forwardedHtmlTag = 'html';
const String _forwardedConvertedTextTag = 'converted_text';
const String _forwardedQuotedContextTag = 'quoted_context';
const String _forwardedQuotedSenderLabelAttr = 'sender_label';
const String _forwardedQuotedPlainTextTag = 'plain';
const String _quoteStanzaIdAttr = 'quote_stanza_id';
const String _quoteOriginIdAttr = 'quote_origin_id';
const String _quoteMucStanzaIdAttr = 'quote_muc_stanza_id';
const String _quoteIdAttr = 'quote_id';
const String _quoteKindAttr = 'quote_kind';
const String _attachmentsTag = 'attachments';
const String _attachmentTag = 'attachment';
const String _attachmentIdAttr = 'id';
const String _attachmentUrlAttr = 'url';
const String _attachmentNameAttr = 'name';
const String _attachmentMimeAttr = 'mime';
const String _attachmentSizeAttr = 'size';
const String _attachmentWidthAttr = 'width';
const String _attachmentHeightAttr = 'height';
const String _defaultMaxItems = '1000';
const int _draftSyncMaxForwardedBlocks = 4;
const Duration _ensureNodeBackoff = Duration(minutes: 5);
const String _draftsPubSubBootstrapOperationName =
    'DraftsPubSubManager.bootstrapOnNegotiations';
const String _draftsPubSubRefreshOperationName =
    'DraftsPubSubManager.refreshFromServer';

final class DraftRecipient {
  const DraftRecipient({required this.jid, required this.role, this.transport});

  final String jid;
  final String role;
  final MessageTransport? transport;

  static DraftRecipient? fromXml(mox.XMLNode node) {
    if (node.tag != _recipientTag) {
      return null;
    }
    final rawJid = node.attributes[_recipientJidAttr]?.toString();
    final normalizedJid = rawJid?.validatedBareJid(
      maxBytes: draftSyncMaxRecipientBytes,
    );
    if (normalizedJid == null) {
      return null;
    }
    final rawRole = node.attributes[_recipientRoleAttr]?.toString().trim();
    final normalizedRole = rawRole?.toLowerCase();
    final resolvedRole = draftSyncAllowedRecipientRoles.contains(normalizedRole)
        ? normalizedRole!
        : _recipientRoleDefault;
    return DraftRecipient(
      jid: normalizedJid,
      role: resolvedRole,
      transport: MessageTransportCodec.tryFromWireValue(
        node.attributes[_recipientTransportAttr],
      ),
    );
  }

  mox.XMLNode toXml() {
    final normalizedRole = role.trim().toLowerCase();
    final resolvedRole = draftSyncAllowedRecipientRoles.contains(normalizedRole)
        ? normalizedRole
        : _recipientRoleDefault;
    return mox.XMLNode(
      tag: _recipientTag,
      attributes: {
        _recipientJidAttr: jid,
        _recipientRoleAttr: resolvedRole,
        _recipientTransportAttr: ?transport?.wireValue,
      },
    );
  }
}

final class DraftAttachmentRef {
  const DraftAttachmentRef({
    required this.id,
    this.url,
    this.filename,
    this.mimeType,
    this.sizeBytes,
    this.width,
    this.height,
  });

  final String id;
  final String? url;
  final String? filename;
  final String? mimeType;
  final int? sizeBytes;
  final int? width;
  final int? height;

  static DraftAttachmentRef? fromXml(mox.XMLNode node) {
    if (node.tag != _attachmentTag) {
      return null;
    }
    final rawId = _normalizeIdAttr(node.attributes[_attachmentIdAttr]);
    if (rawId == null || rawId.isEmpty) {
      return null;
    }
    final url = _normalizeUrlAttr(node.attributes[_attachmentUrlAttr]);
    final filename = _normalizeAttr(
      node.attributes[_attachmentNameAttr],
      maxBytes: draftSyncMaxAttachmentNameBytes,
    );
    final mimeType = _normalizeAttr(
      node.attributes[_attachmentMimeAttr],
      maxBytes: draftSyncMaxAttachmentMimeBytes,
    );
    final sizeBytes = _parsePositiveIntAttr(
      node.attributes[_attachmentSizeAttr],
      maxValue: draftSyncMaxAttachmentSizeBytes,
    );
    final width = _parsePositiveIntAttr(node.attributes[_attachmentWidthAttr]);
    final height = _parsePositiveIntAttr(
      node.attributes[_attachmentHeightAttr],
    );
    return DraftAttachmentRef(
      id: rawId,
      url: url,
      filename: filename,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      width: width,
      height: height,
    );
  }

  mox.XMLNode toXml() {
    final normalizedUrl = _normalizeUrlAttr(url);
    final normalizedName = _normalizeAttr(
      filename,
      maxBytes: draftSyncMaxAttachmentNameBytes,
    );
    final normalizedMime = _normalizeAttr(
      mimeType,
      maxBytes: draftSyncMaxAttachmentMimeBytes,
    );
    final normalizedSize = _normalizePositiveInt(
      sizeBytes,
      maxValue: draftSyncMaxAttachmentSizeBytes,
    );
    final normalizedWidth = _normalizePositiveInt(width);
    final normalizedHeight = _normalizePositiveInt(height);
    return mox.XMLNode(
      tag: _attachmentTag,
      attributes: {
        _attachmentIdAttr: id,
        if (normalizedUrl != null && normalizedUrl.isNotEmpty)
          _attachmentUrlAttr: normalizedUrl,
        if (normalizedName != null && normalizedName.isNotEmpty)
          _attachmentNameAttr: normalizedName,
        if (normalizedMime != null && normalizedMime.isNotEmpty)
          _attachmentMimeAttr: normalizedMime,
        if (normalizedSize != null)
          _attachmentSizeAttr: normalizedSize.toString(),
        if (normalizedWidth != null)
          _attachmentWidthAttr: normalizedWidth.toString(),
        if (normalizedHeight != null)
          _attachmentHeightAttr: normalizedHeight.toString(),
      },
    );
  }

  static String? _normalizeAttr(Object? value, {required int maxBytes}) {
    final normalized = value?.toString().trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    final clamped = clampUtf8Value(normalized, maxBytes: maxBytes);
    if (clamped == null || clamped.trim().isEmpty) {
      return null;
    }
    return clamped;
  }

  static String? _normalizeIdAttr(Object? value) {
    final normalized = value?.toString().trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    if (!isWithinUtf8ByteLimit(normalized, maxBytes: draftSyncMaxIdBytes)) {
      return null;
    }
    return normalized;
  }

  static String? _normalizeUrlAttr(Object? value) {
    final normalized = _normalizeAttr(
      value,
      maxBytes: draftSyncMaxAttachmentUrlBytes,
    );
    if (normalized == null) {
      return null;
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasAuthority || !uri.hasScheme) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (!draftSyncAllowedAttachmentSchemes.contains(scheme)) {
      return null;
    }
    return uri.toString();
  }

  static int? _parsePositiveIntAttr(Object? value, {int? maxValue}) {
    final normalized = value?.toString().trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    final parsed = int.tryParse(normalized);
    return _normalizePositiveInt(parsed, maxValue: maxValue);
  }

  static int? _normalizePositiveInt(int? value, {int? maxValue}) {
    if (value == null || value <= 0) {
      return null;
    }
    if (maxValue != null && value > maxValue) {
      return null;
    }
    return value;
  }
}

sealed class DraftSyncItem {
  const DraftSyncItem({
    required this.syncId,
    required this.updatedAt,
    required this.sourceId,
  });

  final String syncId;
  final DateTime updatedAt;
  final String sourceId;

  String get itemId => syncId;

  mox.XMLNode toXml();

  static DraftSyncItem? fromXml(mox.XMLNode node, {String? itemId}) {
    return switch (node.tag) {
      DraftReplicaSyncPayload.tag => DraftReplicaSyncPayload.fromXml(
        node,
        itemId: itemId,
      ),
      _draftTag => DraftSyncPayload.fromXml(node, itemId: itemId),
      _ => null,
    };
  }

  static ({String sourceId, String syncId, DateTime updatedAt})?
  metadataFromXml(mox.XMLNode node, {String? itemId}) {
    if (node.attributes['xmlns']?.toString() != draftsPubSubNode) {
      return null;
    }
    final rawSyncId = node.attributes[_draftSyncIdAttr]?.toString().trim();
    final normalizedItemId = itemId?.trim();
    if (rawSyncId != null &&
        rawSyncId.isNotEmpty &&
        normalizedItemId != null &&
        normalizedItemId.isNotEmpty &&
        rawSyncId != normalizedItemId) {
      return null;
    }
    final resolvedSyncId = normalizedItemId == null || normalizedItemId.isEmpty
        ? rawSyncId
        : normalizedItemId;
    if (resolvedSyncId == null || resolvedSyncId.isEmpty) {
      return null;
    }
    if (!isWithinUtf8ByteLimit(resolvedSyncId, maxBytes: draftSyncMaxIdBytes)) {
      return null;
    }
    final rawUpdatedAt = node.attributes[_draftUpdatedAtAttr]
        ?.toString()
        .trim();
    if (rawUpdatedAt == null || rawUpdatedAt.isEmpty) {
      return null;
    }
    final parsedUpdatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
    if (parsedUpdatedAt == null) {
      return null;
    }
    final rawSourceId = node.attributes[_draftSourceIdAttr]?.toString().trim();
    if (rawSourceId == null ||
        rawSourceId.isEmpty ||
        !isWithinUtf8ByteLimit(rawSourceId, maxBytes: draftSyncMaxIdBytes)) {
      return null;
    }
    return (
      sourceId: rawSourceId,
      syncId: resolvedSyncId,
      updatedAt: parsedUpdatedAt,
    );
  }
}

final class DraftReplicaSyncPayload extends DraftSyncItem {
  DraftReplicaSyncPayload({
    required String draftSyncId,
    required this.replicaItemId,
    this.fromEncryptedSnapshot = false,
    required this.actorId,
    required this.counter,
    required this.causalContext,
    required this.kind,
    required this.createdAt,
    required this.document,
    this.withdrawnQuoteIds = const <String>[],
    required List<FileMetadataData> attachmentMetadata,
  }) : attachmentMetadata = List<FileMetadataData>.unmodifiable(
         attachmentMetadata,
       ),
       super(syncId: draftSyncId, updatedAt: createdAt, sourceId: actorId);

  static const String tag = 'draft-replica';
  static const String _itemIdAttr = 'item_id';
  static const String _actorIdAttr = 'actor_id';
  static const String _counterAttr = 'counter';
  static const String _kindAttr = 'kind';
  static const String _createdAtAttr = 'created_at';
  static const String _withdrawnQuotesAttr = 'withdrawn_quotes';
  static const String _contextTag = 'context';
  static const String _contextEntryTag = 'entry';
  static const String _snapshotTag = 'snapshot';
  static const String _encodingAttr = 'encoding';
  static const String _base64Encoding = 'base64';

  final String replicaItemId;
  final bool fromEncryptedSnapshot;

  bool get isSendCheckpoint =>
      document?.lastSendAttempt == DraftDot(actorId: actorId, counter: counter);

  bool get containsAttachmentSecrets =>
      attachmentMetadata.any((file) => file.hasEncryptedSource);

  final String actorId;
  final int counter;
  final DraftCausalContext causalContext;
  final DraftReplicaKind kind;
  final DateTime createdAt;
  final DraftDocument? document;
  final List<String> withdrawnQuoteIds;
  final List<FileMetadataData> attachmentMetadata;

  @override
  String get itemId => replicaItemId;

  List<String> get attachmentMetadataIds =>
      attachmentMetadata.map((metadata) => metadata.id).toList(growable: false);

  bool get isValid {
    if (!_validId(syncId) ||
        !_validId(replicaItemId) ||
        !_validId(actorId) ||
        replicaItemId !=
            DraftReplicaValue.itemIdFor(
              draftSyncId: syncId,
              actorId: actorId,
            ) ||
        counter <= 0 ||
        !DraftReplicaValue.validWithdrawnQuoteIds(withdrawnQuoteIds) ||
        causalContext.counters.length > draftSyncMaxCausalActors ||
        (causalContext.counters[actorId] ?? 0) >= counter ||
        causalContext.counters.entries.any(
          (entry) => !_validId(entry.key) || entry.value <= 0,
        )) {
      return false;
    }
    if (kind.hasDocument != (document != null)) {
      return false;
    }
    if (!kind.hasDocument) {
      return attachmentMetadata.isEmpty;
    }
    if (!_validDocument(document!) ||
        !document!.hasValidSendHistory(
          causalContext,
          DraftDot(actorId: actorId, counter: counter),
        )) {
      return false;
    }
    final metadataIds = attachmentMetadataIds;
    if (metadataIds.toSet().length != metadataIds.length ||
        metadataIds.any((metadataId) => !_validId(metadataId)) ||
        attachmentMetadata.any((metadata) => !_validMetadata(metadata))) {
      return false;
    }
    return _sameOrderedStrings(document!.attachmentMetadataIds, metadataIds);
  }

  static DraftReplicaSyncPayload? fromXml(
    mox.XMLNode node, {
    String? itemId,
    bool fromEncryptedSnapshot = false,
  }) {
    if (node.tag != tag ||
        node.attributes['xmlns']?.toString() != draftsPubSubNode) {
      return null;
    }
    final draftSyncId = node.attributes[_draftSyncIdAttr]?.toString().trim();
    final payloadItemId = node.attributes[_itemIdAttr]?.toString().trim();
    final publishedItemId = itemId?.trim();
    final actorId = node.attributes[_actorIdAttr]?.toString().trim();
    final counter = int.tryParse(
      node.attributes[_counterAttr]?.toString().trim() ?? '',
    );
    final createdAt = DateTime.tryParse(
      node.attributes[_createdAtAttr]?.toString().trim() ?? '',
    )?.toUtc();
    final kindName = node.attributes[_kindAttr]?.toString().trim();
    DraftReplicaKind? kind;
    for (final candidate in DraftReplicaKind.values) {
      if (candidate.name == kindName) {
        kind = candidate;
        break;
      }
    }
    if (draftSyncId == null ||
        payloadItemId == null ||
        publishedItemId == null ||
        actorId == null ||
        counter == null ||
        createdAt == null ||
        kind == null ||
        payloadItemId != publishedItemId) {
      return null;
    }
    final counters = <String, int>{};
    final contextNode = node.firstTag(_contextTag);
    if (contextNode != null) {
      for (final entryNode in contextNode.findTags(_contextEntryTag)) {
        final contextActorId = entryNode.attributes[_actorIdAttr]
            ?.toString()
            .trim();
        final contextCounter = int.tryParse(
          entryNode.attributes[_counterAttr]?.toString().trim() ?? '',
        );
        if (contextActorId == null ||
            contextActorId.isEmpty ||
            contextCounter == null ||
            contextCounter <= 0 ||
            counters.containsKey(contextActorId)) {
          return null;
        }
        counters[contextActorId] = contextCounter;
      }
    }
    final causalContext = DraftCausalContext(counters);

    DraftDocument? document;
    var attachmentMetadata = const <FileMetadataData>[];
    final snapshotNode = node.firstTag(_snapshotTag);
    if (kind.hasDocument) {
      if (snapshotNode == null ||
          snapshotNode.attributes[_encodingAttr]?.toString() !=
              _base64Encoding) {
        return null;
      }
      final snapshot = _snapshotFromBase64(snapshotNode.innerText());
      if (snapshot == null) {
        return null;
      }
      final rawDocument = snapshot[_documentKey];
      final rawAttachmentMetadata = snapshot[_attachmentMetadataKey];
      if (rawDocument is! Map ||
          rawDocument.keys.any((key) => key is! String) ||
          rawAttachmentMetadata is! List) {
        return null;
      }
      document = DraftDocument.tryFromJson(
        Map<String, dynamic>.from(rawDocument),
      );
      if (document == null) {
        return null;
      }
      final parsedMetadata = <FileMetadataData>[];
      for (final entry in rawAttachmentMetadata) {
        if (entry is! Map || entry.keys.any((key) => key is! String)) {
          return null;
        }
        final metadata = _fileMetadataFromJson(
          Map<String, dynamic>.from(entry),
        );
        if (metadata == null) {
          return null;
        }
        parsedMetadata.add(metadata);
      }
      attachmentMetadata = List<FileMetadataData>.unmodifiable(parsedMetadata);
    } else if (snapshotNode != null) {
      return null;
    }

    final payload = DraftReplicaSyncPayload(
      draftSyncId: draftSyncId,
      replicaItemId: payloadItemId,
      fromEncryptedSnapshot: fromEncryptedSnapshot,
      actorId: actorId,
      counter: counter,
      causalContext: causalContext,
      kind: kind,
      createdAt: createdAt,
      document: document,
      withdrawnQuoteIds:
          node.attributes[_withdrawnQuotesAttr]?.toString().split(' ') ??
          const <String>[],
      attachmentMetadata: attachmentMetadata,
    );
    return payload.isValid ? payload : null;
  }

  @override
  mox.XMLNode toXml() {
    if (!isValid) {
      throw const FormatException('Invalid draft replica payload.');
    }
    return mox.XMLNode.xmlns(
      tag: tag,
      xmlns: draftsPubSubNode,
      attributes: <String, String>{
        _draftSyncIdAttr: syncId,
        _itemIdAttr: replicaItemId,
        _actorIdAttr: actorId,
        _counterAttr: counter.toString(),
        _kindAttr: kind.name,
        _createdAtAttr: createdAt.toUtc().toIso8601String(),
        if (withdrawnQuoteIds.isNotEmpty)
          _withdrawnQuotesAttr: withdrawnQuoteIds.join(' '),
      },
      children: <mox.XMLNode>[
        if (causalContext.counters.isNotEmpty)
          mox.XMLNode(
            tag: _contextTag,
            children: causalContext.counters.entries
                .map(
                  (entry) => mox.XMLNode(
                    tag: _contextEntryTag,
                    attributes: <String, String>{
                      _actorIdAttr: entry.key,
                      _counterAttr: entry.value.toString(),
                    },
                  ),
                )
                .toList(growable: false),
          ),
        if (kind.hasDocument)
          mox.XMLNode(
            tag: _snapshotTag,
            attributes: const <String, String>{_encodingAttr: _base64Encoding},
            text: _snapshotToBase64(
              document: document!,
              attachmentMetadata: attachmentMetadata,
            ),
          ),
      ],
    );
  }

  static const String _documentKey = 'document';
  static const String _attachmentMetadataKey = 'attachmentMetadata';
  static const String _metadataIdKey = 'id';
  static const String _metadataFilenameKey = 'filename';
  static const String _metadataSourceUrlsKey = 'sourceUrls';
  static const String _metadataMimeTypeKey = 'mimeType';
  static const String _metadataSizeBytesKey = 'sizeBytes';
  static const String _metadataWidthKey = 'width';
  static const String _metadataHeightKey = 'height';
  static const String _metadataEncryptionKeyKey = 'encryptionKey';
  static const String _metadataEncryptionIvKey = 'encryptionIV';
  static const String _metadataEncryptionSchemeKey = 'encryptionScheme';
  static const String _metadataCipherTextHashesKey = 'cipherTextHashes';
  static const String _metadataPlainTextHashesKey = 'plainTextHashes';
  static const String _metadataThumbnailTypeKey = 'thumbnailType';
  static const String _metadataThumbnailDataKey = 'thumbnailData';

  static bool _validDocument(DraftDocument document) {
    final quote = document.quoteSnapshot;
    if (quote != null &&
        (!_validRecipientJid(quote.sourceAccountJid) ||
            !_validRecipientJid(quote.sourcePeerJid) ||
            !isWithinUtf8ByteLimit(
              quote.senderJid,
              maxBytes: draftSyncMaxRecipientBytes,
            ))) {
      return false;
    }
    final recipients = document.authoritativeRecipients;
    if (recipients.length > draftSyncMaxRecipients ||
        document.attachmentMetadataIds.length > draftSyncMaxAttachments ||
        document.forwardedBlocks.length > _draftSyncMaxForwardedBlocks ||
        document.forwardedBlocks.any((block) => !_validForwardedBlock(block)) ||
        recipients.any(
          (recipient) =>
              !_validDraftRecipient(recipient) ||
              !draftSyncAllowedRecipientRoles.contains(
                recipient.role.trim().toLowerCase(),
              ),
        ) ||
        !isWithinUtf8ByteLimit(
          document.subject,
          maxBytes: draftSyncMaxSubjectBytes,
        ) ||
        !isWithinUtf8ByteLimit(
          document.body,
          maxBytes: draftSyncMaxBodyBytes,
        ) ||
        !isWithinUtf8ByteLimit(
          document.quoteSnapshot?.body,
          maxBytes: draftSyncMaxBodyBytes,
        ) ||
        !isWithinUtf8ByteLimit(
          document.quoteSnapshot?.emailReplyBody,
          maxBytes: draftSyncMaxBodyBytes,
        ) ||
        !isWithinUtf8ByteLimit(
          document.quoteSnapshot?.subject,
          maxBytes: draftSyncMaxSubjectBytes,
        ) ||
        !_validOptionalId(document.quotingStanzaId) ||
        !_validOptionalId(document.quotingOriginId) ||
        !_validOptionalId(document.quotingMucStanzaId) ||
        !_validOptionalId(document.quotingEmailMessageId) ||
        (document.quotingEmailAccountJid != null &&
            !_validRecipientJid(document.quotingEmailAccountJid!))) {
      return false;
    }
    if ((document.quoteSnapshot != null ||
            document.quotingEmailMessageId != null ||
            document.quotingEmailAccountJid != null) &&
        DraftQuoteTarget.fromDraft(
              stanzaId: document.quotingStanzaId,
              originId: document.quotingOriginId,
              mucStanzaId: document.quotingMucStanzaId,
              emailMessageId: document.quotingEmailMessageId,
              emailAccountJid: document.quotingEmailAccountJid,
              snapshot: document.quoteSnapshot,
            ) ==
            null) {
      return false;
    }
    final calendarTask = document.calendarTaskIcsMessage;
    return calendarTask == null ||
        isWithinUtf8ByteLimit(
          jsonEncode(calendarTask.toJson()),
          maxBytes: draftSyncMaxCalendarTaskIcsBytes,
        );
  }

  static bool _validForwardedBlock(DraftForwardedBlock block) =>
      _validId(block.blockId) &&
      (block.sourceAccount == null ||
          validatedAccountAddress(block.sourceAccount) == block.sourceAccount ||
          validatedEmailAddress(block.sourceAccount) == block.sourceAccount) &&
      (block.pendingSource == null ||
          block.sourceAccount == null ||
          block.sourceAccount == block.pendingSource!.account) &&
      normalizeWireMessageReferenceValue(block.sourceMessageId) ==
          block.sourceMessageId &&
      block.senderJid.trim() == block.senderJid &&
      isWithinUtf8ByteLimit(
        block.senderJid,
        maxBytes: draftSyncMaxRecipientBytes,
      ) &&
      (block.pendingSource == null
          ? _validRecipientJid(block.senderJid)
          : validatedEmailAddress(block.senderJid) == block.senderJid) &&
      isWithinUtf8ByteLimit(
        block.senderLabel,
        maxBytes: draftSyncMaxSubjectBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.originalSubject,
        maxBytes: draftSyncMaxSubjectBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.originalPlainText,
        maxBytes: draftSyncMaxBodyBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.originalHtml,
        maxBytes: draftSyncMaxHtmlBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.convertedText,
        maxBytes: draftSyncMaxBodyBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.quotedContext?.senderLabel,
        maxBytes: draftSyncMaxSubjectBytes,
      ) &&
      isWithinUtf8ByteLimit(
        block.quotedContext?.plainText,
        maxBytes: draftSyncMaxBodyBytes,
      );

  static bool _validDraftRecipient(DraftRecipientData recipient) {
    return switch (recipient.kind) {
      DraftRecipientKind.address => switch (recipient.address) {
        final address? => _validRecipientJid(address),
        null => false,
      },
      DraftRecipientKind.xmpp => switch ((
        recipient.accountJid,
        recipient.peerJid,
      )) {
        (final accountJid?, final peerJid?) =>
          _validRecipientJid(accountJid) &&
              _validRecipientJid(peerJid) &&
              recipient.transport?.isXmpp == true,
        _ => false,
      },
      DraftRecipientKind.email => switch ((
        recipient.accountAddress,
        recipient.peerAddress,
      )) {
        (final accountAddress?, final peerAddress?) =>
          _validRecipientJid(accountAddress) &&
              _validRecipientJid(peerAddress) &&
              recipient.transport?.isEmail == true,
        _ => false,
      },
      DraftRecipientKind.legacy => switch (recipient.legacyJid) {
        final legacyJid? => _validRecipientJid(legacyJid),
        null => false,
      },
    };
  }

  static bool _validMetadata(FileMetadataData metadata) {
    final filename = metadata.filename.trim();
    final sourceUrls = metadata.sourceUrls;
    if (!_validId(metadata.id) ||
        filename.isEmpty ||
        !isWithinUtf8ByteLimit(
          metadata.filename,
          maxBytes: draftSyncMaxAttachmentNameBytes,
        ) ||
        sourceUrls == null ||
        sourceUrls.isEmpty ||
        sourceUrls.any((sourceUrl) => !_validSourceUrl(sourceUrl)) ||
        !isWithinUtf8ByteLimit(
          metadata.mimeType,
          maxBytes: draftSyncMaxAttachmentMimeBytes,
        )) {
      return false;
    }
    final sizeBytes = metadata.sizeBytes;
    if (sizeBytes != null &&
        (sizeBytes <= 0 || sizeBytes > draftSyncMaxAttachmentSizeBytes)) {
      return false;
    }
    final width = metadata.width;
    final height = metadata.height;
    return (width == null || width > 0) && (height == null || height > 0);
  }

  static bool _validRecipientJid(String jid) =>
      jid.validatedBareJid(maxBytes: draftSyncMaxRecipientBytes) != null;

  static bool _validOptionalId(String? value) =>
      value == null || value.isEmpty || _validId(value);

  static bool _validSourceUrl(String value) {
    if (value.trim() != value ||
        !isWithinUtf8ByteLimit(
          value,
          maxBytes: draftSyncMaxAttachmentUrlBytes,
        )) {
      return false;
    }
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.hasScheme &&
        uri.hasAuthority &&
        draftSyncAllowedAttachmentSchemes.contains(uri.scheme.toLowerCase());
  }

  static bool _validId(String value) {
    final normalized = value.trim();
    return normalized.isNotEmpty &&
        normalized == value &&
        isWithinUtf8ByteLimit(value, maxBytes: draftSyncMaxIdBytes);
  }

  static bool _sameOrderedStrings(List<String> first, List<String> second) {
    if (first.length != second.length) {
      return false;
    }
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) {
        return false;
      }
    }
    return true;
  }

  static String _snapshotToBase64({
    required DraftDocument document,
    required List<FileMetadataData> attachmentMetadata,
  }) => base64Encode(
    utf8.encode(
      jsonEncode(<String, dynamic>{
        _documentKey: document.toJson(),
        _attachmentMetadataKey: attachmentMetadata
            .map(_fileMetadataToJson)
            .toList(growable: false),
      }),
    ),
  );

  static Map<String, dynamic>? _snapshotFromBase64(String encoded) {
    try {
      final decoded = jsonDecode(utf8.decode(base64Decode(encoded.trim())));
      if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
        return null;
      }
      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      return null;
    }
  }

  static Map<String, dynamic> _fileMetadataToJson(
    FileMetadataData metadata,
  ) => <String, dynamic>{
    _metadataIdKey: metadata.id,
    _metadataFilenameKey: metadata.filename,
    if (metadata.sourceUrls != null)
      _metadataSourceUrlsKey: metadata.sourceUrls,
    if (metadata.mimeType != null) _metadataMimeTypeKey: metadata.mimeType,
    if (metadata.sizeBytes != null) _metadataSizeBytesKey: metadata.sizeBytes,
    if (metadata.width != null) _metadataWidthKey: metadata.width,
    if (metadata.height != null) _metadataHeightKey: metadata.height,
    if (metadata.encryptionKey != null)
      _metadataEncryptionKeyKey: metadata.encryptionKey,
    if (metadata.encryptionIV != null)
      _metadataEncryptionIvKey: metadata.encryptionIV,
    if (metadata.encryptionScheme != null)
      _metadataEncryptionSchemeKey: metadata.encryptionScheme,
    if (metadata.cipherTextHashes != null)
      _metadataCipherTextHashesKey: _hashesToJson(metadata.cipherTextHashes!),
    if (metadata.plainTextHashes != null)
      _metadataPlainTextHashesKey: _hashesToJson(metadata.plainTextHashes!),
    if (metadata.thumbnailType != null)
      _metadataThumbnailTypeKey: metadata.thumbnailType,
    if (metadata.thumbnailData != null)
      _metadataThumbnailDataKey: metadata.thumbnailData,
  };

  static FileMetadataData? _fileMetadataFromJson(Map<String, dynamic> json) {
    final id = json[_metadataIdKey];
    final filename = json[_metadataFilenameKey];
    final sourceUrls = json[_metadataSourceUrlsKey];
    final mimeType = json[_metadataMimeTypeKey];
    final sizeBytes = json[_metadataSizeBytesKey];
    final width = json[_metadataWidthKey];
    final height = json[_metadataHeightKey];
    final encryptionKey = json[_metadataEncryptionKeyKey];
    final encryptionIv = json[_metadataEncryptionIvKey];
    final encryptionScheme = json[_metadataEncryptionSchemeKey];
    final rawCipherTextHashes = json[_metadataCipherTextHashesKey];
    final rawPlainTextHashes = json[_metadataPlainTextHashesKey];
    final thumbnailType = json[_metadataThumbnailTypeKey];
    final thumbnailData = json[_metadataThumbnailDataKey];
    if (id is! String ||
        filename is! String ||
        sourceUrls != null &&
            (sourceUrls is! List ||
                sourceUrls.any((sourceUrl) => sourceUrl is! String)) ||
        mimeType != null && mimeType is! String ||
        sizeBytes != null && sizeBytes is! int ||
        width != null && width is! int ||
        height != null && height is! int ||
        encryptionKey != null && encryptionKey is! String ||
        encryptionIv != null && encryptionIv is! String ||
        encryptionScheme != null && encryptionScheme is! String ||
        thumbnailType != null && thumbnailType is! String ||
        thumbnailData != null && thumbnailData is! String) {
      return null;
    }
    final cipherTextHashes = _hashesFromJson(rawCipherTextHashes);
    final plainTextHashes = _hashesFromJson(rawPlainTextHashes);
    if (rawCipherTextHashes != null && cipherTextHashes == null ||
        rawPlainTextHashes != null && plainTextHashes == null) {
      return null;
    }
    return FileMetadataData(
      id: id,
      filename: filename,
      sourceUrls: sourceUrls is List
          ? sourceUrls.whereType<String>().toList(growable: false)
          : null,
      mimeType: mimeType as String?,
      sizeBytes: sizeBytes as int?,
      width: width as int?,
      height: height as int?,
      encryptionKey: encryptionKey as String?,
      encryptionIV: encryptionIv as String?,
      encryptionScheme: encryptionScheme as String?,
      cipherTextHashes: cipherTextHashes,
      plainTextHashes: plainTextHashes,
      thumbnailType: thumbnailType as String?,
      thumbnailData: thumbnailData as String?,
    );
  }

  static Map<String, String> _hashesToJson(
    Map<mox.HashFunction, String> hashes,
  ) {
    final entries = hashes.entries.toList()
      ..sort(
        (first, second) => first.key.toName().compareTo(second.key.toName()),
      );
    return <String, String>{
      for (final entry in entries) entry.key.toName(): entry.value,
    };
  }

  static Map<mox.HashFunction, String>? _hashesFromJson(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is! Map ||
        value.keys.any((key) => key is! String) ||
        value.values.any((hash) => hash is! String)) {
      return null;
    }
    final hashes = <mox.HashFunction, String>{};
    for (final entry in value.entries) {
      final hashFunction = mox.HashFunction.maybeFromName(entry.key as String);
      if (hashFunction == null) {
        return null;
      }
      hashes[hashFunction] = entry.value as String;
    }
    return hashes;
  }
}

final class DraftSyncPayload extends DraftSyncItem {
  const DraftSyncPayload({
    required super.syncId,
    required super.updatedAt,
    required super.sourceId,
    required this.recipients,
    this.subject,
    this.body,
    this.html,
    this.quotingStanzaId,
    this.quotingOriginId,
    this.quotingMucStanzaId,
    this.attachments = const <DraftAttachmentRef>[],
    this.calendarTaskIcsMessage,
    this.forwardedBlocks = const <DraftForwardedBlock>[],
  });

  final List<DraftRecipient> recipients;
  final String? subject;
  final String? body;
  final String? html;
  final String? quotingStanzaId;
  final String? quotingOriginId;
  final String? quotingMucStanzaId;
  final List<DraftAttachmentRef> attachments;
  final CalendarTaskIcsMessage? calendarTaskIcsMessage;
  final List<DraftForwardedBlock> forwardedBlocks;

  List<String> get recipientJids =>
      recipients.map((recipient) => recipient.jid).toList(growable: false);

  List<String> get attachmentMetadataIds =>
      attachments.map((attachment) => attachment.id).toList(growable: false);

  static DraftSyncPayload? fromXml(mox.XMLNode node, {String? itemId}) {
    if (node.tag != _draftTag) return null;
    final metadata = DraftSyncItem.metadataFromXml(node, itemId: itemId);
    if (metadata == null) return null;

    final recipientsNode = node.firstTag(_recipientsTag);
    final recipients = <DraftRecipient>[];
    for (final recipientNode
        in recipientsNode?.findTags(_recipientTag) ?? const <mox.XMLNode>[]) {
      final recipient = DraftRecipient.fromXml(recipientNode);
      if (recipient == null) {
        return null;
      }
      recipients.add(recipient);
    }

    final subject = _normalizeText(
      node.firstTag(_subjectTag)?.innerText(),
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final body = _normalizeText(
      node.firstTag(_bodyTag)?.innerText(),
      maxBytes: draftSyncMaxBodyBytes,
    );
    final html = _normalizeText(
      node.firstTag(_htmlTag)?.innerText(),
      maxBytes: draftSyncMaxHtmlBytes,
    );
    final calendarTaskIcsMessage = _parseCalendarTaskIcsMessage(
      node.firstTag(_calendarTaskIcsTag)?.innerText(),
    );
    final forwardedBlocksNode = node.firstTag(_forwardedBlocksTag);
    final forwardedBlocks = <DraftForwardedBlock>[];
    for (final forwardedBlockNode
        in forwardedBlocksNode?.findTags(_forwardedBlockTag) ??
            const <mox.XMLNode>[]) {
      final forwardedBlock = _parseForwardedBlock(forwardedBlockNode);
      if (forwardedBlock == null) {
        return null;
      }
      forwardedBlocks.add(forwardedBlock);
    }
    final quotingStanzaId = _parseQuoteId(
      _normalizeText(
        node.attributes[_quoteStanzaIdAttr]?.toString(),
        maxBytes: draftSyncMaxIdBytes,
      ),
    );
    final quotingOriginId = _parseQuoteId(
      _normalizeText(
        node.attributes[_quoteOriginIdAttr]?.toString(),
        maxBytes: draftSyncMaxIdBytes,
      ),
    );
    final quotingMucStanzaId = _parseQuoteId(
      _normalizeText(
        node.attributes[_quoteMucStanzaIdAttr]?.toString(),
        maxBytes: draftSyncMaxIdBytes,
      ),
    );
    final legacyQuote = _parseLegacyQuoteReference(
      _normalizeText(
        node.attributes[_quoteIdAttr]?.toString(),
        maxBytes: draftSyncMaxIdBytes,
      ),
      node.attributes[_quoteKindAttr]?.toString(),
    );

    final attachmentsNode = node.firstTag(_attachmentsTag);
    final attachments = <DraftAttachmentRef>[];
    for (final attachmentNode
        in attachmentsNode?.findTags(_attachmentTag) ?? const <mox.XMLNode>[]) {
      final attachment = DraftAttachmentRef.fromXml(attachmentNode);
      if (attachment == null) {
        return null;
      }
      attachments.add(attachment);
    }
    if (recipients.length > draftSyncMaxRecipients) return null;
    if (attachments.length > draftSyncMaxAttachments) return null;
    if (forwardedBlocks.length > _draftSyncMaxForwardedBlocks) return null;

    String? resolvedQuotingStanzaId = quotingStanzaId;
    // ignore: prefer_conditional_assignment
    if (resolvedQuotingStanzaId == null) {
      resolvedQuotingStanzaId = legacyQuote.stanzaId;
    }
    String? resolvedQuotingOriginId = quotingOriginId;
    // ignore: prefer_conditional_assignment
    if (resolvedQuotingOriginId == null) {
      resolvedQuotingOriginId = legacyQuote.originId;
    }
    String? resolvedQuotingMucStanzaId = quotingMucStanzaId;
    // ignore: prefer_conditional_assignment
    if (resolvedQuotingMucStanzaId == null) {
      resolvedQuotingMucStanzaId = legacyQuote.mucStanzaId;
    }

    return DraftSyncPayload(
      syncId: metadata.syncId,
      updatedAt: metadata.updatedAt,
      sourceId: metadata.sourceId,
      recipients: recipients,
      subject: subject,
      body: body,
      html: html,
      quotingStanzaId: resolvedQuotingStanzaId,
      quotingOriginId: resolvedQuotingOriginId,
      quotingMucStanzaId: resolvedQuotingMucStanzaId,
      attachments: attachments,
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks,
    );
  }

  @override
  mox.XMLNode toXml() {
    final updatedAtIso = updatedAt.toUtc().toIso8601String();
    final normalizedSourceId = _normalizeText(
      sourceId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final normalizedSubject = _normalizeText(
      subject,
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final normalizedBody = _normalizeText(
      body,
      maxBytes: draftSyncMaxBodyBytes,
    );
    final normalizedHtml = _normalizeText(
      html,
      maxBytes: draftSyncMaxHtmlBytes,
    );
    final normalizedCalendarTaskIcs = _normalizeText(
      calendarTaskIcsMessage == null
          ? null
          : jsonEncode(calendarTaskIcsMessage!.toJson()),
      maxBytes: draftSyncMaxCalendarTaskIcsBytes,
    );
    final limitedForwardedBlocks =
        forwardedBlocks.length > _draftSyncMaxForwardedBlocks
        ? forwardedBlocks
              .take(_draftSyncMaxForwardedBlocks)
              .toList(growable: false)
        : forwardedBlocks;
    final normalizedQuoteId = _normalizeText(
      quotingStanzaId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final normalizedQuoteOriginId = _normalizeText(
      quotingOriginId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final normalizedQuoteMucStanzaId = _normalizeText(
      quotingMucStanzaId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final limitedRecipients = recipients.length > draftSyncMaxRecipients
        ? recipients.take(draftSyncMaxRecipients).toList(growable: false)
        : recipients;
    final limitedAttachments = attachments.length > draftSyncMaxAttachments
        ? attachments.take(draftSyncMaxAttachments).toList(growable: false)
        : attachments;
    return mox.XMLNode.xmlns(
      tag: _draftTag,
      xmlns: draftsPubSubNode,
      attributes: {
        _draftSyncIdAttr: syncId,
        _draftUpdatedAtAttr: updatedAtIso,
        _draftSourceIdAttr: ?normalizedSourceId,
        _quoteStanzaIdAttr: ?normalizedQuoteId,
        _quoteOriginIdAttr: ?normalizedQuoteOriginId,
        _quoteMucStanzaIdAttr: ?normalizedQuoteMucStanzaId,
      },
      children: [
        if (limitedRecipients.isNotEmpty)
          mox.XMLNode(
            tag: _recipientsTag,
            children: limitedRecipients
                .map((recipient) => recipient.toXml())
                .toList(growable: false),
          ),
        if (normalizedSubject case final value?)
          mox.XMLNode(tag: _subjectTag, text: value),
        if (normalizedBody case final value?)
          mox.XMLNode(tag: _bodyTag, text: value),
        if (normalizedHtml case final value?)
          mox.XMLNode(tag: _htmlTag, text: value),
        if (normalizedCalendarTaskIcs case final value?)
          mox.XMLNode(tag: _calendarTaskIcsTag, text: value),
        if (limitedForwardedBlocks.isNotEmpty)
          mox.XMLNode(
            tag: _forwardedBlocksTag,
            children: limitedForwardedBlocks
                .map(_forwardedBlockToXml)
                .whereType<mox.XMLNode>()
                .toList(growable: false),
          ),
        if (limitedAttachments.isNotEmpty)
          mox.XMLNode(
            tag: _attachmentsTag,
            children: limitedAttachments
                .map((attachment) => attachment.toXml())
                .toList(),
          ),
      ],
    );
  }

  static String? _normalizeText(String? value, {required int maxBytes}) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final clamped = clampUtf8Value(trimmed, maxBytes: maxBytes);
    if (clamped == null || clamped.trim().isEmpty) {
      return null;
    }
    return clamped;
  }

  static CalendarTaskIcsMessage? _parseCalendarTaskIcsMessage(String? value) {
    final normalized = _normalizeText(
      value,
      maxBytes: draftSyncMaxCalendarTaskIcsBytes,
    );
    if (normalized == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(normalized);
      if (decoded is! Map) {
        return null;
      }
      return CalendarTaskIcsMessage.tryParse(
        Map<String, dynamic>.from(decoded),
      );
    } on FormatException {
      return null;
    }
  }

  static DraftForwardedBlock? _parseForwardedBlock(mox.XMLNode node) {
    if (node.tag != _forwardedBlockTag) {
      return null;
    }
    final blockId = _normalizeText(
      node.attributes[_forwardedBlockIdAttr]?.toString(),
      maxBytes: draftSyncMaxIdBytes,
    );
    final sourceMessageId = _normalizeText(
      node.attributes[_forwardedSourceMessageIdAttr]?.toString(),
      maxBytes: draftSyncMaxIdBytes,
    );
    final sourceNode = node.firstTag(_forwardPendingSourceTag);
    final pendingSource = DraftForwardSource.parse(sourceNode?.attributes);
    if (sourceNode != null &&
        (pendingSource == null ||
            node.firstTag(_forwardedPlainTextTag) != null ||
            node.firstTag(_forwardedHtmlTag) != null ||
            node.firstTag(_forwardedConvertedTextTag) != null ||
            node.attributes[_forwardedConversionStateAttr] ==
                DraftForwardedBlockConversionState.convertedText.name)) {
      return null;
    }
    final rawSender = node.attributes[_forwardedSenderJidAttr]?.toString();
    final senderJid = pendingSource == null
        ? rawSender?.validatedBareJid(maxBytes: draftSyncMaxRecipientBytes)
        : validatedEmailAddress(rawSender);
    final senderLabel = _normalizeText(
      node.attributes[_forwardedSenderLabelAttr]?.toString(),
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final originalPlainText = _normalizeText(
      node.firstTag(_forwardedPlainTextTag)?.innerText(),
      maxBytes: draftSyncMaxBodyBytes,
    );
    if (blockId == null ||
        sourceMessageId == null ||
        senderJid == null ||
        senderLabel == null ||
        originalPlainText == null &&
            pendingSource == null &&
            node.firstTag(_forwardedPlainTextTag)?.innerText() != '') {
      return null;
    }
    final rawTimestamp = node.attributes[_forwardedTimestampAttr]
        ?.toString()
        .trim();
    final timestamp = rawTimestamp == null || rawTimestamp.isEmpty
        ? null
        : DateTime.tryParse(rawTimestamp)?.toUtc();
    final originalSubject = _normalizeText(
      node.firstTag(_forwardedSubjectTag)?.innerText(),
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final originalHtml = _normalizeText(
      node.firstTag(_forwardedHtmlTag)?.innerText(),
      maxBytes: draftSyncMaxHtmlBytes,
    );
    final quotedContext = _forwardedQuoteContextFromXml(
      node.firstTag(_forwardedQuotedContextTag),
    );
    final convertedText = _normalizeText(
      node.firstTag(_forwardedConvertedTextTag)?.innerText(),
      maxBytes: draftSyncMaxBodyBytes,
    );
    return DraftForwardedBlock(
      blockId: blockId,
      sourceMessageId: sourceMessageId,
      senderJid: senderJid,
      senderLabel: senderLabel,
      timestamp: timestamp,
      originalSubject: originalSubject,
      pendingSource: pendingSource,
      sourceAccount: node.attributes['source_account']?.toString(),
      originalPlainText: originalPlainText ?? '',
      originalHtml: originalHtml,
      quotedContext: quotedContext,
      conversionState: DraftForwardedBlockConversionState.fromName(
        node.attributes[_forwardedConversionStateAttr]?.toString(),
      ),
      convertedText: convertedText,
    );
  }

  static mox.XMLNode? _forwardedBlockToXml(DraftForwardedBlock block) {
    final blockId = _normalizeText(
      block.blockId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final sourceMessageId = _normalizeText(
      block.sourceMessageId,
      maxBytes: draftSyncMaxIdBytes,
    );
    final senderJid = block.pendingSource != null
        ? validatedEmailAddress(block.senderJid)
        : block.senderJid.validatedBareJid(
            maxBytes: draftSyncMaxRecipientBytes,
          );
    final senderLabel = _normalizeText(
      block.senderLabel,
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final originalPlainText = _normalizeText(
      block.originalPlainText,
      maxBytes: draftSyncMaxBodyBytes,
    );
    if (blockId == null ||
        sourceMessageId == null ||
        senderJid == null ||
        senderLabel == null ||
        originalPlainText == null && block.originalPlainText.isNotEmpty) {
      return null;
    }
    final originalSubject = _normalizeText(
      block.originalSubject,
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final originalHtml = _normalizeText(
      block.originalHtml,
      maxBytes: draftSyncMaxHtmlBytes,
    );
    final quotedContext = _forwardedQuoteContextToXml(block.quotedContext);
    final convertedText = _normalizeText(
      block.convertedText,
      maxBytes: draftSyncMaxBodyBytes,
    );
    return mox.XMLNode(
      tag: _forwardedBlockTag,
      attributes: {
        _forwardedBlockIdAttr: blockId,
        _forwardedSourceMessageIdAttr: sourceMessageId,
        if (block.sourceAccount != null) 'source_account': block.sourceAccount!,
        _forwardedSenderJidAttr: senderJid,
        _forwardedSenderLabelAttr: senderLabel,
        if (block.timestamp != null)
          _forwardedTimestampAttr: block.timestamp!.toUtc().toIso8601String(),
        _forwardedConversionStateAttr: block.conversionState.name,
      },
      children: [
        if (block.pendingSource case final source?)
          mox.XMLNode(
            tag: _forwardPendingSourceTag,
            attributes: source.toJson(),
          ),
        if (originalSubject case final value?)
          mox.XMLNode(tag: _forwardedSubjectTag, text: value),
        if (block.pendingSource == null)
          mox.XMLNode(
            tag: _forwardedPlainTextTag,
            text: originalPlainText ?? '',
          ),
        if (originalHtml case final value?)
          mox.XMLNode(tag: _forwardedHtmlTag, text: value),
        ?quotedContext,
        if (convertedText case final value?)
          mox.XMLNode(tag: _forwardedConvertedTextTag, text: value),
      ],
    );
  }

  static DraftForwardedQuoteContext? _forwardedQuoteContextFromXml(
    mox.XMLNode? node,
  ) {
    if (node == null) {
      return null;
    }
    final senderLabel = _normalizeText(
      node.attributes[_forwardedQuotedSenderLabelAttr]?.toString(),
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final plainText = _normalizeText(
      node.firstTag(_forwardedQuotedPlainTextTag)?.innerText(),
      maxBytes: draftSyncMaxBodyBytes,
    );
    if (senderLabel == null || plainText == null) {
      return null;
    }
    return DraftForwardedQuoteContext(
      senderLabel: senderLabel,
      plainText: plainText,
    );
  }

  static mox.XMLNode? _forwardedQuoteContextToXml(
    DraftForwardedQuoteContext? context,
  ) {
    if (context == null) {
      return null;
    }
    final senderLabel = _normalizeText(
      context.senderLabel,
      maxBytes: draftSyncMaxSubjectBytes,
    );
    final plainText = _normalizeText(
      context.plainText,
      maxBytes: draftSyncMaxBodyBytes,
    );
    if (senderLabel == null || plainText == null) {
      return null;
    }
    return mox.XMLNode(
      tag: _forwardedQuotedContextTag,
      attributes: {_forwardedQuotedSenderLabelAttr: senderLabel},
      children: [
        mox.XMLNode(tag: _forwardedQuotedPlainTextTag, text: plainText),
      ],
    );
  }

  static String? _parseQuoteId(String? value) {
    final normalized = value?.trim();
    if (normalized == null ||
        normalized.isEmpty ||
        _isLegacyReferenceValue(normalized)) {
      return null;
    }
    return normalized;
  }

  static ({String? stanzaId, String? originId, String? mucStanzaId})
  _parseLegacyQuoteReference(String? value, String? rawKind) {
    final normalized = value?.trim();
    if (normalized == null ||
        normalized.isEmpty ||
        _isLegacyReferenceValue(normalized)) {
      return (stanzaId: null, originId: null, mucStanzaId: null);
    }
    return switch (rawKind?.trim()) {
      'origin' => (stanzaId: null, originId: normalized, mucStanzaId: null),
      'muc' => (stanzaId: null, originId: null, mucStanzaId: normalized),
      'stanza' => (stanzaId: normalized, originId: null, mucStanzaId: null),
      _ => (stanzaId: normalized, originId: null, mucStanzaId: null),
    };
  }

  static bool _isLegacyReferenceValue(String? value) =>
      isLegacyWireMessageReferenceValue(value);
}

final class DraftSyncUpdatedEvent extends mox.XmppEvent {
  DraftSyncUpdatedEvent(this.payload);

  final DraftSyncItem payload;
}

final class DraftSyncRetractedEvent extends mox.XmppEvent {
  DraftSyncRetractedEvent(this.itemId, {this.previous});

  final String itemId;
  final DraftSyncItem? previous;
}

enum DraftReplicaPublishStatus {
  published,
  retryable,
  payloadTooLarge,
  serverRejected,
}

final class DraftsPubSubManager extends PepItemPubSubNodeManager<DraftSyncItem>
    implements PubSubHubDelegate {
  DraftsPubSubManager({
    required Future<String> Function(
      String context,
      LegacyOmemoSnapshot envelope,
    )
    decryptSnapshot,
    String? maxItems,
  }) : _maxItems = maxItems ?? _defaultMaxItems,
       _decryptSnapshot = decryptSnapshot,
       super(managerId);

  static const String managerId = 'axi.drafts';
  static const String encryptedNamespace = 'urn:axi:drafts:encrypted:1';
  static const String _keyRequestTag = 'draft-key-request';
  static const String _keyRequestIdPrefix = 'key-request:';
  static const int _stanzaOverheadBytes = 64 * 1024;
  static const int _maxSnapshotBytes =
      maxXmppStanzaBytes - _stanzaOverheadBytes;
  final String _maxItems;
  Set<String>? _changedDuringSnapshot;
  final _pendingNotificationReads = <String, Object>{};
  final _unreadableEncryptedItems = <String, Object>{};
  final Future<String> Function(String, LegacyOmemoSnapshot) _decryptSnapshot;

  @override
  bool get fetchItemsIndividually => true;

  @override
  bool get failOnUnparsedItems => true;

  @override
  Future<({List<DraftSyncItem> items, bool isSuccess, bool isComplete})>
  fetchAllWithStatus({bool emitOperationEvents = true}) async {
    if (emitOperationEvents) {
      getAttributes().sendEvent(
        XmppOperationEvent(
          kind: operationKind,
          stage: XmppOperationStage.start,
        ),
      );
    }
    var success = false;
    final changed = <String>{};
    _changedDuringSnapshot = changed;
    bool current(String? id) =>
        identical(_changedDuringSnapshot, changed) && !changed.contains(id);
    try {
      final unreadableAtStart = Map.of(_unreadableEncryptedItems);
      final pendingAtStart = Map.of(_pendingNotificationReads);
      final result = await readItemSnapshot(
        emitOperationEvents: false,
        clearCacheOnMissingNode: false,
        parseItem: (payload, {itemId}) {
          if (!current(itemId)) return null;
          _pendingNotificationReads.remove(itemId);
          return _parsePayload(
            payload,
            itemId: itemId,
            stillCurrent: () => current(itemId),
          );
        },
      );
      final complete = result.isComplete && current(null) && changed.isEmpty;
      if (complete) {
        _pendingNotificationReads.removeWhere(
          (id, read) => identical(pendingAtStart[id], read),
        );
        _unreadableEncryptedItems.removeWhere(
          (id, read) => identical(unreadableAtStart[id], read),
        );
      }
      success = result.isSuccess;
      return (
        items: result.items.where((item) => current(item.itemId)).toList(),
        isSuccess: success,
        isComplete: complete,
      );
    } finally {
      if (identical(_changedDuringSnapshot, changed)) {
        _changedDuringSnapshot = null;
      }
      if (emitOperationEvents) {
        getAttributes().sendEvent(
          XmppOperationEvent(
            kind: operationKind,
            stage: XmppOperationStage.end,
            isSuccess: success,
          ),
        );
      }
    }
  }

  @override
  bool ignoreUnparsedPayload(mox.XMLNode payload, {String? itemId}) =>
      _keyRequestEnvelope(payload, itemId: itemId) != null;

  LegacyOmemoEnvelope? _keyRequestEnvelope(
    mox.XMLNode payload, {
    required String? itemId,
  }) {
    if (payload.tag != _keyRequestTag ||
        payload.xmlns != encryptedNamespace ||
        payload.children.length != 1 ||
        utf8.encode(payload.toXml()).length > _maxSnapshotBytes) {
      return null;
    }
    try {
      final envelope = const LegacyOmemoCodec().decode(payload.children.single);
      if (envelope.isKeyTransport ||
          (itemId != _keyRequestItemId(envelope) &&
              itemId != '$_keyRequestIdPrefix${envelope.senderDeviceId}')) {
        return null;
      }
      return envelope;
    } on LegacyOmemoException {
      return null;
    }
  }

  String _keyRequestItemId(LegacyOmemoEnvelope envelope) {
    final key = const LegacyOmemoCodec().encode(envelope).toXml();
    final digest = crypto.sha256.convert(utf8.encode(key));
    return '$_keyRequestIdPrefix${envelope.senderDeviceId}:$digest';
  }

  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(draftSyncRateLimit);

  @override
  String get nodeId => draftsPubSubNode;

  @override
  String get maxItemsValue => _maxItems;

  @override
  String get defaultMaxItemsValue => _defaultMaxItems;

  @override
  Duration get ensureNodeBackoff => _ensureNodeBackoff;

  @override
  String get bootstrapOperationName => _draftsPubSubBootstrapOperationName;

  @override
  String get refreshOperationName => _draftsPubSubRefreshOperationName;

  @override
  XmppOperationKind get operationKind => XmppOperationKind.pubSubDrafts;

  @override
  bool get allowReadableNodeFallback => false;

  @override
  List<mox.AccessModel> get candidateAccessModels => const [
    mox.AccessModel.whitelist,
  ];

  @override
  bool get treatMissingNodeAsEmptySnapshot => true;

  Future<DraftReplicaPublishStatus> publishDraftReplica(
    DraftReplicaSyncPayload payload, {
    bool emitOperationEvents = true,
  }) async {
    if (!payload.isValid) {
      return DraftReplicaPublishStatus.serverRejected;
    }
    final result = await publishItemWithStatus(
      payload,
      emitOperationEvents: emitOperationEvents,
    );
    if (result.isSuccess) {
      return DraftReplicaPublishStatus.published;
    }
    return switch (result.error) {
      mox.PayloadTooBigError() => DraftReplicaPublishStatus.payloadTooLarge,
      mox.InvalidPayloadError() ||
      mox.ItemForbiddenError() ||
      mox.PreconditionsNotMetError() ||
      mox.PersistentItemsUnsupportedError() ||
      mox.UnsupportedAccessModelError() ||
      mox.MaxPublishAttemptsExceededError() =>
        DraftReplicaPublishStatus.serverRejected,
      _ => DraftReplicaPublishStatus.retryable,
    };
  }

  Future<bool> retractDraft(String itemId) async =>
      !_unreadableEncryptedItems.containsKey(itemId) &&
      !_pendingNotificationReads.containsKey(itemId) &&
      await retractItem(itemId);

  @override
  bool Function() beginNotificationRead(String itemId) {
    _changedDuringSnapshot?.add(itemId);
    final token = Object();
    _pendingNotificationReads[itemId] = token;
    if (_unreadableEncryptedItems.containsKey(itemId)) {
      _unreadableEncryptedItems[itemId] = token;
    }
    return () => identical(_pendingNotificationReads[itemId], token);
  }

  @override
  Future<DraftSyncItem?> parsePayload(mox.XMLNode payload, {String? itemId}) {
    if (itemId != null) {
      _changedDuringSnapshot?.add(itemId);
      _pendingNotificationReads.remove(itemId);
    }
    return _parsePayload(payload, itemId: itemId);
  }

  Future<DraftSyncItem?> _parsePayload(
    mox.XMLNode payload, {
    required String? itemId,
    bool Function()? stillCurrent,
  }) async {
    if (itemId == null ||
        itemId.isEmpty ||
        !isWithinUtf8ByteLimit(itemId, maxBytes: draftSyncMaxIdBytes)) {
      return null;
    }
    final isEncrypted =
        payload.tag == 'encrypted-draft' && payload.xmlns == encryptedNamespace;
    late final Object encryptedRead;
    if (isEncrypted) {
      encryptedRead = Object();
      _unreadableEncryptedItems[itemId] = encryptedRead;
    }
    if (utf8.encode(payload.toXml()).length > _maxSnapshotBytes) return null;
    if (payload.tag == _draftTag && payload.xmlns == draftsPubSubNode) {
      if (payload.attributes[_draftSyncIdAttr] != itemId) return null;
      final draft = DraftSyncPayload.fromXml(payload, itemId: itemId);
      if (draft != null) _unreadableEncryptedItems.remove(itemId);
      return draft;
    }
    if (payload.tag == DraftReplicaSyncPayload.tag) {
      final replica = DraftReplicaSyncPayload.fromXml(payload, itemId: itemId);
      if (replica == null || replica.containsAttachmentSecrets) return null;
      _unreadableEncryptedItems.remove(itemId);
      return replica;
    }
    if (!isEncrypted || payload.children.length != 2) return null;
    try {
      final keys = payload.findTags(
        'encrypted',
        xmlns: LegacyOmemoCodec.namespace,
      );
      final data = payload.findTags('data');
      if (keys.length != 1 ||
          data.length != 1 ||
          data.single.attributes['iv'] is! String) {
        return null;
      }
      final snapshot = LegacyOmemoSnapshot(
        keyEnvelope: const LegacyOmemoCodec().decode(keys.single),
        iv: base64Decode(data.single.attributes['iv'] as String),
        payload: base64Decode(data.single.text ?? ''),
      );
      final plaintext = await _decryptSnapshot(
        '$encryptedNamespace/$itemId',
        snapshot,
      );
      if (stillCurrent?.call() == false ||
          !identical(_unreadableEncryptedItems[itemId], encryptedRead) ||
          utf8.encode(plaintext).length > _maxSnapshotBytes) {
        return null;
      }
      final node = _decodeSnapshotNode(jsonDecode(plaintext));
      if (node == null) return null;
      final decoded = node.tag == DraftReplicaSyncPayload.tag
          ? DraftReplicaSyncPayload.fromXml(
              node,
              itemId: itemId,
              fromEncryptedSnapshot: true,
            )
          : DraftSyncItem.fromXml(node, itemId: itemId);
      if (decoded == null || decoded.itemId != itemId) return null;
      _unreadableEncryptedItems.remove(itemId);
      return decoded;
    } on LegacyOmemoException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  String itemIdOf(DraftSyncItem payload) => payload.itemId;

  @override
  mox.XMLNode payloadToXml(DraftSyncItem payload) {
    if (payload is! DraftReplicaSyncPayload ||
        !payload.isValid ||
        payload.isSendCheckpoint ||
        payload.containsAttachmentSecrets) {
      throw mox.InvalidPayloadError();
    }
    final node = payload.toXml();
    if (utf8.encode(node.toXml()).length > _maxSnapshotBytes) {
      throw mox.PayloadTooBigError();
    }
    return node;
  }

  bool _canWriteItem(String itemId) =>
      !_unreadableEncryptedItems.containsKey(itemId) &&
      !_pendingNotificationReads.containsKey(itemId);

  Future<PrivatePepNodeStatus> draftPrivacyStatus(String itemId) async {
    final pubsub = getAttributes().getManagerById<PubSubManager>(
      mox.pubsubManager,
    );
    if (pubsub == null || !_canWriteItem(itemId)) {
      return PrivatePepNodeStatus.retryable;
    }
    final host = getAttributes().getConnectionSettings().jid.toBare();
    final status = await pubsub.privatePepNodeStatus(host, nodeId);
    if (host != getAttributes().getConnectionSettings().jid.toBare() ||
        !_canWriteItem(itemId)) {
      return PrivatePepNodeStatus.retryable;
    }
    return status;
  }

  @override
  Future<({bool isSuccess, mox.PubSubError? error})> publishItemWithStatus(
    DraftSyncItem payload, {
    bool emitOperationEvents = true,
  }) async {
    if (_unreadableEncryptedItems.containsKey(payload.itemId)) {
      return (isSuccess: false, error: null);
    }
    try {
      final xml = payloadToXml(payload);
      final pubsub = getAttributes().getManagerById<PubSubManager>(
        mox.pubsubManager,
      );
      final host = getAttributes().getConnectionSettings().jid.toBare();
      final privacy = await draftPrivacyStatus(payload.itemId);
      if (privacy == PrivatePepNodeStatus.rejected) {
        return (isSuccess: false, error: mox.UnsupportedAccessModelError());
      }
      if (privacy != PrivatePepNodeStatus.ready ||
          pubsub == null ||
          payload is! DraftReplicaSyncPayload) {
        return (isSuccess: false, error: null);
      }
      bool current() {
        final latest = cache[payload.itemId];
        return host == getAttributes().getConnectionSettings().jid.toBare() &&
            _canWriteItem(payload.itemId) &&
            (latest is! DraftReplicaSyncPayload ||
                latest.counter <= payload.counter);
      }

      if (!current()) return (isSuccess: false, error: null);
      final result = await pubsub.publishPrivateItem(
        host,
        nodeId,
        payload.itemId,
        xml,
        maxItems: maxItemsValue,
        stillCurrent: current,
        reconcile: (previous) {
          final replica = DraftReplicaSyncPayload.fromXml(
            previous,
            itemId: payload.itemId,
          );
          if (replica == null ||
              replica.syncId != payload.syncId ||
              replica.actorId != payload.actorId) {
            return PrivateItemDisposition.conflict;
          }
          if (replica.counter < payload.counter) {
            return PrivateItemDisposition.replace;
          }
          return replica.counter == payload.counter &&
                  replica.toXml().toXml() == xml.toXml()
              ? PrivateItemDisposition.alreadyPublished
              : PrivateItemDisposition.conflict;
        },
      );
      if (result != null || !current()) {
        return (isSuccess: false, error: result);
      }
      cache[payload.itemId] = payload;
      emitUpdatePayload(payload);
      return (isSuccess: true, error: null);
    } on mox.InvalidPayloadError catch (error) {
      return (isSuccess: false, error: error);
    } on mox.PayloadTooBigError catch (error) {
      return (isSuccess: false, error: error);
    }
  }

  static mox.XMLNode? _decodeSnapshotNode(Object? value, [int depth = 0]) {
    if (depth > 8 || value is! Map<String, dynamic>) return null;
    final tag = value['tag'];
    final attributes = value['attributes'];
    final text = value['text'];
    final children = value['children'];
    if (tag is! String ||
        attributes is! Map<String, dynamic> ||
        attributes.values.any((value) => value is! String) ||
        (text != null && text is! String) ||
        children is! List) {
      return null;
    }
    final decodedChildren = <mox.XMLNode>[];
    for (final child in children) {
      final decoded = _decodeSnapshotNode(child, depth + 1);
      if (decoded == null) return null;
      decodedChildren.add(decoded);
    }
    return mox.XMLNode(
      tag: tag,
      attributes: attributes,
      text: text as String?,
      children: decodedChildren,
    );
  }

  @override
  void emitUpdatePayload(DraftSyncItem payload) {
    getAttributes().sendEvent(DraftSyncUpdatedEvent(payload));
  }

  @override
  DraftSyncItem? mergeIncomingNotification(
    DraftSyncItem incoming, {
    DraftSyncItem? cached,
  }) {
    if (cached == null) {
      return incoming;
    }
    final preferred = _preferredItem(incoming, cached);
    return identical(preferred, cached) ? null : preferred;
  }

  @override
  DraftSyncItem mergeRefreshedItem(
    DraftSyncItem incoming, {
    DraftSyncItem? cached,
  }) => cached == null ? incoming : _preferredItem(incoming, cached);

  DraftSyncItem _preferredItem(DraftSyncItem first, DraftSyncItem second) {
    if (first case final DraftReplicaSyncPayload firstReplica) {
      if (second case final DraftReplicaSyncPayload secondReplica) {
        if (firstReplica.counter != secondReplica.counter) {
          return firstReplica.counter > secondReplica.counter ? first : second;
        }
        return second;
      }
      return first;
    }
    if (second is DraftReplicaSyncPayload) {
      return second;
    }
    final comparison = _compareLegacyDraftItems(first, second);
    if (comparison > 0) {
      return first;
    }
    if (comparison < 0) {
      return second;
    }
    return first;
  }

  int _compareLegacyDraftItems(DraftSyncItem first, DraftSyncItem second) {
    final firstUtc = first.updatedAt.toUtc();
    final secondUtc = second.updatedAt.toUtc();
    final firstUpdatedAt = DateTime.utc(
      firstUtc.year,
      firstUtc.month,
      firstUtc.day,
      firstUtc.hour,
      firstUtc.minute,
      firstUtc.second,
    );
    final secondUpdatedAt = DateTime.utc(
      secondUtc.year,
      secondUtc.month,
      secondUtc.day,
      secondUtc.hour,
      secondUtc.minute,
      secondUtc.second,
    );
    final timestampComparison = firstUpdatedAt.compareTo(secondUpdatedAt);
    if (timestampComparison != 0) {
      return timestampComparison;
    }
    return first.sourceId.trim().compareTo(second.sourceId.trim());
  }

  Timer? _trailingRefresh;

  @override
  void onRefreshDeferred() {
    final host = getAttributes().getConnectionSettings().jid.toBare();
    _trailingRefresh ??= Timer(rateLimiter.limit.refreshCooldown, () {
      _trailingRefresh = null;
      if (_pendingNotificationReads.isNotEmpty &&
          host == getAttributes().getConnectionSettings().jid.toBare()) {
        fireAndForget(refreshFromServer, operationName: refreshOperationName);
      }
    });
  }

  @override
  Future<void> close() async {
    onNodeCleared();
    await super.close();
  }

  @override
  void onNodeCleared() {
    _trailingRefresh?.cancel();
    _trailingRefresh = null;
    _changedDuringSnapshot = null;
    _pendingNotificationReads.clear();
    _unreadableEncryptedItems.clear();
  }

  @override
  void emitRetractionId(String itemId) {
    emitRetraction(itemId);
  }

  @override
  void emitRetraction(String itemId, {DraftSyncItem? previous}) {
    _changedDuringSnapshot?.add(itemId);
    _pendingNotificationReads.remove(itemId);
    _unreadableEncryptedItems.remove(itemId);
    getAttributes().sendEvent(
      DraftSyncRetractedEvent(itemId, previous: previous),
    );
  }
}
