// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/unicode_safety.dart';
import 'package:equatable/equatable.dart';
import 'package:http/http.dart' as http;

enum ServiceAdvisoryKind { incident, maintenance }

enum ServiceAdvisoryPhase { scheduled, active }

enum ServiceAdvisorySeverity { warning, downtime }

enum _ServiceAdvisoryStatus {
  operational,
  resolved,
  degraded,
  downtime,
  maintenance;

  static _ServiceAdvisoryStatus? fromFeed(Object? value) =>
      switch (_nonEmptyString(value)?.toLowerCase()) {
        'operational' => operational,
        'resolved' || 'cancelled' || 'completed' => resolved,
        'degraded' => degraded,
        'downtime' => downtime,
        'maintenance' => maintenance,
        _ => null,
      };

  bool get isFinished => switch (this) {
    operational || resolved => true,
    degraded || downtime || maintenance => false,
  };

  bool isCurrentFor(ServiceAdvisoryKind kind) => switch ((kind, this)) {
    (ServiceAdvisoryKind.incident, degraded || downtime) => true,
    (ServiceAdvisoryKind.maintenance, maintenance) => true,
    _ => false,
  };

  ServiceAdvisorySeverity? severityFor(ServiceAdvisoryKind kind) => switch ((
    kind,
    this,
  )) {
    (ServiceAdvisoryKind.incident, downtime) =>
      ServiceAdvisorySeverity.downtime,
    (ServiceAdvisoryKind.incident, degraded) => ServiceAdvisorySeverity.warning,
    (ServiceAdvisoryKind.maintenance, maintenance) =>
      ServiceAdvisorySeverity.warning,
    _ => null,
  };
}

final class ServiceAdvisoryUpdate extends Equatable {
  const ServiceAdvisoryUpdate({
    required this.id,
    required this.publishedAt,
    this.message,
  });

  final String id;
  final DateTime publishedAt;
  final String? message;

  @override
  List<Object?> get props => <Object?>[id, publishedAt, message];
}

final class ServiceAdvisory extends Equatable {
  const ServiceAdvisory({
    required this.id,
    required this.kind,
    required this.severity,
    required this.startsAt,
    this.endsAt,
    this.title,
    this.latestUpdate,
  });

  final String id;
  final ServiceAdvisoryKind kind;
  final ServiceAdvisorySeverity severity;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String? title;
  final ServiceAdvisoryUpdate? latestUpdate;

  ServiceAdvisoryPhase? phaseAt(DateTime now) {
    final instant = now.toUtc();
    if (kind == ServiceAdvisoryKind.incident && instant.isBefore(startsAt)) {
      return null;
    }
    if (instant.isBefore(startsAt)) {
      return ServiceAdvisoryPhase.scheduled;
    }
    final end = endsAt;
    if (end != null && !instant.isBefore(end)) {
      return null;
    }
    return ServiceAdvisoryPhase.active;
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    kind,
    severity,
    startsAt,
    endsAt,
    title,
    latestUpdate,
  ];
}

final class ServiceAdvisoryService {
  ServiceAdvisoryService({
    required http.Client httpClient,
    Set<String> resourcePublicNames = const {'axi.im', 'axi.chat'},
    Duration? requestTimeout,
  }) : _httpClient = httpClient,
       _resourcePublicNames = resourcePublicNames,
       _requestTimeout = requestTimeout ?? const Duration(seconds: 15);

  static final Uri feedUri = Uri.parse('https://status.axi.chat/index.json');

  final http.Client _httpClient;
  final Set<String> _resourcePublicNames;
  final Duration _requestTimeout;
  final Set<Completer<void>> _requests = {};

  void cancelRequests() {
    for (final request in _requests) {
      if (!request.isCompleted) request.complete();
    }
  }

  Future<List<ServiceAdvisory>?> fetchAdvisories() async {
    final abortRequest = Completer<void>();
    _requests.add(abortRequest);
    try {
      final request =
          http.AbortableRequest(
              'GET',
              feedUri,
              abortTrigger: abortRequest.future,
            )
            ..followRedirects = false
            ..headers['Accept'] = 'application/json';
      final fetch = () async {
        final streamedResponse = await _httpClient.send(request);
        final response = await http.Response.fromStream(streamedResponse);
        if (response.statusCode != 200) return null;
        return parseServiceAdvisories(
          jsonDecode(response.body),
          resourcePublicNames: _resourcePublicNames,
        );
      }();
      return await Future.any<List<ServiceAdvisory>?>([
        fetch,
        abortRequest.future.then<List<ServiceAdvisory>?>((_) => null),
      ]).timeout(
        _requestTimeout,
        onTimeout: () {
          abortRequest.complete();
          return null;
        },
      );
    } on http.ClientException {
      return null;
    } on IOException {
      return null;
    } on FormatException {
      return null;
    } finally {
      _requests.remove(abortRequest);
    }
  }
}

List<ServiceAdvisory>? parseServiceAdvisories(
  Object? payload, {
  Set<String> resourcePublicNames = const {'axi.im', 'axi.chat'},
}) {
  final normalizedNames = resourcePublicNames
      .map((name) => name.trim().toLowerCase())
      .toSet();
  final root = _stringMap(payload);
  final included = root?['included'];
  if (root == null || included is! List<Object?>) {
    return null;
  }

  final includedByReference = <String, Map<String, Object?>>{};
  for (final item in included) {
    final object = _stringMap(item);
    final type = _nonEmptyString(object?['type']);
    final id = _identifier(object?['id']);
    if (object == null || type == null || id == null) continue;
    includedByReference[_referenceKey(type, id)] = object;
  }

  final targetResourceIds = <String>{};
  for (final resource in includedByReference.values) {
    if (resource['type'] != 'status_page_resource') continue;
    final attributes = _stringMap(resource['attributes']);
    final publicName = _nonEmptyString(attributes?['public_name']);
    if (publicName != null &&
        normalizedNames.contains(publicName.toLowerCase())) {
      final id = _identifier(resource['id']);
      if (id != null) targetResourceIds.add(id);
    }
  }
  if (targetResourceIds.isEmpty) return <ServiceAdvisory>[];

  final advisories = <ServiceAdvisory>[];
  for (final report in includedByReference.values) {
    if (report['type'] != 'status_report') continue;
    final reportId = _identifier(report['id']);
    if (reportId == null) continue;
    final attributes = _stringMap(report['attributes']);
    if (attributes == null) continue;
    final kind = switch (_nonEmptyString(attributes['report_type'])) {
      'maintenance' => ServiceAdvisoryKind.maintenance,
      _ => null,
    };
    if (kind == null) continue;
    final reportStatus = _ServiceAdvisoryStatus.fromFeed(
      attributes['aggregate_state'],
    );
    if (reportStatus?.isFinished ?? false) {
      continue;
    }
    if (kind == ServiceAdvisoryKind.incident &&
        (reportStatus == null || !reportStatus.isCurrentFor(kind))) {
      continue;
    }

    final startsAt = _timestamp(attributes['starts_at']);
    final endsAt = _timestamp(attributes['ends_at']);
    if (startsAt == null ||
        (endsAt != null && !endsAt.isAfter(startsAt)) ||
        (kind == ServiceAdvisoryKind.maintenance && endsAt == null)) {
      continue;
    }

    final targetResources = _affectedTargetResources(
      attributes['affected_resources'],
      targetResourceIds,
    );
    if (targetResources == null || targetResources.isEmpty) continue;
    final targetStatuses = targetResources.values
        .whereType<_ServiceAdvisoryStatus>()
        .toList(growable: false);
    final severity = kind == ServiceAdvisoryKind.maintenance
        ? ServiceAdvisorySeverity.warning
        : targetStatuses.isEmpty
        ? reportStatus?.severityFor(kind)
        : _severityForReport(kind, targetStatuses);
    if (severity == null) continue;

    final reportRelationships = _stringMap(report['relationships']);
    final updateReferences = _relationshipReferences(
      reportRelationships?['status_updates'],
    );
    final relevantUpdates = <ServiceAdvisoryUpdate>[];
    for (final updateReference in updateReferences ?? const []) {
      if (updateReference.type != 'status_update') continue;
      final update =
          includedByReference[_referenceKey(
            updateReference.type,
            updateReference.id,
          )];
      final updateAttributes = _stringMap(update?['attributes']);
      final publishedAt = _timestamp(updateAttributes?['published_at']);
      final affectedResources = updateAttributes?['affected_resources'];
      if (updateAttributes == null || publishedAt == null) continue;
      if (affectedResources != null && affectedResources is! List<Object?>) {
        continue;
      }
      if (affectedResources case final List<Object?> resources
          when resources.isNotEmpty) {
        final updateTargetResources = _affectedTargetResources(
          resources,
          targetResourceIds,
        );
        if (updateTargetResources == null || updateTargetResources.isEmpty) {
          continue;
        }
      }
      relevantUpdates.add(
        ServiceAdvisoryUpdate(
          id: updateReference.id,
          publishedAt: publishedAt,
          message: _remoteText(updateAttributes['message']),
        ),
      );
    }
    relevantUpdates.sort((left, right) {
      final publishedComparison = left.publishedAt.compareTo(right.publishedAt);
      return publishedComparison != 0
          ? publishedComparison
          : left.id.compareTo(right.id);
    });

    advisories.add(
      ServiceAdvisory(
        id: reportId,
        kind: kind,
        severity: severity,
        startsAt: startsAt,
        endsAt: endsAt,
        title: _remoteText(attributes['title']),
        latestUpdate: relevantUpdates.isEmpty ? null : relevantUpdates.last,
      ),
    );
  }
  advisories.sort((left, right) {
    final startComparison = left.startsAt.compareTo(right.startsAt);
    return startComparison != 0 ? startComparison : left.id.compareTo(right.id);
  });
  return List<ServiceAdvisory>.unmodifiable(advisories);
}

Map<String, _ServiceAdvisoryStatus?>? _affectedTargetResources(
  Object? value,
  Set<String> targetResourceIds,
) {
  if (value is! List<Object?>) {
    return null;
  }
  final resources = <String, _ServiceAdvisoryStatus?>{};
  for (final item in value) {
    final resource = _stringMap(item);
    final id = _identifier(resource?['status_page_resource_id']);
    if (resource == null || id == null) return null;
    if (!targetResourceIds.contains(id)) continue;
    resources[id] = _ServiceAdvisoryStatus.fromFeed(resource['status']);
  }
  return resources;
}

ServiceAdvisorySeverity? _severityForReport(
  ServiceAdvisoryKind kind,
  Iterable<_ServiceAdvisoryStatus> statuses,
) {
  ServiceAdvisorySeverity? severity;
  for (final status in statuses) {
    final candidate = status.severityFor(kind);
    if (candidate == ServiceAdvisorySeverity.downtime) return candidate;
    severity ??= candidate;
  }
  return severity;
}

List<({String type, String id})>? _relationshipReferences(Object? value) {
  final relationship = _stringMap(value);
  final data = relationship?['data'];
  if (relationship == null || data is! List<Object?>) return null;
  final references = <({String type, String id})>[];
  for (final item in data) {
    final reference = _stringMap(item);
    final type = _nonEmptyString(reference?['type']);
    final id = _identifier(reference?['id']);
    if (type == null || id == null) return null;
    references.add((type: type, id: id));
  }
  return references;
}

Map<String, Object?>? _stringMap(Object? value) {
  if (value is! Map<Object?, Object?>) return null;
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    if (entry.key case final String key) result[key] = entry.value;
  }
  return result;
}

String _referenceKey(String type, String id) => '$type\u0000$id';

String? _identifier(Object? value) => switch (value) {
  final String value when value.trim().isNotEmpty => value.trim(),
  final int value => value.toString(),
  _ => null,
};

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _remoteText(Object? value) {
  final text = _nonEmptyString(value);
  if (text == null) return null;
  final sanitized = sanitizeUnicodeControls(text).value.trim();
  return sanitized.isEmpty ? null : sanitized;
}

DateTime? _timestamp(Object? value) {
  final text = _nonEmptyString(value);
  if (text == null) return null;
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(?:(Z)|([+-])(\d{2}):(\d{2}))$',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  final offsetHour = match.group(9) == null ? null : int.parse(match.group(9)!);
  final offsetMinute = match.group(10) == null
      ? null
      : int.parse(match.group(10)!);
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > DateTime.utc(year, month + 1, 0).day ||
      hour > 23 ||
      minute > 59 ||
      second > 59 ||
      (offsetHour != null && offsetHour > 23) ||
      (offsetMinute != null && offsetMinute > 59)) {
    return null;
  }
  return DateTime.tryParse(text)?.toUtc();
}
