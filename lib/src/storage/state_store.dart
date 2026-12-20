// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/storage/database.dart';
import 'package:hive_ce/hive.dart';

abstract class KeyValueDatabase<K, V> implements Database {
  FutureOr<V?> read({required K key});

  Future<bool> write({required K key, required V? value});

  Future<bool> delete({required K key});

  FutureOr<Map<String, V?>> readAll();

  Future<bool> writeAll({required Map<K, V?> data});

  Future<bool> deleteAll();
}

class RegisteredStateKey {
  RegisteredStateKey._(this.value);

  final String value;

  @override
  bool operator ==(Object other) =>
      other is RegisteredStateKey && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

class XmppStateStore implements KeyValueDatabase<RegisteredStateKey, Object> {
  factory XmppStateStore() => _instance ??= XmppStateStore._();

  XmppStateStore._();

  static XmppStateStore? _instance;

  static const boxName = '.axichat.state_store';

  bool get initialized => Hive.isBoxOpen(boxName);

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  static final _registeredKeys = <String, RegisteredStateKey>{};

  static RegisteredStateKey registerKey(String key) {
    return _registeredKeys.putIfAbsent(key, () => RegisteredStateKey._(key));
  }

  Stream<S>? watch<S>({required RegisteredStateKey key}) {
    if (!initialized) return null;
    return _box.watch(key: key.value).map<S>((e) => e.value as S);
  }

  @override
  Object? read({required RegisteredStateKey key}) {
    if (!initialized) return null;
    return _box.get(key.value);
  }

  @override
  Future<bool> write({
    required RegisteredStateKey key,
    required Object? value,
  }) async {
    if (!initialized) return false;
    await _box.put(key.value, value);
    return true;
  }

  @override
  Future<bool> delete({required RegisteredStateKey key}) async {
    if (!initialized) return false;
    await _box.delete(key.value);
    return true;
  }

  @override
  Map<String, Object?> readAll() {
    final result = <String, Object?>{};
    if (!initialized) return result;
    for (final entry in _box.toMap().entries) {
      result[entry.key.toString()] = entry.value;
    }
    return result;
  }

  @override
  Future<bool> writeAll({
    required Map<RegisteredStateKey, Object?> data,
  }) async {
    if (!initialized) return false;
    await _box.putAll(data.map((k, v) => MapEntry(k.value, v)));
    return true;
  }

  @override
  Future<bool> deleteAll() async {
    if (!initialized) return false;
    await _box.deleteAll(_registeredKeys.keys);
    return true;
  }

  @override
  Future<void> close() async {
    if (!initialized) return;
    await _box.close();
    _instance = null;
  }
}
