// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

extension _MessageTimelineTimestamp on $MessagesTable {
  CustomExpression<int> get _instantMicros => CustomExpression<int>(
    Messages.timestampMicrosSql.replaceAll(
      'timestamp',
      '$aliasedName.timestamp',
    ),
  );
}

@DriftAccessor(tables: [Messages])
class MessagesAccessor extends BaseAccessor<Message, $MessagesTable>
    with _$MessagesAccessorMixin {
  MessagesAccessor(super.attachedDatabase);

  @override
  $MessagesTable get table => messages;

  Stream<List<Message>> watchChat(String jid, {int limit = 50}) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy(
              attachedDatabase._timelineMessageOrdering(newestFirst: true),
            )
            ..limit(limit))
          .watch();

  Future<List<Message>> selectChatMessages(String jid) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy(
              attachedDatabase._timelineMessageOrdering(newestFirst: true),
            ))
          .get();

  @override
  Future<Message?> selectOne(({String chatId, String stanzaId}) key) =>
      selectOneByStanzaId(chatId: key.chatId, stanzaId: key.stanzaId);

  Future<Message?> selectOneByStanzaId({
    required String chatId,
    required String stanzaId,
  }) =>
      (select(table)..where(
            (table) =>
                table.chatId.equals(chatId) & table.stanzaID.equals(stanzaId),
          ))
          .getSingleOrNull();

  Future<void> updateTrust(int device, BTBVTrustState trust, bool trusted) =>
      (update(table)..where((table) => table.deviceID.equals(device))).write(
        MessagesCompanion(trust: Value(trust)),
      );

  @override
  Future<void> deleteOne(({String chatId, String stanzaId}) key) =>
      (delete(table)..where(
            (item) =>
                item.chatId.equals(key.chatId) &
                item.stanzaID.equals(key.stanzaId),
          ))
          .go();

  Future<void> deleteChatMessages(String jid) =>
      (delete(table)..where((item) => item.chatId.equals(jid))).go();
}

mixin _RosterChatProjection on _$XmppDrift {
  String get principalAccountJid;
  MessageTransport? get _principalSelfChatTransport;

  MessageTransport _sessionTransport(
    MessageTransport stored, {
    required bool principalSelf,
  }) => principalSelf && _principalSelfChatTransport == MessageTransport.email
      ? MessageTransport.email
      : stored;

  Chat _sessionChat(Chat chat) {
    final transport = _sessionTransport(
      chat.transport,
      principalSelf: chat.accountJid == principalAccountJid && chat.isSelfChat,
    );
    return chat.transport == transport
        ? chat
        : chat.copyWith(transport: transport);
  }

  Expression<bool> _principalRosterChat($ChatsTable chat) =>
      chat.accountJid.equals(principalAccountJid) &
      chat.type.equals(ChatType.chat.index) &
      chat.transport.equals(MessageTransport.xmpp.index) &
      chat.archiveSourceChatId.isNull() &
      chat.peerJid.equalsExp(chat.accountJid).not();

  Expression<bool> _rosterContactMatchesPeer($ChatsTable chat) =>
      roster.isRoom.equals(false) & roster.addressKey.equalsExp(chat.peerJid);

  Expression<bool> _rosterMatchesChat($ChatsTable chat) =>
      _principalRosterChat(chat) & _rosterContactMatchesPeer(chat);

  Join<HasResultSet, Object?> _joinChatRoster($ChatsTable chat) =>
      leftOuterJoin(roster, _rosterMatchesChat(chat));

  Expression<bool> _linkedRosterMatchesChat($ChatsTable chat) =>
      linkedXmppRosterEntries.isRoom.equals(false) &
      linkedXmppRosterEntries.principalJid.equals(principalAccountJid) &
      linkedXmppRosterEntries.accountJid.equalsExp(chat.accountJid) &
      linkedXmppRosterEntries.addressKey.equalsExp(chat.peerJid) &
      chat.type.equals(ChatType.chat.index) &
      chat.transport.equals(MessageTransport.xmpp.index) &
      chat.archiveSourceChatId.isNull();

  GenerationContext get _rosterChatJoinContext {
    final context = GenerationContext.fromDb(this)..hasMultipleTables = true;
    _rosterMatchesChat(chats).writeInto(context);
    return context;
  }

  Chat? _mapChatWithRoster(QueryRow row) {
    if (row.readNullable<String>('chats.jid') == null) return null;
    final chat = _sessionChat(chats.map(row.data, tablePrefix: 'chats'));
    final jid = row.readNullable<String>('roster_jid');
    return jid == null
        ? chat
        : chat.copyWith(
            rosterContact: (jid: jid, title: row.read<String>('roster_title')),
          );
  }

  Chat? _chatWithRoster(TypedResult row, $ChatsTable table) {
    final stored = row.readTableOrNull(table);
    if (stored == null) return null;
    final chat = _sessionChat(stored);
    final item = row.readTableOrNull(roster);
    final linkedItem = row.readTableOrNull(linkedXmppRosterEntries);
    if (linkedItem != null) {
      return chat.copyWith(
        rosterContact: (jid: linkedItem.peerJid, title: linkedItem.title),
      );
    }
    return item == null
        ? chat
        : chat.copyWith(rosterContact: (jid: item.jid, title: item.title));
  }
}

enum _PreviewMode { immediate, deferred, activityOnly, omitted }

class _PreviewWatch {
  _PreviewWatch(this.output, {required this.progressive});

  final MultiStreamController<List<Chat>> output;
  final bool progressive;
  List<Chat> rows = const [];
  Map<({String chatId, String stanzaId}), ChatMessagePreview> sources = {};
  final temporary =
      <
        ({String chatId, String stanzaId}),
        ({bool hasAttachment, ChatMessagePreview preview})
      >{};

  final completed = <({String chatId, String stanzaId}), ChatMessagePreview>{};
  final _sinceUpdate = Stopwatch();
  static const _updateInterval = Duration(milliseconds: 100);

  void replaceRows(List<Chat> items) {
    rows = items;
    completed.clear();
    _sinceUpdate.stop();
  }

  void publishBatch() {
    if (progressive && sources.isNotEmpty) {
      if (_sinceUpdate.isRunning && _sinceUpdate.elapsed < _updateInterval) {
        return;
      }
      _sinceUpdate
        ..reset()
        ..start();
    }
    publish();
  }

  void publish({bool failed = false}) {
    if (completed.isNotEmpty || failed) {
      rows = rows
          .map((row) {
            final message = row.latestMessage;
            final source = message?.pendingSource;
            if (message == null || source == null) return row;
            final preview = completed[source.id];
            if (preview == null && !failed) return row;
            return row.copyWith(latestMessage: message.resolvedEmail(preview));
          })
          .toList(growable: false);
      completed.clear();
    }
    if (temporary.isEmpty) {
      output.add(rows);
      return;
    }
    output.add(
      rows
          .map((row) {
            final message = row.latestMessage;
            final source = message?.pendingSource;
            if (message == null || source == null) return row;
            final preview = temporary[source.id]?.preview;
            if (preview == null ||
                !progressive &&
                    (!message.needsTemporaryPreview || preview.body.isEmpty)) {
              return row;
            }
            return row.copyWith(latestMessage: message.resolvedEmail(preview));
          })
          .toList(growable: false),
    );
  }
}

@DriftAccessor(tables: [Chats])
class ChatsAccessor extends BaseAccessor<Chat, $ChatsTable>
    with _$ChatsAccessorMixin {
  ChatsAccessor(super.attachedDatabase);

  final _htmlPreviews = EmailHtmlPreviewCache();
  static const _previewBatchSize = 4;
  Set<_PreviewWatch>? _previewQueue = {};
  Future<void>? _previewWork;

  void _setPreviewRows(_PreviewWatch watcher, List<Chat> items) {
    final queue = _previewQueue;
    if (queue == null) return;
    watcher.replaceRows(items);
    final sources = {
      for (final item in items)
        if (item.latestMessage?.pendingSource case final source?)
          source.id: item.latestMessage!,
    };
    watcher.temporary.removeWhere(
      (id, value) =>
          sources[id]?.pendingSource?.hasAttachment != value.hasAttachment,
    );
    for (final id in watcher.temporary.keys) {
      sources.remove(id);
    }
    watcher.sources = sources;
    if (sources.isEmpty) {
      queue.remove(watcher);
    } else {
      queue.add(watcher);
      _startPreviewWork();
    }
  }

  void _startPreviewWork() {
    if (_previewQueue?.isNotEmpty != true) return;
    _previewWork ??= Future(_preparePreviews)
        .whenComplete(() {
          _previewWork = null;
        })
        .then((_) => _startPreviewWork());
  }

  Future<void> _stopPreviewWork() async {
    _previewQueue?.clear();
    _previewQueue = null;
    await _previewWork;
  }

  Future<void> _preparePreviews() async {
    final db = attachedDatabase;
    final queue = _previewQueue;
    if (queue == null) return;
    try {
      while (queue.isNotEmpty) {
        final owner = queue.first;
        final batch = {
          for (final entry in owner.sources.entries.take(_previewBatchSize))
            entry.key: entry.value.pendingSource!.hasAttachment,
        };
        bool released(({String chatId, String stanzaId}) id, bool attachment) =>
            !queue.any(
              (w) => w.sources[id]?.pendingSource?.hasAttachment == attachment,
            );
        final query = select(db.messages)
          ..where(
            (m) => Expression.or([
              for (final id in batch.keys)
                m.chatId.equals(id.chatId) & m.stanzaID.equals(id.stanzaId),
            ]),
          );
        Future<Map<({String chatId, String stanzaId}), Message>>
        readSources() async => {
          for (final message in await query.get())
            if (message.isEmailBacked && !message.retracted)
              (chatId: message.chatId, stanzaId: message.stanzaID): message,
        };
        final sources = await readSources();
        batch.removeWhere(released);
        if (batch.isEmpty) continue;
        final prepared = await compute(_convertPreviews, [
          for (final MapEntry(key: id, value: message) in sources.entries)
            if (batch.containsKey(id))
              (message: message, hasAttachment: batch[id]!),
        ]);
        if (queue.isEmpty) return;
        final validated = <({String chatId, String stanzaId})>{};
        await db.transaction(() async {
          final current = await readSources();
          final ready = <EmailChatPreview>[];
          for (final id in batch.keys) {
            if (released(id, batch[id]!)) continue;
            final message = current[id];
            if (message != null &&
                (sources[id] != message || !prepared.containsKey(id))) {
              continue;
            }
            validated.add(id);
            final result = prepared[id];
            if (message == null) prepared.remove(id);
            if (message == null || result == null || result.timedOut) continue;
            final preview = result.preview;
            ready.add(
              EmailChatPreview(
                chatId: id.chatId,
                stanzaId: id.stanzaId,
                hasAttachment: batch[id]!,
                kind: preview.storedKind,
                subject: preview.subject,
                body: preview.body,
                searchSubject: preview.searchSource?.subject,
                searchBody: preview.searchSource?.body,
                searchOriginal: preview.searchSource?.original,
              ),
            );
          }
          if (ready.isNotEmpty) {
            await db.batch(
              (b) => b.insertAllOnConflictUpdate(db.emailChatPreviews, ready),
            );
          }
        });
        for (final watcher in queue.toList()) {
          var showTemporary = false;
          for (final id in validated) {
            if (watcher.sources[id]?.pendingSource?.hasAttachment !=
                batch[id]) {
              continue;
            }
            final source = watcher.sources.remove(id)!;
            final result = prepared[id];
            if (result == null) continue;
            if (result.timedOut) {
              watcher.temporary[id] = (
                hasAttachment: batch[id]!,
                preview: result.preview,
              );
              showTemporary =
                  watcher.progressive ||
                  source.needsTemporaryPreview &&
                      result.preview.body.isNotEmpty;
            } else {
              watcher.completed[id] = result.preview;
            }
          }
          if (watcher.sources.isEmpty) queue.remove(watcher);
          if (watcher.completed.isNotEmpty || showTemporary) {
            watcher.publishBatch();
          }
        }
        if (queue.remove(owner)) queue.add(owner);
      }
    } on SqliteException {
      for (final watcher in queue) {
        if (watcher.progressive) watcher.publish(failed: true);
      }
      queue.clear();
      db._log.warning('Could not save email previews.');
    }
  }

  static Map<
    ({String chatId, String stanzaId}),
    ({ChatMessagePreview preview, bool timedOut})
  >
  _convertPreviews(List<({Message message, bool hasAttachment})> sources) {
    final previews =
        <
          ({String chatId, String stanzaId}),
          ({ChatMessagePreview preview, bool timedOut})
        >{};
    final cache = EmailHtmlPreviewCache();
    for (final (:message, :hasAttachment) in sources) {
      final id = (chatId: message.chatId, stanzaId: message.stanzaID);
      final result = HtmlContentCodec.forStorage(
        () => ChatMessagePreview.fromRow(
          timestamp: message.timestamp!,
          retracted: message.retracted,
          edited: message.edited,
          hydrated: message.hasRfc822BodyContent,
          email: true,
          subject: message.subject,
          body: message.body,
          html: message.htmlBody,
          textSource: message.emailTextSource,
          markedForward: message.isForwarded,
          sections: message.emailTextSource == EmailTextSource.mixed
              ? message.emailTextSections
              : null,
          htmlPreviews: cache,
          type: message.pseudoMessageType,
          error: message.error,
          taskTitle: message.calendarTaskIcs?.title,
          attachment: hasAttachment ? (filename: null) : null,
        ),
      );
      previews[id] = result;
      if (result.timedOut) break;
    }
    return previews;
  }

  static const _trimCharacters =
      'char(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,'
      '8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288,65279)';

  Set<TableInfo<Table, Object?>> get _previewTables => {
    attachedDatabase.messageCopies,
    attachedDatabase.messageParticipants,
    attachedDatabase.messageShares,
    attachedDatabase.messageAttachments,
    attachedDatabase.fileMetadata,
  };

  late final _previewRowId = CustomExpression<int>(
    '(${_latestPreviewRowSql()})',
    watchedTables: _previewTables,
  );

  late final _previewMessage = alias(attachedDatabase.messages, 'chat_preview');

  Join<HasResultSet, Object?> get _joinPreviewMessage => leftOuterJoin(
    _previewMessage,
    _previewMessage.rowId.equalsExp(_previewRowId),
    useColumns: false,
  );

  List<OrderingTerm> get _activityOrder {
    final lastChangeMicros = CustomExpression<int>(
      Messages.timestampMicrosSql.replaceAll(
        'timestamp',
        'chats.last_change_timestamp',
      ),
    );
    final hasRoomActivity =
        table.type.equals(ChatType.groupChat.index) &
        table.transport.equals(MessageTransport.xmpp.index) &
        lastChangeMicros.isBiggerThanValue(
          Chat.emptyActivityTimestamp.microsecondsSinceEpoch,
        );
    return [
      OrderingTerm.asc(_previewMessage.rowId.isNull() & hasRoomActivity.not()),
      OrderingTerm.desc(
        coalesce<int>([_previewMessage._instantMicros, lastChangeMicros]),
      ),
      OrderingTerm.asc(table.chatId),
    ];
  }

  String _latestPreviewRowSql() {
    final db = attachedDatabase;
    final candidate = alias(db.messages, 'm');
    final sent = alias(db.messages, 'shared_sent');
    final shared = GenerationContext.fromDb(db, supportsVariables: false)
      ..hasMultipleTables = true;
    (db._sharedSentRows(chats.chatId, sent)
          ..addColumns([sent.rowId, sent._instantMicros])
          ..where(sent.chatId.equalsExp(chats.chatId).not()))
        .writeInto(shared);
    final excludedTypes = PseudoMessageType.values
        .where((type) => type.isSystemStatus || type.isHiddenInviteLifecycle)
        .map((type) => type.index)
        .join(', ');
    final snapshotSuffix = RegExp.escape(CalendarSnapshotCodec.fileExtension);
    final snapshotPath =
        '^(?:(?:[a-z][a-z0-9+.-]*:)?//[^/?#]*/|(?!([a-z][a-z0-9+.-]*:)?//))'
        '[^?#]*$snapshotSuffix(?:[?#]|\$)';
    return '''SELECT ranked.id FROM (
        SELECT m.rowid AS id, ${candidate._instantMicros.content} AS time
        FROM messages m WHERE m.chat_jid = chats.jid
        UNION ALL
        ${shared.sql}
        ORDER BY time DESC, id DESC LIMIT -1
      ) ranked
      CROSS JOIN messages m ON m.rowid = ranked.id
      ${db._timelineCopyJoinSql}
      WHERE (m.provider_spam = 0 OR chats.spam = 1)
        AND (mc.share_id IS NULL OR EXISTS (
          SELECT 1 FROM message_participants p
          WHERE p.share_id = mc.share_id AND p.contact_jid = chats.jid))
        AND (m.pseudo_message_type IS NULL OR m.pseudo_message_type NOT IN ($excludedTypes))
        AND NOT (lower(trim(coalesce(m.subject,''), $_trimCharacters)) = '$multiDeviceSyncSubject'
          AND lower(ltrim(coalesce(m.body,''), $_trimCharacters)) LIKE '$multiDeviceSyncBodyPrefix%')
        AND NOT EXISTS (SELECT 1 FROM file_metadata f WHERE f.id IN (
          SELECT trim(m.file_metadata_i_d) UNION ALL
          SELECT a.file_metadata_id FROM message_attachments a
          WHERE a.chat_jid = m.chat_jid AND a.message_id = m.stanza_i_d)
          AND (lower(trim(f.mime_type, $_trimCharacters)) = '${CalendarSnapshotCodec.mimeType}'
            OR lower(trim(f.filename, $_trimCharacters)) LIKE '%${CalendarSnapshotCodec.fileExtension}'
            OR EXISTS (SELECT 1 FROM json_each(f.source_urls) url
              WHERE lower(trim(url.value, $_trimCharacters)) REGEXP '$snapshotPath')))
      ORDER BY ranked.time DESC, ranked.id DESC LIMIT 1''';
  }

  @override
  $ChatsTable get table => chats;

  Future<String> _directoryActivity() async {
    final known = _knownSender;
    final visible = _hasNonSpamMessages;
    final query = selectOnly(table).join([_joinPreviewMessage])
      ..addColumns([table.chatId, known, visible])
      ..where(table.provisional.equals(false))
      ..orderBy(_activityOrder);
    final activity = Subquery(query, 'activity');
    final snapshot = AggregateFunctionExpression<String>('json_group_array', [
      FunctionCallExpression<String>('json_array', [
        activity.ref(table.chatId),
        activity.ref(known),
        activity.ref(visible),
      ]),
    ]);
    final row = await (selectOnly(
      activity,
    )..addColumns([snapshot])).getSingle();
    return row.read(snapshot)!;
  }

  Stream<Set<TableUpdate>> get _chatChanges {
    final db = attachedDatabase;
    return db.tableUpdates(
      TableUpdateQuery.onAllTables([
        table,
        db.roster,
        db.linkedXmppRosterEntries,
        db.privateContactRecords,
        db.privateContactDetailFields,
        db.messages,
        ..._previewTables,
      ]),
    );
  }

  Stream<List<Chat>> _watchPreviewSources(Selectable<Chat> query) =>
      _chatChanges
          .startWith(const <TableUpdate>{})
          .asyncMapSample((_) => query.get());

  @override
  Stream<List<Chat>> watchAll({bool includePreviews = true}) {
    final query = _orderedQuery(
      predicate: table.provisional.equals(false),
      previews: includePreviews ? _PreviewMode.deferred : _PreviewMode.omitted,
    );
    return _watchPreviews((watcher) {
      if (includePreviews) return _watchPreviewSources(query);

      var revision = 0;
      int? loaded;
      String? activity;
      return _chatChanges
          .map((updates) {
            if (updates.any(
              (u) =>
                  u.table != attachedDatabase.messages.actualTableName ||
                  u.kind != UpdateKind.update,
            )) {
              revision++;
            }
            return revision;
          })
          .startWith(0)
          .asyncMapSample((current) async {
            if (current == loaded) {
              activity ??= jsonEncode([
                for (final chat in watcher.rows)
                  [
                    chat.chatId,
                    chat.knownSender ? 1 : 0,
                    chat.hasNonSpamMessages ? 1 : 0,
                  ],
              ]);
              if (activity == await _directoryActivity()) return watcher.rows;
            }
            final rows = await query.get();
            loaded = current;
            activity = null;
            return rows;
          });
    }, progressive: includePreviews).distinct(listEquals);
  }

  @override
  Future<List<Chat>> selectAll({bool includePreviews = true}) => _orderedQuery(
    predicate: table.provisional.equals(false),
    previews: includePreviews
        ? _PreviewMode.immediate
        : _PreviewMode.activityOnly,
  ).get();

  Stream<SpamPage> watchSpamPage({int? limit, bool newestFirst = true}) {
    final message = alias(attachedDatabase.messages, 'spam_message');
    final providerPart = alias(attachedDatabase.messages, 'provider_spam_part');
    final originId = FunctionCallExpression<String>('trim', [
      message.originID,
      const Constant<String>(' <>'),
    ]);
    final providerGroup =
        message.providerSpam.equals(true) |
        existsQuery(
          select(providerPart)..where(
            (part) =>
                part.chatId.equalsExp(message.chatId) &
                part.providerSpam.equals(true) &
                part.originID.isInExp([
                  message.originID,
                  originId,
                  const Constant<String>('<') +
                      originId +
                      const Constant<String>('>'),
                ]) &
                part.senderJid.lower().equalsExp(message.senderJid.lower()),
          ),
        );
    final join = innerJoin(
      message,
      message.chatId.equalsExp(table.chatId) &
          providerGroup &
          CustomExpression<bool>(
            attachedDatabase._visibleMessageSqlPredicate('spam_message'),
          ),
      useColumns: false,
    );
    final order = [
      OrderingTerm.desc(
        coalesce<DateTime>([message.timestamp, table.lastChangeTimestamp]),
      ),
      OrderingTerm.desc(message.rowId),
    ];
    final index = selectOnly(table)
      ..join([join])
      ..addColumns([
        message.rowId,
        message.chatId,
        message.originID,
        message.senderJid,
        message.deltaChatId,
        message.deltaMsgId,
        message.providerSpam,
        message.displayed,
        message.received,
      ])
      ..where(table.hidden.equals(false))
      ..orderBy(order);
    return index.watch().asyncMapSample((rows) async {
      final parts = <Object, List<int>>{};
      final provider = <Object>{};
      final unread = <Object>{};
      for (final row in rows) {
        final id = row.read(message.rowId)!;
        final group =
            row.read(message.deltaChatId) != null ||
                row.read(message.deltaMsgId) != null
            ? MessageContent.rfcGroupKey(
                chatId: row.read(message.chatId)!,
                senderJid: row.read(message.senderJid),
                originID: row.read(message.originID),
              )
            : null;
        final key = switch (group) {
          null => (rowId: id),
          final String value => value,
        };
        parts.putIfAbsent(key, () => []).add(id);
        if (row.read(message.providerSpam) == true) provider.add(key);
        if (row.read(message.received) == true &&
            row.read(message.displayed) == false) {
          unread.add(key);
        }
      }
      final keys = parts.keys.where(provider.contains).toList();
      final selected = newestFirst ? keys : keys.reversed;
      final ids = selected
          .take(limit ?? keys.length)
          .expand((key) => parts[key]!)
          .toList();
      final count = unread.intersection(provider).length;
      if (ids.isEmpty) return SpamPage(const [], count);
      final query = select(table).join([
        innerJoin(message, message.chatId.equalsExp(table.chatId)),
      ])..orderBy(order);
      query.where(
        message.rowId.isInExp(ids.map((id) => Constant<int>(id)).toList()),
      );
      final payloads = await query.get();
      final grouped = <Object, ({Chat chat, List<Message> parts})>{};
      for (final row in payloads) {
        final messagePart = row.readTable(message);
        final group = messagePart.emailRfcGroupKey;
        final key = switch (group) {
          null => (chatId: messagePart.chatId, stanzaId: messagePart.stanzaID),
          final String group => group,
        };
        grouped
            .putIfAbsent(
              key,
              () => (
                chat: attachedDatabase._sessionChat(row.readTable(table)),
                parts: <Message>[],
              ),
            )
            .parts
            .add(messagePart);
      }
      return SpamPage(
        List<SpamListEntry>.unmodifiable([
          for (final group in grouped.values)
            if (group.parts.any((part) => part.providerSpam))
              SpamListEntry(
                chat: group.chat,
                messages: List.unmodifiable(group.parts),
              ),
        ]),
        count,
      );
    });
  }

  Stream<List<Chat>> watchRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).watch().distinct(listEquals);

  Future<List<Chat>> selectRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).get();

  Stream<List<Chat>> watchHome({
    required int recentLimit,
    int? archiveLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) => _watchPreviews(
    (_) => _watchPreviewSources(
      _homeQuery(
        preparePreviews: true,
        archiveLimit: archiveLimit,
        recentLimit: recentLimit,
        unknownSenderPolicy: unknownSenderPolicy,
        ownedSenderAddresses: ownedSenderAddresses,
        requestPlacements: requestPlacements,
      ),
    ),
  );

  Stream<List<Chat>> _watchPreviews(
    Stream<List<Chat>> Function(_PreviewWatch) rows, {
    bool progressive = false,
  }) {
    return Stream.multi((listener) {
      final watcher = _PreviewWatch(listener, progressive: progressive);
      StreamSubscription<Set<TableUpdate>>? edits;
      final subscription = rows(watcher).listen(
        (items) {
          if (identical(items, watcher.rows)) return;
          _setPreviewRows(watcher, items);
          if (watcher.sources.isEmpty && watcher.temporary.isEmpty) {
            unawaited(edits?.cancel());
            edits = null;
          } else {
            edits ??= attachedDatabase
                .tableUpdates(
                  TableUpdateQuery.onTable(attachedDatabase.messages),
                )
                .listen((_) => watcher.temporary.clear());
          }
          watcher.publish();
        },
        onError: listener.addErrorSync,
        onDone: listener.closeSync,
      );
      listener
        ..onPause = subscription.pause
        ..onResume = subscription.resume
        ..onCancel = () async {
          _setPreviewRows(watcher, const []);
          await Future.wait([subscription.cancel(), ?edits?.cancel()]);
        };
    }, isBroadcast: true);
  }

  Future<List<Chat>> selectHome({
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) => _homeQuery(
    recentLimit: recentLimit,
    unknownSenderPolicy: unknownSenderPolicy,
    ownedSenderAddresses: ownedSenderAddresses,
    requestPlacements: requestPlacements,
  ).get();

  Expression<bool> get _isSignupWelcomeChat =>
      table.type.equals(ChatType.chat.index) &
      table.chatId.equals(ChatSystemThreadExtension.welcomeJid) &
      table.peerJid.equals(ChatSystemThreadExtension.welcomeJid) &
      table.accountJid.equals(attachedDatabase.principalAccountJid) &
      table.transport.equals(MessageTransport.xmpp.index) &
      (table.archiveSourceChatId.isNull() |
          table.archiveSourceChatId.trim().equals('')) &
      table.deltaChatId.isNull() &
      (table.emailAddress.isNull() | table.emailAddress.trim().equals('')) &
      (table.emailFromAddress.isNull() |
          table.emailFromAddress.trim().equals(''));

  Expression<bool> _requestExpression({
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
  }) {
    final placements = <String, Map<String, String>>{};
    for (final entry in requestPlacements.entries) {
      placements.putIfAbsent(
        entry.key.accountJid,
        () => {},
      )[entry.key.peerJid] = entry.value.name;
    }
    final placement = FunctionCallExpression<String>('json_extract', [
      Variable<String>(jsonEncode(placements)),
      const Constant<String>(r'$.') +
          FunctionCallExpression<String>('json_quote', [table.accountJid]) +
          const Constant<String>('.') +
          FunctionCallExpression<String>('json_quote', [table.peerJid]),
    ]);
    return (table.type.equals(ChatType.chat.index) &
        _savedContact.not() &
        table.spam.equals(false) &
        coalesce<bool>([
          table.peerJid.equals(EndpointConfig.axiImDomain) |
              _isSignupWelcomeChat,
          const Constant(false),
        ]).not() &
        coalesce<bool>([
          table.accountJid.equalsExp(table.peerJid),
          const Constant(false),
        ]).not() &
        (coalesce<bool>([
              placement.equals(ChatRequestPlacement.requests.name),
              const Constant(false),
            ]) |
            (placement.isNull() &
                table.providerInboxHistory.not() &
                coalesce<bool>([
                  ownedSenderAddresses.entries.fold<Expression<bool>>(
                    const Constant(false),
                    (expression, entry) =>
                        expression |
                        (table.transport.equals(entry.key.index) &
                            table.peerJid.isIn(entry.value)),
                  ),
                  const Constant(false),
                ]).not() &
                _knownSender.not() &
                Constant(
                  unknownSenderPolicy == UnknownSenderPolicy.requests,
                ))));
  }

  Expression<bool> get _visibleNonSpam =>
      table.provisional.equals(false) &
      table.archived.equals(false) &
      table.hidden.equals(false) &
      table.spam.equals(false) &
      _hasNonSpamMessages;

  Stream<List<Chat>> watchMessageRequests({
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    int? limit,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
  }) {
    final query = _orderedQuery(
      limit: limit,
      previews: _PreviewMode.activityOnly,
      predicate:
          _visibleNonSpam &
          _requestExpression(
            unknownSenderPolicy: unknownSenderPolicy,
            ownedSenderAddresses: ownedSenderAddresses,
            requestPlacements: requestPlacements,
          ),
    );
    return query.watch().distinct(listEquals);
  }

  Stream<Map<String, ChatMessagePreview>> watchRequestPreviews(
    Stream<Set<String>> chatIds,
  ) {
    return _watchPreviews(
          (watcher) => chatIds.switchMap((ids) {
            _setPreviewRows(watcher, [
              for (final row in watcher.rows)
                if (ids.contains(row.chatId)) row,
            ]);
            if (ids.isEmpty) return Stream.value(const <Chat>[]);
            return _watchPreviewSources(
              _orderedQuery(
                previews: _PreviewMode.deferred,
                predicate: table.chatId.isIn(ids),
              ),
            );
          }),
        )
        .map(
          (items) => Map<String, ChatMessagePreview>.unmodifiable({
            for (final item in items) item.chatId: ?item.latestMessage,
          }),
        )
        .distinct(mapEquals);
  }

  Stream<ChatUnreadCounts> watchUnreadCounts({
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
  }) {
    final request = _requestExpression(
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    );
    final chats = table.unreadCount.sum(filter: request.not());
    final requests = table.unreadCount.sum(filter: request);
    final requestIds = AggregateFunctionExpression<String>('json_group_array', [
      table.chatId,
    ], filter: request);
    final principalSelf =
        table.type.equals(ChatType.chat.index) &
        table.accountJid.equals(attachedDatabase.principalAccountJid) &
        table.peerJid.equalsExp(table.accountJid) &
        table.archiveSourceChatId.isNull();
    final query = selectOnly(table)
      ..addColumns([
        table.accountJid,
        table.transport,
        principalSelf,
        chats,
        requests,
        requestIds,
      ])
      ..where(_visibleNonSpam)
      ..groupBy([table.accountJid, table.transport, principalSelf]);
    return query.watch().map((rows) {
      final byAccount =
          <
            ({String? accountJid, MessageTransport transport}),
            ({int chats, int requests})
          >{};
      var chatCount = 0;
      var requestCount = 0;
      final ids = <String>[];
      for (final row in rows) {
        final accountJid = row.read(table.accountJid);
        final transport = row.read(table.transport);
        final counts = (
          chats: row.read(chats) ?? 0,
          requests: row.read(requests) ?? 0,
        );
        chatCount += counts.chats;
        requestCount += counts.requests;
        final encoded = row.read(requestIds);
        if (encoded != null) {
          ids.addAll((jsonDecode(encoded) as List).cast<String>());
        }
        if (transport == null) {
          throw StateError("Unread aggregate has no transport");
        }
        final key = (
          accountJid: accountJid,
          transport: attachedDatabase._sessionTransport(
            MessageTransport.values[transport],
            principalSelf: row.read(principalSelf) == true,
          ),
        );
        final previous = byAccount[key];
        byAccount[key] = (
          chats: counts.chats + (previous?.chats ?? 0),
          requests: counts.requests + (previous?.requests ?? 0),
        );
      }
      return ChatUnreadCounts(
        chats: chatCount,
        requests: requestCount,
        requestIds: List.unmodifiable(ids),
        byAccount: Map.unmodifiable(byAccount),
      );
    });
  }

  Selectable<Chat> _homeQuery({
    required int recentLimit,
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    int? archiveLimit,
    bool preparePreviews = false,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
  }) {
    final eligible =
        _requestExpression(
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        ).not() &
        _hasNonSpamMessages;
    final recentJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate:
          table.archived.equals(false) &
          table.spam.equals(false) &
          table.hidden.equals(false) &
          eligible,
    );
    final recentArchivedJids = _recentJidsQuery(
      recentLimit: archiveLimit ?? recentLimit,
      predicate: table.archived.equals(true) & table.hidden.equals(false),
    );
    return _orderedQuery(
      previews: preparePreviews
          ? _PreviewMode.deferred
          : _PreviewMode.immediate,
      predicate:
          table.provisional.equals(false) &
          ((table.unreadCount.isBiggerThanValue(0) & eligible) |
              table.chatId.isInQuery(recentJids) |
              table.chatId.isInQuery(recentArchivedJids)),
    );
  }

  JoinedSelectStatement<$ChatsTable, Chat> _recentJidsQuery({
    required int recentLimit,
    required Expression<bool> predicate,
  }) {
    return selectOnly(table)
      ..join([_joinPreviewMessage])
      ..addColumns([table.chatId])
      ..where(predicate & table.provisional.equals(false))
      ..orderBy(_activityOrder)
      ..limit(recentLimit);
  }

  Expression<bool> get _savedContact {
    final roster = attachedDatabase.roster;
    final contacts = attachedDatabase.privateContactRecords;
    final fields = attachedDatabase.privateContactDetailFields;
    return existsQuery(
          selectOnly(roster)
            ..addColumns([const Constant(1)])
            ..where(
              attachedDatabase._rosterContactMatchesPeer(table) &
                  (attachedDatabase._principalRosterChat(table) |
                      table.transport.equals(MessageTransport.email.index)),
            ),
        ) |
        existsQuery(
          selectOnly(attachedDatabase.linkedXmppRosterEntries)
            ..addColumns([const Constant(1)])
            ..where(attachedDatabase._linkedRosterMatchesChat(table)),
        ) |
        ((table.accountJid.equals(attachedDatabase.principalAccountJid) |
                table.transport.equals(MessageTransport.email.index)) &
            existsQuery(
              selectOnly(contacts)
                ..addColumns([const Constant(1)])
                ..where(
                  contacts.addressKey.equalsExp(table.peerJid) &
                      contacts.active.equals(true) &
                      (contacts.manual.equals(true) |
                          contacts.favorited.equals(true) |
                          (contacts.displayNameOverride.isNotNull() &
                              contacts.displayNameOverride.length
                                  .isBiggerThanValue(0)) |
                          existsQuery(
                            selectOnly(fields)
                              ..addColumns([const Constant(1)])
                              ..where(
                                fields.addressKey.equalsExp(
                                      contacts.addressKey,
                                    ) &
                                    fields.active.equals(true),
                              ),
                          )),
                ),
            ));
  }

  Expression<bool> get _knownSender {
    final messages = attachedDatabase.messages;
    return _savedContact |
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  messages.senderJid.equalsExp(table.accountJid) &
                  messages.pseudoMessageType.isNull(),
            ),
        );
  }

  Expression<bool> get _hasNonSpamMessages {
    final messages = attachedDatabase.messages;
    return existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  messages.providerSpam.equals(false) &
                  (messages.pseudoMessageType.isNull() |
                      messages.pseudoMessageType
                          .equalsValue(PseudoMessageType.emailEncryptionStatus)
                          .not()),
            ),
        ) |
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  (messages.pseudoMessageType.isNull() |
                      messages.pseudoMessageType
                          .equalsValue(PseudoMessageType.emailEncryptionStatus)
                          .not()),
            ),
        ).not();
  }

  Selectable<Chat> _orderedQuery({
    _PreviewMode previews = _PreviewMode.immediate,
    Expression<bool>? predicate,
    int? limit,
    int? offset,
  }) {
    final knownSender = _knownSender;
    final savedContact = _savedContact;
    final hasNonSpamMessages = _hasNonSpamMessages;
    final query =
        select(table).join([
            attachedDatabase._joinChatRoster(table),
            leftOuterJoin(
              attachedDatabase.linkedXmppRosterEntries,
              attachedDatabase._linkedRosterMatchesChat(table),
            ),
            _joinPreviewMessage,
          ])
          ..addColumns([knownSender, savedContact, hasNonSpamMessages])
          ..orderBy(_activityOrder);
    if (predicate != null) query.where(predicate);
    if (limit != null) query.limit(limit, offset: offset);
    Chat readChat(TypedResult row) => attachedDatabase
        ._chatWithRoster(row, table)!
        .copyWith(
          knownSender: row.read(knownSender) == true,
          savedContact: row.read(savedContact) == true,
          hasNonSpamMessages: row.read(hasNonSpamMessages) == true,
        );
    if (previews == _PreviewMode.omitted) return query.map(readChat);
    final previewMessage = _previewMessage;
    if (previews == _PreviewMode.activityOnly) {
      query.addColumns([previewMessage.timestamp]);
      return query.map((row) {
        final chat = readChat(row);
        final timestamp = row.read(previewMessage.timestamp);
        return timestamp == null
            ? chat
            : chat.copyWith(
                latestMessage: ChatMessagePreview.activityOnly(timestamp),
              );
      });
    }
    final preparePreviews = previews == _PreviewMode.deferred;
    final saved = attachedDatabase.emailChatPreviews;
    final email =
        previewMessage.deltaChatId.isNotNull() |
        previewMessage.deltaMsgId.isNotNull();
    final hasFingerprint = previewMessage.omemoFingerprint.isNotNull();
    const source = CustomExpression<String>(
      r"json_extract(chat_preview.pseudo_message_data, '$.emailTextSource')",
    );
    final sections = CustomExpression<String>(
      "CASE WHEN email_chat_previews.chat_id IS NULL AND ${source.content} = 'mixed' AND "
      r"json_type(chat_preview.pseudo_message_data, '$.emailTextSections') = 'array' "
      r"THEN json_extract(chat_preview.pseudo_message_data, '$.emailTextSections') END",
    );
    const markedForward = CustomExpression<bool>(
      r"json_extract(chat_preview.pseudo_message_data, '$.forwarded') = 1",
    );
    final html = CustomExpression<String>(
      "CASE WHEN email_chat_previews.chat_id IS NULL AND NOT chat_preview.retracted AND ("
      "nullif(trim(chat_preview.body, $_trimCharacters), '') IS NULL OR "
      "${source.content} IN ('html','mixed') OR "
      "${markedForward.content} OR lower(trim(chat_preview.subject, $_trimCharacters)) LIKE 'fw%:%' OR "
      "instr(chat_preview.body, '>') > 0 OR "
      "((chat_preview.delta_chat_id IS NOT NULL OR chat_preview.delta_msg_id IS NOT NULL) AND "
      "instr(chat_preview.body, '<') > 0 AND "
      "coalesce(${source.content}, 'unknown') = 'unknown')) "
      "THEN chat_preview.html_body END",
    );
    final needsPreview = email & (html.isNotNull() | sections.isNotNull());
    final inlineHtml = preparePreviews
        ? html.iif(email.not(), const Constant<String>(null))
        : html;
    final taskData = CustomExpression<String>(
      'CASE WHEN chat_preview.pseudo_message_type = ${PseudoMessageType.calendarTaskIcs.index} '
      'THEN chat_preview.pseudo_message_data END',
    );
    final attachments = attachedDatabase.messageAttachments;
    final metadata = attachedDatabase.fileMetadata;
    final linked = alias(attachments, 'preview_attachment');
    final hasAttachment =
        previewMessage.fileMetadataID.isNotNull() | linked.id.isNotNull();
    const uncachedBody = CustomExpression<String>(
      'CASE WHEN email_chat_previews.chat_id IS NULL THEN chat_preview.body END',
    );
    final firstLink = selectOnly(attachments)
      ..addColumns([attachments.id])
      ..where(
        attachments.chatId.equalsExp(previewMessage.chatId) &
            attachments.messageId.equalsExp(previewMessage.stanzaID),
      )
      ..orderBy([
        OrderingTerm.asc(attachments.sortOrder),
        OrderingTerm.asc(attachments.id),
      ])
      ..limit(1);
    query
      ..join([
        leftOuterJoin(
          linked,
          previewMessage.fileMetadataID.isNull() &
              linked.id.equalsExp(subqueryExpression<int>(firstLink)),
          useColumns: false,
        ),
        leftOuterJoin(
          metadata,
          metadata.id.equalsExp(previewMessage.fileMetadataID) |
              metadata.id.equalsExp(linked.fileMetadataId),
          useColumns: false,
        ),
        leftOuterJoin(
          saved,
          saved.chatId.equalsExp(previewMessage.chatId) &
              saved.stanzaId.equalsExp(previewMessage.stanzaID) &
              saved.hasAttachment.equalsExp(hasAttachment),
        ),
      ])
      ..addColumns([
        previewMessage.timestamp,
        previewMessage.retracted,
        previewMessage.edited,
        previewMessage.rfc822BodyStatus,
        previewMessage.subject,
        uncachedBody,
        previewMessage.chatId,
        previewMessage.stanzaID,
        previewMessage.senderJid,
        previewMessage.senderRealJid,
        hasFingerprint,
        previewMessage.error,
        previewMessage.pseudoMessageType,
        hasAttachment,
        email,
        source,
        if (preparePreviews) needsPreview else sections,
        markedForward,
        inlineHtml,
        taskData,
        metadata.filename,
      ]);
    return query.map((row) {
      final projected = readChat(row);
      final timestamp = row.read(previewMessage.timestamp);
      if (timestamp == null) return projected;
      final task = row.read(taskData);
      final taskTitle = task == null
          ? null
          : CalendarTaskIcsMessage.tryParse(
              jsonDecode(task) as Map<String, dynamic>,
            )?.task.title;
      final error = row.readWithConverter(previewMessage.error)!;
      final retracted = row.read(previewMessage.retracted)!;
      final isEmail = row.read(email)!;
      MessageTransport? failedTransport;
      if (!retracted &&
          error.isSendFailure(hasOmemoFingerprint: row.read(hasFingerprint)!) &&
          Message.senderIsAccount(
            accountJid: projected.accountJid,
            senderJid: row.read(previewMessage.senderJid)!,
            senderRealJid: row.read(previewMessage.senderRealJid),
            email: isEmail,
          )) {
        failedTransport = isEmail
            ? MessageTransport.email
            : MessageTransport.xmpp;
      }
      final attachment = row.read(hasAttachment)!
          ? (filename: row.read(metadata.filename))
          : null;
      final cached = row.readTableOrNull(saved);
      if (cached != null) {
        return projected.copyWith(
          latestMessage: ChatMessagePreview.storedEmail(
            timestamp: timestamp,
            kind: cached.kind,
            subject: cached.subject,
            body: cached.body,
            error: error,
            failedTransport: failedTransport,
            filename: attachment?.filename,
            taskTitle: taskTitle,
            searchSubject: cached.searchSubject,
            searchBody: cached.searchBody,
            searchOriginal: cached.searchOriginal,
          ),
        );
      }
      final textSource = EmailTextSource.fromStoredName(row.read(source));
      final subject = row.read(previewMessage.subject);
      final body = row.read(uncachedBody);
      final emailSections = preparePreviews ? null : row.read(sections);
      if (preparePreviews &&
          isEmail &&
          !retracted &&
          (row.read(needsPreview) == true ||
              EmailTextSource.hasLegacyHtml(body ?? '', textSource))) {
        final id = (
          chatId: row.read(previewMessage.chatId)!,
          stanzaId: row.read(previewMessage.stanzaID)!,
        );
        return projected.copyWith(
          latestMessage: ChatMessagePreview.pendingEmail(
            id: id,
            hasAttachment: attachment != null,
            timestamp: timestamp,
            subject: subject,
            body: body,
            source: textSource,
            filename: attachment?.filename,
            taskTitle: taskTitle,
            error: error,
            failedTransport: failedTransport,
          ),
        );
      }
      return projected.copyWith(
        latestMessage: ChatMessagePreview.fromRow(
          timestamp: timestamp,
          retracted: retracted,
          edited: row.read(previewMessage.edited)!,
          hydrated:
              row
                  .readWithConverter(previewMessage.rfc822BodyStatus)
                  ?.isHydrated ==
              true,
          email: isEmail,
          subject: subject,
          body: body,
          html: row.read(inlineHtml),
          textSource: textSource,
          markedForward: row.read(markedForward) == true,
          sections: emailSections == null
              ? null
              : jsonDecode(emailSections) as List<dynamic>?,
          htmlPreviews: _htmlPreviews,
          type: row.readWithConverter<PseudoMessageType?, int>(
            previewMessage.pseudoMessageType,
          ),
          error: error,
          failedTransport: failedTransport,
          taskTitle: taskTitle,
          attachment: attachment,
        ),
      );
    });
  }

  Selectable<Chat> _orderedRangeQuery({required int start, required int end}) {
    if (end > start) {
      return _orderedQuery(
        predicate: table.provisional.equals(false),
        limit: end - start,
        offset: start,
      );
    }
    return _orderedQuery(predicate: table.provisional.equals(false));
  }

  Stream<Chat?> watchOne(String jid) => _orderedQuery(
    predicate: table.chatId.equals(jid),
  ).watchSingleOrNull().distinct();

  @override
  Future<Chat?> selectOne(String value) =>
      _orderedQuery(predicate: table.chatId.equals(value)).getSingleOrNull();

  Future<List<Chat>> selectForJids(List<String> jids) {
    if (jids.isEmpty) return Future.value(const []);
    final ids = Variable.withString(
      jsonEncode(jids),
    ).jsonEach(attachedDatabase);
    return _orderedQuery(
      predicate: table.chatId.isInQuery(
        selectOnly(ids)..addColumns([ids.value]),
      ),
    ).get();
  }

  Future<Chat?> selectOpen() => _orderedQuery(
    predicate: table.open.equals(true) & table.provisional.equals(false),
  ).getSingleOrNull();

  Future<Chat?> selectAccountChat({
    required String accountJid,
    required String peerJid,
    ChatType? type,
    bool includeListDetails = true,
  }) {
    final identity =
        table.accountJid.equals(accountJid) &
        table.peerJid.equals(peerJid) &
        (type == null ? const Constant(true) : table.type.equals(type.index));
    if (includeListDetails) {
      return _orderedQuery(predicate: identity).getSingleOrNull();
    }
    return (select(table)..where((_) => identity)).getSingleOrNull();
  }

  Future<List<Chat>> closeOpen() =>
      (update(table)..where((table) => table.open.equals(true))).writeReturning(
        const ChatsCompanion(
          open: Value(false),
          chatState: Value(mox.ChatState.gone),
        ),
      );

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((item) => item.chatId.equals(value))).go();
}
