// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:drift/drift.dart';

@DataClassName('MeetingEntry')
@TableIndex(
  name: 'meeting_identity',
  columns: {#deltaAccountId, #uid},
  unique: true,
)
class Meetings extends Table {
  TextColumn get meetingKey => text()();

  IntColumn get deltaAccountId => integer()();

  TextColumn get uid => text()();

  TextColumn get organizerAddress => text()();

  IntColumn get localRole => integer()();

  IntColumn get lifecycle => integer()();

  IntColumn get responseStatus => integer().nullable()();

  IntColumn get method => integer()();

  IntColumn get sequence => integer()();

  IntColumn get dtstampMillis => integer()();

  TextColumn get canonicalIcs => text()();

  TextColumn get localReminderOverrideJson => text().nullable()();

  TextColumn get sourceCalendarItemId => text().nullable()();

  TextColumn get pendingRecipientAddressesJson =>
      text().withDefault(const Constant('[]'))();

  TextColumn get sourceStanzaId => text().nullable()();

  IntColumn get sourceDeltaMsgId => integer().nullable()();

  TextColumn get sourceChatJid => text().nullable()();

  TextColumn get operationId => text().nullable()();

  TextColumn get operationIcs => text().nullable()();

  IntColumn get warningMask => integer()();

  IntColumn get updatedAtMillis => integer()();

  @override
  Set<Column<Object>> get primaryKey => {meetingKey};
}

@DataClassName('MeetingParticipantEntry')
class MeetingParticipants extends Table {
  TextColumn get meetingKey =>
      text().references(Meetings, #meetingKey, onDelete: KeyAction.cascade)();

  TextColumn get address => text()();

  IntColumn get role => integer().nullable()();

  IntColumn get status => integer().nullable()();

  BoolColumn get rsvp => boolean()();

  IntColumn get lastReplySequence => integer().nullable()();

  IntColumn get lastReplyDtstampMillis => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {meetingKey, address};
}

@DataClassName('MeetingMessageEntry')
@TableIndex(
  name: 'meeting_message_content',
  columns: {#deltaAccountId, #deltaMsgId, #partIndex, #contentHash},
  unique: true,
)
class MeetingMessages extends Table {
  TextColumn get sourceKey => text()();

  TextColumn get meetingKey =>
      text().references(Meetings, #meetingKey, onDelete: KeyAction.cascade)();

  TextColumn get contentHash => text()();

  IntColumn get method => integer()();

  IntColumn get sequence => integer()();

  IntColumn get dtstampMillis => integer()();

  IntColumn get disposition => integer()();

  IntColumn get receivedAtMillis => integer()();

  IntColumn get deltaAccountId => integer()();

  IntColumn get deltaMsgId => integer()();

  IntColumn get partIndex => integer()();

  TextColumn get sourceStanzaId => text().nullable()();

  TextColumn get replyingAttendeeAddress => text().nullable()();

  IntColumn get replyingAttendeeStatus => integer().nullable()();

  IntColumn get warningMask => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {sourceKey};
}

@DataClassName('MeetingScanCursorEntry')
class MeetingScanCursors extends Table {
  IntColumn get deltaAccountId => integer()();

  IntColumn get lastDeltaMsgId => integer()();

  @override
  Set<Column<Object>> get primaryKey => {deltaAccountId};
}
