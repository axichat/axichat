// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

mixin BaseStreamService on XmppBase {
  Stream<List<T>> createPaginatedStream<T, D extends Database>({
    required Future<Stream<List<T>>> Function(D db) watchFunction,
    required Future<List<T>> Function(D db) getFunction,
  }) => _watchLoadedDatabase<List<T>, D>(
    ready: () => isDatabaseReady,
    watch: (db) async {
      final stream = await watchFunction(db);
      final initial = await getFunction(db);
      return stream.startWith(initial);
    },
  );

  Stream<T> createSingleItemStream<T, D extends Database>({
    required Future<Stream<T>> Function(D db) watchFunction,
  }) async* {
    yield* _watchLoadedDatabase<T, D>(
      ready: () => isDatabaseReady,
      watch: watchFunction,
    );
  }

  Stream<T> createSingleStateStoreStream<T>({
    required Future<Stream<T>> Function(XmppStateStore store) watchFunction,
  }) async* {
    yield* _watchLoadedDatabase<T, XmppStateStore>(
      ready: () => isStateStoreReady,
      watch: watchFunction,
    );
  }

  Stream<T> _watchAccountState<T>({
    required String account,
    required RegisteredStateKey key,
    required T Function(Object?) decode,
  }) {
    return createSingleStateStoreStream(
      watchFunction: (store) async => Stream<T>.multi((listener) {
        if (myJid != account) {
          listener.close();
          return;
        }
        final changes = store.watch<Object?>(key: key);
        if (changes == null) {
          listener.addError(XmppAbortedException());
          listener.close();
          return;
        }
        final subscription = changes
            .map(decode)
            .listen(
              listener.add,
              onError: listener.addError,
              onDone: listener.close,
            );
        listener
          ..onCancel = subscription.cancel
          ..onPause = subscription.pause
          ..onResume = subscription.resume
          ..add(decode(store.read(key: key)));
      }),
    );
  }

  Stream<T> _watchLoadedDatabase<T, D extends Database>({
    required bool Function() ready,
    required Future<Stream<T>> Function(D db) watch,
  }) => databaseReloadStream
      .startWith(null)
      .switchMap((_) async* {
        if (!ready()) return;
        try {
          final stream = await _dbOpReturning<D, Stream<T>>(watch);
          yield* stream;
        } on XmppAbortedException {
          return;
        }
      })
      .handleError((_, _) {}, test: (error) => error is XmppAbortedException);
}
