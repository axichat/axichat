// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

part 'calendar_participant.freezed.dart';
part 'calendar_participant.g.dart';

const int _calendarParticipantRoleTypeId = 61;
const int _calendarParticipantRoleChairField = 0;
const int _calendarParticipantRoleRequiredField = 1;
const int _calendarParticipantRoleOptionalField = 2;
const int _calendarParticipantRoleNonParticipantField = 3;

const int _calendarParticipantStatusTypeId = 62;
const int _calendarParticipantStatusNeedsActionField = 0;
const int _calendarParticipantStatusAcceptedField = 1;
const int _calendarParticipantStatusDeclinedField = 2;
const int _calendarParticipantStatusTentativeField = 3;
const int _calendarParticipantStatusDelegatedField = 4;
const int _calendarParticipantStatusCompletedField = 5;
const int _calendarParticipantStatusInProcessField = 6;

const int _calendarParticipantTypeTypeId = 63;
const int _calendarParticipantTypeIndividualField = 0;
const int _calendarParticipantTypeGroupField = 1;
const int _calendarParticipantTypeResourceField = 2;
const int _calendarParticipantTypeRoomField = 3;
const int _calendarParticipantTypeUnknownField = 4;

const int _calendarOrganizerTypeId = 64;
const int _calendarAttendeeTypeId = 65;

const int _calendarParticipantAddressField = 0;
const int _calendarParticipantCommonNameField = 1;
const int _calendarParticipantDirectoryField = 2;
const int _calendarParticipantSentByField = 3;
const int _calendarParticipantRoleField = 4;
const int _calendarParticipantStatusField = 5;
const int _calendarParticipantTypeField = 6;
const int _calendarParticipantRsvpField = 7;
const int _calendarParticipantDelegatedToField = 8;
const int _calendarParticipantDelegatedFromField = 9;
const int _calendarParticipantMembersField = 10;

const String _participantRoleChairIcs = 'CHAIR';
const String _participantRoleRequiredIcs = 'REQ-PARTICIPANT';
const String _participantRoleOptionalIcs = 'OPT-PARTICIPANT';
const String _participantRoleNonParticipantIcs = 'NON-PARTICIPANT';

const String _participantStatusNeedsActionIcs = 'NEEDS-ACTION';
const String _participantStatusAcceptedIcs = 'ACCEPTED';
const String _participantStatusDeclinedIcs = 'DECLINED';
const String _participantStatusTentativeIcs = 'TENTATIVE';
const String _participantStatusDelegatedIcs = 'DELEGATED';
const String _participantStatusCompletedIcs = 'COMPLETED';
const String _participantStatusInProcessIcs = 'IN-PROCESS';

const String _participantTypeIndividualIcs = 'INDIVIDUAL';
const String _participantTypeGroupIcs = 'GROUP';
const String _participantTypeResourceIcs = 'RESOURCE';
const String _participantTypeRoomIcs = 'ROOM';
const String _participantTypeUnknownIcs = 'UNKNOWN';

const List<String> _emptyParticipantAddresses = <String>[];
const bool _calendarParticipantDefaultRsvp = false;

@HiveType(typeId: _calendarParticipantRoleTypeId)
enum CalendarParticipantRole {
  @HiveField(_calendarParticipantRoleChairField)
  chair(_calendarParticipantRoleChairField, _participantRoleChairIcs, 'Chair'),
  @HiveField(_calendarParticipantRoleRequiredField)
  requiredParticipant(
    _calendarParticipantRoleRequiredField,
    _participantRoleRequiredIcs,
    'Required',
  ),
  @HiveField(_calendarParticipantRoleOptionalField)
  optionalParticipant(
    _calendarParticipantRoleOptionalField,
    _participantRoleOptionalIcs,
    'Optional',
  ),
  @HiveField(_calendarParticipantRoleNonParticipantField)
  nonParticipant(
    _calendarParticipantRoleNonParticipantField,
    _participantRoleNonParticipantIcs,
    'Non-participant',
  );

  const CalendarParticipantRole(this.storageValue, this.icsValue, this._label);

  final int storageValue;
  final String icsValue;
  final String _label;

  bool get isChair => this == CalendarParticipantRole.chair;
  bool get isRequired => this == CalendarParticipantRole.requiredParticipant;
  bool get isOptional => this == CalendarParticipantRole.optionalParticipant;
  bool get isEditableGuestRole => isRequired || isOptional;
  bool get isNonParticipant => this == CalendarParticipantRole.nonParticipant;

  static CalendarParticipantRole fromStorage(int value) => switch (value) {
    _calendarParticipantRoleChairField => CalendarParticipantRole.chair,
    _calendarParticipantRoleRequiredField =>
      CalendarParticipantRole.requiredParticipant,
    _calendarParticipantRoleOptionalField =>
      CalendarParticipantRole.optionalParticipant,
    _calendarParticipantRoleNonParticipantField =>
      CalendarParticipantRole.nonParticipant,
    _ => throw ArgumentError.value(value, 'value', 'Unknown participant role'),
  };

  static CalendarParticipantRole? fromIcsValue(
    String? value,
  ) => switch (value) {
    _participantRoleChairIcs => CalendarParticipantRole.chair,
    _participantRoleRequiredIcs => CalendarParticipantRole.requiredParticipant,
    _participantRoleOptionalIcs => CalendarParticipantRole.optionalParticipant,
    _participantRoleNonParticipantIcs => CalendarParticipantRole.nonParticipant,
    _ => null,
  };
}

extension CalendarParticipantRoleLabelX on CalendarParticipantRole {
  String get label => _label;
}

@HiveType(typeId: _calendarParticipantStatusTypeId)
enum CalendarParticipantStatus {
  @HiveField(_calendarParticipantStatusNeedsActionField)
  needsAction(
    _calendarParticipantStatusNeedsActionField,
    _participantStatusNeedsActionIcs,
    'Needs action',
  ),
  @HiveField(_calendarParticipantStatusAcceptedField)
  accepted(
    _calendarParticipantStatusAcceptedField,
    _participantStatusAcceptedIcs,
    'Accepted',
  ),
  @HiveField(_calendarParticipantStatusDeclinedField)
  declined(
    _calendarParticipantStatusDeclinedField,
    _participantStatusDeclinedIcs,
    'Declined',
  ),
  @HiveField(_calendarParticipantStatusTentativeField)
  tentative(
    _calendarParticipantStatusTentativeField,
    _participantStatusTentativeIcs,
    'Tentative',
  ),
  @HiveField(_calendarParticipantStatusDelegatedField)
  delegated(
    _calendarParticipantStatusDelegatedField,
    _participantStatusDelegatedIcs,
    'Delegated',
  ),
  @HiveField(_calendarParticipantStatusCompletedField)
  completed(
    _calendarParticipantStatusCompletedField,
    _participantStatusCompletedIcs,
    'Completed',
  ),
  @HiveField(_calendarParticipantStatusInProcessField)
  inProcess(
    _calendarParticipantStatusInProcessField,
    _participantStatusInProcessIcs,
    'In process',
  );

  const CalendarParticipantStatus(
    this.storageValue,
    this.icsValue,
    this._label,
  );

  final int storageValue;
  final String icsValue;
  final String _label;

  bool get isNeedsAction => this == CalendarParticipantStatus.needsAction;
  bool get isAccepted => this == CalendarParticipantStatus.accepted;
  bool get isDeclined => this == CalendarParticipantStatus.declined;
  bool get isTentative => this == CalendarParticipantStatus.tentative;
  bool get isDelegated => this == CalendarParticipantStatus.delegated;
  bool get isCompleted => this == CalendarParticipantStatus.completed;
  bool get isInProcess => this == CalendarParticipantStatus.inProcess;
  bool get isEventStatus => !isCompleted && !isInProcess;

  static CalendarParticipantStatus fromStorage(int value) => switch (value) {
    _calendarParticipantStatusNeedsActionField =>
      CalendarParticipantStatus.needsAction,
    _calendarParticipantStatusAcceptedField =>
      CalendarParticipantStatus.accepted,
    _calendarParticipantStatusDeclinedField =>
      CalendarParticipantStatus.declined,
    _calendarParticipantStatusTentativeField =>
      CalendarParticipantStatus.tentative,
    _calendarParticipantStatusDelegatedField =>
      CalendarParticipantStatus.delegated,
    _calendarParticipantStatusCompletedField =>
      CalendarParticipantStatus.completed,
    _calendarParticipantStatusInProcessField =>
      CalendarParticipantStatus.inProcess,
    _ => throw ArgumentError.value(
      value,
      'value',
      'Unknown participant status',
    ),
  };

  static CalendarParticipantStatus? fromIcsValue(String? value) =>
      switch (value) {
        _participantStatusNeedsActionIcs =>
          CalendarParticipantStatus.needsAction,
        _participantStatusAcceptedIcs => CalendarParticipantStatus.accepted,
        _participantStatusDeclinedIcs => CalendarParticipantStatus.declined,
        _participantStatusTentativeIcs => CalendarParticipantStatus.tentative,
        _participantStatusDelegatedIcs => CalendarParticipantStatus.delegated,
        _participantStatusCompletedIcs => CalendarParticipantStatus.completed,
        _participantStatusInProcessIcs => CalendarParticipantStatus.inProcess,
        _ => null,
      };
}

extension CalendarParticipantStatusLabelX on CalendarParticipantStatus {
  String get label => _label;
}

@HiveType(typeId: _calendarParticipantTypeTypeId)
enum CalendarParticipantType {
  @HiveField(_calendarParticipantTypeIndividualField)
  individual(_participantTypeIndividualIcs, 'Individual'),
  @HiveField(_calendarParticipantTypeGroupField)
  group(_participantTypeGroupIcs, 'Group'),
  @HiveField(_calendarParticipantTypeResourceField)
  resource(_participantTypeResourceIcs, 'Resource'),
  @HiveField(_calendarParticipantTypeRoomField)
  room(_participantTypeRoomIcs, 'Room'),
  @HiveField(_calendarParticipantTypeUnknownField)
  unknown(_participantTypeUnknownIcs, 'Unknown');

  const CalendarParticipantType(this.icsValue, this._label);

  final String icsValue;
  final String _label;

  bool get isIndividual => this == CalendarParticipantType.individual;
  bool get isGroup => this == CalendarParticipantType.group;
  bool get isResource => this == CalendarParticipantType.resource;
  bool get isRoom => this == CalendarParticipantType.room;
  bool get isUnknown => this == CalendarParticipantType.unknown;

  static CalendarParticipantType? fromIcsValue(String? value) =>
      switch (value) {
        _participantTypeIndividualIcs => CalendarParticipantType.individual,
        _participantTypeGroupIcs => CalendarParticipantType.group,
        _participantTypeResourceIcs => CalendarParticipantType.resource,
        _participantTypeRoomIcs => CalendarParticipantType.room,
        _participantTypeUnknownIcs => CalendarParticipantType.unknown,
        _ => null,
      };
}

extension CalendarParticipantTypeLabelX on CalendarParticipantType {
  String get label => _label;
}

String _participantDisplayName(String? commonName, String address) {
  final name = commonName?.trim();
  return name == null || name.isEmpty ? address : name;
}

extension CalendarOrganizerDisplayX on CalendarOrganizer {
  String get displayName => _participantDisplayName(commonName, address);
}

extension CalendarAttendeeDisplayX on CalendarAttendee {
  String get displayName => _participantDisplayName(commonName, address);
}

@freezed
@HiveType(typeId: _calendarOrganizerTypeId)
abstract class CalendarOrganizer with _$CalendarOrganizer {
  const factory CalendarOrganizer({
    @HiveField(_calendarParticipantAddressField) required String address,
    @HiveField(_calendarParticipantCommonNameField) String? commonName,
    @HiveField(_calendarParticipantDirectoryField) String? directory,
    @HiveField(_calendarParticipantSentByField) String? sentBy,
    @HiveField(_calendarParticipantRoleField) CalendarParticipantRole? role,
    @HiveField(_calendarParticipantStatusField)
    CalendarParticipantStatus? status,
    @HiveField(_calendarParticipantTypeField) CalendarParticipantType? type,
    @HiveField(_calendarParticipantRsvpField)
    @Default(_calendarParticipantDefaultRsvp)
    bool rsvp,
    @HiveField(_calendarParticipantDelegatedToField)
    @Default(_emptyParticipantAddresses)
    List<String> delegatedTo,
    @HiveField(_calendarParticipantDelegatedFromField)
    @Default(_emptyParticipantAddresses)
    List<String> delegatedFrom,
    @HiveField(_calendarParticipantMembersField)
    @Default(_emptyParticipantAddresses)
    List<String> members,
  }) = _CalendarOrganizer;

  factory CalendarOrganizer.fromJson(Map<String, dynamic> json) =>
      _$CalendarOrganizerFromJson(json);
}

@freezed
@HiveType(typeId: _calendarAttendeeTypeId)
abstract class CalendarAttendee with _$CalendarAttendee {
  const factory CalendarAttendee({
    @HiveField(_calendarParticipantAddressField) required String address,
    @HiveField(_calendarParticipantCommonNameField) String? commonName,
    @HiveField(_calendarParticipantDirectoryField) String? directory,
    @HiveField(_calendarParticipantSentByField) String? sentBy,
    @HiveField(_calendarParticipantRoleField) CalendarParticipantRole? role,
    @HiveField(_calendarParticipantStatusField)
    CalendarParticipantStatus? status,
    @HiveField(_calendarParticipantTypeField) CalendarParticipantType? type,
    @HiveField(_calendarParticipantRsvpField)
    @Default(_calendarParticipantDefaultRsvp)
    bool rsvp,
    @HiveField(_calendarParticipantDelegatedToField)
    @Default(_emptyParticipantAddresses)
    List<String> delegatedTo,
    @HiveField(_calendarParticipantDelegatedFromField)
    @Default(_emptyParticipantAddresses)
    List<String> delegatedFrom,
    @HiveField(_calendarParticipantMembersField)
    @Default(_emptyParticipantAddresses)
    List<String> members,
  }) = _CalendarAttendee;

  factory CalendarAttendee.fromJson(Map<String, dynamic> json) =>
      _$CalendarAttendeeFromJson(json);
}
