// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

@DriftAccessor(tables: [FileMetadata])
class FileMetadataAccessor
    extends BaseAccessor<FileMetadataData, $FileMetadataTable>
    with _$FileMetadataAccessorMixin {
  FileMetadataAccessor(super.attachedDatabase);

  @override
  $FileMetadataTable get table => fileMetadata;

  @override
  Future<FileMetadataData?> selectOne(Object value) async {
    final row = await (select(
      table,
    )..where((table) => table.id.equals(value as String))).getSingleOrNull();
    return row == null
        ? null
        : await attachedDatabase._resolveFileMetadata(row);
  }

  Future<List<FileMetadataData>> _resolveRows(List<FileMetadataData> rows) =>
      Future.wait(rows.map(attachedDatabase._resolveFileMetadata));

  @override
  Future<List<FileMetadataData>> selectAll() async =>
      _resolveRows(await select(table).get());

  @override
  Stream<List<FileMetadataData>> watchAll() =>
      select(table).watch().asyncMap(_resolveRows);

  Future<List<FileMetadataData>> selectForIds(List<String> ids) async {
    final normalizedIds = _normalizedUniqueIds(ids);
    if (normalizedIds.isEmpty) return const [];
    const maxInClauseItems = 900;
    if (normalizedIds.length <= maxInClauseItems) {
      return _resolveRows(
        await (select(
          table,
        )..where((table) => table.id.isIn(normalizedIds))).get(),
      );
    }
    return _selectForIdsChunked(
      ids: normalizedIds,
      chunkSize: maxInClauseItems,
    );
  }

  Stream<List<FileMetadataData>> watchForIds(List<String> ids) {
    final normalizedIds = _normalizedUniqueIds(ids);
    if (normalizedIds.isEmpty) {
      return Stream.value(const <FileMetadataData>[]);
    }
    const maxInClauseItems = 900;
    if (normalizedIds.length <= maxInClauseItems) {
      return (select(table)..where((table) => table.id.isIn(normalizedIds)))
          .watch()
          .asyncMap(_resolveRows);
    }
    final trackedIds = normalizedIds.toSet();
    return select(table).watch().asyncMap(
      (rows) => _resolveRows(
        rows
            .where((row) => trackedIds.contains(row.id))
            .toList(growable: false),
      ),
    );
  }

  Stream<FileMetadataData?> watchOne(String id) =>
      (select(
        table,
      )..where((table) => table.id.equals(id))).watchSingleOrNull().asyncMap(
        (row) async => row == null
            ? null
            : await attachedDatabase._resolveFileMetadata(row),
      );

  Future<FileMetadataData?> selectOneByPlaintextHashes(
    Map<HashFunction, String> hashes,
  ) async {
    final row =
        await (select(table)
              ..where((table) => table.plainTextHashes.equalsValue(hashes)))
            .getSingleOrNull();
    return row == null
        ? null
        : await attachedDatabase._resolveFileMetadata(row);
  }

  @override
  Future<void> deleteOne(String id) =>
      (delete(table)..where((item) => item.id.equals(id))).go();

  List<String> _normalizedUniqueIds(List<String> ids) {
    if (ids.isEmpty) {
      return const <String>[];
    }
    final seen = <String>{};
    final normalized = <String>[];
    for (final rawId in ids) {
      final id = rawId.trim();
      if (id.isEmpty || !seen.add(id)) {
        continue;
      }
      normalized.add(id);
    }
    return normalized;
  }

  Future<List<FileMetadataData>> _selectForIdsChunked({
    required List<String> ids,
    required int chunkSize,
  }) async {
    final byId = <String, FileMetadataData>{};
    var start = 0;
    while (start < ids.length) {
      final end = start + chunkSize < ids.length
          ? start + chunkSize
          : ids.length;
      final chunk = ids.sublist(start, end);
      final rows = await (select(
        table,
      )..where((table) => table.id.isIn(chunk))).get();
      for (final metadata in await _resolveRows(rows)) {
        byId[metadata.id] = metadata;
      }
      start = end;
    }
    final ordered = <FileMetadataData>[];
    for (final id in ids) {
      final metadata = byId[id];
      if (metadata != null) {
        ordered.add(metadata);
      }
    }
    return ordered;
  }
}

@DriftAccessor(tables: [Roster])
class RosterAccessor extends BaseAccessor<RosterItem, $RosterTable>
    with _$RosterAccessorMixin {
  RosterAccessor(super.attachedDatabase);

  @override
  $RosterTable get table => roster;

  @override
  Future<RosterItem?> selectOne(String value) =>
      (select(table)..where(
            (row) => row.addressKey.equals(RosterItem.addressKeyFor(value)),
          ))
          .getSingleOrNull();

  @override
  Future<void> deleteOne(String value) async {
    final removed =
        await (delete(table)..where(
              (row) => row.addressKey.equals(RosterItem.addressKeyFor(value)),
            ))
            .goAndReturn();
    if (removed.any((item) => item.isRoom)) {
      attachedDatabase.markTablesUpdated({attachedDatabase.recipientAddresses});
    }
  }
}

@DriftAccessor(tables: [Invites])
class InvitesAccessor extends BaseAccessor<Invite, $InvitesTable>
    with _$InvitesAccessorMixin {
  InvitesAccessor(super.attachedDatabase);

  @override
  $InvitesTable get table => invites;

  @override
  Future<Invite?> selectOne((String, String) value) =>
      (select(table)..where((row) => _matches(row, value))).getSingleOrNull();

  @override
  Future<void> deleteOne((String, String) value) =>
      (delete(table)..where((row) => _matches(row, value))).go();

  Expression<bool> _matches($InvitesTable row, (String, String) value) =>
      row.accountJid.equals(value.$1) & row.jid.equals(value.$2);
}

@DriftAccessor(tables: [Contacts])
class ContactsAccessor extends BaseAccessor<Contact, $ContactsTable>
    with _$ContactsAccessorMixin {
  ContactsAccessor(super.attachedDatabase);

  @override
  $ContactsTable get table => contacts;

  @override
  Future<Contact?> selectOne(String value) => (select(
    table,
  )..where((table) => table.nativeID.equals(value))).getSingleOrNull();

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((item) => item.nativeID.equals(value))).go();
}

@DriftAccessor(tables: [Blocklist])
class BlocklistAccessor extends BaseAccessor<BlocklistData, $BlocklistTable>
    with _$BlocklistAccessorMixin {
  BlocklistAccessor(super.attachedDatabase);

  @override
  $BlocklistTable get table => blocklist;

  @override
  Future<BlocklistData?> selectOne(String value) => (select(
    table,
  )..where((table) => table.jid.equals(value))).getSingleOrNull();

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((item) => item.jid.equals(value))).go();

  Future<void> deleteAll() => delete(blocklist).go();
}

extension AttachmentGalleryQueries on XmppDrift {
  Stream<List<AttachmentGalleryItem>> watchAttachmentGallery({
    String? chatId,
    bool includeChat = true,
  }) {
    final trimmedJid = chatId?.trim();
    final messagesTable = messages;
    final messageAttachmentsTable = messageAttachments;
    final fileMetadataTable = fileMetadata;
    final chatsTable = chats;
    final joins = <Join<HasResultSet, Object?>>[
      leftOuterJoin(
        messageAttachmentsTable,
        messageAttachmentsTable.chatId.equalsExp(messagesTable.chatId) &
            messageAttachmentsTable.messageId.equalsExp(messagesTable.stanzaID),
      ),
      innerJoin(
        fileMetadataTable,
        fileMetadataTable.id.equalsExp(messageAttachmentsTable.fileMetadataId) |
            (messageAttachmentsTable.id.isNull() &
                fileMetadataTable.id.equalsExp(messagesTable.fileMetadataID)),
      ),
    ];
    if (includeChat) {
      joins.add(
        leftOuterJoin(
          chatsTable,
          chatsTable.chatId.equalsExp(messagesTable.chatId),
        ),
      );
      joins.add(_joinChatRoster(chatsTable));
    }
    final attachmentQuery = select(messagesTable).join(joins);
    attachmentQuery.where(messagesTable.retracted.equals(false));
    if (trimmedJid != null && trimmedJid.isNotEmpty) {
      attachmentQuery.where(messagesTable.chatId.equals(trimmedJid));
    }
    return attachmentQuery.watch().asyncMap((rows) async {
      final items = await Future.wait(
        rows.map(
          (row) async => AttachmentGalleryItem(
            message: row.readTable(messagesTable),
            metadata: await _resolveFileMetadata(
              row.readTable(fileMetadataTable),
            ).then((metadata) => metadata.withVerifiedLocalPath()),
            chat: includeChat ? _chatWithRoster(row, chatsTable) : null,
          ),
        ),
      );
      return List.unmodifiable(items);
    });
  }
}
