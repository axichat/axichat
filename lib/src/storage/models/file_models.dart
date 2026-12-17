// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/calendar/models/calendar_task_ics_message.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_file_reference.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models/chat_models.dart';
import 'package:axichat/src/storage/models/database_converters.dart';
import 'package:axichat/src/storage/models/message_models.dart';
import 'package:drift/drift.dart' hide JsonKey;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:uuid/uuid.dart';

part 'file_models.freezed.dart';

final class DraftDefaults {
  static const String sourceLegacyId = 'legacy';
}

enum DraftReplicaKind {
  content,
  discarded,
  sent;

  bool get hasDocument => this == content;

  bool get isDeletion => !hasDocument;
}

enum DraftMutationException implements Exception {
  staleEditor,
  sendInProgress,
  draftUnavailable,
}

class DraftReplicaKindConverter
    extends TypeConverter<DraftReplicaKind, String> {
  const DraftReplicaKindConverter();

  @override
  DraftReplicaKind fromSql(String fromDb) {
    for (final value in DraftReplicaKind.values) {
      if (value.name == fromDb) {
        return value;
      }
    }
    throw const FormatException('Invalid draft replica kind.');
  }

  @override
  String toSql(DraftReplicaKind value) => value.name;
}

final class DraftDot {
  const DraftDot({required this.actorId, required this.counter});

  final String actorId;
  final int counter;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DraftDot && other.actorId == actorId && other.counter == counter;

  @override
  int get hashCode => Object.hash(actorId, counter);
}

final class DraftCausalContext {
  DraftCausalContext(Map<String, int> counters)
    : counters = Map<String, int>.unmodifiable(
        Map<String, int>.fromEntries(
          counters.entries.toList(growable: false)
            ..sort((first, second) => first.key.compareTo(second.key)),
        ),
      );

  const DraftCausalContext.empty() : counters = const <String, int>{};

  final Map<String, int> counters;

  bool contains(DraftDot dot) => (counters[dot.actorId] ?? 0) >= dot.counter;

  DraftCausalContext including(DraftDot dot) {
    if (contains(dot)) {
      return this;
    }
    return DraftCausalContext(<String, int>{
      ...counters,
      dot.actorId: dot.counter,
    });
  }

  DraftCausalContext mergedWith(DraftCausalContext other) {
    final merged = <String, int>{...counters};
    for (final entry in other.counters.entries) {
      final current = merged[entry.key] ?? 0;
      if (entry.value > current) {
        merged[entry.key] = entry.value;
      }
    }
    return DraftCausalContext(merged);
  }

  int nextCounter(String actorId) => (counters[actorId] ?? 0) + 1;

  Map<String, dynamic> toJson() => <String, dynamic>{...counters};

  static DraftCausalContext? tryFromJson(Map<String, dynamic> json) {
    final counters = <String, int>{};
    for (final entry in json.entries) {
      final actorId = entry.key.trim();
      final counter = entry.value;
      if (actorId.isEmpty || counter is! int || counter <= 0) {
        return null;
      }
      counters[actorId] = counter;
    }
    return DraftCausalContext(counters);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! DraftCausalContext ||
        other.counters.length != counters.length) {
      return false;
    }
    for (final entry in counters.entries) {
      if (other.counters[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(
    counters.entries.map((entry) => Object.hash(entry.key, entry.value)),
  );
}

class DraftCausalContextConverter
    extends TypeConverter<DraftCausalContext, String> {
  const DraftCausalContextConverter();

  @override
  DraftCausalContext fromSql(String fromDb) {
    final decoded = jsonDecode(fromDb);
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('Invalid draft causal context.');
    }
    final context = DraftCausalContext.tryFromJson(
      Map<String, dynamic>.from(decoded),
    );
    if (context == null) {
      throw const FormatException('Invalid draft causal context.');
    }
    return context;
  }

  @override
  String toSql(DraftCausalContext value) => jsonEncode(value.toJson());
}

final class DraftCausalToken {
  DraftCausalToken({
    required this.draftId,
    required this.context,
    required Iterable<String> headItemIds,
    this.mayHaveBeenSent = false,
  }) : headItemIds = Set<String>.unmodifiable(headItemIds);

  final String draftId;
  final DraftCausalContext context;
  final Set<String> headItemIds;
  final bool mayHaveBeenSent;

  DraftDot? get headDot {
    if (headItemIds.length != 1) return null;
    for (final entry in context.counters.entries) {
      if (DraftReplicaValue.itemIdFor(
            draftSyncId: draftId,
            actorId: entry.key,
          ) ==
          headItemIds.single) {
        return DraftDot(actorId: entry.key, counter: entry.value);
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DraftCausalToken &&
          other.draftId == draftId &&
          other.context == context &&
          other.mayHaveBeenSent == mayHaveBeenSent &&
          other.headItemIds.length == headItemIds.length &&
          other.headItemIds.containsAll(headItemIds);

  @override
  int get hashCode => Object.hash(
    draftId,
    context,
    mayHaveBeenSent,
    Object.hashAll(headItemIds.toList(growable: false)..sort()),
  );
}

enum DraftSyncIssue {
  protectedContent,
  payloadTooLarge,
  invalidPayload,
  attachmentUnavailable,
  serverRejected;

  bool get canRetry => this == attachmentUnavailable || this == serverRejected;

  static DraftSyncIssue fromStorage(String? value) {
    return DraftSyncIssue.values.firstWhere(
      (issue) => issue.name == value,
      orElse: () => DraftSyncIssue.serverRejected,
    );
  }
}

final class DraftSyncIssueEntry {
  const DraftSyncIssueEntry({
    required this.value,
    required this.editableDraftId,
  });

  final DraftReplicaValue value;
  final int? editableDraftId;

  (String, int) get revision => (value.itemId, value.counter);
  DraftSyncIssue get issue => DraftSyncIssue.fromStorage(value.syncIssue);
}

enum DraftRecipientKind {
  address,
  xmpp,
  email,
  legacy;

  static DraftRecipientKind? fromWireValue(Object? value) {
    if (value is! String) {
      return null;
    }
    return DraftRecipientKind.values
        .where((kind) => kind.name == value.trim())
        .firstOrNull;
  }
}

final class DraftRecipientData {
  const DraftRecipientData({
    required String jid,
    required this.role,
    this.transport,
    this.preferredTransport,
  }) : kind = DraftRecipientKind.legacy,
       address = null,
       accountJid = null,
       peerJid = null,
       accountAddress = null,
       peerAddress = null,
       legacyJid = jid;

  const DraftRecipientData.address({
    required String this.address,
    required this.role,
    this.transport,
    this.preferredTransport,
  }) : kind = DraftRecipientKind.address,
       accountJid = null,
       peerJid = null,
       accountAddress = null,
       peerAddress = null,
       legacyJid = null;

  const DraftRecipientData.xmpp({
    required String this.accountJid,
    required String this.peerJid,
    required this.role,
    required MessageTransport this.transport,
    this.preferredTransport,
  }) : kind = DraftRecipientKind.xmpp,
       address = null,
       accountAddress = null,
       peerAddress = null,
       legacyJid = null;

  const DraftRecipientData.email({
    required String this.accountAddress,
    required String this.peerAddress,
    required this.role,
    required MessageTransport this.transport,
    this.preferredTransport,
  }) : kind = DraftRecipientKind.email,
       address = null,
       accountJid = null,
       peerJid = null,
       legacyJid = null;

  static const String _kindKey = 'kind';
  static const String _addressKey = 'address';
  static const String _accountJidKey = 'accountJid';
  static const String _peerJidKey = 'peerJid';
  static const String _accountAddressKey = 'accountAddress';
  static const String _peerAddressKey = 'peerAddress';
  static const String _jidKey = 'jid';
  static const String _roleKey = 'role';
  static const String _transportKey = 'transport';
  static const String _preferredTransportKey = 'preferredTransport';
  static const String _roleFallback = 'to';

  final DraftRecipientKind kind;
  final String? address;
  final String? accountJid;
  final String? peerJid;
  final String? accountAddress;
  final String? peerAddress;
  final String? legacyJid;
  final String role;
  final MessageTransport? transport;
  final MessageTransport? preferredTransport;

  bool get hasXmppResource =>
      transport?.isEmail != true && hasXmppRecipientResource(displayAddress);

  bool get isUnresolvedAddressForTransport => switch (kind) {
    DraftRecipientKind.address || DraftRecipientKind.legacy =>
      hasXmppResource ||
          (transport != null && transport!.addressKey(displayAddress) == null),
    DraftRecipientKind.xmpp => validatedRosterAddress(peerJid) == null,
    DraftRecipientKind.email => false,
  };

  String get displayAddress => switch (kind) {
    DraftRecipientKind.address => address!,
    DraftRecipientKind.xmpp => peerJid!,
    DraftRecipientKind.email => peerAddress!,
    DraftRecipientKind.legacy => legacyJid!,
  };

  DraftRecipientData forLegacyImport({required String? principalAccountJid}) {
    if (kind != DraftRecipientKind.legacy) {
      return this;
    }
    if (transport?.isXmpp != true) {
      return DraftRecipientData.address(
        address: legacyJid!,
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      );
    }
    final account = normalizedBareAddressValue(principalAccountJid);
    final peer = normalizedBareAddressValue(legacyJid);
    if (account == null || peer == null) {
      throw const FormatException('Invalid legacy XMPP draft recipient.');
    }
    return DraftRecipientData.xmpp(
      accountJid: account,
      peerJid: peer,
      role: role,
      transport: transport!,
      preferredTransport: preferredTransport,
    );
  }

  @Deprecated('Use the typed recipient identity fields.')
  String get jid => displayAddress;

  static DraftRecipientData normalized({
    required String jid,
    String role = _roleFallback,
    MessageTransport? transport,
    MessageTransport? preferredTransport,
  }) {
    final normalizedJid = jid.trim();
    final normalizedRole = role.trim().isNotEmpty ? role.trim() : _roleFallback;
    return DraftRecipientData(
      jid: normalizedJid,
      role: normalizedRole,
      transport: transport,
      preferredTransport: preferredTransport,
    );
  }

  DraftRecipientData copyWith({
    String? jid,
    String? role,
    MessageTransport? preferredTransport,
  }) {
    final resolvedRole = switch (role) {
      final value? => value,
      null => this.role,
    };
    return switch (kind) {
      DraftRecipientKind.address => DraftRecipientData.address(
        address: switch (jid) {
          final value? => value,
          null => address!,
        },
        role: resolvedRole,
        transport: transport,
        preferredTransport: preferredTransport ?? this.preferredTransport,
      ),
      DraftRecipientKind.xmpp => DraftRecipientData.xmpp(
        accountJid: accountJid!,
        peerJid: switch (jid) {
          final value? => value,
          null => peerJid!,
        },
        role: resolvedRole,
        transport: transport!,
        preferredTransport: preferredTransport ?? this.preferredTransport,
      ),
      DraftRecipientKind.email => DraftRecipientData.email(
        accountAddress: accountAddress!,
        peerAddress: switch (jid) {
          final value? => value,
          null => peerAddress!,
        },
        role: resolvedRole,
        transport: transport!,
        preferredTransport: preferredTransport ?? this.preferredTransport,
      ),
      DraftRecipientKind.legacy => DraftRecipientData(
        jid: switch (jid) {
          final value? => value,
          null => legacyJid!,
        },
        role: resolvedRole,
        transport: transport,
        preferredTransport: preferredTransport ?? this.preferredTransport,
      ),
    };
  }

  DraftRecipientData withTransport(MessageTransport? transport) {
    return switch (kind) {
      DraftRecipientKind.address => DraftRecipientData.address(
        address: address!,
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      ),
      DraftRecipientKind.xmpp => DraftRecipientData.xmpp(
        accountJid: accountJid!,
        peerJid: peerJid!,
        role: role,
        transport: transport!,
        preferredTransport: preferredTransport,
      ),
      DraftRecipientKind.email => DraftRecipientData.email(
        accountAddress: accountAddress!,
        peerAddress: peerAddress!,
        role: role,
        transport: transport!,
        preferredTransport: preferredTransport,
      ),
      DraftRecipientKind.legacy => DraftRecipientData(
        jid: legacyJid!,
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      ),
    };
  }

  Map<String, dynamic> toJson() => switch (kind) {
    DraftRecipientKind.address => <String, dynamic>{
      _kindKey: kind.name,
      _addressKey: address,
      _roleKey: role,
      _preferredTransportKey: ?preferredTransport?.wireValue,
      _transportKey: ?transport?.wireValue,
    },
    DraftRecipientKind.xmpp => <String, dynamic>{
      _kindKey: kind.name,
      _accountJidKey: accountJid,
      _peerJidKey: peerJid,
      _roleKey: role,
      _preferredTransportKey: ?preferredTransport?.wireValue,
      _transportKey: transport!.wireValue,
    },
    DraftRecipientKind.email => <String, dynamic>{
      _kindKey: kind.name,
      _accountAddressKey: accountAddress,
      _peerAddressKey: peerAddress,
      _roleKey: role,
      _preferredTransportKey: ?preferredTransport?.wireValue,
      _transportKey: transport!.wireValue,
    },
    DraftRecipientKind.legacy => <String, dynamic>{
      _kindKey: kind.name,
      _jidKey: legacyJid,
      _roleKey: role,
      _preferredTransportKey: ?preferredTransport?.wireValue,
      _transportKey: ?transport?.wireValue,
    },
  };

  static DraftRecipientData? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final rawRole = json[_roleKey];
    final role = rawRole is String && rawRole.trim().isNotEmpty
        ? rawRole.trim()
        : _roleFallback;
    final transport = MessageTransportCodec.tryFromWireValue(
      json[_transportKey],
    );
    final preferredTransport = MessageTransportCodec.tryFromWireValue(
      json[_preferredTransportKey],
    );
    final kind = DraftRecipientKind.fromWireValue(json[_kindKey]);
    if (kind == null) {
      if (json.containsKey(_kindKey)) {
        return null;
      }
      final rawJid = json[_jidKey];
      if (rawJid is! String || rawJid.trim().isEmpty) {
        return null;
      }
      return DraftRecipientData(
        jid: rawJid.trim(),
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      );
    }
    return switch (kind) {
      DraftRecipientKind.address => switch (json[_addressKey]) {
        final String value when value.trim().isNotEmpty =>
          DraftRecipientData.address(
            address: value.trim(),
            role: role,
            transport: transport,
            preferredTransport: preferredTransport,
          ),
        _ => null,
      },
      DraftRecipientKind.xmpp => _xmppFromJson(
        accountJid: json[_accountJidKey],
        peerJid: json[_peerJidKey],
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      ),
      DraftRecipientKind.email => _emailFromJson(
        accountAddress: json[_accountAddressKey],
        peerAddress: json[_peerAddressKey],
        role: role,
        transport: transport,
        preferredTransport: preferredTransport,
      ),
      DraftRecipientKind.legacy => switch (json[_jidKey]) {
        final String value when value.trim().isNotEmpty => DraftRecipientData(
          jid: value.trim(),
          role: role,
          transport: transport,
          preferredTransport: preferredTransport,
        ),
        _ => null,
      },
    };
  }

  static DraftRecipientData? _xmppFromJson({
    required Object? accountJid,
    required Object? peerJid,
    required String role,
    required MessageTransport? transport,
    required MessageTransport? preferredTransport,
  }) {
    if (accountJid is! String || peerJid is! String || transport == null) {
      return null;
    }
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    final normalizedPeerJid = normalizedBareAddressValue(peerJid);
    if (normalizedAccountJid == null ||
        normalizedPeerJid == null ||
        accountJid != normalizedAccountJid ||
        peerJid != normalizedPeerJid ||
        !transport.isXmpp) {
      return null;
    }
    return DraftRecipientData.xmpp(
      accountJid: normalizedAccountJid,
      peerJid: normalizedPeerJid,
      role: role,
      transport: transport,
      preferredTransport: preferredTransport,
    );
  }

  static DraftRecipientData? _emailFromJson({
    required Object? accountAddress,
    required Object? peerAddress,
    required String role,
    required MessageTransport? transport,
    required MessageTransport? preferredTransport,
  }) {
    if (accountAddress is! String ||
        peerAddress is! String ||
        transport == null) {
      return null;
    }
    final normalizedAccountAddress = normalizedAddressValue(accountAddress);
    final normalizedPeerAddress = normalizedAddressValue(peerAddress);
    if (normalizedAccountAddress == null ||
        normalizedPeerAddress == null ||
        accountAddress != normalizedAccountAddress ||
        peerAddress != normalizedPeerAddress ||
        !transport.isEmail) {
      return null;
    }
    return DraftRecipientData.email(
      accountAddress: normalizedAccountAddress,
      peerAddress: normalizedPeerAddress,
      role: role,
      transport: transport,
      preferredTransport: preferredTransport,
    );
  }
}

enum DraftRecipientSelectionKind { chat, portable }

final class DraftRecipientSelection {
  const DraftRecipientSelection.chat({
    required String this.chatId,
    required this.role,
    this.transport,
    this.preferredTransport,
  }) : kind = DraftRecipientSelectionKind.chat,
       portableRecipient = null;

  const DraftRecipientSelection.portable({
    required DraftRecipientData recipient,
  }) : kind = DraftRecipientSelectionKind.portable,
       chatId = null,
       role = null,
       transport = null,
       preferredTransport = null,
       portableRecipient = recipient;

  final DraftRecipientSelectionKind kind;
  final String? chatId;
  final String? role;
  final MessageTransport? transport;
  final MessageTransport? preferredTransport;
  final DraftRecipientData? portableRecipient;
}

enum DraftRecipientAvailability { available, unavailable, room }

final class ResolvedDraftRecipient {
  const ResolvedDraftRecipient({
    required this.recipient,
    required this.chat,
    required this.availability,
  });

  final DraftRecipientData recipient;
  final Chat? chat;
  final DraftRecipientAvailability availability;

  bool get isAvailable => availability == DraftRecipientAvailability.available;
}

final class ResolvedDraft {
  const ResolvedDraft({required this.draft, required this.recipients});

  final Draft draft;
  final List<ResolvedDraftRecipient> recipients;
}

class DraftRecipientListConverter
    extends TypeConverter<List<DraftRecipientData>, String> {
  const DraftRecipientListConverter();

  static final ListConverter<Map<String, dynamic>> _listConverter =
      ListConverter<Map<String, dynamic>>();

  @override
  List<DraftRecipientData> fromSql(String fromDb) {
    final List<Map<String, dynamic>> decoded = _listConverter.fromSql(fromDb);
    final recipients = <DraftRecipientData>[];
    for (final entry in decoded) {
      final DraftRecipientData? recipient = DraftRecipientData.fromJson(entry);
      if (recipient == null) {
        throw const FormatException('Invalid stored draft recipient.');
      }
      recipients.add(recipient);
    }
    return List<DraftRecipientData>.unmodifiable(recipients);
  }

  @override
  String toSql(List<DraftRecipientData> value) {
    final List<Map<String, dynamic>> encoded = value
        .map((recipient) => recipient.toJson())
        .toList(growable: false);
    return _listConverter.toSql(encoded);
  }
}

class CalendarTaskIcsMessageConverter
    extends TypeConverter<CalendarTaskIcsMessage, String> {
  const CalendarTaskIcsMessageConverter();

  @override
  CalendarTaskIcsMessage fromSql(String fromDb) {
    final decoded = jsonDecode(fromDb);
    if (decoded is! Map) {
      throw const FormatException('Invalid calendar task draft payload.');
    }
    final parsed = CalendarTaskIcsMessage.tryParse(
      Map<String, dynamic>.from(decoded),
    );
    if (parsed == null) {
      throw const FormatException('Invalid calendar task draft payload.');
    }
    return parsed;
  }

  @override
  String toSql(CalendarTaskIcsMessage value) => jsonEncode(value.toJson());
}

final class DraftSyncMetadata implements Comparable<DraftSyncMetadata> {
  const DraftSyncMetadata({
    required this.id,
    required this.updatedAt,
    required this.sourceId,
  });

  factory DraftSyncMetadata.secondPrecision({
    required String id,
    required DateTime updatedAt,
    required String sourceId,
  }) => DraftSyncMetadata(
    id: id.trim(),
    updatedAt: _atSecondPrecision(updatedAt),
    sourceId: sourceId.trim(),
  );

  factory DraftSyncMetadata.nextLocal({
    required String id,
    required DateTime now,
    required String sourceId,
    DraftSyncMetadata? previous,
  }) {
    var updatedAt = _atSecondPrecision(now);
    if (!_canAdvance(updatedAt)) {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    final previousUpdatedAt = previous?.secondPrecisionUpdatedAt;
    if (previousUpdatedAt != null && !updatedAt.isAfter(previousUpdatedAt)) {
      final advanced = _tryAdvance(previousUpdatedAt);
      if (advanced != null && _canAdvance(advanced)) {
        updatedAt = advanced;
      }
    }
    return DraftSyncMetadata(
      id: id.trim(),
      updatedAt: updatedAt,
      sourceId: sourceId.trim(),
    );
  }

  final String id;
  final DateTime updatedAt;
  final String sourceId;

  String get normalizedId => id.trim();

  String get normalizedSourceId => sourceId.trim();

  DateTime get secondPrecisionUpdatedAt => _atSecondPrecision(updatedAt);

  DraftSyncMetadata withResolvedIdentity({
    required String fallbackSourceId,
    required String Function() createId,
  }) {
    final resolvedId = normalizedId.isEmpty ? createId().trim() : normalizedId;
    final resolvedSourceId = normalizedSourceId.isEmpty
        ? fallbackSourceId.trim()
        : normalizedSourceId;
    return DraftSyncMetadata(
      id: resolvedId,
      updatedAt: updatedAt.toUtc(),
      sourceId: resolvedSourceId,
    );
  }

  DraftSyncMetadata forLocalMutation({
    required DateTime updatedAt,
    required String sourceId,
    required String Function() createId,
  }) {
    return DraftSyncMetadata.nextLocal(
      id: normalizedId.isEmpty ? createId() : normalizedId,
      now: updatedAt,
      sourceId: sourceId,
      previous: normalizedId.isEmpty ? null : this,
    );
  }

  bool hasVersion({required DateTime updatedAt, required String sourceId}) {
    return secondPrecisionUpdatedAt == _atSecondPrecision(updatedAt) &&
        normalizedSourceId == sourceId.trim();
  }

  @override
  int compareTo(DraftSyncMetadata other) {
    final timestampComparison = secondPrecisionUpdatedAt.compareTo(
      other.secondPrecisionUpdatedAt,
    );
    if (timestampComparison != 0) {
      return timestampComparison;
    }
    return normalizedSourceId.compareTo(other.normalizedSourceId);
  }

  static bool _canAdvance(DateTime updatedAt) => _tryAdvance(updatedAt) != null;

  static DateTime? _tryAdvance(DateTime updatedAt) {
    try {
      return updatedAt.toUtc().add(const Duration(seconds: 1));
    } on ArgumentError {
      return null;
    }
  }

  static DateTime _atSecondPrecision(DateTime value) {
    final utc = value.toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
      utc.millisecondsSinceEpoch - utc.millisecond,
      isUtc: true,
    );
  }
}

final class DraftQuoteSnapshot {
  const DraftQuoteSnapshot._({
    required this.sourceAccountJid,
    required this.sourcePeerJid,
    required this.senderJid,
    required this.body,
    this.subject,
    this.emailReplyBody,
    this.emailReplyBodyIsOriginal = false,
    this.retracted = false,
    this.timestamp,
  });

  final String sourceAccountJid;
  final String sourcePeerJid;
  final String senderJid;
  final String body;
  final String? subject;

  final String? emailReplyBody;
  final bool emailReplyBodyIsOriginal;
  final bool retracted;

  DraftQuoteSnapshot get withdrawn => DraftQuoteSnapshot._(
    sourceAccountJid: sourceAccountJid,
    sourcePeerJid: sourcePeerJid,
    senderJid: senderJid,
    body: '',
    retracted: true,
    timestamp: timestamp,
  );
  final DateTime? timestamp;

  bool isFromChat(Chat chat) =>
      chat.defaultTransport.addressKey(chat.accountJid) == sourceAccountJid &&
      chat.defaultTransport.addressKey(chat.peerJid) == sourcePeerJid;

  static DraftQuoteSnapshot? fromMessage({
    required Message message,
    required Chat owningChat,
  }) {
    final accountJid = owningChat.defaultTransport.addressKey(
      owningChat.accountJid,
    );
    final peerJid = owningChat.defaultTransport.addressKey(owningChat.peerJid);
    if (message.chatId != owningChat.chatId ||
        accountJid == null ||
        peerJid == null) {
      return null;
    }
    final content = message.readableParts;
    final replyBody = message.isEmailBacked
        ? message.replyQuoteParts.body
        : null;
    return DraftQuoteSnapshot._(
      sourceAccountJid: accountJid,
      sourcePeerJid: peerJid,
      senderJid: message.senderJid,
      body: content.body,
      subject: content.subject,
      emailReplyBody: replyBody == content.body ? null : replyBody,
      emailReplyBodyIsOriginal: replyBody == content.body && !message.retracted,
      retracted: message.retracted,
      timestamp: message.timestamp?.toUtc(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sourceAccountJid': sourceAccountJid,
    'sourcePeerJid': sourcePeerJid,
    'senderJid': senderJid,
    'body': body,
    if (subject != null) 'subject': subject,
    if (emailReplyBody != null) 'emailReplyBody': emailReplyBody,
    if (emailReplyBodyIsOriginal) 'emailReplyBodyIsOriginal': true,
    if (retracted) 'retracted': true,
    if (timestamp != null) 'timestamp': timestamp!.toIso8601String(),
  };

  static DraftQuoteSnapshot? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final account = value['sourceAccountJid'];
    final peer = value['sourcePeerJid'];
    final sender = value['senderJid'];
    final body = value['body'];
    final subject = value['subject'];
    final emailReplyBody = value['emailReplyBody'];
    final original = value['emailReplyBodyIsOriginal'];
    final retracted = value['retracted'];
    final timestampValue = value['timestamp'];
    if (account is! String ||
        peer is! String ||
        sender is! String ||
        body is! String ||
        (subject != null && subject is! String) ||
        (emailReplyBody != null && emailReplyBody is! String) ||
        (original != null && original is! bool) ||
        (retracted != null && retracted is! bool) ||
        (original == true && emailReplyBody != null) ||
        (retracted == true &&
            (body.isNotEmpty || subject != null || emailReplyBody != null)) ||
        (timestampValue != null && timestampValue is! String)) {
      return null;
    }
    final timestamp = timestampValue is String
        ? DateTime.tryParse(timestampValue)
        : null;
    if (timestampValue != null && (timestamp == null || !timestamp.isUtc)) {
      return null;
    }
    final accountJid = normalizedAddressValue(account);
    final peerJid = normalizedAddressValue(peer);
    if (accountJid == null || peerJid == null) return null;
    return DraftQuoteSnapshot._(
      sourceAccountJid: accountJid,
      sourcePeerJid: peerJid,
      senderJid: sender,
      body: body,
      subject: subject as String?,
      emailReplyBody: emailReplyBody as String?,
      emailReplyBodyIsOriginal: original == true,
      retracted: retracted == true,
      timestamp: timestamp,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DraftQuoteSnapshot &&
          sourceAccountJid == other.sourceAccountJid &&
          sourcePeerJid == other.sourcePeerJid &&
          senderJid == other.senderJid &&
          body == other.body &&
          subject == other.subject &&
          emailReplyBody == other.emailReplyBody &&
          emailReplyBodyIsOriginal == other.emailReplyBodyIsOriginal &&
          retracted == other.retracted &&
          timestamp == other.timestamp;

  @override
  int get hashCode => Object.hash(
    sourceAccountJid,
    sourcePeerJid,
    senderJid,
    body,
    subject,
    emailReplyBody,
    emailReplyBodyIsOriginal,
    retracted,
    timestamp,
  );
}

class DraftQuoteSnapshotConverter
    extends TypeConverter<DraftQuoteSnapshot, String> {
  const DraftQuoteSnapshotConverter();

  @override
  DraftQuoteSnapshot fromSql(String fromDb) {
    final snapshot = DraftQuoteSnapshot.fromJson(jsonDecode(fromDb));
    if (snapshot == null) {
      throw const FormatException('Invalid draft quotation.');
    }
    return snapshot;
  }

  @override
  String toSql(DraftQuoteSnapshot value) => jsonEncode(value.toJson());
}

final class DraftQuoteTarget {
  const DraftQuoteTarget._({
    this.stanzaId,
    this.originId,
    this.mucStanzaId,
    this.emailMessageId,
    this.emailAccountJid,
    this.snapshot,
  });

  final String? stanzaId;
  final String? originId;
  final String? mucStanzaId;
  final String? emailMessageId;
  final String? emailAccountJid;
  final DraftQuoteSnapshot? snapshot;

  ({String? subject, String body}) savedQuoteParts(Message? source) {
    final saved = snapshot!;
    if (saved.retracted) return (subject: null, body: '');
    final String body;
    if (emailMessageId == null || saved.emailReplyBodyIsOriginal) {
      body = saved.body;
    } else {
      body =
          saved.emailReplyBody ??
          (source != null &&
                  source.isEmailBacked &&
                  source.senderJid == saved.senderJid &&
                  source.readableParts.subject == saved.subject &&
                  source.readableParts.body == saved.body
              ? source.replyQuoteParts.body
              : emailReplyBody(body: saved.body));
    }
    return (subject: saved.subject, body: body);
  }

  bool matchesSource(Message message) {
    if (snapshot != null && snapshot!.senderJid != message.senderJid) {
      return false;
    }
    if (emailMessageId != null) {
      return message.isEmailBacked &&
          genuineEmailMessageId(message.originID) == emailMessageId;
    }
    if (message.isEmailBacked) return false;
    if (stanzaId != null) return message.trimmedStanzaId == stanzaId;
    if (originId != null) return message.trimmedOriginId == originId;
    return mucStanzaId != null && message.trimmedMucStanzaId == mucStanzaId;
  }

  String? get xmppReferenceId =>
      emailMessageId == null && emailAccountJid == null
      ? <String?>[stanzaId, originId, mucStanzaId].whereType<String>().single
      : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DraftQuoteTarget &&
          other.stanzaId == stanzaId &&
          other.originId == originId &&
          other.mucStanzaId == mucStanzaId &&
          other.emailMessageId == emailMessageId &&
          other.emailAccountJid == emailAccountJid &&
          other.snapshot == snapshot;

  @override
  int get hashCode => Object.hash(
    stanzaId,
    originId,
    mucStanzaId,
    emailMessageId,
    emailAccountJid,
    snapshot,
  );

  static DraftQuoteTarget? fromMessage({
    required Message message,
    required Chat owningChat,
  }) {
    final snapshot = DraftQuoteSnapshot.fromMessage(
      message: message,
      owningChat: owningChat,
    );
    if (snapshot == null) {
      return null;
    }
    if (message.isEmailBacked) {
      return fromDraft(
        stanzaId: null,
        originId: null,
        mucStanzaId: null,
        emailMessageId: message.originID,
        emailAccountJid: owningChat.accountJid,
        snapshot: snapshot,
      );
    }
    if (owningChat.type == ChatType.groupChat) {
      return fromDraft(
        stanzaId: null,
        originId: null,
        mucStanzaId: message.trimmedMucStanzaId,
        snapshot: snapshot,
      );
    }
    final originId = message.trimmedOriginId;
    return fromDraft(
      stanzaId: originId == null ? message.trimmedStanzaId : null,
      originId: originId,
      mucStanzaId: null,
      snapshot: snapshot,
    );
  }

  static DraftQuoteTarget? fromDraft({
    required String? stanzaId,
    required String? originId,
    required String? mucStanzaId,
    String? emailMessageId,
    String? emailAccountJid,
    DraftQuoteSnapshot? snapshot,
  }) {
    final normalizedStanzaId = stanzaId?.trim();
    final normalizedOriginId = originId?.trim();
    final normalizedMucStanzaId = mucStanzaId?.trim();
    final normalizedEmailMessageId = genuineEmailMessageId(emailMessageId);
    final normalizedEmailAccountJid = normalizedAddressValue(emailAccountJid);
    final resolvedStanzaId =
        normalizedStanzaId == null ||
            normalizedStanzaId.isEmpty ||
            isLegacyWireMessageReferenceValue(normalizedStanzaId)
        ? null
        : normalizedStanzaId;
    final resolvedOriginId =
        normalizedOriginId == null ||
            normalizedOriginId.isEmpty ||
            isLegacyWireMessageReferenceValue(normalizedOriginId)
        ? null
        : normalizedOriginId;
    final resolvedMucStanzaId =
        normalizedMucStanzaId == null ||
            normalizedMucStanzaId.isEmpty ||
            isLegacyWireMessageReferenceValue(normalizedMucStanzaId)
        ? null
        : normalizedMucStanzaId;
    final xmppIdentifierCount = <String?>[
      resolvedStanzaId,
      resolvedOriginId,
      resolvedMucStanzaId,
    ].whereType<String>().length;
    final suppliedEmailIdentity =
        emailMessageId?.trim().isNotEmpty == true ||
        emailAccountJid?.trim().isNotEmpty == true;
    final completeEmailIdentity =
        normalizedEmailMessageId != null && normalizedEmailAccountJid != null;
    if ((completeEmailIdentity &&
            snapshot != null &&
            snapshot.sourceAccountJid != normalizedEmailAccountJid) ||
        xmppIdentifierCount > 1 ||
        (suppliedEmailIdentity &&
            (!completeEmailIdentity || xmppIdentifierCount != 0)) ||
        (xmppIdentifierCount == 0 && !completeEmailIdentity)) {
      return null;
    }
    return DraftQuoteTarget._(
      stanzaId: resolvedStanzaId,
      originId: resolvedOriginId,
      mucStanzaId: resolvedMucStanzaId,
      emailMessageId: completeEmailIdentity ? normalizedEmailMessageId : null,
      emailAccountJid: completeEmailIdentity ? normalizedEmailAccountJid : null,
      snapshot: snapshot,
    );
  }
}

final class DraftAttachmentMetadataIds {
  DraftAttachmentMetadataIds(Iterable<String> ids)
    : _ids = _normalizeIds(ids).toList(growable: false);

  final List<String> _ids;

  List<String> get values => List<String>.unmodifiable(_ids);

  bool get isNotEmpty => _ids.isNotEmpty;

  List<String> limited({required int maxCount}) {
    if (_ids.length <= maxCount) {
      return values;
    }
    return List<String>.unmodifiable(
      _ids.take(maxCount).toList(growable: false),
    );
  }

  List<String> staleComparedTo(Iterable<String> incoming) {
    if (_ids.isEmpty) {
      return const <String>[];
    }
    final incomingIds = _normalizeIds(incoming).toSet();
    return _ids
        .where((metadataId) => !incomingIds.contains(metadataId))
        .toList(growable: false);
  }

  static Iterable<String> _normalizeIds(Iterable<String> ids) sync* {
    final seen = <String>{};
    for (final id in ids) {
      final normalized = id.trim();
      if (normalized.isEmpty || !seen.add(normalized)) {
        continue;
      }
      yield normalized;
    }
  }
}

final class DraftRecipients {
  const DraftRecipients({
    required List<String> jids,
    required List<DraftRecipientData> storedRecipients,
  }) : _jids = jids,
       _storedRecipients = storedRecipients;

  final List<String> _jids;
  final List<DraftRecipientData> _storedRecipients;

  List<DraftRecipientData> get values {
    final source = _storedRecipients.isEmpty
        ? _jids
              .map((jid) => DraftRecipientData.normalized(jid: jid))
              .toList(growable: false)
        : _storedRecipients;
    final resolved = <DraftRecipientData>[];
    final addressKeys = <(MessageTransport?, String)>{};
    final xmppKeys = <(String, String)>{};
    final emailKeys = <(String, String)>{};
    final legacyKeys = <String>{};
    for (final recipient in source) {
      if (recipient.isUnresolvedAddressForTransport) {
        resolved.add(recipient);
        continue;
      }
      final added = switch (recipient.kind) {
        DraftRecipientKind.address => switch (switch (recipient.transport) {
          final transport? => transport.addressKey(recipient.address),
          null => normalizedAddressValue(recipient.address),
        }) {
          final key? => addressKeys.add((recipient.transport, key)),
          _ => false,
        },
        DraftRecipientKind.xmpp => xmppKeys.add((
          recipient.accountJid!,
          recipient.peerJid!,
        )),
        DraftRecipientKind.email => emailKeys.add((
          recipient.accountAddress!,
          recipient.peerAddress!,
        )),
        DraftRecipientKind.legacy => switch (switch (recipient.transport) {
          final transport? => transport.addressKey(recipient.legacyJid),
          null => normalizedAddressValue(recipient.legacyJid),
        }) {
          final key? => legacyKeys.add(key),
          _ => false,
        },
      };
      if (added) resolved.add(recipient);
    }
    return List<DraftRecipientData>.unmodifiable(resolved);
  }

  List<String> get jids => List<String>.unmodifiable(
    values.map((recipient) => recipient.displayAddress),
  );

  List<String> get accountAddresses {
    final accounts = <String>{};
    for (final recipient in values) {
      final account = switch (recipient.kind) {
        DraftRecipientKind.xmpp => recipient.accountJid!,
        DraftRecipientKind.email => recipient.accountAddress!,
        DraftRecipientKind.address || DraftRecipientKind.legacy => null,
      };
      if (account == null) continue;
      final validated = recipient.kind == DraftRecipientKind.email
          ? validatedEmailAddress(account)
          : validatedBareAddress(account);
      if (validated == null || !sameFullAddress(validated, account)) {
        throw StateError('Draft recipient has an invalid account address.');
      }
      accounts.add(account);
    }
    return List<String>.unmodifiable(accounts);
  }

  bool get hasUnresolvedAccounts => values.any(
    (recipient) => switch (recipient.kind) {
      DraftRecipientKind.address || DraftRecipientKind.legacy => true,
      DraftRecipientKind.xmpp || DraftRecipientKind.email => false,
    },
  );

  List<DraftRecipientData> get storedRecipients =>
      List<DraftRecipientData>.unmodifiable(values);

  @Deprecated('Use values.')
  List<DraftRecipientData> resolvedStoredRecipients() {
    return values;
  }

  bool matchesSearchQuery(
    String lowerQuery, {
    required String? body,
    required String? subject,
  }) {
    if (lowerQuery.isEmpty) {
      return true;
    }
    final recipientText = values
        .expand((recipient) sync* {
          yield recipient.displayAddress;
          if (recipient.kind == DraftRecipientKind.xmpp) {
            yield recipient.accountJid!;
          }
          if (recipient.kind == DraftRecipientKind.email) {
            yield recipient.accountAddress!;
          }
        })
        .join(', ')
        .toLowerCase();
    return recipientText.contains(lowerQuery) ||
        (body?.toLowerCase().contains(lowerQuery) ?? false) ||
        (subject?.toLowerCase().contains(lowerQuery) ?? false);
  }
}

enum DraftForwardedBlockConversionState {
  originalHtml,
  convertedText;

  bool get isConverted => this == convertedText;

  static DraftForwardedBlockConversionState fromName(String? value) {
    return switch (value?.trim()) {
      'convertedText' => convertedText,
      _ => originalHtml,
    };
  }
}

final class DraftForwardSource {
  const DraftForwardSource._(this.account, this.peer, this.wireId, this.device);
  final String account;
  final String peer;
  final String? wireId;
  final String? device;

  static DraftForwardSource? parse(Object? value) {
    if (value is! Map) return null;
    final account = value['account'];
    final peer = value['peer'];
    final wire = value['wireId'];
    if (value['sourceDevice'] != null &&
        (wire == null || value['device'] != null)) {
      return null;
    }
    final device = value.containsKey('sourceDevice')
        ? value['sourceDevice']
        : value['device'];
    if (account is! String ||
        validatedEmailAddress(account) != account ||
        peer is! String ||
        validatedEmailAddress(peer) != peer ||
        (wire == null && device == null) ||
        (wire != null &&
            (wire is! String || genuineEmailMessageId(wire) != wire)) ||
        (device != null &&
            (device is! String || device.isEmpty || device.length > 128))) {
      return null;
    }
    return DraftForwardSource._(
      account,
      peer,
      wire as String?,
      device as String?,
    );
  }

  Map<String, String> toJson() => {
    'account': account,
    'peer': peer,
    'wireId': ?wireId,
    if (wireId == null) 'device': ?device else 'sourceDevice': ?device,
  };

  @override
  bool operator ==(Object other) =>
      other is DraftForwardSource &&
      account == other.account &&
      peer == other.peer &&
      wireId == other.wireId &&
      device == other.device;
  @override
  int get hashCode => Object.hash(account, peer, wireId, device);
}

final class DraftForwardedBlock {
  const DraftForwardedBlock({
    required this.blockId,
    required this.sourceMessageId,
    required this.senderJid,
    required this.senderLabel,
    required this.originalPlainText,
    this.pendingSource,
    this.sourceAccount,
    this.timestamp,
    this.originalSubject,
    this.originalHtml,
    this.quotedContext,
    this.conversionState = DraftForwardedBlockConversionState.originalHtml,
    this.convertedText,
  });

  static const String _blockIdKey = 'blockId';
  static const String _sourceMessageIdKey = 'sourceMessageId';
  static const String _senderJidKey = 'senderJid';
  static const String _senderLabelKey = 'senderLabel';
  static const String _timestampKey = 'timestamp';
  static const String _originalSubjectKey = 'originalSubject';
  static const String _originalPlainTextKey = 'originalPlainText';
  static const String _originalHtmlKey = 'originalHtml';
  static const String _quotedContextKey = 'quotedContext';
  static const String _conversionStateKey = 'conversionState';
  static const String _convertedTextKey = 'convertedText';

  final DraftForwardSource? pendingSource;
  final String? sourceAccount;
  final String blockId;
  final String sourceMessageId;
  final String senderJid;
  final String senderLabel;
  final DateTime? timestamp;
  final String? originalSubject;
  final String originalPlainText;
  final String? originalHtml;
  final DraftForwardedQuoteContext? quotedContext;
  final DraftForwardedBlockConversionState conversionState;
  final String? convertedText;

  bool get isConverted => conversionState.isConverted;

  String get activePlainText {
    if (isConverted) {
      return convertedText ?? '';
    }
    return originalPlainText;
  }

  DraftForwardedBlock copyWith({
    String? blockId,
    String? sourceMessageId,
    String? senderJid,
    String? senderLabel,
    DateTime? timestamp,
    String? originalSubject,
    String? originalPlainText,
    String? originalHtml,
    DraftForwardedQuoteContext? quotedContext,
    DraftForwardedBlockConversionState? conversionState,
    String? convertedText,
  }) {
    return DraftForwardedBlock(
      sourceAccount: sourceAccount,
      pendingSource: pendingSource,
      blockId: blockId ?? this.blockId,
      sourceMessageId: sourceMessageId ?? this.sourceMessageId,
      senderJid: senderJid ?? this.senderJid,
      senderLabel: senderLabel ?? this.senderLabel,
      timestamp: timestamp ?? this.timestamp,
      originalSubject: originalSubject ?? this.originalSubject,
      originalPlainText: originalPlainText ?? this.originalPlainText,
      originalHtml: originalHtml ?? this.originalHtml,
      quotedContext: quotedContext ?? this.quotedContext,
      conversionState: conversionState ?? this.conversionState,
      convertedText: convertedText ?? this.convertedText,
    );
  }

  bool get hasContent => !isConverted || activePlainText.trim().isNotEmpty;

  DraftForwardedBlock asConverted(String text) {
    return DraftForwardedBlock(
      sourceAccount: sourceAccount,
      pendingSource: pendingSource,
      blockId: blockId,
      sourceMessageId: sourceMessageId,
      senderJid: senderJid,
      senderLabel: senderLabel,
      timestamp: timestamp,
      originalSubject: originalSubject,
      originalPlainText: '',
      conversionState: DraftForwardedBlockConversionState.convertedText,
      convertedText: text,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (sourceAccount != null) 'sourceAccount': sourceAccount,
    if (pendingSource != null) 'pendingSource': pendingSource!.toJson(),
    _blockIdKey: blockId,
    _sourceMessageIdKey: sourceMessageId,
    _senderJidKey: senderJid,
    _senderLabelKey: senderLabel,
    if (timestamp != null) _timestampKey: timestamp!.toUtc().toIso8601String(),
    if (originalSubject?.trim().isNotEmpty == true)
      _originalSubjectKey: originalSubject,
    if (pendingSource == null) _originalPlainTextKey: originalPlainText,
    if (originalHtml?.trim().isNotEmpty == true) _originalHtmlKey: originalHtml,
    if (quotedContext != null) _quotedContextKey: quotedContext!.toJson(),
    _conversionStateKey: conversionState.name,
    if (convertedText?.trim().isNotEmpty == true)
      _convertedTextKey: convertedText,
  };

  static DraftForwardedBlock? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final pendingSource = DraftForwardSource.parse(json['pendingSource']);
    if (json.containsKey('pendingSource') && pendingSource == null) return null;
    final sourceAccount = json['sourceAccount'];
    if (sourceAccount != null &&
        (sourceAccount is! String ||
            (validatedAccountAddress(sourceAccount) != sourceAccount &&
                validatedEmailAddress(sourceAccount) != sourceAccount) ||
            (pendingSource != null &&
                pendingSource.account != sourceAccount))) {
      return null;
    }
    final rawBlockId = json[_blockIdKey];
    final rawSourceMessageId = json[_sourceMessageIdKey];
    final rawSenderJid = json[_senderJidKey];
    final rawSenderLabel = json[_senderLabelKey];
    if (pendingSource != null &&
        (json.containsKey(_originalPlainTextKey) ||
            json.containsKey(_originalHtmlKey) ||
            json.containsKey(_convertedTextKey) ||
            json[_conversionStateKey] ==
                DraftForwardedBlockConversionState.convertedText.name)) {
      return null;
    }
    final rawPlainText = pendingSource == null
        ? json[_originalPlainTextKey]
        : '';
    if (rawBlockId is! String ||
        rawSourceMessageId is! String ||
        rawSenderJid is! String ||
        rawSenderLabel is! String ||
        rawPlainText is! String) {
      return null;
    }
    final blockId = rawBlockId.trim();
    final sourceMessageId = rawSourceMessageId.trim();
    if (blockId.isEmpty || sourceMessageId.isEmpty) {
      return null;
    }
    final rawTimestamp = json[_timestampKey];
    final timestamp = rawTimestamp is String
        ? DateTime.tryParse(rawTimestamp)?.toUtc()
        : null;
    final rawSubject = json[_originalSubjectKey];
    final rawHtml = json[_originalHtmlKey];
    final rawQuotedContext = json[_quotedContextKey];
    final rawConvertedText = json[_convertedTextKey];
    final rawConversionState = json[_conversionStateKey];
    return DraftForwardedBlock(
      sourceAccount: sourceAccount as String?,
      pendingSource: pendingSource,
      blockId: blockId,
      sourceMessageId: sourceMessageId,
      senderJid: rawSenderJid.trim(),
      senderLabel: rawSenderLabel.trim(),
      timestamp: timestamp,
      originalSubject: rawSubject is String && rawSubject.trim().isNotEmpty
          ? rawSubject
          : null,
      originalPlainText: rawPlainText,
      originalHtml: rawHtml is String && rawHtml.trim().isNotEmpty
          ? rawHtml
          : null,
      quotedContext: rawQuotedContext is Map
          ? DraftForwardedQuoteContext.fromJson(
              Map<String, dynamic>.from(rawQuotedContext),
            )
          : null,
      conversionState: DraftForwardedBlockConversionState.fromName(
        rawConversionState is String ? rawConversionState : null,
      ),
      convertedText:
          rawConvertedText is String && rawConvertedText.trim().isNotEmpty
          ? rawConvertedText
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DraftForwardedBlock &&
            other.sourceAccount == sourceAccount &&
            other.pendingSource == pendingSource &&
            other.blockId == blockId &&
            other.sourceMessageId == sourceMessageId &&
            other.senderJid == senderJid &&
            other.senderLabel == senderLabel &&
            other.timestamp == timestamp &&
            other.originalSubject == originalSubject &&
            other.originalPlainText == originalPlainText &&
            other.originalHtml == originalHtml &&
            other.quotedContext == quotedContext &&
            other.conversionState == conversionState &&
            other.convertedText == convertedText;
  }

  @override
  int get hashCode => Object.hash(
    sourceAccount,
    pendingSource,
    blockId,
    sourceMessageId,
    senderJid,
    senderLabel,
    timestamp,
    originalSubject,
    originalPlainText,
    originalHtml,
    quotedContext,
    conversionState,
    convertedText,
  );
}

final class DraftForwardedQuoteContext {
  const DraftForwardedQuoteContext({
    required this.senderLabel,
    required this.plainText,
  });

  static const String _senderLabelKey = 'senderLabel';
  static const String _plainTextKey = 'plainText';

  final String senderLabel;
  final String plainText;

  Map<String, dynamic> toJson() => <String, dynamic>{
    _senderLabelKey: senderLabel,
    _plainTextKey: plainText,
  };

  static DraftForwardedQuoteContext? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final rawSenderLabel = json[_senderLabelKey];
    final rawPlainText = json[_plainTextKey];
    if (rawSenderLabel is! String || rawPlainText is! String) {
      return null;
    }
    final senderLabel = rawSenderLabel.trim();
    final plainText = rawPlainText.trim();
    if (senderLabel.isEmpty || plainText.isEmpty) {
      return null;
    }
    return DraftForwardedQuoteContext(
      senderLabel: senderLabel,
      plainText: plainText,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DraftForwardedQuoteContext &&
            other.senderLabel == senderLabel &&
            other.plainText == plainText;
  }

  @override
  int get hashCode => Object.hash(senderLabel, plainText);
}

class DraftForwardedBlockListConverter
    extends TypeConverter<List<DraftForwardedBlock>, String> {
  const DraftForwardedBlockListConverter();

  static final ListConverter<Map<String, dynamic>> _listConverter =
      ListConverter<Map<String, dynamic>>();

  @override
  List<DraftForwardedBlock> fromSql(String fromDb) {
    final List<Map<String, dynamic>> decoded = _listConverter.fromSql(fromDb);
    final blocks = <DraftForwardedBlock>[];
    for (final entry in decoded) {
      final block = DraftForwardedBlock.fromJson(entry);
      if (block == null) {
        throw const FormatException('Invalid stored draft forwarded block.');
      }
      blocks.add(block);
    }
    return List<DraftForwardedBlock>.unmodifiable(blocks);
  }

  @override
  String toSql(List<DraftForwardedBlock> value) {
    return jsonEncode(
      value.map((block) => block.toJson()).toList(growable: false),
    );
  }
}

final class DraftDocument {
  const DraftDocument({
    List<String> jids = const <String>[],
    required this.recipients,
    required this.attachmentMetadataIds,
    required this.forwardedBlocks,
    this.body,
    this.subject,
    this.quotingStanzaId,
    this.quotingOriginId,
    this.quotingMucStanzaId,
    this.quotingEmailMessageId,
    this.quotingEmailAccountJid,
    this.quoteSnapshot,
    this.calendarTaskIcsMessage,
    this.mayHaveBeenSent = false,
    this.lastSendAttempt,
    this.sentRevisions = const DraftCausalContext.empty(),
  }) : _legacyJids = jids;

  static const String _jidsKey = 'jids';
  static const String _recipientsKey = 'recipients';
  static const String _bodyKey = 'body';
  static const String _subjectKey = 'subject';
  static const String _quotingStanzaIdKey = 'quotingStanzaId';
  static const String _quotingOriginIdKey = 'quotingOriginId';
  static const String _quotingMucStanzaIdKey = 'quotingMucStanzaId';
  static const String _quotingEmailMessageIdKey = 'quotingEmailMessageId';
  static const String _quotingEmailAccountJidKey = 'quotingEmailAccountJid';
  static const String _quoteSnapshotKey = 'quoteSnapshot';
  static const String _attachmentMetadataIdsKey = 'attachmentMetadataIds';
  static const String _calendarTaskIcsMessageKey = 'calendarTaskIcsMessage';
  static const String _forwardedBlocksKey = 'forwardedBlocks';
  static const String _sentRevisionsKey = 'sentRevisions';
  static const String _lastSendAttemptKey = 'lastSendAttempt';
  static const String _mayHaveBeenSentKey = 'mayHaveBeenSent';

  factory DraftDocument.fromDraft(Draft draft) {
    return DraftDocument(
      recipients: draft.recipients.values,
      body: draft.body,
      subject: draft.subject,
      quotingStanzaId: draft.quotingStanzaId,
      quotingOriginId: draft.quotingOriginId,
      quotingMucStanzaId: draft.quotingMucStanzaId,
      quotingEmailMessageId: draft.quotingEmailMessageId,
      quotingEmailAccountJid: draft.quotingEmailAccountJid,
      quoteSnapshot: draft.quoteSnapshot,
      attachmentMetadataIds: draft.attachmentMetadata.values,
      calendarTaskIcsMessage: draft.calendarTaskIcsMessage,
      forwardedBlocks: draft.forwardedBlocks,
      mayHaveBeenSent: draft.mayHaveBeenSent,
    );
  }

  final List<String> _legacyJids;
  final List<DraftRecipientData> recipients;
  final String? body;
  final String? subject;
  final String? quotingStanzaId;
  final String? quotingOriginId;
  final String? quotingMucStanzaId;
  final String? quotingEmailMessageId;
  final String? quotingEmailAccountJid;
  final DraftQuoteSnapshot? quoteSnapshot;
  final List<String> attachmentMetadataIds;
  final CalendarTaskIcsMessage? calendarTaskIcsMessage;
  final List<DraftForwardedBlock> forwardedBlocks;
  final bool mayHaveBeenSent;
  final DraftDot? lastSendAttempt;
  final DraftCausalContext sentRevisions;

  List<DraftRecipientData> get authoritativeRecipients => recipients.isEmpty
      ? DraftRecipients(
          jids: _legacyJids,
          storedRecipients: const <DraftRecipientData>[],
        ).values
      : DraftRecipients(
          jids: const <String>[],
          storedRecipients: recipients,
        ).values;

  @Deprecated('Use authoritativeRecipients.')
  List<String> get jids => authoritativeRecipients
      .map((recipient) => recipient.displayAddress)
      .toList(growable: false);

  bool get hasAttachments =>
      attachmentMetadataIds.isNotEmpty || calendarTaskIcsMessage != null;

  bool hasContent({String? emailWatermark}) =>
      authoritativeRecipients.isNotEmpty ||
      hasMeaningfulBodyText(body, emailWatermark: emailWatermark) ||
      subject?.trim().isNotEmpty == true ||
      quoteTarget != null ||
      hasAttachments ||
      forwardedBlocks.isNotEmpty;

  static bool hasMeaningfulBodyText(String? body, {String? emailWatermark}) {
    final text = body?.trim();
    return text != null && text.isNotEmpty && text != emailWatermark?.trim();
  }

  String get searchableText => <String>[
    for (final recipient in authoritativeRecipients) ...[
      recipient.displayAddress,
      if (recipient.kind == DraftRecipientKind.xmpp) recipient.accountJid!,
      if (recipient.kind == DraftRecipientKind.email) recipient.accountAddress!,
    ],
    ?subject,
    ?body,
    ?quoteSnapshot?.subject,
    ?quoteSnapshot?.body,
    for (final block in forwardedBlocks) block.activePlainText,
  ].join('\n');

  Map<String, dynamic> toJson({
    bool includeSendHistory = true,
  }) => <String, dynamic>{
    _recipientsKey: authoritativeRecipients
        .map((recipient) => recipient.toJson())
        .toList(growable: false),
    if (body != null) _bodyKey: body,
    if (subject != null) _subjectKey: subject,
    if (quotingStanzaId != null) _quotingStanzaIdKey: quotingStanzaId,
    if (quotingOriginId != null) _quotingOriginIdKey: quotingOriginId,
    if (quotingMucStanzaId != null) _quotingMucStanzaIdKey: quotingMucStanzaId,
    if (quotingEmailMessageId != null)
      _quotingEmailMessageIdKey: quotingEmailMessageId,
    if (quotingEmailAccountJid != null)
      _quotingEmailAccountJidKey: quotingEmailAccountJid,
    if (quoteSnapshot != null) _quoteSnapshotKey: quoteSnapshot!.toJson(),
    _attachmentMetadataIdsKey: attachmentMetadataIds,
    if (calendarTaskIcsMessage != null)
      _calendarTaskIcsMessageKey: calendarTaskIcsMessage!.toJson(),
    _forwardedBlocksKey: forwardedBlocks
        .map((block) => block.toJson())
        .toList(growable: false),
    if (mayHaveBeenSent) _mayHaveBeenSentKey: true,
    if (lastSendAttempt case final attempt? when includeSendHistory)
      _lastSendAttemptKey: {attempt.actorId: attempt.counter},
    if (includeSendHistory && sentRevisions.counters.isNotEmpty)
      _sentRevisionsKey: sentRevisions.toJson(),
  };

  static DraftDocument fromJson(Map<String, dynamic> json) {
    final document = tryFromJson(json);
    if (document == null) {
      throw const FormatException('Invalid draft document.');
    }
    return document;
  }

  static DraftDocument? tryFromJson(Map<String, dynamic> json) {
    final rawJids = json[_jidsKey];
    final rawRecipients = json[_recipientsKey];
    final rawAttachmentIds = json[_attachmentMetadataIdsKey];
    final rawForwardedBlocks = json[_forwardedBlocksKey];
    final rawCalendarTask = json[_calendarTaskIcsMessageKey];
    final rawBody = json[_bodyKey];
    final rawSubject = json[_subjectKey];
    final rawMayHaveBeenSent = json[_mayHaveBeenSentKey];
    if (json.containsKey(_mayHaveBeenSentKey) && rawMayHaveBeenSent is! bool) {
      return null;
    }
    var sentRevisions = const DraftCausalContext.empty();
    if (json.containsKey(_sentRevisionsKey)) {
      final raw = json[_sentRevisionsKey];
      if (raw is! Map<String, dynamic> ||
          raw.keys.any((actor) => actor.trim() != actor)) {
        return null;
      }
      final parsed = DraftCausalContext.tryFromJson(raw);
      if (parsed == null) return null;
      sentRevisions = parsed;
    }
    DraftDot? lastSendAttempt;
    if (json.containsKey(_lastSendAttemptKey)) {
      final raw = json[_lastSendAttemptKey];
      if (rawMayHaveBeenSent != true ||
          raw is! Map<String, dynamic> ||
          raw.length != 1) {
        return null;
      }
      final actor = raw.keys.single;
      final counter = raw[actor];
      if (actor.isEmpty ||
          actor.trim() != actor ||
          counter is! int ||
          counter <= 0) {
        return null;
      }
      lastSendAttempt = DraftDot(actorId: actor, counter: counter);
    }
    final rawQuotingStanzaId = json[_quotingStanzaIdKey];
    final rawQuotingOriginId = json[_quotingOriginIdKey];
    final rawQuotingMucStanzaId = json[_quotingMucStanzaIdKey];
    final rawQuotingEmailMessageId = json[_quotingEmailMessageIdKey];
    final rawQuotingEmailAccountJid = json[_quotingEmailAccountJidKey];
    final rawQuoteSnapshot = json[_quoteSnapshotKey];
    final quoteSnapshot = DraftQuoteSnapshot.fromJson(rawQuoteSnapshot);
    if (rawQuoteSnapshot != null && quoteSnapshot == null) return null;
    if (rawJids != null &&
        (rawJids is! List || rawJids.any((value) => value is! String))) {
      return null;
    }
    if (rawAttachmentIds != null &&
        (rawAttachmentIds is! List ||
            rawAttachmentIds.any((value) => value is! String))) {
      return null;
    }
    if (rawBody != null && rawBody is! String ||
        rawSubject != null && rawSubject is! String ||
        rawQuotingStanzaId != null && rawQuotingStanzaId is! String ||
        rawQuotingOriginId != null && rawQuotingOriginId is! String ||
        rawQuotingMucStanzaId != null && rawQuotingMucStanzaId is! String ||
        rawQuotingEmailMessageId != null &&
            rawQuotingEmailMessageId is! String ||
        rawQuotingEmailAccountJid != null &&
            rawQuotingEmailAccountJid is! String) {
      return null;
    }
    if ((quoteSnapshot != null ||
            rawQuotingEmailMessageId != null ||
            rawQuotingEmailAccountJid != null) &&
        DraftQuoteTarget.fromDraft(
              stanzaId: rawQuotingStanzaId as String?,
              originId: rawQuotingOriginId as String?,
              mucStanzaId: rawQuotingMucStanzaId as String?,
              emailMessageId: rawQuotingEmailMessageId as String?,
              emailAccountJid: rawQuotingEmailAccountJid as String?,
              snapshot: quoteSnapshot,
            ) ==
            null) {
      return null;
    }
    final recipients = <DraftRecipientData>[];
    if (rawRecipients != null) {
      if (rawRecipients is! List) {
        return null;
      }
      for (final entry in rawRecipients) {
        if (entry is! Map || entry.keys.any((key) => key is! String)) {
          return null;
        }
        final recipient = DraftRecipientData.fromJson(
          Map<String, dynamic>.from(entry),
        );
        if (recipient == null) {
          return null;
        }
        recipients.add(recipient);
      }
    }
    CalendarTaskIcsMessage? calendarTaskIcsMessage;
    if (rawCalendarTask != null) {
      if (rawCalendarTask is! Map ||
          rawCalendarTask.keys.any((key) => key is! String)) {
        return null;
      }
      calendarTaskIcsMessage = CalendarTaskIcsMessage.tryParse(
        Map<String, dynamic>.from(rawCalendarTask),
      );
      if (calendarTaskIcsMessage == null) {
        return null;
      }
    }
    final forwardedBlocks = <DraftForwardedBlock>[];
    if (rawForwardedBlocks != null) {
      if (rawForwardedBlocks is! List) {
        return null;
      }
      for (final entry in rawForwardedBlocks) {
        if (entry is! Map || entry.keys.any((key) => key is! String)) {
          return null;
        }
        final block = DraftForwardedBlock.fromJson(
          Map<String, dynamic>.from(entry),
        );
        if (block == null) {
          return null;
        }
        forwardedBlocks.add(block);
      }
    }
    return DraftDocument(
      jids: rawRecipients == null && rawJids is List
          ? rawJids.whereType<String>().toList(growable: false)
          : const <String>[],
      recipients: List<DraftRecipientData>.unmodifiable(recipients),
      body: rawBody as String?,
      subject: rawSubject as String?,
      quotingStanzaId: rawQuotingStanzaId as String?,
      quotingOriginId: rawQuotingOriginId as String?,
      quotingMucStanzaId: rawQuotingMucStanzaId as String?,
      quotingEmailMessageId: rawQuotingEmailMessageId as String?,
      quotingEmailAccountJid: rawQuotingEmailAccountJid as String?,
      quoteSnapshot: quoteSnapshot,
      attachmentMetadataIds: rawAttachmentIds is List
          ? rawAttachmentIds.whereType<String>().toList(growable: false)
          : const <String>[],
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: List<DraftForwardedBlock>.unmodifiable(forwardedBlocks),
      mayHaveBeenSent: rawMayHaveBeenSent == true,
      lastSendAttempt: lastSendAttempt,
      sentRevisions: sentRevisions,
    );
  }

  bool hasValidSendHistory(DraftCausalContext parents, DraftDot revision) {
    if (sentRevisions.counters.entries.any(
      (entry) =>
          entry.value <= 0 || (parents.counters[entry.key] ?? 0) < entry.value,
    )) {
      return false;
    }
    final attempt = lastSendAttempt;
    if (attempt == null) return true;
    return mayHaveBeenSent &&
        attempt.actorId.isNotEmpty &&
        attempt.actorId.trim() == attempt.actorId &&
        attempt.counter > 0 &&
        (revision == attempt || parents.contains(attempt));
  }

  bool hasSameContent(DraftDocument other, {bool includeSendHistory = true}) =>
      jsonEncode(toJson(includeSendHistory: includeSendHistory)) ==
      jsonEncode(other.toJson(includeSendHistory: includeSendHistory));

  DraftDocument withAttachmentMetadataIds(List<String> metadataIds) {
    return DraftDocument(
      recipients: authoritativeRecipients,
      body: body,
      subject: subject,
      quotingStanzaId: quotingStanzaId,
      quotingOriginId: quotingOriginId,
      quotingMucStanzaId: quotingMucStanzaId,
      quotingEmailMessageId: quotingEmailMessageId,
      quotingEmailAccountJid: quotingEmailAccountJid,
      quoteSnapshot: quoteSnapshot,
      attachmentMetadataIds: metadataIds,
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks,
      mayHaveBeenSent: mayHaveBeenSent,
      lastSendAttempt: lastSendAttempt,
      sentRevisions: sentRevisions,
    );
  }

  DraftDocument withRecipients(List<DraftRecipientData> recipients) {
    return DraftDocument(
      recipients: recipients,
      body: body,
      subject: subject,
      quotingStanzaId: quotingStanzaId,
      quotingOriginId: quotingOriginId,
      quotingMucStanzaId: quotingMucStanzaId,
      quotingEmailMessageId: quotingEmailMessageId,
      quotingEmailAccountJid: quotingEmailAccountJid,
      quoteSnapshot: quoteSnapshot,
      attachmentMetadataIds: attachmentMetadataIds,
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks,
      mayHaveBeenSent: mayHaveBeenSent,
      lastSendAttempt: lastSendAttempt,
      sentRevisions: sentRevisions,
    );
  }

  DraftQuoteTarget? get quoteTarget => DraftQuoteTarget.fromDraft(
    stanzaId: quotingStanzaId,
    originId: quotingOriginId,
    mucStanzaId: quotingMucStanzaId,
    emailMessageId: quotingEmailMessageId,
    emailAccountJid: quotingEmailAccountJid,
    snapshot: quoteSnapshot,
  );

  DraftDocument withWithdrawnQuote() {
    return DraftDocument(
      recipients: authoritativeRecipients,
      body: body,
      subject: subject,
      quotingStanzaId: quotingStanzaId,
      quotingOriginId: quotingOriginId,
      quotingMucStanzaId: quotingMucStanzaId,
      quotingEmailMessageId: quotingEmailMessageId,
      quotingEmailAccountJid: quotingEmailAccountJid,
      quoteSnapshot: quoteSnapshot!.withdrawn,
      attachmentMetadataIds: attachmentMetadataIds,
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks,
      mayHaveBeenSent: mayHaveBeenSent,
      lastSendAttempt: lastSendAttempt,
      sentRevisions: sentRevisions,
    );
  }

  DraftDocument withSendHistory({
    required DraftCausalContext sentRevisions,
    required DraftDot? lastSendAttempt,
  }) {
    if (sentRevisions == this.sentRevisions &&
        lastSendAttempt == this.lastSendAttempt) {
      return this;
    }
    return DraftDocument(
      recipients: authoritativeRecipients,
      body: body,
      subject: subject,
      quotingStanzaId: quotingStanzaId,
      quotingOriginId: quotingOriginId,
      quotingMucStanzaId: quotingMucStanzaId,
      quotingEmailMessageId: quotingEmailMessageId,
      quotingEmailAccountJid: quotingEmailAccountJid,
      quoteSnapshot: quoteSnapshot,
      attachmentMetadataIds: attachmentMetadataIds,
      calendarTaskIcsMessage: calendarTaskIcsMessage,
      forwardedBlocks: forwardedBlocks,
      mayHaveBeenSent: mayHaveBeenSent || lastSendAttempt != null,
      lastSendAttempt: lastSendAttempt,
      sentRevisions: sentRevisions,
    );
  }
}

class DraftDocumentConverter extends TypeConverter<DraftDocument, String> {
  const DraftDocumentConverter();

  @override
  DraftDocument fromSql(String fromDb) {
    final decoded = jsonDecode(fromDb);
    if (decoded is! Map) {
      throw const FormatException('Invalid draft document.');
    }
    return DraftDocument.fromJson(Map<String, dynamic>.from(decoded));
  }

  @override
  String toSql(DraftDocument value) => jsonEncode(value.toJson());
}

@Freezed(toJson: false, fromJson: false)
sealed class FileMetadataData
    with _$FileMetadataData
    implements Insertable<FileMetadataData> {
  bool get hasEncryptedSource =>
      encryptionKey != null ||
      encryptionIV != null ||
      encryptionScheme != null ||
      (sourceUrls?.any((url) {
            final uri = Uri.tryParse(url);
            return uri?.scheme == 'aesgcm' || uri?.hasFragment == true;
          }) ??
          false);

  factory FileMetadataData({
    required String id,
    required String filename,
    String? path,
    List<String>? sourceUrls,
    List<String>? draftSourceUrls,
    String? mimeType,
    int? sizeBytes,
    int? width,
    int? height,
    String? encryptionKey,
    String? encryptionIV,
    String? encryptionScheme,
    Map<mox.HashFunction, String>? cipherTextHashes,
    Map<mox.HashFunction, String>? plainTextHashes,
    String? thumbnailType,
    String? thumbnailData,
  }) => FileMetadataData.withFile(
    id: id,
    filename: filename,
    file: path == null ? null : AppOwnedFileLocation.fromStorage(path),
    sourceUrls: sourceUrls,
    draftSourceUrls: draftSourceUrls,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    width: width,
    height: height,
    encryptionKey: encryptionKey,
    encryptionIV: encryptionIV,
    encryptionScheme: encryptionScheme,
    cipherTextHashes: cipherTextHashes,
    plainTextHashes: plainTextHashes,
    thumbnailType: thumbnailType,
    thumbnailData: thumbnailData,
  );

  const factory FileMetadataData.withFile({
    required String id,
    required String filename,
    AppOwnedFileLocation? file,
    List<String>? sourceUrls,
    List<String>? draftSourceUrls,
    String? mimeType,
    int? sizeBytes,
    int? width,
    int? height,
    String? encryptionKey,
    String? encryptionIV,
    String? encryptionScheme,
    Map<mox.HashFunction, String>? cipherTextHashes,
    Map<mox.HashFunction, String>? plainTextHashes,
    String? thumbnailType,
    String? thumbnailData,
  }) = _FileMetadataData;

  const FileMetadataData._();

  FileMetadataData get draftDownloadMetadata {
    final urls = draftSourceUrls;
    if (urls == null || urls.isEmpty) return this;
    return copyWith(
      sourceUrls: urls,
      encryptionKey: null,
      encryptionIV: null,
      encryptionScheme: null,
      cipherTextHashes: null,
    );
  }

  String? get path => file?.path;

  FileMetadataData withLocalPath(String? path) => copyWith(
    file: path == null ? null : AppOwnedFileLocation.fromStorage(path),
  );

  Future<FileMetadataData> withVerifiedLocalPath() async {
    final location = file;
    final localPath = location?.path;
    if (location == null ||
        localPath == null ||
        await File(localPath).exists()) {
      return this;
    }
    return copyWith(
      file: AppOwnedFileLocation(reference: location.reference, path: null),
    );
  }

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) {
    Value<T?> nullableValue<T>(T? value) {
      if (nullToAbsent && value == null) {
        return const Value.absent();
      }
      return Value<T?>(value);
    }

    return FileMetadataCompanion(
      id: Value(id),
      filename: Value(filename),
      path: nullableValue(file?.reference.storageValue),
      sourceUrls: nullableValue(sourceUrls),
      draftSourceUrls: nullableValue(draftSourceUrls),
      mimeType: nullableValue(mimeType),
      sizeBytes: nullableValue(sizeBytes),
      width: nullableValue(width),
      height: nullableValue(height),
      encryptionKey: nullableValue(encryptionKey),
      encryptionIV: nullableValue(encryptionIV),
      encryptionScheme: nullableValue(encryptionScheme),
      cipherTextHashes: nullableValue(cipherTextHashes),
      plainTextHashes: nullableValue(plainTextHashes),
      thumbnailType: nullableValue(thumbnailType),
      thumbnailData: nullableValue(thumbnailData),
    ).toColumns(nullToAbsent);
  }
}

final class AttachmentGalleryItem {
  const AttachmentGalleryItem({
    required this.message,
    required this.metadata,
    required this.chat,
  });

  final Message message;
  final FileMetadataData metadata;
  final Chat? chat;
}

@UseRowClass(FileMetadataData)
class FileMetadata extends Table {
  TextColumn get id => text().clientDefault(() => uuid.v4())();

  TextColumn get filename => text()();

  TextColumn get path => text().nullable()();

  TextColumn get draftSourceUrls =>
      text().map(ListConverter<String>()).nullable()();

  TextColumn get sourceUrls => text().map(ListConverter<String>()).nullable()();

  TextColumn get mimeType => text().nullable()();

  IntColumn get sizeBytes => integer().nullable()();

  IntColumn get width => integer().nullable()();

  IntColumn get height => integer().nullable()();

  TextColumn get encryptionKey => text().nullable()();

  TextColumn get encryptionIV => text().nullable()();

  TextColumn get encryptionScheme => text().nullable()();

  TextColumn get cipherTextHashes => text().map(HashesConverter()).nullable()();

  TextColumn get plainTextHashes => text().map(HashesConverter()).nullable()();

  TextColumn get thumbnailType => text().nullable()();

  TextColumn get thumbnailData => text().nullable()();

  @override
  Set<Column<Object>>? get primaryKey => {id};
}

@Freezed(toJson: false, fromJson: false)
abstract class Sticker with _$Sticker {
  const factory Sticker({
    required String id,
    required String stickerPackID,
    required String fileMetadataID,
    required String description,
    required Map<String, String> suggestions,
  }) = _Sticker;
}

@UseRowClass(Sticker)
class Stickers extends Table {
  TextColumn get id => text()();

  TextColumn get stickerPackID => text()();

  TextColumn get fileMetadataID => text()();

  TextColumn get description => text()();

  TextColumn get suggestions => text().map(const MapStringStringConverter())();

  @override
  Set<Column> get primaryKey => {id};
}

@Freezed(toJson: false, fromJson: false)
abstract class StickerPack with _$StickerPack {
  const factory StickerPack({
    required String id,
    required String name,
    required String description,
    required String hashAlgorithm,
    required String hashValue,
    required bool restricted,
    required DateTime addedTimestamp,
    @Default(<Sticker>[]) List<Sticker> stickers,
    @Default(0) int sizeBytes,
    @Default(true) bool local,
  }) = _StickerPack;
}

@UseRowClass(StickerPack)
class StickerPacks extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get description => text()();

  TextColumn get hashAlgorithm => text()();

  TextColumn get hashValue => text()();

  BoolColumn get restricted => boolean()();

  DateTimeColumn get addedTimestamp => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@Freezed(toJson: false, fromJson: false)
abstract class Draft with _$Draft implements Insertable<Draft> {
  const factory Draft({
    required int id,
    required List<String> jids,
    required String draftSyncId,
    required DateTime draftUpdatedAt,
    required String draftSourceId,
    @Default(DraftCausalContext.empty()) DraftCausalContext draftCausalContext,
    @Default(<String>[]) List<String> draftHeadItemIds,
    @Default('') String draftConflictSearchText,
    @Default(false) bool draftConflictHasAttachments,
    @Default(<DraftRecipientData>[]) List<DraftRecipientData> draftRecipients,
    String? body,
    String? subject,
    String? quotingStanzaId,
    String? quotingOriginId,
    String? quotingMucStanzaId,
    String? quotingEmailMessageId,
    String? quotingEmailAccountJid,
    DraftQuoteSnapshot? quoteSnapshot,
    @Default(<String>[]) List<String> attachmentMetadataIds,
    CalendarTaskIcsMessage? calendarTaskIcsMessage,
    @Default(<DraftForwardedBlock>[]) List<DraftForwardedBlock> forwardedBlocks,
    @Default(false) bool autosaveEnabled,
    @Default(false) bool mayHaveBeenSent,
  }) = _Draft;

  const Draft._();

  DraftSyncMetadata get syncMetadata => DraftSyncMetadata(
    id: draftSyncId,
    updatedAt: draftUpdatedAt,
    sourceId: draftSourceId,
  );

  DraftCausalToken? get causalToken {
    final draftId = syncMetadata.normalizedId;
    final headIds = draftHeadItemIds
        .map((itemId) => itemId.trim())
        .where((itemId) => itemId.isNotEmpty)
        .toSet();
    if (draftId.isEmpty || headIds.isEmpty) {
      return null;
    }
    return DraftCausalToken(
      draftId: draftId,
      context: draftCausalContext,
      headItemIds: headIds,
      mayHaveBeenSent: mayHaveBeenSent,
    );
  }

  DraftRecipients get recipients =>
      DraftRecipients(jids: jids, storedRecipients: draftRecipients);

  DraftAttachmentMetadataIds get attachmentMetadata =>
      DraftAttachmentMetadataIds(attachmentMetadataIds);

  DraftQuoteTarget? get quoteTarget => DraftQuoteTarget.fromDraft(
    stanzaId: quotingStanzaId,
    originId: quotingOriginId,
    mucStanzaId: quotingMucStanzaId,
    emailMessageId: quotingEmailMessageId,
    emailAccountJid: quotingEmailAccountJid,
    snapshot: quoteSnapshot,
  );

  bool get hasSyncIdentity => syncMetadata.normalizedId.isNotEmpty;

  bool get hasAttachments =>
      attachmentMetadata.isNotEmpty || draftConflictHasAttachments;

  bool get hasConflict => draftHeadItemIds.length > 1;

  bool get hasCalendarTaskIcs => calendarTaskIcsMessage != null;

  bool get hasForwardedBlocks => forwardedBlocks.isNotEmpty;

  bool matchesSearchQuery(String lowerQuery) {
    return draftConflictSearchText.toLowerCase().contains(lowerQuery) ||
        recipients.matchesSearchQuery(
          lowerQuery,
          body: _searchBody,
          subject: subject,
        );
  }

  String? get _searchBody {
    final values = <String>[
      if (body?.trim().isNotEmpty == true) body!,
      ?quoteSnapshot?.subject,
      ?quoteSnapshot?.body,
      for (final block in forwardedBlocks) block.activePlainText,
    ];
    if (values.isEmpty) {
      return null;
    }
    return values.join('\n');
  }

  Draft copyWithSyncMetadata(DraftSyncMetadata metadata) {
    return copyWith(
      draftSyncId: metadata.id,
      draftUpdatedAt: metadata.updatedAt.toUtc(),
      draftSourceId: metadata.sourceId,
    );
  }

  Draft copyWithQuoteTarget(DraftQuoteTarget? target) {
    return copyWith(
      quotingStanzaId: target?.stanzaId,
      quotingOriginId: target?.originId,
      quotingMucStanzaId: target?.mucStanzaId,
      quotingEmailMessageId: target?.emailMessageId,
      quotingEmailAccountJid: target?.emailAccountJid,
      quoteSnapshot: target?.snapshot,
    );
  }

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) {
    Value<T?> nullableValue<T>(T? value) {
      if (nullToAbsent && value == null) {
        return const Value.absent();
      }
      return Value<T?>(value);
    }

    return DraftsCompanion(
      id: Value(id),
      jids: Value(jids),
      draftSyncId: Value(draftSyncId),
      draftUpdatedAt: Value(draftUpdatedAt),
      draftSourceId: Value(draftSourceId),
      draftCausalContext: Value(draftCausalContext),
      draftHeadItemIds: Value(draftHeadItemIds),
      draftConflictSearchText: Value(draftConflictSearchText),
      draftConflictHasAttachments: Value(draftConflictHasAttachments),
      draftRecipients: Value(draftRecipients),
      body: nullableValue(body),
      subject: nullableValue(subject),
      quotingStanzaId: nullableValue(quotingStanzaId),
      quotingOriginId: nullableValue(quotingOriginId),
      quotingMucStanzaId: nullableValue(quotingMucStanzaId),
      quotingEmailMessageId: nullableValue(quotingEmailMessageId),
      quotingEmailAccountJid: nullableValue(quotingEmailAccountJid),
      quoteSnapshot: nullableValue(quoteSnapshot),
      attachmentMetadataIds: Value(attachmentMetadataIds),
      calendarTaskIcsMessage: nullableValue(calendarTaskIcsMessage),
      forwardedBlocks: Value(forwardedBlocks),
      autosaveEnabled: Value(autosaveEnabled),
      mayHaveBeenSent: Value(mayHaveBeenSent),
    ).toColumns(nullToAbsent);
  }
}

@UseRowClass(Draft)
class Drafts extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get jids => text().map(ListConverter<String>())();

  TextColumn get draftSyncId => text().withDefault(const Constant(''))();

  DateTimeColumn get draftUpdatedAt =>
      dateTime().withDefault(currentDateAndTime)();

  TextColumn get draftSourceId =>
      text().withDefault(const Constant('legacy'))();

  TextColumn get draftCausalContext => text()
      .map(const DraftCausalContextConverter())
      .withDefault(const Constant('{}'))();

  TextColumn get draftHeadItemIds =>
      text().map(ListConverter<String>()).withDefault(const Constant('[]'))();

  TextColumn get draftConflictSearchText =>
      text().withDefault(const Constant(''))();

  BoolColumn get draftConflictHasAttachments =>
      boolean().withDefault(const Constant(false))();

  TextColumn get draftRecipients => text()
      .map(const DraftRecipientListConverter())
      .withDefault(const Constant('[]'))();

  TextColumn get body => text().nullable()();

  TextColumn get subject => text().nullable()();

  TextColumn get quotingStanzaId => text().nullable()();

  TextColumn get quotingOriginId => text().nullable()();

  TextColumn get quotingMucStanzaId => text().nullable()();

  TextColumn get quotingEmailMessageId => text().nullable()();

  TextColumn get quotingEmailAccountJid => text().nullable()();

  TextColumn get quoteSnapshot =>
      text().map(const DraftQuoteSnapshotConverter()).nullable()();

  TextColumn get attachmentMetadataIds =>
      text().map(ListConverter<String>()).withDefault(const Constant('[]'))();

  TextColumn get calendarTaskIcsMessage => text()
      .named('calendar_task_ics')
      .map(const CalendarTaskIcsMessageConverter())
      .nullable()();

  TextColumn get forwardedBlocks => text()
      .named('forwarded_blocks')
      .map(const DraftForwardedBlockListConverter())
      .withDefault(const Constant('[]'))();

  BoolColumn get autosaveEnabled =>
      boolean().named('autosave_enabled').withDefault(const Constant(false))();

  BoolColumn get mayHaveBeenSent =>
      boolean().withDefault(const Constant(false))();
}

final class DraftReplicaValue implements Insertable<DraftReplicaValue> {
  const DraftReplicaValue({
    required this.itemId,
    required this.draftSyncId,
    required this.actorId,
    required this.counter,
    required this.causalContext,
    required this.kind,
    required this.createdAt,
    required this.document,
    required this.attachmentMetadataIds,
    required this.publicationState,
    required this.syncIssue,
    this.withdrawnQuoteIds = const <String>[],
  });

  factory DraftReplicaValue.fromLegacy({
    required String syncId,
    required String sourceId,
    required DateTime updatedAt,
    required DraftDocument document,
    required String? principalAccountJid,
  }) {
    if (syncId.trim().isEmpty || sourceId.trim().isEmpty) {
      throw const FormatException('Legacy draft identity is missing.');
    }
    final metadata = DraftSyncMetadata.secondPrecision(
      id: syncId,
      sourceId: sourceId,
      updatedAt: updatedAt,
    );
    final importedDocument = document.withRecipients(<DraftRecipientData>[
      for (final recipient in document.authoritativeRecipients)
        recipient.forLegacyImport(principalAccountJid: principalAccountJid),
    ]);
    String actorFor(Map<String, dynamic> content) => const Uuid().v5(
      Namespace.url.value,
      jsonEncode(<String, Object>{
        'protocol': 'urn:axi:drafts/replica/v1/import',
        'draftId': metadata.id,
        'sourceId': metadata.sourceId,
        'updatedAt': metadata.updatedAt.toIso8601String(),
        'document': content,
      }),
    );

    final content = importedDocument.toJson();
    final actorId = actorFor(content);
    for (final key in const [
      DraftDocument._bodyKey,
      DraftDocument._subjectKey,
    ]) {
      final text = content[key] as String?;
      if (text == null) continue;
      final trimmed = text.trim();
      if (trimmed.isEmpty) {
        content.remove(key);
      } else {
        content[key] = trimmed;
      }
    }
    final wireActorId = actorFor(content);
    return DraftReplicaValue(
      itemId: itemIdFor(draftSyncId: metadata.id, actorId: actorId),
      draftSyncId: metadata.id,
      actorId: actorId,
      counter: 1,
      causalContext: wireActorId == actorId
          ? const DraftCausalContext.empty()
          : DraftCausalContext({wireActorId: 1}),
      kind: DraftReplicaKind.content,
      createdAt: metadata.updatedAt,
      document: importedDocument,
      attachmentMetadataIds: importedDocument.attachmentMetadataIds,
      publicationState: 'pending',
      syncIssue: null,
    );
  }

  final String itemId;
  final String draftSyncId;
  final String actorId;
  final int counter;
  final DraftCausalContext causalContext;
  final DraftReplicaKind kind;
  final DateTime createdAt;
  final DraftDocument? document;
  final List<String> attachmentMetadataIds;
  final String publicationState;
  final String? syncIssue;
  final List<String> withdrawnQuoteIds;

  static bool validWithdrawnQuoteIds(List<String> ids) =>
      ids.toSet().length == ids.length &&
      ids.every(
        (id) => id == id.toLowerCase() && Uuid.isValidUUID(fromString: id),
      );

  static String quoteWithdrawalActor(String itemId, int counter) =>
      const Uuid().v5(
        Namespace.url.value,
        jsonEncode(['urn:axi:drafts/quote-withdrawal', itemId, counter]),
      );

  bool get isQuoteWithdrawalSuccessor =>
      counter == 1 &&
      document?.quoteSnapshot?.retracted == true &&
      causalContext.counters.entries.any(
        (entry) =>
            actorId ==
            quoteWithdrawalActor(
              itemIdFor(draftSyncId: draftSyncId, actorId: entry.key),
              entry.value,
            ),
      );

  static String itemIdFor({
    required String draftSyncId,
    required String actorId,
  }) => const Uuid().v5(
    Namespace.url.value,
    jsonEncode(<String, String>{
      'protocol': 'urn:axi:drafts/replica/v1',
      'draftId': draftSyncId,
      'actorId': actorId,
    }),
  );

  static String legacyActorId({
    required String draftSyncId,
    required String sourceId,
  }) => const Uuid().v5(
    Namespace.url.value,
    jsonEncode(<String, String>{
      'protocol': 'urn:axi:drafts/replica/v1/legacy-actor',
      'draftId': draftSyncId.trim(),
      'sourceId': sourceId.trim(),
    }),
  );

  DraftCausalContext get sentRevisions => switch (kind) {
    DraftReplicaKind.sent => causalContext,
    DraftReplicaKind.content => document!.sentRevisions,
    DraftReplicaKind.discarded => const DraftCausalContext.empty(),
  };

  DraftDot get dot => DraftDot(actorId: actorId, counter: counter);

  DraftCausalContext get fullContext => causalContext.including(dot);

  Draft toDraftSnapshot({required int id, required bool autosaveEnabled}) {
    final document = this.document;
    if (!kind.hasDocument || document == null) {
      throw StateError('A draft snapshot requires a content revision.');
    }
    final recipients = document.authoritativeRecipients;
    return Draft(
      id: id,
      jids: recipients
          .map((recipient) => recipient.displayAddress)
          .toList(growable: false),
      draftSyncId: draftSyncId,
      draftUpdatedAt: createdAt,
      draftSourceId: actorId,
      draftCausalContext: fullContext,
      draftHeadItemIds: <String>[itemId],
      draftRecipients: recipients,
      body: document.body,
      subject: document.subject,
      quotingStanzaId: document.quotingStanzaId,
      quotingOriginId: document.quotingOriginId,
      quotingMucStanzaId: document.quotingMucStanzaId,
      quotingEmailMessageId: document.quotingEmailMessageId,
      quotingEmailAccountJid: document.quotingEmailAccountJid,
      quoteSnapshot: document.quoteSnapshot,
      attachmentMetadataIds: document.attachmentMetadataIds,
      calendarTaskIcsMessage: document.calendarTaskIcsMessage,
      forwardedBlocks: document.forwardedBlocks,
      autosaveEnabled: autosaveEnabled,
      mayHaveBeenSent: document.mayHaveBeenSent,
    );
  }

  bool dominates(DraftReplicaValue other) {
    if (fullContext.contains(other.dot)) return true;
    final source = other.migratedRevision;
    return source != null && causalContext.contains(source);
  }

  bool get isLocalOnly => publicationState == 'localOnly';
  bool get isLocalCheckpoint =>
      isLocalOnly || publicationState == 'localCheckpoint';

  static String migrationActor(String itemId, int counter) => const Uuid().v5(
    Namespace.url.value,
    jsonEncode(['urn:axi:drafts/plaintext-migration', itemId, counter]),
  );

  DraftDot? get migratedRevision {
    if (counter != 1) return null;
    for (final entry in causalContext.counters.entries) {
      final parent = itemIdFor(draftSyncId: draftSyncId, actorId: entry.key);
      if (actorId == migrationActor(parent, entry.value)) {
        return DraftDot(actorId: entry.key, counter: entry.value);
      }
    }
    return null;
  }

  bool get isPending => publicationState == 'pending';

  bool get isBlocked => publicationState == 'blocked';

  DraftReplicaValue copyWith({
    String? itemId,
    String? draftSyncId,
    String? actorId,
    int? counter,
    DraftCausalContext? causalContext,
    DraftReplicaKind? kind,
    DateTime? createdAt,
    DraftDocument? document,
    bool clearDocument = false,
    List<String>? attachmentMetadataIds,
    String? publicationState,
    String? syncIssue,
    bool clearSyncIssue = false,
    List<String>? withdrawnQuoteIds,
  }) {
    return DraftReplicaValue(
      itemId: itemId ?? this.itemId,
      draftSyncId: draftSyncId ?? this.draftSyncId,
      actorId: actorId ?? this.actorId,
      counter: counter ?? this.counter,
      causalContext: causalContext ?? this.causalContext,
      kind: kind ?? this.kind,
      createdAt: createdAt ?? this.createdAt,
      document: clearDocument ? null : document ?? this.document,
      attachmentMetadataIds:
          attachmentMetadataIds ?? this.attachmentMetadataIds,
      publicationState: publicationState ?? this.publicationState,
      syncIssue: clearSyncIssue ? null : syncIssue ?? this.syncIssue,
      withdrawnQuoteIds: withdrawnQuoteIds ?? this.withdrawnQuoteIds,
    );
  }

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) {
    return DraftReplicaValuesCompanion(
      itemId: Value(itemId),
      draftSyncId: Value(draftSyncId),
      actorId: Value(actorId),
      counter: Value(counter),
      causalContext: Value(causalContext),
      kind: Value(kind),
      createdAt: Value(createdAt.toUtc()),
      document: document == null && nullToAbsent
          ? const Value.absent()
          : Value(document),
      attachmentMetadataIds: Value(attachmentMetadataIds),
      publicationState: Value(publicationState),
      withdrawnQuoteIds: Value(withdrawnQuoteIds),
      syncIssue: syncIssue == null && nullToAbsent
          ? const Value.absent()
          : Value(syncIssue),
    ).toColumns(nullToAbsent);
  }
}

@UseRowClass(DraftReplicaValue)
@TableIndex(
  name: 'idx_draft_replica_values_draft_actor',
  columns: {#draftSyncId, #actorId},
  unique: true,
)
class DraftReplicaValues extends Table {
  TextColumn get itemId => text()();

  TextColumn get draftSyncId => text()();

  TextColumn get actorId => text()();

  IntColumn get counter => integer()();

  TextColumn get causalContext =>
      text().map(const DraftCausalContextConverter())();

  TextColumn get kind => text().map(const DraftReplicaKindConverter())();

  DateTimeColumn get createdAt => dateTime()();

  TextColumn get document =>
      text().map(const DraftDocumentConverter()).nullable()();

  TextColumn get attachmentMetadataIds =>
      text().map(ListConverter<String>()).withDefault(const Constant('[]'))();

  TextColumn get publicationState =>
      text().withDefault(const Constant('pending'))();

  TextColumn get syncIssue => text().nullable()();

  TextColumn get withdrawnQuoteIds =>
      text().map(ListConverter<String>()).withDefault(const Constant('[]'))();

  @override
  Set<Column<Object>> get primaryKey => {itemId};
}

@DataClassName('DraftAttachmentRef')
class DraftAttachmentRefs extends Table {
  IntColumn get draftId => integer().references(Drafts, #id)();

  TextColumn get fileMetadataId => text().references(FileMetadata, #id)();

  @override
  Set<Column> get primaryKey => {draftId, fileMetadataId};
}

@DataClassName('DraftReplicaAttachmentRef')
class DraftReplicaAttachmentRefs extends Table {
  TextColumn get itemId => text().references(DraftReplicaValues, #itemId)();

  TextColumn get fileMetadataId => text().references(FileMetadata, #id)();

  @override
  Set<Column<Object>> get primaryKey => {itemId, fileMetadataId};
}
