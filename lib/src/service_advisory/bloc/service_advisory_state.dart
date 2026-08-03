// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'service_advisory_cubit.dart';

final class ServiceAdvisoryPresentation extends Equatable {
  const ServiceAdvisoryPresentation({
    required this.advisory,
    required this.phase,
  });

  final ServiceAdvisory advisory;
  final ServiceAdvisoryPhase phase;

  Map<String, Object?> get fingerprintData => <String, Object?>{
    'id': advisory.id,
    'kind': advisory.kind.name,
    'phase': phase.name,
    'severity': advisory.severity.name,
    'title': advisory.title,
    'starts_at': advisory.startsAt.toIso8601String(),
    'ends_at': advisory.endsAt?.toIso8601String(),
    'update_id': advisory.latestUpdate?.id,
    'update_at': advisory.latestUpdate?.publishedAt.toIso8601String(),
    'update_message': advisory.latestUpdate?.message,
  };

  @override
  List<Object?> get props => <Object?>[advisory, phase];
}

final class ServiceAdvisoryState extends Equatable {
  const ServiceAdvisoryState({
    required this.evaluatedAt,
    this.placement = ServiceAdvisoryPlacement.hidden,
    this.activity = ServiceAdvisoryActivity.foreground,
    this.confirmedAdvisories = const <ServiceAdvisory>[],
    this.latestFetchSucceeded = false,
    this.dismissedFingerprint,
  });

  final ServiceAdvisoryPlacement placement;
  final ServiceAdvisoryActivity activity;
  final List<ServiceAdvisory> confirmedAdvisories;
  final bool latestFetchSucceeded;
  final DateTime evaluatedAt;
  final String? dismissedFingerprint;

  List<ServiceAdvisoryPresentation> get visibleAdvisories {
    if (placement == ServiceAdvisoryPlacement.hidden || !latestFetchSucceeded) {
      return const <ServiceAdvisoryPresentation>[];
    }
    final active = <ServiceAdvisoryPresentation>[];
    final scheduled = <ServiceAdvisoryPresentation>[];
    for (final advisory in confirmedAdvisories) {
      final phase = advisory.phaseAt(evaluatedAt);
      if (phase == ServiceAdvisoryPhase.active) {
        active.add(
          ServiceAdvisoryPresentation(advisory: advisory, phase: phase!),
        );
      } else if (phase == ServiceAdvisoryPhase.scheduled &&
          advisory.kind == ServiceAdvisoryKind.maintenance) {
        scheduled.add(
          ServiceAdvisoryPresentation(advisory: advisory, phase: phase!),
        );
      }
    }
    active.sort(_comparePresentations);
    scheduled.sort((left, right) {
      final startComparison = left.advisory.startsAt.compareTo(
        right.advisory.startsAt,
      );
      return startComparison != 0
          ? startComparison
          : left.advisory.id.compareTo(right.advisory.id);
    });
    final visible = <ServiceAdvisoryPresentation>[...active];
    if (placement.showsScheduledMaintenance && scheduled.isNotEmpty) {
      visible.add(scheduled.first);
    }
    return List<ServiceAdvisoryPresentation>.unmodifiable(visible);
  }

  String? get visibleFingerprint => _fingerprint(visibleAdvisories);

  List<ServiceAdvisoryPresentation> get presentedAdvisories {
    final visible = visibleAdvisories;
    final fingerprint = _fingerprint(visible);
    return fingerprint != null && fingerprint == dismissedFingerprint
        ? const <ServiceAdvisoryPresentation>[]
        : visible;
  }

  String? _fingerprint(List<ServiceAdvisoryPresentation> visible) {
    if (visible.isEmpty) return null;
    final fingerprintItems =
        visible.map((presentation) => presentation.fingerprintData).toList()
          ..sort(
            (left, right) =>
                (left['id']! as String).compareTo(right['id']! as String),
          );
    return jsonEncode(fingerprintItems);
  }

  int _comparePresentations(
    ServiceAdvisoryPresentation left,
    ServiceAdvisoryPresentation right,
  ) {
    final severityComparison = right.advisory.severity.index.compareTo(
      left.advisory.severity.index,
    );
    if (severityComparison != 0) return severityComparison;
    final startComparison = left.advisory.startsAt.compareTo(
      right.advisory.startsAt,
    );
    return startComparison != 0
        ? startComparison
        : left.advisory.id.compareTo(right.advisory.id);
  }

  ServiceAdvisoryState copyWith({
    ServiceAdvisoryPlacement? placement,
    ServiceAdvisoryActivity? activity,
    List<ServiceAdvisory>? confirmedAdvisories,
    bool? latestFetchSucceeded,
    DateTime? evaluatedAt,
    String? dismissedFingerprint,
    bool clearDismissedFingerprint = false,
  }) => ServiceAdvisoryState(
    placement: placement ?? this.placement,
    activity: activity ?? this.activity,
    confirmedAdvisories: confirmedAdvisories ?? this.confirmedAdvisories,
    latestFetchSucceeded: latestFetchSucceeded ?? this.latestFetchSucceeded,
    evaluatedAt: evaluatedAt ?? this.evaluatedAt,
    dismissedFingerprint: clearDismissedFingerprint
        ? null
        : dismissedFingerprint ?? this.dismissedFingerprint,
  );

  @override
  List<Object?> get props => <Object?>[
    placement,
    activity,
    confirmedAdvisories,
    latestFetchSucceeded,
    evaluatedAt,
    dismissedFingerprint,
  ];
}
