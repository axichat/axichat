// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/storage/calendar_state_storage_codec.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:crypto/crypto.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

const String _chatCalendarStorageIdPrefix = 'chat_calendar_';
const String _chatCalendarSyncStatePrefix = 'chat_calendar_sync_v1_';

String chatCalendarStorageId(String chatId) {
  return '$_chatCalendarStorageIdPrefix${_hashChatCalendarJid(chatId)}';
}

String chatCalendarSyncStateKey(String chatId) {
  return '$_chatCalendarSyncStatePrefix${_hashChatCalendarJid(chatId)}';
}

String _hashChatCalendarJid(String jid) {
  final normalized = normalizedAddressValueOrEmpty(jid);
  final bytes = utf8.encode(normalized);
  return sha256.convert(bytes).toString();
}

class ChatCalendarStorage {
  ChatCalendarStorage({Storage? storage, String? storagePrefix})
    : _storage = storage ?? HydratedBloc.storage,
      _storagePrefix = storagePrefix ?? authStoragePrefix;

  final Storage _storage;
  final String _storagePrefix;

  CalendarModel readModel(String chatId) {
    final CalendarState? state = readState(chatId);
    return state?.model ?? CalendarModel.empty();
  }

  CalendarState? readState(String chatId) {
    final raw = _storage.read(_storageToken(chatId));
    if (raw is! Map) {
      return null;
    }
    return CalendarStateStorageCodec.decode(Map<String, dynamic>.from(raw));
  }

  Future<void> writeModel(String chatId, CalendarModel model) async {
    final CalendarState base = readState(chatId) ?? CalendarState.initial();
    final CalendarState updated = base.copyWith(model: model);
    await writeState(chatId, updated);
  }

  Future<void> writeState(String chatId, CalendarState state) async {
    final encoded = CalendarStateStorageCodec.encode(state);
    if (encoded == null) {
      return;
    }
    await _storage.write(_storageToken(chatId), encoded);
  }

  String _storageToken(String chatId) {
    return '$_storagePrefix${chatCalendarStorageId(chatId)}';
  }
}
