// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:stream_transform/stream_transform.dart';

const downTime = Duration(milliseconds: 100);

EventTransformer<E> blocThrottle<E>(Duration duration) =>
    (events, mapper) => droppable<E>().call(events.throttle(duration), mapper);

EventTransformer<E> blocDebounce<E>(Duration duration) =>
    (events, mapper) => droppable<E>().call(events.debounce(duration), mapper);

EventTransformer<E> dedupeConcurrentBy<E, K>(K Function(E event) keyOf) {
  final Set<K> activeKeys = <K>{};
  return (events, mapper) => events
      .where((E event) => activeKeys.add(keyOf(event)))
      .concurrentAsyncExpand((E event) async* {
        final K key = keyOf(event);
        try {
          yield* mapper(event);
        } finally {
          activeKeys.remove(key);
        }
      });
}
