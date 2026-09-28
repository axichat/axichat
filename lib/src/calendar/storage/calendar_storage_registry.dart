// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logging/logging.dart';

class CalendarStorageRegistry implements Storage {
  CalendarStorageRegistry({required Storage fallback})
    : _fallback = fallback,
      _log = Logger('CalendarStorageRegistry');

  Storage _fallback;
  final Logger _log;
  final Map<String, Storage> _prefixToStorage = {};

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
  Future<void> write(String key, dynamic value) =>
      _storageFor(key).write(key, value);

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
