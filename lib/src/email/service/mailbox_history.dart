// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers
part of 'package:axichat/src/email/service/email_service.dart';

extension _MailboxImport on EmailService {
  static const _legacyInboxOnlyKey = 'ui.axichat.history_inbox_only';

  Future<void> _runMailboxImport(
    String inputAddress,
    int limit, {
    String? sentFolder,
    String? confirmAlias,
    bool chooseSentFolder = false,
    bool live = false,
    int? pollAccountId,
  }) async {
    if (!HistoryImports.limits.contains(limit)) {
      throw ArgumentError.value(limit);
    }
    final address = validatedEmailAddress(inputAddress);
    if (address == null) throw const HistoryImportUnavailable();
    final scope = _activeCredentialScope;
    if (scope == null) throw const HistoryImportUnavailable();
    final epoch = _existingHistoryImportSessionOperationId;
    final source = HistorySource(MessageTransport.email, address);
    late _EmailAccountBinding account;
    late XmppDatabase db;
    late int id;
    late int operationId;
    final lease = const Uuid().v4();
    int? leasedAccount;
    MailboxHistory? manual;
    var background = false;
    List<String> aliases = const [];
    Future<void> bind() async {
      if (epoch != _existingHistoryImportSessionOperationId ||
          scope != _activeCredentialScope) {
        throw const HistoryImportUnavailable();
      }
      account = await _accountBindingForAddress(address);
      id = account.deltaAccountId;
      operationId = _existingHistoryImportAccountOperationId(id);
      db = await _databaseBuilder();
    }

    void check() {
      if (!_isExistingHistoryImportAccountCurrent(
        scope: scope,
        sessionOperationId: epoch,
        accountId: id,
        accountOperationId: operationId,
      )) {
        throw const HistoryImportUnavailable();
      }
    }

    void checkPoll() {
      check();
      if (pollAccountId == null) return;
      if (pollAccountId != id) throw const HistoryImportUnavailable();
      if (id == principalDeltaAccountId && !_mailAppVisible) {
        throw const HistoryImportPaused();
      }
      if (!_canCheckMailbox(id)) throw const HistoryImportUnavailable();
    }

    Future<Map<String, dynamic>> read(Map<String, Object?> request) async {
      checkPoll();
      leasedAccount = id;
      final result = jsonDecode(
        await _transport.fetchMailboxHistory(
          accountId: id,
          request: {...request, 'lease': lease},
        ),
      );
      check();
      if (result is! Map<String, dynamic>) {
        throw const FormatException('Invalid mailbox result');
      }
      return result;
    }

    Future<MailboxHistory> resumeSentWindow(
      MailboxHistory saved, {
      bool requestFolder = false,
    }) async {
      final oldest = await db.oldestLoadedEmail(id, address);
      final cutoff = saved.cutoff;
      final window = saved.copyWith(
        phase: requestFolder
            ? MailboxHistoryPhase.requestFolder
            : MailboxHistoryPhase.folders,
        background: false,
        live: false,
        extendSent: false,
        cutoff: Value(
          oldest == null || (cutoff != null && cutoff < oldest)
              ? cutoff
              : oldest,
        ),
        sentChecked: 0,
        sentTotal: const Value(null),
      );
      check();
      await db.writeMailboxHistory(window);
      return window;
    }

    if (live) {
      await bind();
      check();
      final old = await db.readMailboxHistory(id, address);
      check();
      manual = old;
      if (old?.phase == MailboxHistoryPhase.requestFolder) {
        historyImports.restoreProgress(
          _mailboxProgress(source, old!, HistoryStage.paused),
        );
        return;
      }
      if (old?.phase == MailboxHistoryPhase.chooseFolder &&
          old?.folder != null &&
          historyImports.progress.any(
            (p) => p.source == source && p.stage == HistoryStage.chooseFolder,
          )) {
        return;
      }
      if (old != null &&
          old.phase != MailboxHistoryPhase.idle &&
          old.phase != MailboxHistoryPhase.chooseFolder &&
          !old.live) {
        historyImports.restoreProgress(
          _mailboxProgress(source, old, HistoryStage.paused),
        );
        if (id != principalDeltaAccountId &&
            (old.folder == null || old.validity == null)) {
          return;
        }
      }
      if (old == null &&
          (await _readExistingHistoryImportJournal(
                    scope: scope,
                    accountId: id,
                  ) !=
                  null ||
              (_pendingExistingHistoryImportAccountIds.contains(id)))) {
        return;
      }
    }
    var starting = true;
    try {
      await historyImports.runMailbox(
        source,
        limit,
        () => _trackAppDatabaseOperation(() async {
          MailboxHistory? checkpoint;
          Never fail(Exception error, StackTrace trace) {
            if (SafeLogging.historyDiagnosticsEnabled) {
              final category = switch (error) {
                DeltaOperationException(message: 'Mailbox history timed out') ||
                TimeoutException() => 'timeout',
                DeltaOperationException(message: 'Canceled') => 'cancelled',
                DeltaSafeException() => DeltaChatExceptionMapper.fromDeltaSafe(
                  error,
                  operation: 'mailbox history',
                ).code.name,
                SqliteException() => 'sqlite-${error.extendedResultCode}',
                _ => error.runtimeType.toString(),
              };
              SafeLogging.traceHistory(
                'mailbox failed category=$category phase=${checkpoint?.phase.name ?? 'setup'} '
                'inbox=${checkpoint?.inboxChecked} sent=${checkpoint?.sentChecked} '
                'limit=${checkpoint?.allowance ?? limit} live=$live',
              );
            }
            Error.throwWithStackTrace(const HistoryImportUnavailable(), trace);
          }

          try {
            if (starting && !live) await bind();
            checkPoll();
            if (starting) {
              var saved = await db.readMailboxHistory(id, address);
              if (chooseSentFolder || (sentFolder != null && saved == null)) {
                final previous =
                    saved ??
                    await db.readMailboxHistory(id, address, background: true);
                final window =
                    saved ??
                    MailboxHistory(
                      accountId: id,
                      address: address,
                      background: false,
                      phase: MailboxHistoryPhase.idle,
                      allowance: limit,
                      inboxCursor: null,
                      extendSent: false,
                      live: false,
                      folder: previous?.folder,
                      validity: previous?.validity,
                      indexedThrough: previous?.indexedThrough ?? 0,
                      liveAfter: previous?.liveAfter,
                      inboxChecked: 0,
                      sentChecked: 0,
                      added: 0,
                      unplaced: 0,
                    );
                saved = await resumeSentWindow(window, requestFolder: true);
              }
              if (live && saved?.phase == MailboxHistoryPhase.requestFolder) {
                return _mailboxProgress(source, saved!, HistoryStage.paused);
              }
              final legacyInboxOnly =
                  await _transport.getCoreConfig(
                    _legacyInboxOnlyKey,
                    accountId: id,
                  ) ==
                  '1';
              check();
              manual = saved;
              if (saved != null &&
                  switch (saved.phase) {
                    MailboxHistoryPhase.idle =>
                      legacyInboxOnly ||
                          chooseSentFolder ||
                          sentFolder != null ||
                          (live && saved.folder == null),
                    MailboxHistoryPhase.chooseFolder => saved.live,
                    _ => false,
                  }) {
                manual = await resumeSentWindow(saved);
              } else {
                background = saved == null
                    ? live ||
                          confirmAlias != null ||
                          sentFolder != null ||
                          chooseSentFolder
                    : live && saved.phase != MailboxHistoryPhase.chooseFolder;
              }
              if (legacyInboxOnly) {
                check();
                await _transport.setCoreConfig(
                  key: _legacyInboxOnlyKey,
                  value: '0',
                  accountId: id,
                );
              }
            }
            final savedImport = manual;
            final pendingManualSnapshot =
                background &&
                    savedImport != null &&
                    !savedImport.live &&
                    savedImport.phase != MailboxHistoryPhase.idle &&
                    savedImport.folder != null &&
                    savedImport.validity == null
                ? savedImport
                : null;
            var loaded = starting && !background
                ? manual
                : await db.readMailboxHistory(
                    id,
                    address,
                    background: background,
                  );
            if (starting && background && manual != null) {
              final saved = manual!;
              if (pendingManualSnapshot != null &&
                  (loaded?.folder != saved.folder ||
                      loaded?.validity == null)) {
                return _mailboxProgress(source, saved, HistoryStage.paused);
              }
              if (saved.folder != null &&
                  (loaded == null || loaded.folder != saved.folder)) {
                loaded = saved.copyWith(
                  background: true,
                  live: true,
                  phase: MailboxHistoryPhase.idle,
                  indexedThrough: saved.indexedThrough > 0
                      ? saved.indexedThrough
                      : (saved.liveAfter ?? 0),
                );
              }
            }
            check();
            if (starting) {
              starting = false;
              if (confirmAlias != null) {
                final alias = validatedEmailAddress(confirmAlias);
                final state = loaded;
                if (state == null || alias == null) {
                  throw const HistoryImportUnavailable();
                }
                switch (state.phase) {
                  case MailboxHistoryPhase.idle:
                    break;
                  case MailboxHistoryPhase.snapshot:
                  case MailboxHistoryPhase.scan:
                  case MailboxHistoryPhase.sent:
                    if (!state.background) {
                      throw const HistoryImportUnavailable();
                    }
                  default:
                    throw const HistoryImportUnavailable();
                }
                final folder = state.folder;
                if (folder == null) throw const HistoryImportUnavailable();
                final snapshot = await read({
                  'mode': 'snapshot',
                  'folder': folder,
                });
                final generation = snapshot['validity'];
                if (generation is! int || generation < 1) {
                  throw const HistoryImportUnavailable();
                }
                await db.transaction(() async {
                  check();
                  await db.confirmHistoryAlias(
                    state.copyWith(validity: Value(generation)),
                    alias,
                  );
                  loaded = state.copyWith(
                    phase: MailboxHistoryPhase.snapshot,
                    live: false,
                    sentChecked: 0,
                    sentTotal: const Value(null),
                    unplaced: 0,
                    added: 0,
                  );
                  await db.writeMailboxHistory(loaded!);
                });
              }
              aliases = await db.confirmedHistoryAliases(id, address);
              await _requireDeltaDownloadLimit(accountIds: [id]);
              await _transport.setCoreConfig(
                key: EmailService._showEmailsConfigKey,
                value: EmailService._showEmailsAllValue,
                accountId: id,
              );
              if (loaded == null ||
                  loaded!.phase == MailboxHistoryPhase.idle ||
                  (!live &&
                      loaded!.live &&
                      loaded!.phase != MailboxHistoryPhase.chooseFolder &&
                      loaded!.phase != MailboxHistoryPhase.folders)) {
                final saved = loaded;
                final legacy = saved?.inboxCursor == null
                    ? await _transport.getCoreConfig(
                        'ui.axichat.inbox_history_cursor',
                        accountId: id,
                      )
                    : saved!.inboxCursor;
                final repair = live && loaded == null;
                final encoded = legacy == null || legacy.isEmpty
                    ? null
                    : legacy;
                final exhausted =
                    encoded != null &&
                    _mailboxCursor(jsonDecode(encoded)).last == 0;
                final oldest = await db.oldestLoadedEmail(id, address);
                loaded = MailboxHistory(
                  accountId: id,
                  address: address,
                  background: background,
                  phase: chooseSentFolder || sentFolder != null
                      ? MailboxHistoryPhase.folders
                      : live
                      ? (loaded?.folder == null
                            ? MailboxHistoryPhase.folders
                            : MailboxHistoryPhase.snapshot)
                      : MailboxHistoryPhase.inbox,
                  allowance: limit,
                  inboxCursor: encoded,
                  extendSent: !live && exhausted,
                  live: live && !repair,
                  folder: loaded?.folder,
                  validity: loaded?.validity,
                  indexedThrough: loaded?.indexedThrough ?? 0,
                  liveAfter: loaded?.liveAfter,
                  cutoff: oldest,
                  inboxChecked: 0,
                  sentChecked: 0,
                  added: 0,
                  unplaced: 0,
                );
                checkPoll();
                await db.writeMailboxHistory(loaded!);
                if (!live) {
                  await _deleteExistingHistoryImportJournal(
                    scope: scope,
                    accountId: id,
                  );
                }
              }
            }
            if (background &&
                loaded?.phase == MailboxHistoryPhase.folders &&
                manual?.phase == MailboxHistoryPhase.idle) {
              background = false;
              loaded = await resumeSentWindow(manual!);
            }
            final state = loaded;
            if (state == null) throw const HistoryImportUnavailable();
            checkpoint = state;
            if (SafeLogging.historyDiagnosticsEnabled) {
              SafeLogging.traceHistory(
                'mailbox page phase=${state.phase.name} inbox=${state.inboxChecked} '
                'sent=${state.sentChecked} limit=${state.allowance} live=$live '
                'savedCursor=${state.inboxCursor != null}',
              );
            }
            var next = state;
            List<String> choices = const [];
            List<String> designatedSentFolders = const [];
            ({int checked, int total})? sentIndex;
            var stage = HistoryStage.checking;
            switch (state.phase) {
              case MailboxHistoryPhase.idle:
                throw const HistoryImportUnavailable();
              case MailboxHistoryPhase.inbox:
                final remaining = state.allowance - state.inboxChecked;
                final result = await read({
                  'mode': 'inbox',
                  'limit': min(25, remaining),
                  'cursor': state.inboxCursor == null
                      ? null
                      : jsonDecode(state.inboxCursor!),
                });
                final cursor = _mailboxCursor(result['cursor']);
                final messages = result['messages'] as List;
                final end = result['complete'] == true;
                if (messages.length > min(25, remaining) ||
                    !end && messages.isEmpty) {
                  throw const HistoryImportUnavailable();
                }
                final done =
                    end ||
                    state.inboxChecked + messages.length == state.allowance;
                await db.transaction(() async {
                  final counts = await _placeMailboxMessages(
                    db,
                    account,
                    messages,
                    check,
                  );
                  next = state.copyWith(
                    inboxCursor: Value(jsonEncode(cursor)),
                    inboxChecked: state.inboxChecked + messages.length,
                    added: state.added + counts.added,
                    unplaced: state.unplaced + counts.unplaced,
                    extendSent:
                        end && state.inboxChecked == 0 && messages.isEmpty,
                    cutoff: Value(await db.oldestLoadedEmail(id, address)),
                    phase: done
                        ? (state.folder == null
                              ? MailboxHistoryPhase.folders
                              : MailboxHistoryPhase.snapshot)
                        : MailboxHistoryPhase.inbox,
                  );
                  check();
                  await db.writeMailboxHistory(next);
                });
              case MailboxHistoryPhase.requestFolder:
              case MailboxHistoryPhase.chooseFolder:
              case MailboxHistoryPhase.folders:
                stage = HistoryStage.indexingSent;
                final available = await read({'mode': 'folders'});
                final folders = (available['folders'] as List).cast<String>();
                final designated = (available['designated'] as List)
                    .cast<String>();
                var chosen = sentFolder;
                if (chosen == null &&
                    state.phase != MailboxHistoryPhase.requestFolder &&
                    !chooseSentFolder &&
                    !(state.folder != null &&
                        state.phase == MailboxHistoryPhase.chooseFolder)) {
                  chosen = designated.singleOrNull;
                }
                if (folders.isEmpty) {
                  next = state.copyWith(
                    phase: MailboxHistoryPhase.idle,
                    folder: const Value(null),
                    validity: const Value(null),
                    indexedThrough: 0,
                    liveAfter: const Value(null),
                  );
                  await db.writeMailboxHistory(next);
                  if (!live && !state.background && state.inboxCursor != null) {
                    await _completeExistingHistoryImport(
                      scope: scope,
                      accountIds: [id],
                      source: _EmailSyncSource.bootstrapComplete,
                      updatePrompt: id == principalDeltaAccountId,
                    );
                  }
                  stage = HistoryStage.sentUnavailable;
                } else if (chosen == null || !folders.contains(chosen)) {
                  choices = folders;
                  designatedSentFolders = designated;
                  next = state.copyWith(
                    phase: state.phase == MailboxHistoryPhase.requestFolder
                        ? MailboxHistoryPhase.requestFolder
                        : MailboxHistoryPhase.chooseFolder,
                  );
                  await db.writeMailboxHistory(next);
                  stage = HistoryStage.chooseFolder;
                } else {
                  next = state.copyWith(
                    folder: Value(chosen),
                    validity: chosen == state.folder
                        ? Value(state.validity)
                        : const Value(null),
                    indexedThrough: chosen == state.folder
                        ? state.indexedThrough
                        : 0,
                    liveAfter: chosen == state.folder
                        ? Value(state.liveAfter)
                        : const Value(null),
                    phase: MailboxHistoryPhase.snapshot,
                  );
                  await db.writeMailboxHistory(next);
                }
              case MailboxHistoryPhase.snapshot:
                stage = HistoryStage.indexingSent;
                final snapshot = await read({
                  'mode': 'snapshot',
                  'folder': state.folder!,
                });
                if (snapshot['missingFolder'] == true) {
                  if (pendingManualSnapshot != null) {
                    return _mailboxProgress(
                      source,
                      pendingManualSnapshot,
                      HistoryStage.paused,
                    );
                  }
                  next = state.copyWith(
                    folder: const Value(null),
                    validity: const Value(null),
                    indexedThrough: 0,
                    liveAfter: const Value(null),
                    sentChecked: 0,
                    sentTotal: const Value(null),
                    phase: MailboxHistoryPhase.folders,
                  );
                  await db.writeMailboxHistory(next);
                  break;
                }
                final validity = snapshot['validity'] as int;
                final upper = snapshot['upper'] as int;
                final same = state.validity == validity;
                final oldUpper = same ? state.indexedThrough : 0;
                if (state.live && same && upper == oldUpper) {
                  next = state.copyWith(phase: MailboxHistoryPhase.idle);
                  await db.writeMailboxHistory(next);
                  stage = HistoryStage.more;
                  break;
                }
                next = state.copyWith(
                  live: state.live && (same || state.validity == null),
                  validity: Value(validity),
                  upper: Value(upper),
                  sentChecked: 0,
                  sentTotal: const Value(null),
                  beforeUid: Value(upper + 1),
                  indexedThrough: oldUpper,
                  liveAfter: Value(
                    same
                        ? state.liveAfter!
                        : state.validity == null
                        ? upper
                        : 0,
                  ),
                  phase: MailboxHistoryPhase.scan,
                );
                await db.writeMailboxHistory(next);
              case MailboxHistoryPhase.scan:
                stage = HistoryStage.indexingSent;
                final result = await read({
                  'mode': 'index',
                  'folder': state.folder!,
                  'validity': state.validity!,
                  'before': state.beforeUid!,
                  'after': state.indexedThrough,
                  'upper': state.upper!,
                });
                if (result['missingFolder'] == true) {
                  await db.writeMailboxHistory(
                    state.copyWith(phase: MailboxHistoryPhase.snapshot),
                  );
                  break;
                }
                if (result['changed'] == true) {
                  await db.writeMailboxHistory(
                    state.copyWith(phase: MailboxHistoryPhase.snapshot),
                  );
                  throw const HistoryImportUnavailable();
                }
                if (result case {
                  'indexed': final int checked,
                  'indexTotal': final int total,
                }) {
                  if (checked < 0 || checked > total) {
                    throw const FormatException(
                      'Invalid Sent indexing progress',
                    );
                  }
                  sentIndex = (checked: checked, total: total);
                }
                final entries = <SentHistoryEntry>[];
                for (final item in result['entries'] as List) {
                  if (item case [final int uid, final int stamp]) {
                    entries.add(
                      SentHistoryEntry(
                        accountId: id,
                        address: address,
                        folder: state.folder!,
                        validity: state.validity!,
                        uid: uid,
                        stamp: stamp,
                        handled: false,
                      ),
                    );
                  } else {
                    throw const FormatException('Invalid Sent entry');
                  }
                }
                final cursor = _mailboxCursor(result['cursor']);
                await db.transaction(() async {
                  await db.indexSentEntries(entries);
                  next = state.copyWith(beforeUid: Value(cursor.last as int));
                  if (sentIndex case final index?) {
                    next = next.copyWith(
                      sentChecked: index.checked,
                      sentTotal: Value(index.total),
                    );
                  }
                  if (result['complete'] == true) {
                    int? cutoff = state.cutoff;
                    if (!state.live && (state.extendSent || cutoff == null)) {
                      final older = await db.olderSentBoundary(
                        state,
                        state.allowance,
                      );
                      if (older != null && (cutoff == null || older < cutoff)) {
                        cutoff = older;
                      }
                    }
                    next = next.copyWith(
                      cutoff: Value(cutoff),
                      indexedThrough: state.upper!,
                      sentChecked: 0,
                      phase: MailboxHistoryPhase.sent,
                    );
                    next = next.copyWith(
                      sentTotal: Value(await db.countSentEntries(next)),
                    );
                  }
                  check();
                  await db.writeMailboxHistory(next);
                });
              case MailboxHistoryPhase.sent:
                stage = HistoryStage.importingSent;
                final pending = await db.nextSentEntries(state, 25);
                if (pending.isEmpty) {
                  next = state.copyWith(phase: MailboxHistoryPhase.idle);
                  if (!live && !state.background && state.inboxCursor != null) {
                    await _completeExistingHistoryImport(
                      scope: scope,
                      accountIds: [id],
                      source: _EmailSyncSource.bootstrapComplete,
                      updatePrompt: id == principalDeltaAccountId,
                    );
                  }
                  check();
                  await db.writeMailboxHistory(next);
                  stage = HistoryStage.more;
                } else {
                  final uids = pending.map((r) => r.uid).toList();
                  final result = await read({
                    'mode': 'sent',
                    'folder': state.folder!,
                    'validity': state.validity!,
                    'uids': uids,
                    'aliases': aliases,
                  });
                  if (result['missingFolder'] == true) {
                    await db.writeMailboxHistory(
                      state.copyWith(phase: MailboxHistoryPhase.snapshot),
                    );
                    break;
                  }
                  if (result['changed'] == true) {
                    await db.writeMailboxHistory(
                      state.copyWith(
                        phase: MailboxHistoryPhase.snapshot,
                        sentChecked: 0,
                        sentTotal: const Value(null),
                      ),
                    );
                    throw const HistoryImportUnavailable();
                  }
                  await db.transaction(() async {
                    final envelopes = <Object?>[];
                    final reviewing = <int>{};
                    for (final value in result['messages'] as List) {
                      if (value case {
                        'uid': final int uid,
                        'alias': final String input,
                      }) {
                        final alias = validatedEmailAddress(input);
                        if (!uids.contains(uid) || !reviewing.add(uid)) {
                          throw const FormatException('Invalid Sent alias');
                        }
                        if (alias != null) {
                          await db.flagHistoryAlias(state, uid, alias);
                        }
                      } else {
                        envelopes.add(value);
                      }
                    }
                    final counts = await _placeMailboxMessages(
                      db,
                      account,
                      envelopes,
                      check,
                    );
                    await db.finishSentEntries(state, uids);
                    next = state.copyWith(
                      sentChecked: state.sentChecked + uids.length,
                      added: state.added + counts.added,
                      unplaced:
                          state.unplaced + counts.unplaced + reviewing.length,
                    );
                    check();
                    await db.writeMailboxHistory(next);
                  });
                }
            }
            check();
            var sentCoverage = HistoryCoverage.unknown;
            if (!next.background &&
                !next.live &&
                next.folder != null &&
                next.validity != null &&
                next.liveAfter != null &&
                next.beforeUid == 0) {
              if (next.sentTotal case final int total
                  when total > next.sentChecked) {
                sentCoverage = HistoryCoverage.more;
              } else {
                sentCoverage = await db.olderSentBoundary(next, 1) != null
                    ? HistoryCoverage.more
                    : HistoryCoverage.exhausted;
              }
            }
            check();
            return _mailboxProgress(
              source,
              next,
              stage,
              folders: choices,
              designatedSentFolders: designatedSentFolders,
              sentIndex: sentIndex,
              sentCoverage: sentCoverage,
              aliases: next.phase == MailboxHistoryPhase.idle
                  ? await db.pendingHistoryAliases(next)
                  : const [],
            );
          } on HistoryImportUnavailable catch (error, trace) {
            fail(error, trace);
          } on TimeoutException catch (error, trace) {
            fail(error, trace);
          } on DeltaSafeException catch (error, trace) {
            fail(error, trace);
          } on EmailServiceException catch (error, trace) {
            fail(error, trace);
          } on EmailProvisioningException catch (error, trace) {
            fail(error, trace);
          } on EmailDeltaWorkerRuntimeException catch (error, trace) {
            fail(error, trace);
          } on DeltaChatException catch (error, trace) {
            fail(error, trace);
          } on SqliteException catch (error, trace) {
            fail(error, trace);
          } on DriftRemoteException catch (error, trace) {
            if (error.remoteCause case final SqliteException cause) {
              fail(cause, trace);
            }
            rethrow;
          } on FormatException catch (error, trace) {
            fail(error, trace);
          }
        }),
        live: live,
        onAutomaticPause: !live && pollAccountId != null
            ? () {
                _initialInboxImports[pollAccountId] =
                    _InitialInboxImport.waitingForForeground;
              }
            : null,
        preserveProgress:
            live &&
            manual != null &&
            manual.phase != MailboxHistoryPhase.idle &&
            manual.phase != MailboxHistoryPhase.chooseFolder,
      );
    } finally {
      final accountId = leasedAccount;
      if (accountId != null &&
          _isExistingHistoryImportAccountCurrent(
            scope: scope,
            sessionOperationId: epoch,
            accountId: accountId,
            accountOperationId: operationId,
          )) {
        try {
          await _transport.fetchMailboxHistory(
            accountId: accountId,
            request: {'mode': 'close', 'lease': lease},
          );
        } on DeltaSafeException catch (error) {
          _log.fine('Closing history connection', error);
        } on EmailDeltaWorkerRuntimeException catch (error) {
          _log.fine('Closing history connection', error);
        }
      }
    }
  }

  HistoryProgress _mailboxProgress(
    HistorySource source,
    MailboxHistory next,
    HistoryStage stage, {
    List<String> folders = const [],
    List<String> designatedSentFolders = const [],
    ({int checked, int total})? sentIndex,
    List<String> aliases = const [],
    HistoryCoverage sentCoverage = HistoryCoverage.unknown,
  }) {
    final inboxCoverage = _mailboxInboxCoverage(next);
    return HistoryProgress(
      source,
      next.allowance,
      stage == HistoryStage.more &&
              inboxCoverage == HistoryCoverage.exhausted &&
              sentCoverage == HistoryCoverage.exhausted
          ? HistoryStage.exhausted
          : stage,
      next.inboxChecked,
      next.added,
      total:
          !next.background &&
              !next.live &&
              next.inboxCursor != null &&
              next.phase != MailboxHistoryPhase.inbox
          ? next.inboxChecked
          : null,
      sentChecked: next.sentChecked,
      sentTotal: next.sentTotal,
      sentIndex:
          next.phase == MailboxHistoryPhase.scan && next.sentTotal != null
          ? (checked: next.sentChecked, total: next.sentTotal!)
          : sentIndex,
      unplaced: next.unplaced,
      sentFolder: next.folder,
      folders: folders,
      designatedSentFolders: designatedSentFolders,
      aliases: aliases,
      live: next.background || next.live,
      inboxCoverage: inboxCoverage,
      sentCoverage: sentCoverage,
      cutoff: next.cutoff == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              next.cutoff! * 1000,
              isUtc: true,
            ),
    );
  }

  HistoryCoverage _mailboxInboxCoverage(MailboxHistory history) {
    final cursor = history.inboxCursor;
    if (history.background || history.live || cursor == null) {
      return HistoryCoverage.unknown;
    }
    try {
      return _mailboxCursor(jsonDecode(cursor)).last == 0
          ? HistoryCoverage.exhausted
          : HistoryCoverage.more;
    } on FormatException {
      return HistoryCoverage.unknown;
    }
  }

  List<Object> _mailboxCursor(Object? value) {
    if (value case [
      final String folder,
      final int validity,
      final int before,
    ] when folder.isNotEmpty && validity > 0 && before >= 0) {
      return [folder, validity, before];
    }
    throw const FormatException('Invalid mailbox cursor');
  }

  Future<({int added, int unplaced})> _placeMailboxMessages(
    XmppDatabase db,
    _EmailAccountBinding account,
    List<dynamic> envelopes,
    void Function() check,
  ) async {
    final consumer = _deltaConsumerForAccount(account.deltaAccountId);
    final touched = <String>{};
    var added = 0, unplaced = 0;
    for (final envelope in envelopes) {
      if (envelope == null) {
        unplaced++;
        continue;
      }
      if (envelope is! List) {
        throw const FormatException('Invalid mailbox envelope');
      }
      var inserted = false, placed = false;
      for (final id in envelope.cast<int>()) {
        check();
        final result = await consumer.hydrateMessage(
          id,
          deferRfc822BodyContent: true,
          providerHistory: true,
        );
        if (result == null) throw const HistoryImportUnavailable();
        final chatId = result.chatId;
        if (chatId == null || !result.affectsUserChat) continue;
        final message = await db.getMessageByDeltaId(
          id,
          deltaAccountId: account.deltaAccountId,
        );
        if (message == null) continue;
        final chat = await db.getStoredChat(chatId);
        if (chat == null ||
            message.chatId != chatId ||
            !chat.supportsEmail ||
            !sameNormalizedAddressValue(chat.accountJid, account.address)) {
          throw const HistoryImportUnavailable();
        }
        if (touched.add(chatId)) {
          await db.updateChat(
            chatId: chatId,
            changes: const ChatsCompanion(
              providerInboxHistory: Value(true),
              provisional: Value(false),
            ),
          );
        }
        placed = true;
        if (result.saveResult?.change == MessageSaveChange.inserted) {
          inserted = true;
        }
      }
      if (inserted) added++;
      if (envelope.isNotEmpty && !placed) unplaced++;
    }
    for (final chatId in touched) {
      await db.repairChatSummaryFromMessages(chatId);
    }
    check();
    return (added: added, unplaced: unplaced);
  }
}
