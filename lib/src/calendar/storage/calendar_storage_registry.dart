// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logging/logging.dart';

class CalendarStorageRegistry implements Storage {
  CalendarStorageRegistry({required Storage fallback})
    : _fallback = fallback,
      _log = Logger('CalendarStorageRegistry');

  Storage _fallback;
  final Logger _log;
  final Map<String, Storage> _prefixToStorage = {};
  final _completedWrites =
      StreamController<
        ({Storage storage, String key, Object? value, Object? origin})
      >.broadcast(sync: true);
  final Object _writeOriginKey = Object();

  Future<void> writeConfirmed({
    required Storage storage,
    required String key,
    required Map<String, dynamic> value,
  }) async {
    if (!identical(_storageFor(key), storage)) {
      throw const CalendarStorageException('Calendar storage is unavailable.');
    }
    await write(key, value);
    if (!identical(_storageFor(key), storage)) {
      throw const CalendarStorageException('Calendar storage changed.');
    }
  }

  T withWriteOrigin<T>(Object origin, T Function() action) =>
      runZoned(action, zoneValues: {_writeOriginKey: origin});

  Stream<({Object? value, Object? origin})> completedWritesFor({
    required Storage storage,
    required String key,
  }) => _completedWrites.stream
      .where((write) => identical(write.storage, storage) && write.key == key)
      .map((write) => (value: write.value, origin: write.origin));

  void registerPrefix(String prefix, Storage storage) {
    _log.fine('Registering calendar storage prefix');
    _prefixToStorage[prefix] = storage;
  }

  void unregisterPrefix(String prefix) {
    _log.fine('Unregistering calendar storage prefix');
    _prefixToStorage.remove(prefix);
  }

  bool hasPrefix(String prefix) => _prefixToStorage.containsKey(prefix);

  Storage? storageForPrefix(String prefix) => _prefixToStorage[prefix];

  Storage get fallbackStorage => _fallback;

  void replaceFallbackStorage(Storage storage) {
    _fallback = storage;
  }

  Storage _storageFor(String key) {
    for (final entry in _prefixToStorage.entries) {
      if (key.startsWith(entry.key)) {
        return entry.value;
      }
    }
    return _fallback;
  }

  @override
  dynamic read(String key) => _storageFor(key).read(key);

  @override
  Future<void> write(String key, dynamic value) async {
    final storage = _storageFor(key);
    final origin = Zone.current[_writeOriginKey];
    await storage.write(key, value);
    if (!_completedWrites.isClosed) {
      _completedWrites.add((
        storage: storage,
        key: key,
        value: value,
        origin: origin,
      ));
    }
  }

  @override
  Future<void> delete(String key) => _storageFor(key).delete(key);

  @override
  Future<void> clear() async {
    final processed = <Storage>{};
    for (final storage in _prefixToStorage.values.toList(growable: false)) {
      if (processed.add(storage)) {
        await storage.clear();
      }
    }
    if (processed.add(_fallback)) {
      await _fallback.clear();
    }
  }

  @override
  Future<void> close() async {
    await _completedWrites.close();
    final processed = <Storage>{};
    for (final storage in _prefixToStorage.values.toList(growable: false)) {
      if (processed.add(storage)) {
        await storage.close();
      }
    }
    if (processed.add(_fallback)) {
      await _fallback.close();
    }
  }
}
