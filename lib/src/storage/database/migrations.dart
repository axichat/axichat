// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

extension _XmppDriftUnreleasedMigration on XmppDrift {
  Future<void> _migrateReleasedFileReferences() async {
    if (_fileScope == null) return;
    final converted = <String, String>{};
    for (final (table, column) in [
      ('file_metadata', 'path'),
      ('roster', 'avatar_path'),
      ('roster', 'contact_avatar_path'),
      ('chats', 'avatar_path'),
      ('chats', 'contact_avatar_path'),
      ('notifications', 'avatar_path'),
      ('notifications', 'media_path'),
    ]) {
      final rows = await customSelect(
        'SELECT rowid AS record_id, "$column" AS stored_reference '
        'FROM "$table" WHERE "$column" IS NOT NULL',
      ).get();
      for (final row in rows) {
        final value = row.read<String>('stored_reference');
        final String stored;
        if (converted.containsKey(value)) {
          stored = converted[value]!;
        } else {
          stored = (await _storedFileValue(value))!;
          converted[value] = stored;
        }
        if (stored == value) continue;
        await customStatement(
          'UPDATE "$table" SET "$column" = ? WHERE rowid = ?',
          [stored, row.read<int>('record_id')],
        );
      }
    }
  }

  Future<void> _migrateReleasedAttachmentOwners() async {
    final candidates = await customSelect('''
SELECT a.id AS attachment_id, m.stanza_i_d
FROM message_attachments a
JOIN messages m ON a.message_id = m.id
UNION
SELECT a.id AS attachment_id, m.stanza_i_d
FROM message_attachments a
JOIN messages m ON a.message_id = m.stanza_i_d
''').get();
    final owners = <int, Set<String>>{};
    for (final row in candidates) {
      owners
          .putIfAbsent(row.read<int>('attachment_id'), () => <String>{})
          .add(row.read<String>('stanza_i_d'));
    }
    if (owners.values.any((values) => values.length != 1)) {
      throw StateError(
        'Cannot migrate ambiguous message attachment ownership.',
      );
    }
    final groups = <(String, String), List<QueryRow>>{};
    for (final row in await customSelect(
      'SELECT * FROM message_attachments ORDER BY id',
    ).get()) {
      final candidates = owners[row.read<int>('id')];
      if (candidates == null) continue;
      groups
          .putIfAbsent((
            candidates.single,
            row.read<String>('file_metadata_id'),
          ), () => <QueryRow>[])
          .add(row);
    }
    for (final entry in groups.entries) {
      final rows = entry.value;
      final target = entry.key.$1;
      if (rows.length == 1 &&
          rows.single.read<String>('message_id') == target) {
        continue;
      }
      String? sharedValue(String column) {
        final values = rows
            .map((row) => row.readNullable<String>(column))
            .nonNulls
            .toSet();
        if (values.length > 1) {
          throw StateError(
            'Cannot migrate conflicting attachment $column values.',
          );
        }
        return values.singleOrNull;
      }

      final group = sharedValue('transport_group_id');
      final quote = sharedValue('group_quoted_reference');
      final canonical = rows
          .where((row) => row.read<String>('message_id') == target)
          .toList();
      final keeper = canonical.isEmpty ? rows.first : canonical.single;
      var order = keeper.read<int>('sort_order');
      for (final row in rows) {
        if (row.read<int>('sort_order') < order) {
          order = row.read<int>('sort_order');
        }
        if (row.read<int>('id') != keeper.read<int>('id')) {
          await customStatement(
            'DELETE FROM message_attachments WHERE id = ?',
            [row.read<int>('id')],
          );
        }
      }
      await customStatement(
        '''
UPDATE message_attachments
SET message_id = ?, sort_order = ?, transport_group_id = ?, group_quoted_reference = ?
WHERE id = ?
''',
        [target, order, group, quote, keeper.read<int>('id')],
      );
    }
  }

  Future<void> _backfillReleasedShareOriginators() async {
    final inconsistent = await customSelect('''
SELECT share_id FROM message_shares AS s
WHERE originator_dc_msg_id IS NOT NULL AND (
  originator_dc_msg_id <= 0 OR EXISTS (
    SELECT 1 FROM messages AS m
    WHERE m.delta_msg_id = s.originator_dc_msg_id
      AND m.delta_account_id NOT IN (0, 1)
  ) OR EXISTS (
    SELECT 1 FROM message_copies AS c
    WHERE c.dc_msg_id = s.originator_dc_msg_id
      AND c.dc_account_id NOT IN (0, 1)
  )
)
LIMIT 1
''').getSingleOrNull();
    if (inconsistent != null) {
      throw StateError('A released share has an inconsistent email identity.');
    }
    await customStatement(
      'UPDATE message_shares SET originator_dc_account_id = ? '
      'WHERE originator_dc_msg_id IS NOT NULL',
      [DeltaAccountDefaults.singleContextId],
    );
  }

  Future<void> _migrateReleasedMessageKeys(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    await customStatement('''
DELETE FROM message_attachments
WHERE NOT EXISTS (
  SELECT 1 FROM messages
  WHERE messages.stanza_i_d = message_attachments.message_id
)
''');
    for (final (table, chatColumn, messageColumn) in [
      (
        schema.messageAttachments,
        schema.messageAttachments.chatJid,
        'message_id',
      ),
      (schema.reactions, schema.reactions.chatJid, 'message_i_d'),
      (schema.reactionStates, schema.reactionStates.chatJid, 'message_i_d'),
    ]) {
      final tableName = table.actualTableName;
      final unowned = await customSelect('''
SELECT 1 FROM $tableName
WHERE NOT EXISTS (
  SELECT 1 FROM messages
  WHERE messages.stanza_i_d = $tableName.$messageColumn
)
LIMIT 1
''').getSingleOrNull();
      if (unowned != null) {
        throw StateError(
          'Cannot migrate $tableName without its owning message.',
        );
      }
      await m.alterTable(
        // ignore: experimental_member_use
        TableMigration(
          table,
          newColumns: [chatColumn],
          columnTransformer: {
            chatColumn: CustomExpression<String>(
              '(SELECT chat_jid FROM messages '
              'WHERE messages.stanza_i_d = $tableName.$messageColumn)',
            ),
          },
        ),
      );
    }
    // ignore: experimental_member_use
    await m.alterTable(TableMigration(schema.mdsDisplayedCursors));
    for (final trigger in ['messages_ai', 'messages_ad', 'messages_au']) {
      await customStatement('DROP TRIGGER IF EXISTS $trigger');
    }
    await m.alterTable(
      // ignore: experimental_member_use
      TableMigration(
        schema.messages,
        columnTransformer: {
          schema.messages.deltaAccountId: const CustomExpression<int>(
            'CASE WHEN delta_account_id = 0 AND delta_chat_id IS NULL '
            'AND delta_msg_id IS NULL THEN NULL ELSE delta_account_id END',
          ),
        },
      ),
    );
    await m.createIndex(schema.idxMessagesStanzaId);
  }

  Future<void> _adoptLocalStateTables(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    if (await _tableExists('local_prompt_states')) {
      await _validateAdoptedTable(
        tableName: 'local_prompt_states',
        expectedColumns: const [
          (
            name: 'account_jid',
            type: 'TEXT',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 1,
          ),
          (
            name: 'prompt_id',
            type: 'TEXT',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 2,
          ),
          (
            name: 'status',
            type: 'TEXT',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
          (
            name: 'updated_at',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
        ],
      );
    } else {
      await m.createTable(schema.localPromptStates);
    }

    if (await _tableExists('email_history_import_journal')) {
      await _validateAdoptedTable(
        tableName: 'email_history_import_journal',
        expectedColumns: const [
          (
            name: 'account_jid',
            type: 'TEXT',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 1,
          ),
          (
            name: 'delta_account_id',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 2,
          ),
          (
            name: 'status',
            type: 'TEXT',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
          (
            name: 'watermark_delta_msg_id',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
          (
            name: 'target_delta_msg_id',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
          (
            name: 'last_projected_delta_msg_id',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
          (
            name: 'fetch_completed',
            type: 'INTEGER',
            notNull: true,
            defaultValue: '0',
            primaryKeyOrder: 0,
          ),
          (
            name: 'updated_at',
            type: 'INTEGER',
            notNull: true,
            defaultValue: null,
            primaryKeyOrder: 0,
          ),
        ],
      );
    } else {
      await m.createTable(schema.emailHistoryImportJournal);
    }
  }

  Future<void> _addDraftConflictProjection(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    if (!await _tableHasColumn(
      drafts.actualTableName,
      'draft_conflict_search_text',
    )) {
      await m.addColumn(schema.drafts, schema.drafts.draftConflictSearchText);
    }
    if (!await _tableHasColumn(
      drafts.actualTableName,
      'draft_conflict_has_attachments',
    )) {
      await m.addColumn(
        schema.drafts,
        schema.drafts.draftConflictHasAttachments,
      );
    }
    final detachedChats = await (select(
      chats,
    )..where((row) => row.archiveSourceChatId.isNotNull())).get();
    final knownArchiveJids = <String>{};
    for (final chat in detachedChats) {
      final sourceJid = chat.archiveSourceChatId?.trim();
      if (sourceJid == null ||
          sourceJid.isEmpty ||
          sourceJid == chat.chatId ||
          isInternalArchiveStorageJid(sourceJid)) {
        continue;
      }
      knownArchiveJids.add(chat.chatId.trim().toLowerCase());
      await _moveDraftReferences(fromJid: chat.chatId, toJid: sourceJid);
    }
    await _removeInternalArchiveRecipientAddresses(knownArchiveJids);
  }

  Future<void> _addDraftReplicaStorage(Migrator m) async {
    final schema = migrations.Schema77(database: this);
    await m.addColumn(schema.drafts, schema.drafts.draftCausalContext);
    await m.addColumn(schema.drafts, schema.drafts.draftHeadItemIds);
    await m.createTable(schema.draftReplicaValues);
    await m.createTable(schema.draftReplicaAttachmentRefs);
    await m.createIndex(schema.idxDraftReplicaValuesDraftActor);

    final draftsBySyncId = <String, List<Draft>>{};
    for (final draft in await select(drafts).get()) {
      final syncId = _legacyDraftSyncId(draft);
      draftsBySyncId.putIfAbsent(syncId, () => <Draft>[]).add(draft);
    }
    for (final entry in draftsBySyncId.entries) {
      final versions = entry.value
        ..sort((a, b) {
          final comparison = a.syncMetadata.compareTo(b.syncMetadata);
          return comparison == 0 ? a.id.compareTo(b.id) : comparison;
        });
      for (final draft in versions) {
        await _migrateLegacyDraft(draft, syncId: entry.key);
      }
      await _projectDraftReplicaValues(
        syncId: entry.key,
        existingOverride: versions.last,
      );
      for (final draft in versions.take(versions.length - 1)) {
        await (delete(
          draftAttachmentRefs,
        )..where((row) => row.draftId.equals(draft.id))).go();
        await draftsAccessor.deleteOne(draft.id);
      }
    }
  }

  Future<void> _migrateChatReferenceColumns(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    const legacyChatId = CustomExpression<String>('chat_jid');
    final indexes = <Index>[
      schema.idxMessageCollectionMembershipsCollectionAdded,
      schema.idxMessageCollectionMembershipsChatAdded,
      schema.idxMessageCollectionMembershipsDelta,
      schema.idxPinnedMessagesChatPinned,
      schema.idxMessagePinsChatReference,
      schema.idxMessagePinsChatActivePinned,
    ];
    for (final index in indexes) {
      await m.drop(index);
    }
    await m.alterTable(
      // ignore: experimental_member_use
      TableMigration(
        schema.messageCollectionMemberships,
        columnTransformer: {
          schema.messageCollectionMemberships.chatId: legacyChatId,
        },
      ),
    );
    await m.alterTable(
      // ignore: experimental_member_use
      TableMigration(
        schema.pinnedMessages,
        columnTransformer: {schema.pinnedMessages.chatId: legacyChatId},
      ),
    );
    await m.alterTable(
      // ignore: experimental_member_use
      TableMigration(
        schema.messagePins,
        columnTransformer: {schema.messagePins.chatId: legacyChatId},
      ),
    );
    for (final index in indexes) {
      await m.createIndex(index);
    }
  }

  String _legacyDraftSyncId(Draft draft) {
    final syncId = draft.syncMetadata.normalizedId;
    if (syncId.isNotEmpty) {
      return syncId;
    }
    return const Uuid().v5(
      Namespace.url.value,
      jsonEncode(<String, Object>{
        'migration': 'axichat-schema-76-draft',
        'account': principalAccountJid,
        'row': draft.id,
      }),
    );
  }

  Future<List<FileMetadataData>> _legacyDraftMetadata(
    List<String> metadataIds,
  ) async {
    final stored = await getFileMetadataForIds(metadataIds);
    final byId = <String, FileMetadataData>{
      for (final metadata in stored) metadata.id: metadata,
    };
    final ordered = <FileMetadataData>[];
    for (final metadataId in metadataIds) {
      final metadata = byId[metadataId];
      if (metadata == null) {
        throw StateError('Draft attachment metadata is unavailable.');
      }
      ordered.add(metadata);
    }
    return ordered;
  }

  Future<List<QueryRow>> _takeReleasedChatSettings() async {
    final legacySettingColumns = <String>[
      'notification_preview_setting',
      'notification_behavior',
      'marker_responsive',
      'share_signature_enabled',
      'attachment_auto_download',
      'email_remote_images_enabled',
      'typing_indicators_enabled',
      'email_read_receipts_enabled',
      'email_send_confirmation_enabled',
      'email_composer_watermark_enabled',
      'chat_settings_confirmed_json',
    ];
    final legacySettingSelections = <String>[];
    for (final columnName in legacySettingColumns) {
      legacySettingSelections.add(
        await _tableHasColumn(chats.actualTableName, columnName)
            ? columnName
            : 'NULL AS $columnName',
      );
    }
    final legacyChats = await customSelect('''
SELECT jid,
       contact_jid,
       type,
       muted,
       archive_source_jid,
       transport,
       account_jid,
       peer_jid,
       email_address,
       email_from_address,
       ${legacySettingSelections.join(',\n       ')}
FROM chats
ORDER BY chat_settings_updated_at DESC,
         chat_settings_source_id DESC,
         (archive_source_jid IS NULL) DESC,
         jid
''').get();
    for (final columnName in const <String>[
      'notification_preview_setting',
      'notification_behavior',
      'marker_responsive',
      'share_signature_enabled',
      'attachment_auto_download',
      'email_remote_images_enabled',
      'typing_indicators_enabled',
      'email_read_receipts_enabled',
      'email_send_confirmation_enabled',
      'email_composer_watermark_enabled',
      'chat_settings_updated_at',
      'chat_settings_source_id',
      'chat_settings_confirmed_json',
      'chat_settings_confirmed_updated_at',
      'chat_settings_confirmed_source_id',
    ]) {
      await _dropColumnIfExists(chats.actualTableName, columnName);
    }
    return legacyChats;
  }

  Future<void> _importReleasedChatSettings(
    List<QueryRow> legacyChats,
    Map<String, String> mergedChatIds,
  ) async {
    bool? legacyBool(Object? value) => switch (value) {
      true || 1 => true,
      false || 0 => false,
      _ => null,
    };
    int? legacyInt(Object? value) => switch (value) {
      final int value => value,
      _ => null,
    };
    String? legacyEnumName<T extends Enum>(Object? value, List<T> values) {
      final index = legacyInt(value);
      if (index == null || index < 0 || index >= values.length) {
        return null;
      }
      return values[index].name;
    }

    String? releasedNotificationBehavior(QueryRow row) =>
        legacyEnumName(
          row.data['notification_behavior'],
          ChatNotificationBehavior.values,
        ) ??
        (legacyBool(row.data['muted']) == true
            ? ChatNotificationBehavior.muted.name
            : null);

    final aliasBehaviors = <String, String>{};
    if (mergedChatIds.isNotEmpty) {
      for (final row in legacyChats) {
        if (row.read<int>('transport') != MessageTransport.xmpp.index ||
            row.read<int>('type') == ChatType.note.index) {
          continue;
        }
        final peer = _releasedXmppPeer(row);
        if (!mergedChatIds.containsKey(peer)) continue;
        final behavior = releasedNotificationBehavior(row);
        if (behavior != null &&
            aliasBehaviors[peer] != ChatNotificationBehavior.muted.name) {
          aliasBehaviors[peer] = behavior;
        }
      }
    }
    final legacyStatesByItemId = <String, ChatSettingsSyncState>{};
    for (final row in legacyChats) {
      final chatId = row.data['jid']?.toString();
      if (chatId == null || chatId.trim().isEmpty) {
        continue;
      }

      final transportId = legacyInt(row.data['transport']);
      if (transportId == null ||
          transportId < 0 ||
          transportId >= MessageTransport.values.length) {
        continue;
      }
      final transport = MessageTransport.values[transportId];
      final accountJid = transport.addressKey(
        row.data['account_jid']?.toString(),
      );
      final peerJid = transport.addressKey(row.data['peer_jid']?.toString());
      ChatSettingsSyncIdentity? identity;
      if (row.read<int>('transport') == MessageTransport.xmpp.index &&
          row.read<int>('type') != ChatType.note.index &&
          accountJid == null &&
          peerJid == null) {
        identity = ChatSettingsSyncIdentity(
          accountJid: null,
          addressKey: _releasedXmppPeer(row),
        );
      } else if (accountJid != null && peerJid != null) {
        identity = ChatSettingsSyncIdentity(
          accountJid:
              sameNormalizedAddressValue(accountJid, principalAccountJid)
              ? null
              : accountJid,
          addressKey: peerJid,
        );
      } else if (accountJid != null || peerJid != null) {
        continue;
      } else {
        if (!transport.isEmail) continue;
        final emailAddress = transport.addressKey(
          row.data['email_address']?.toString(),
        );
        final emailAccount = transport.addressKey(
          row.data['email_from_address']?.toString(),
        );
        if (emailAddress == null || emailAccount == null) {
          continue;
        }
        identity = ChatSettingsSyncIdentity(
          accountJid:
              sameNormalizedAddressValue(emailAccount, principalAccountJid)
              ? null
              : emailAccount,
          addressKey: emailAddress,
        );
      }

      if (legacyStatesByItemId.containsKey(identity.itemId)) continue;
      final mergedChatId = identity.accountJid == null
          ? mergedChatIds[identity.addressKey]
          : null;
      final notificationBehavior = mergedChatId == null
          ? releasedNotificationBehavior(row)
          : aliasBehaviors[identity.addressKey];
      final current = <String, dynamic>{
        ChatSettingId.readReceipts.syncKey: legacyBool(
          row.data['marker_responsive'],
        ),
        ChatSettingId.typingIndicators.syncKey: legacyBool(
          row.data['typing_indicators_enabled'],
        ),
        ChatSettingId.emailImageAutoload.syncKey: legacyBool(
          row.data['email_remote_images_enabled'],
        ),
        ChatSettingId.emailReadReceipts.syncKey: legacyBool(
          row.data['email_read_receipts_enabled'],
        ),
        ChatSettingId.emailSendConfirmation.syncKey: legacyBool(
          row.data['email_send_confirmation_enabled'],
        ),
        ChatSettingId.emailComposerWatermark.syncKey: legacyBool(
          row.data['email_composer_watermark_enabled'],
        ),
        ChatSettingId.shareSignature.syncKey: legacyBool(
          row.data['share_signature_enabled'],
        ),
        ChatSettingId.attachmentAutoDownload.syncKey: legacyEnumName(
          row.data['attachment_auto_download'],
          AttachmentAutoDownload.values,
        ),
        ChatSettingId.notificationPreview.syncKey: legacyEnumName(
          row.data['notification_preview_setting'],
          NotificationPreviewSetting.values,
        ),
        ChatSettingId.notificationBehavior.syncKey: notificationBehavior,
      };
      Map<String, dynamic>? confirmed;
      final legacyConfirmedJson = row.data['chat_settings_confirmed_json']
          ?.toString()
          .trim();
      if (legacyConfirmedJson != null && legacyConfirmedJson.isNotEmpty) {
        try {
          confirmed = decodeSettingsSyncJson(legacyConfirmedJson);
        } on FormatException {
          confirmed = null;
        }
      }
      final pendingPatch = confirmed == null
          ? <String, dynamic>{
              for (final entry in current.entries)
                if (entry.value != null) entry.key: entry.value,
            }
          : SettingsSyncState.pendingPatchFromLegacy(
              current: current,
              confirmed: confirmed,
            );
      final imported = ChatSettingsSyncState(
        itemId: identity.itemId,
        accountJid: identity.accountJid,
        addressKey: identity.addressKey,
        settings: SettingsSyncState(
          current: Map<String, dynamic>.unmodifiable(current),
          pendingPatch: Map<String, dynamic>.unmodifiable(pendingPatch),
        ),
      );
      legacyStatesByItemId[identity.itemId] = imported;
      if (mergedChatId != null) {
        await (update(
          chats,
        )..where((row) => row.chatId.equals(mergedChatId))).write(
          ChatsCompanion(
            muted: Value(
              notificationBehavior == ChatNotificationBehavior.muted.name,
            ),
          ),
        );
      }
    }
    if (legacyStatesByItemId.isNotEmpty) {
      final importer = _legacyChatSettingsImporter;
      if (importer == null) {
        throw StateError('Legacy chat settings importer is unavailable.');
      }
      await importer(legacyStatesByItemId.values.toList(growable: false));
    }
  }

  Future<void> _migrateLegacyDraft(
    Draft draft, {
    required String syncId,
  }) async {
    final document = DraftDocument.fromDraft(draft);
    final imported = DraftReplicaValue.fromLegacy(
      syncId: syncId,
      sourceId: draft.syncMetadata.normalizedSourceId,
      updatedAt: draft.draftUpdatedAt,
      document: document,
      principalAccountJid: principalAccountJid,
    );
    await _storeLegacyDraftReplicaValue(
      imported,
      attachmentMetadata: await _legacyDraftMetadata(
        document.attachmentMetadataIds,
      ),
    );
  }

  Future<void> _removeInternalArchiveRecipientAddresses(
    Set<String> knownArchiveJids,
  ) async {
    final detachedChats = await (select(
      chats,
    )..where((row) => row.archiveSourceChatId.isNotNull())).get();
    knownArchiveJids.addAll(
      detachedChats.map((chat) => chat.chatId.trim().toLowerCase()),
    );
    final archiveJids = knownArchiveJids
        .where((jid) => jid.isNotEmpty)
        .toList(growable: false);
    for (final batch in _chunked(archiveJids, batchSize: 900)) {
      await (delete(
        recipientAddresses,
      )..where((row) => row.address.isIn(batch))).go();
    }
  }

  Future<void> _validateAdoptedTable({
    required String tableName,
    required List<
      ({
        String name,
        String type,
        bool notNull,
        String? defaultValue,
        int primaryKeyOrder,
      })
    >
    expectedColumns,
  }) async {
    final rows = await customSelect('PRAGMA table_info("$tableName")').get();
    final actualColumns = rows
        .map(
          (row) => (
            name: row.read<String>('name'),
            type: row.read<String>('type').toUpperCase(),
            notNull: row.read<int>('notnull') != 0,
            defaultValue: row.data['dflt_value']?.toString(),
            primaryKeyOrder: row.read<int>('pk'),
          ),
        )
        .toList(growable: false);
    if (!listEquals(actualColumns, expectedColumns)) {
      throw StateError(
        'Cannot adopt unexpected $tableName schema. '
        'Expected $expectedColumns, found $actualColumns.',
      );
    }
  }
}

extension _XmppDriftLegacyMigrations on XmppDrift {
  Future<void> _migrateReleasedSchemaTo76(
    Migrator m, {
    required int from,
  }) async {
    final schema = releases.Schema76(database: this);
    final managedTables = schema.entities
        .whereType<TableInfo<Table, Object?>>()
        .toList(growable: false);
    final tableNames = managedTables
        .map((table) => table.actualTableName)
        .toSet();
    final objects = await customSelect(
      "SELECT type, name, tbl_name FROM sqlite_master "
      "WHERE type IN ('index', 'trigger') AND sql IS NOT NULL",
    ).get();
    for (final object in objects) {
      if (!tableNames.contains(object.read<String>('tbl_name'))) continue;
      final name = object.read<String>('name').replaceAll('"', '""');
      final kind = object.read<String>('type') == 'index' ? 'INDEX' : 'TRIGGER';
      await customStatement('DROP $kind "$name"');
    }

    if (from < 2) await _migrateSchemaOneOmemoRatchets(m);
    for (final table in managedTables) {
      if (!await _tableExists(table.actualTableName)) {
        await m.createTable(table);
        continue;
      }
      final info = await customSelect(
        'PRAGMA table_info("${table.actualTableName}")',
      ).get();
      final columns = info.map((row) => row.read<String>('name')).toSet();
      final transforms = <GeneratedColumn, Expression>{};
      final added = <GeneratedColumn>[];
      for (final column in table.$columns) {
        if (!columns.contains(column.name)) added.add(column);
        final expression = _releasedColumnTransform(
          table.actualTableName,
          column.name,
          columns,
          from: from,
        );
        if (expression != null) {
          transforms[column] = CustomExpression<Object>(expression);
        }
      }
      await m.alterTable(
        // ignore: experimental_member_use
        TableMigration(table, columnTransformer: transforms, newColumns: added),
      );
    }
    if (from < 18) {
      await customStatement('''
INSERT INTO message_attachments(message_id, file_metadata_id, sort_order)
SELECT stanza_i_d, file_metadata_i_d, 0 FROM messages
WHERE file_metadata_i_d IS NOT NULL AND trim(file_metadata_i_d) != ''
''');
    }
    if (from < 26) {
      await customStatement('''
INSERT INTO email_chat_accounts(chat_jid, delta_account_id, delta_chat_id)
SELECT jid, 0, delta_chat_id FROM chats WHERE delta_chat_id IS NOT NULL
''');
    }
    if (from < 57) await _migrateMessagePinsTable(m);
    if (from < 29) {
      await _backfillRecipientAddresses();
      await _backfillDraftAttachmentRefs();
    }
    if (from < 22) {
      await customStatement('''
UPDATE chats SET spam_updated_at = last_change_timestamp
WHERE spam = 1 AND spam_updated_at IS NULL
''');
      await customStatement(
        "UPDATE email_blocklist SET source_id = ? "
        "WHERE source_id IS NULL OR trim(source_id) = ''",
        [syncLegacySourceId],
      );
      await customStatement(
        "UPDATE email_spamlist SET source_id = ? "
        "WHERE source_id IS NULL OR trim(source_id) = ''",
        [syncLegacySourceId],
      );
    }
    if (from < 43) await _migrateContactPreferencesToPrivateContacts();
    await seedSystemMessageCollections();
  }

  String? _releasedColumnTransform(
    String table,
    String column,
    Set<String> source, {
    required int from,
  }) {
    if (table == 'chats' &&
        column == 'favorited' &&
        source.contains('favourited')) {
      return 'favourited';
    }
    if (table == 'blocklist' &&
        column == 'blocked_at' &&
        !source.contains(column)) {
      return 'CURRENT_TIMESTAMP';
    }
    if (table == 'chats' && column == 'transport' && !source.contains(column)) {
      final emailFields =
          ['delta_chat_id', 'email_address', 'email_from_address']
              .where(source.contains)
              .map((name) => '$name IS NOT NULL')
              .toList(growable: false);
      return emailFields.isEmpty
          ? '0'
          : 'CASE WHEN ${emailFields.join(' OR ')} THEN 1 ELSE 0 END';
    }
    if (table == 'drafts' &&
        column == 'attachment_metadata_ids' &&
        source.contains('file_metadata_i_d')) {
      return "CASE WHEN file_metadata_i_d IS NULL OR trim(file_metadata_i_d) = '' "
          "THEN '[]' ELSE json_array(file_metadata_i_d) END";
    }
    if (table == 'reactions' && column == 'message_i_d' && from < 4) {
      return '(SELECT stanza_i_d FROM messages WHERE messages.id = reactions.message_i_d)';
    }
    if (table == 'messages' && source.contains('quoting')) {
      final kind = source.contains('quoting_reference_kind')
          ? 'quoting_reference_kind'
          : '0';
      switch (column) {
        case 'reply_stanza_id':
          return "CASE WHEN $kind IS NULL OR $kind = 0 THEN NULLIF(trim(quoting), '') END";
        case 'reply_origin_id':
          return "CASE WHEN $kind = 1 THEN NULLIF(trim(quoting), '') END";
        case 'reply_muc_stanza_id':
          return "CASE WHEN $kind = 2 THEN NULLIF(trim(quoting), '') END";
      }
    }
    if (table == 'drafts' && source.contains('quoting_reference_kind')) {
      switch (column) {
        case 'quoting_stanza_id':
          return 'CASE WHEN quoting_reference_kind IS NULL OR quoting_reference_kind = 0 THEN quoting_stanza_id END';
        case 'quoting_origin_id':
          return 'CASE WHEN quoting_reference_kind = 1 THEN quoting_stanza_id END';
        case 'quoting_muc_stanza_id':
          return 'CASE WHEN quoting_reference_kind = 2 THEN quoting_stanza_id END';
      }
    }
    if (table == 'message_pins' && source.contains('message_reference_kind')) {
      switch (column) {
        case 'message_stanza_id':
          return 'CASE WHEN message_reference_kind = 0 THEN message_reference_id END';
        case 'message_origin_id':
          return 'CASE WHEN message_reference_kind = 1 THEN message_reference_id END';
        case 'message_muc_stanza_id':
          return 'CASE WHEN message_reference_kind = 2 THEN message_reference_id END';
      }
    }
    return null;
  }

  Future<void> _migrateReleasedData(int from) async {
    if (from < 59) await repairGeneratedEmailAttachmentCaptionBodies();
    if (from < 60) await migrateMessageIdentityToLadder();
    if (from < 63) await _repairOverpromotedEmailChatTransports();
    if (from < 64) await clearXmppErrorsFromEmailMessages();
    if (from < 65) await retireDerivedEmailOriginIds();
    if (from < 66) await _migrateEmailRfc822BodyStatusFromPseudoData();
    if (from < 69) await _resolveRebuiltMessageReplyFieldsFromLegacyQuoting();
    if (from < 72) {
      await _normalizeSingleContextDeltaRows(<String>{});
    }
  }

  Map<String, dynamic> _schemaOneJsonObject(String encoded) =>
      Map<String, dynamic>.from(jsonDecode(encoded) as Map);

  String _schemaOneBase64Bytes(Object? value) =>
      base64Encode(List<int>.from(value as List<dynamic>));

  Map<String, dynamic> _schemaOnePublicKey(String encoded) {
    final legacy = _schemaOneJsonObject(encoded);
    return <String, dynamic>{
      'type': legacy['type'] as String,
      'bytes': legacy['publicKey'] as String,
    };
  }

  Map<String, dynamic> _schemaOneKeyPair(String encoded) {
    final legacy = _schemaOneJsonObject(encoded);
    final type = legacy['type'] as String;
    return <String, dynamic>{
      'type': type,
      'public': <String, dynamic>{
        'type': type,
        'bytes': legacy['publicKey'] as String,
      },
      'private': <String, dynamic>{
        'type': type,
        'bytes': legacy['secretKey'] as String,
      },
    };
  }

  Map<String, dynamic> _schemaOneKeyExchange(String encoded) {
    final legacy = _schemaOneJsonObject(encoded);
    return <String, dynamic>{
      'pkId': legacy['pkId'] as int,
      'spkId': legacy['spkId'] as int,
      'ik': _schemaOnePublicKey(legacy['identityKey'] as String),
      'ek': _schemaOnePublicKey(legacy['ephemeralKey'] as String),
    };
  }

  Map<String, dynamic> _schemaOneSkippedKeys(String encoded) {
    final legacy = _schemaOneJsonObject(encoded);
    final entries = <Map<String, dynamic>>[];
    for (final entry in legacy.entries) {
      final skippedKey = _schemaOneJsonObject(entry.key);
      entries.add(<String, dynamic>{
        'key': <String, dynamic>{
          'dh': _schemaOnePublicKey(skippedKey['key'] as String),
          'n': skippedKey['skipped'] as int,
        },
        'value': _schemaOneBase64Bytes(entry.value),
      });
    }
    return <String, dynamic>{'version': 1, 'entries': entries};
  }

  String _schemaOneSerializedRatchet(QueryRow row) {
    final dhr = row.read<String?>('dhr');
    final cks = row.read<String?>('cks');
    final ckr = row.read<String?>('ckr');
    return jsonEncode(<String, dynamic>{
      'version': 2,
      'state': <String, dynamic>{
        'dhs': _schemaOneKeyPair(row.read<String>('dhs')),
        'dhr': dhr == null ? null : _schemaOnePublicKey(dhr),
        'rk': _schemaOneBase64Bytes(jsonDecode(row.read<String>('rk'))),
        'cks': cks == null ? null : _schemaOneBase64Bytes(jsonDecode(cks)),
        'ckr': ckr == null ? null : _schemaOneBase64Bytes(jsonDecode(ckr)),
        'ns': row.read<int>('ns'),
        'nr': row.read<int>('nr'),
        'pn': row.read<int>('pn'),
        'ik': _schemaOnePublicKey(row.read<String>('identity_key')),
        'sessionAd': _schemaOneBase64Bytes(
          jsonDecode(row.read<String>('associated_data')),
        ),
        'acknowledged': row.read<int>('acked') != 0,
        'kex': _schemaOneKeyExchange(row.read<String>('key_exchange_data')),
      },
      'skipKeys': _schemaOneSkippedKeys(row.read<String>('mk_skipped')),
    });
  }

  Future<void> _migrateSchemaOneOmemoRatchets(Migrator m) async {
    final table = releases.Schema76(database: this).omemoRatchets;
    if (!await _tableExists(table.actualTableName) ||
        await _tableHasColumn(table.actualTableName, 'serialized')) {
      return;
    }
    final tableName = table.actualTableName;
    final legacyTableName = '${tableName}_schema_one';
    await customStatement(
      'ALTER TABLE "$tableName" RENAME TO "$legacyTableName"',
    );
    await m.createTable(table);
    final rows = await customSelect('SELECT * FROM "$legacyTableName"').get();
    for (final row in rows) {
      await customStatement(
        'INSERT INTO "$tableName" (jid, device, serialized) VALUES (?, ?, ?)',
        [
          row.read<String>('jid'),
          row.read<int>('device'),
          _schemaOneSerializedRatchet(row),
        ],
      );
    }
    await customStatement('DROP TABLE "$legacyTableName"');
  }

  Future<void> _dropColumnIfExists(String tableName, String columnName) async {
    if (!await _tableHasColumn(tableName, columnName)) {
      return;
    }
    await customStatement('ALTER TABLE "$tableName" DROP COLUMN "$columnName"');
  }

  String _releasedXmppPeer(QueryRow row) {
    final chatId = row.read<String>('jid');
    final archiveSource = row.read<String?>('archive_source_jid');
    final canonicalId = switch (archiveSource) {
      null => chatId,
      final source => source,
    };
    if (isInternalArchiveStorageJid(canonicalId)) {
      throw StateError('A released XMPP chat has no canonical identity.');
    }
    final peer = normalizedBareAddressValue(canonicalId);
    if (peer == null) {
      throw StateError('A released XMPP chat has an invalid peer identity.');
    }
    final contact = row.read<String?>('contact_jid');
    if (contact != null &&
        contact.trim().isNotEmpty &&
        normalizedBareAddressValue(contact) != peer) {
      throw StateError('A released XMPP chat has conflicting peer identities.');
    }
    return peer;
  }

  Future<void> _prepareReleasedArchiveSources() async {
    final rows = await customSelect(
      'SELECT jid, contact_jid, archived FROM chats',
    ).get();
    final pattern = RegExp(r'^(.*)--arch--[0-9a-f]+$', caseSensitive: false);
    for (final row in rows) {
      final chatId = row.read<String>('jid');
      final match = pattern.firstMatch(chatId);
      if (match == null) continue;
      final source = match.group(1);
      final contact = row.read<String?>('contact_jid');
      if (source == null ||
          normalizedAddressValue(source) == null ||
          normalizedAddressValue(source) != normalizedAddressValue(contact)) {
        throw StateError('A released archive has no verified source chat.');
      }
      await customStatement(
        'UPDATE chats SET archive_source_jid = ?, '
        'open = CASE WHEN archived = 1 THEN 0 ELSE open END WHERE jid = ?',
        [source, chatId],
      );
    }
  }

  Future<Map<String, String>> _backfillPrincipalXmppChatIdentities() async {
    final rows = await customSelect(
      '''
SELECT jid, contact_jid, archive_source_jid
FROM chats
WHERE transport = ?
  AND type <> ?
  AND account_jid IS NULL
  AND peer_jid IS NULL
ORDER BY jid
''',
      variables: <Variable<Object>>[
        Variable<int>(MessageTransport.xmpp.index),
        Variable<int>(ChatType.note.index),
      ],
      readsFrom: <ResultSetImplementation>{chats},
    ).get();
    final chatsByPeer = <String, List<String>>{};
    for (final row in rows) {
      chatsByPeer
          .putIfAbsent(_releasedXmppPeer(row), () => [])
          .add(row.read<String>('jid'));
    }
    final mergedChatIds = <String, String>{};
    for (final entry in chatsByPeer.entries) {
      final peerJid = entry.key;
      final String chatId;
      if (entry.value.length == 1) {
        chatId = entry.value.single;
      } else {
        chatId = await _mergeReleasedDomainAliases(entry.value);
        mergedChatIds[peerJid] = chatId;
      }
      await customUpdate(
        'UPDATE chats SET account_jid = ?, peer_jid = ? WHERE jid = ?',
        variables: <Variable<Object>>[
          Variable<String>(principalAccountJid),
          Variable<String>(peerJid),
          Variable<String>(chatId),
        ],
        updates: <ResultSetImplementation>{chats},
      );
    }
    return mergedChatIds;
  }

  Future<String> _mergeReleasedDomainAliases(List<String> chatIds) async {
    final addresses = <String, mox.JID>{};
    for (final id in chatIds) {
      final address = parseJid(id);
      if (address == null || address.toBare().toString() != id) {
        throw StateError('Ambiguous released XMPP conversation identities.');
      }
      try {
        xmppDomainToAscii(address.domain);
      } on FormatException {
        throw StateError(
          'The released XMPP conversation has an invalid domain.',
        );
      }
      addresses[id] = address;
    }
    final first = addresses.values.first;
    for (final address in addresses.values.skip(1)) {
      if (address.local != first.local ||
          address.domain.toLowerCase() != first.domain.toLowerCase()) {
        throw StateError('Ambiguous released XMPP conversation identities.');
      }
    }
    final lowerDomain = mox
        .JID(first.local, first.domain.toLowerCase(), '')
        .toString();
    final targetId = addresses.containsKey(lowerDomain)
        ? lowerDomain
        : chatIds.first;
    for (final id in chatIds.where((id) => id != targetId)) {
      final source = (await chatsAccessor.selectOne(id))!;
      final target = (await chatsAccessor.selectOne(targetId))!;
      if (source.type != target.type ||
          (source.deltaChatId != null &&
              target.deltaChatId != null &&
              source.deltaChatId != target.deltaChatId) ||
          (source.encryptionProtocol.isNotNone &&
              target.encryptionProtocol.isNotNone &&
              source.encryptionProtocol != target.encryptionProtocol)) {
        throw StateError(
          'Released chat aliases have conflicting conversation metadata.',
        );
      }
      await _adoptReleasedEmailAssociations(source, target);
      await _moveChatOwnedRows(
        fromJid: id,
        toJid: targetId,
        moveDraftReferences: true,
      );
      await _moveReleasedReactions(id, targetId);
      await _writeMergedChatDerivedState(
        source: source,
        target: target,
        targetJid: targetId,
        archived: source.archived && target.archived,
      );
      await (update(chats)..where((row) => row.chatId.equals(targetId))).write(
        ChatsCompanion(
          favorited: Value(source.favorited || target.favorited),
          myNickname:
              target.type == ChatType.groupChat &&
                  (target.myNickname?.trim().isEmpty ?? true) &&
                  source.myNickname?.trim().isNotEmpty == true
              ? Value(source.myNickname)
              : const Value.absent(),
          hidden: Value(source.hidden && target.hidden),
          open: Value(
            !(source.archived && target.archived) &&
                (source.open || target.open),
          ),
          encryptionProtocol: target.encryptionProtocol.isNone
              ? Value(source.encryptionProtocol)
              : const Value.absent(),
          avatarPath: target.avatarPath == null && target.avatarHash == null
              ? Value(source.avatarPath)
              : const Value.absent(),
          avatarHash: target.avatarPath == null && target.avatarHash == null
              ? Value(source.avatarHash)
              : const Value.absent(),
          contactAvatarPath:
              target.contactAvatarPath == null &&
                  target.contactAvatarHash == null
              ? Value(source.contactAvatarPath)
              : const Value.absent(),
          contactAvatarHash:
              target.contactAvatarPath == null &&
                  target.contactAvatarHash == null
              ? Value(source.contactAvatarHash)
              : const Value.absent(),
          contactDisplayName: target.contactDisplayName == null
              ? Value(source.contactDisplayName)
              : const Value.absent(),
        ),
      );
      await (update(chats)..where((row) => row.archiveSourceChatId.equals(id)))
          .write(ChatsCompanion(archiveSourceChatId: Value(targetId)));
      await (delete(chats)..where((row) => row.chatId.equals(id))).go();
    }
    return targetId;
  }

  Future<void> _requireConsistentXmppChatIdentities() async {
    final inconsistent = await customSelect(
      '''
SELECT jid
FROM chats
WHERE ((account_jid IS NULL) <> (peer_jid IS NULL))
   OR (transport = ? AND type <> ? AND account_jid IS NULL)
LIMIT 1
''',
      variables: <Variable<Object>>[
        Variable<int>(MessageTransport.xmpp.index),
        Variable<int>(ChatType.note.index),
      ],
      readsFrom: <ResultSetImplementation>{chats},
    ).getSingleOrNull();
    if (inconsistent != null) {
      throw StateError(
        'Chat ${inconsistent.read<String>('jid')} has an incomplete XMPP identity.',
      );
    }
  }

  Future<void> _backfillReleasedEmailChatIdentities() async {
    final legacyChats =
        await (select(chats)..where(
              (row) =>
                  row.transport.equals(MessageTransport.email.index) &
                  row.type.equals(ChatType.chat.index) &
                  row.archiveSourceChatId.isNull() &
                  row.accountJid.isNull() &
                  row.peerJid.isNull(),
            ))
            .get();
    for (final chat in legacyChats) {
      final accountJid = MessageTransport.email.addressKey(
        chat.emailFromAddress,
      );
      final peerJid = MessageTransport.email.addressKey(chat.emailAddress);
      if (accountJid == null ||
          accountJid.isDeltaPlaceholderJid ||
          peerJid == null ||
          peerJid.isDeltaPlaceholderJid) {
        continue;
      }
      await (update(
        chats,
      )..where((row) => row.chatId.equals(chat.chatId))).write(
        ChatsCompanion(accountJid: Value(accountJid), peerJid: Value(peerJid)),
      );
    }
  }

  Future<Set<String>> _mergeLegacyDetachedXmppChats() async {
    final detachedChats =
        await (select(chats)..where(
              (row) =>
                  row.transport.equals(MessageTransport.xmpp.index) &
                  row.archiveSourceChatId.isNotNull() &
                  row.accountJid.isNull() &
                  row.peerJid.isNull(),
            ))
            .get();
    final remainArchived = <String>{};
    for (final detached in detachedChats) {
      final sourceChatId = detached.archiveSourceChatId?.trim();
      if (sourceChatId == null || sourceChatId.isEmpty) {
        continue;
      }
      final original = await chatsAccessor.selectOne(sourceChatId);
      if (original != null) {
        if (original.type != detached.type ||
            original.transport != detached.transport) {
          throw StateError(
            'A released archive conflicts with its canonical chat.',
          );
        }
        await _adoptReleasedEmailAssociations(detached, original);
      }
      if (original == null || original.archived) {
        remainArchived.add(sourceChatId);
      }
      await _restoreChatArchive(detached);
      await _moveReleasedReactions(detached.chatId, sourceChatId);
    }
    return remainArchived;
  }

  Future<void> _adoptReleasedEmailAssociations(Chat source, Chat target) async {
    for (final (column, sourceAddress, targetAddress) in [
      ('email_address', source.emailAddress, target.emailAddress),
      ('email_from_address', source.emailFromAddress, target.emailFromAddress),
    ]) {
      final sourceKey = MessageTransport.email.addressKey(sourceAddress);
      final targetKey = MessageTransport.email.addressKey(targetAddress);
      if ((sourceAddress != null && sourceKey == null) ||
          (targetAddress != null && targetKey == null) ||
          (sourceKey != null && targetKey != null && sourceKey != targetKey)) {
        throw StateError(
          'The released chats have conflicting email associations.',
        );
      }
      if (sourceAddress != null && targetAddress == null) {
        await customStatement('UPDATE chats SET $column = ? WHERE jid = ?', [
          sourceAddress,
          target.chatId,
        ]);
      }
    }
    if (target.deltaChatId == null && source.deltaChatId != null) {
      await customStatement(
        'UPDATE chats SET delta_chat_id = ? WHERE jid = ?',
        [source.deltaChatId, target.chatId],
      );
    }
  }

  Future<void> _moveReleasedReactions(String sourceId, String targetId) async {
    for (final table in ['reactions', 'reaction_states']) {
      await customStatement(
        'UPDATE $table SET chat_jid = ? WHERE chat_jid = ?',
        [targetId, sourceId],
      );
    }
  }

  Future<void> _canonicalizeReleasedRoster(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    await customStatement('ALTER TABLE roster RENAME TO released_roster');
    await m.createTable(schema.roster);
    final old = await customSelect(
      'SELECT *, 0 AS is_room FROM released_roster ORDER BY rowid DESC',
    ).get();
    final items = old.map((row) => roster.map(row.data));

    final byAddress = <String, List<RosterItem>>{};
    for (final item in items) {
      byAddress
          .putIfAbsent(RosterItem.addressKeyFor(item.jid), () => [])
          .add(item);
    }
    for (final entry in byAddress.entries) {
      final rows = entry.value;
      final canonical = rows.where((item) => item.jid == entry.key).firstOrNull;
      final preferred = canonical ?? rows.first;
      final ordered = [preferred, ...rows.where((row) => row != preferred)];
      final named = ordered
          .where(
            (row) =>
                row.title.trim().isNotEmpty &&
                row.title != RosterItem.fromJid(row.jid).title,
          )
          .firstOrNull;
      final avatar = ordered.where((row) => row.avatarPath != null).firstOrNull;
      final native = ordered.where((row) => row.contactID != null).firstOrNull;
      final item = preferred.copyWith(
        title: named?.title ?? '',
        avatarPath: avatar?.avatarPath,
        avatarHash: avatar == null ? preferred.avatarHash : avatar.avatarHash,
        contactID: native?.contactID,
        contactDisplayName:
            native?.contactDisplayName ?? preferred.contactDisplayName,
        contactAvatarPath:
            native?.contactAvatarPath ?? preferred.contactAvatarPath,
      );
      await into(roster).insert(item);
    }
    await customStatement('DROP TABLE released_roster');
  }

  Future<void> _classifyReleasedRosterRooms() async {
    final rows = await (selectOnly(
      roster,
    )..addColumns([roster.addressKey])).get();
    if (rows.isEmpty) return;
    final isRoom = await _rosterRoomLookup(principalAccountJid);
    await batch((batch) {
      for (final row in rows) {
        final key = row.read(roster.addressKey)!;
        if (!isRoom(key)) continue;
        batch.update(
          roster,
          const RosterCompanion(isRoom: Value(true)),
          where: (item) => item.addressKey.equals(key),
        );
      }
    });
  }

  Future<void> _repairEarlyV77RosterRooms() async {
    final migrator = Migrator(this);
    if (!await _tableHasColumn(roster.actualTableName, roster.isRoom.name)) {
      await migrator.addColumn(roster, roster.isRoom);
      await _classifyReleasedRosterRooms();
    }

    final linked = linkedXmppRosterEntries;
    if (await _tableHasColumn(linked.actualTableName, linked.isRoom.name)) {
      return;
    }
    await migrator.addColumn(linked, linked.isRoom);
    final accounts = await getLinkedXmppAccounts(
      principalJid: principalAccountJid,
    );
    for (final account in accounts) {
      final entries = await getLinkedXmppRoster(account.accountJid);
      if (entries.isEmpty) continue;
      final isRoom = await _rosterRoomLookup(account.accountJid);
      await batch((batch) {
        for (final entry in entries) {
          if (!isRoom(entry.peerJid)) continue;
          batch.update(
            linked,
            const LinkedXmppRosterEntriesCompanion(isRoom: Value(true)),
            where: (row) =>
                row.principalJid.equals(entry.principalJid) &
                row.accountJid.equals(entry.accountJid) &
                row.peerJid.equals(entry.peerJid),
          );
        }
      });
    }
  }

  Future<void> _repairEarlyV77Invites() async {
    if (await _tableHasColumn('invites', 'account_jid')) return;

    await _validateAdoptedTable(
      tableName: 'invites',
      expectedColumns: const [
        (
          name: 'jid',
          type: 'TEXT',
          notNull: true,
          defaultValue: null,
          primaryKeyOrder: 1,
        ),
        (
          name: 'title',
          type: 'TEXT',
          notNull: true,
          defaultValue: null,
          primaryKeyOrder: 0,
        ),
      ],
    );
    await _migrateUnscopedInvites(
      Migrator(this),
      migrations.Schema77(database: this),
    );
  }

  Future<void> _migrateUnscopedInvites(
    Migrator m,
    migrations.Schema77 schema,
  ) async {
    await customStatement('ALTER TABLE invites RENAME TO released_invites');
    await m.createTable(schema.invites);
    final requests = await customSelect(
      'SELECT jid, title FROM released_invites ORDER BY jid',
    ).get();
    for (final request in requests) {
      final storedJid = request.read<String>('jid');
      final validated = validatedBareAddress(storedJid);
      await customStatement(
        'INSERT INTO invites (account_jid, jid, title) VALUES (?, ?, ?) '
        'ON CONFLICT (account_jid, jid) DO UPDATE SET title = excluded.title '
        'WHERE excluded.jid = ?',
        [
          principalAccountJid,
          validated == null ? storedJid : _normalizeXmppAccountJid(validated),
          request.read<String>('title'),
          storedJid,
        ],
      );
    }
    await customStatement('DROP TABLE released_invites');
  }

  Future<void> _migrateFrom76To77(
    Migrator m,
    migrations.Schema77 schema, {
    required int releasedFrom,
  }) async {
    await _dropMessageSearchInfrastructure();
    await m.createTable(schema.emailBlockRetractions);
    await _canonicalizeReleasedRoster(m, schema);
    await _migrateUnscopedInvites(m, schema);

    await customStatement(
      'UPDATE chats SET spam = 0, spam_updated_at = NULL WHERE spam = 1',
    );
    await customStatement('UPDATE messages SET warning = ? WHERE warning = ?', [
      MessageWarning.none.index,
      MessageWarning.emailSpamQuarantined.index,
    ]);
    await m.addColumn(schema.chats, schema.chats.accountJid);
    await m.addColumn(schema.chats, schema.chats.peerJid);
    await m.addColumn(schema.chats, schema.chats.archiveSourceJid);
    await m.addColumn(schema.chats, schema.chats.invitePromptDismissed);
    await m.addColumn(schema.chats, schema.chats.provisional);
    await m.addColumn(schema.chats, schema.chats.providerInboxHistory);
    await m.addColumn(schema.chats, schema.chats.pendingRoomBookmark);
    await m.addColumn(schema.messages, schema.messages.omemoFingerprint);
    await m.addColumn(schema.messages, schema.messages.omemoEnvelopeDigest);
    await m.addColumn(schema.messages, schema.messages.draftPartSubmitted);
    await m.addColumn(schema.fileMetadata, schema.fileMetadata.draftSourceUrls);
    await m.addColumn(schema.messages, schema.messages.correctionStanzaIds);
    await m.addColumn(schema.messages, schema.messages.archiveTimestamp);
    await m.addColumn(schema.messages, schema.messages.providerSpam);
    await m.addColumn(schema.messages, schema.messages.providerSpamMoveTarget);
    await m.addColumn(schema.messages, schema.messages.providerSpamMoveFailed);
    await m.addColumn(schema.messages, schema.messages.providerSpamCanMove);
    await m.addColumn(schema.drafts, schema.drafts.quotingEmailMessageId);
    await m.addColumn(schema.drafts, schema.drafts.quotingEmailAccountJid);
    await m.addColumn(schema.drafts, schema.drafts.quoteSnapshot);
    await m.addColumn(schema.drafts, schema.drafts.mayHaveBeenSent);
    await m.addColumn(
      schema.messageShares,
      schema.messageShares.originatorDcAccountId,
    );
    for (final table in <TableInfo<Table, Object?>>[
      schema.legacyOmemoStates,
      schema.linkedXmppAccounts,
      schema.linkedXmppRosterEntries,
      schema.mailboxHistories,
      schema.mailboxHistoryAliases,
      schema.sentHistoryEntries,
      schema.linkedXmppBlocks,
      schema.linkedXmppMamSyncStates,
      schema.linkedXmppPendingMutations,
      schema.pendingMessageRetractions,
      schema.emailRecipients,
      schema.recipientFolderRules,
      schema.messageDeletions,
      schema.meetings,
      schema.meetingParticipants,
      schema.meetingMessages,
      schema.meetingScanCursors,
    ]) {
      await m.createTable(table);
    }
    await _adoptLocalStateTables(m, schema);
    await _migrateChatReferenceColumns(m, schema);
    await _migrateReleasedAttachmentOwners();
    await _migrateReleasedMessageKeys(m, schema);
    await m.createTable(schema.emailChatPreviews);
    await m.createTrigger(schema.invalidateEmailChatPreview);
    if (releasedFrom < 76) {
      await _migrateReleasedData(releasedFrom);
    }
    await _backfillReleasedShareOriginators();
    await _prepareReleasedArchiveSources();
    final releasedSettings = await _takeReleasedChatSettings();
    final remainArchived = await _mergeLegacyDetachedXmppChats();
    for (final chatId in remainArchived) {
      await customStatement(
        'UPDATE chats SET archived = 1, open = 0 WHERE jid = ?',
        [chatId],
      );
    }
    final mergedChatIds = await _backfillPrincipalXmppChatIdentities();
    await _classifyReleasedRosterRooms();
    await _backfillReleasedEmailChatIdentities();
    await _requireConsistentXmppChatIdentities();
    // ignore: experimental_member_use
    await m.alterTable(TableMigration(schema.chats));
    // ignore: experimental_member_use
    await m.alterTable(TableMigration(schema.messageCopies));
    await _addDraftConflictProjection(m, schema);
    await _addDraftReplicaStorage(m);
    await _migrateReleasedFileReferences();
    for (final index in schema.entities.whereType<Index>()) {
      await m.drop(index);
      await m.createIndex(index);
    }
    await _canonicalizeReleasedXmppSubjects();
    final retractedMessages = await (select(
      messages,
    )..where((row) => row.retracted.equals(true))).get();
    for (final message in retractedMessages) {
      await markMessageRetracted(message.stanzaID, chatId: message.chatId);
    }
    await _createMessageSearchInfrastructure();
    await _createRecipientAddressTriggers();
    await _importReleasedChatSettings(releasedSettings, mergedChatIds);
  }

  Future<void> _canonicalizeReleasedXmppSubjects() async {
    final rows = await customSelect(
      'SELECT m.* FROM messages m JOIN chats c ON c.jid = m.chat_jid '
      'WHERE c.transport = ? AND m.delta_chat_id IS NULL '
      'AND m.delta_msg_id IS NULL AND substr(m.body, 1, 1) = ?',
      variables: [
        Variable<int>(MessageTransport.xmpp.index),
        Variable<String>('\u2060'),
      ],
      readsFrom: {messages},
    ).get();
    for (final row in rows) {
      final message = messages.map(row.data);
      final content = ChatSubjectCodec.splitDisplayBody(
        body: message.body,
        subject: message.subject,
      );
      if (content.body == message.body && content.subject == message.subject) {
        continue;
      }
      await (update(messages)..where(
            (table) =>
                table.chatId.equals(message.chatId) &
                table.stanzaID.equals(message.stanzaID),
          ))
          .write(
            MessagesCompanion(
              subject: Value(content.subject),
              body: Value(content.body),
            ),
          );
    }
  }

  Future<void> _validateMigratedDatabase() async {
    final foreignKeys = await customSelect('PRAGMA foreign_key_check').get();
    if (foreignKeys.isNotEmpty) {
      throw StateError('Foreign-key violations after database migration.');
    }
    final integrity = await customSelect('PRAGMA integrity_check').get();
    if (integrity.length != 1 || integrity.single.data.values.single != 'ok') {
      throw StateError('Database integrity validation failed after migration.');
    }
  }

  MigrationStrategy get _databaseMigrationStrategy {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _createMessageSearchInfrastructure();
        await _createRecipientAddressTriggers();
        await seedSystemMessageCollections();
      },
      onUpgrade: (m, from, to) async {
        await customStatement('PRAGMA foreign_keys = OFF');
        try {
          await transaction(() async {
            if (from < 76) {
              await _migrateReleasedSchemaTo76(m, from: from);
            }
            await migrations.stepByStep(
              from76To77: (m, schema) =>
                  _migrateFrom76To77(m, schema, releasedFrom: from),
            )(m, 76, to);
            await _validateMigratedDatabase();
          });
        } finally {
          await customStatement('PRAGMA foreign_keys = ON');
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
        if (!details.wasCreated) {
          await transaction(() async {
            if (details.versionBefore == 77 && details.versionNow == 77) {
              await _repairEarlyV77Invites();
              await _repairEarlyV77RosterRooms();
            }
            await _canonicalizeBlocklistKeys();
          });
        }
      },
    );
  }
}
