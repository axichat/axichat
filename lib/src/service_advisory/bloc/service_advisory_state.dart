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
    this.confirmedAdvisory,
    this.latestFetchSucceeded = false,
    this.dismissedFingerprint,
  });

  final ServiceAdvisoryPlacement placement;
  final ServiceAdvisoryActivity activity;
  final ServiceAdvisory? confirmedAdvisory;
  final bool latestFetchSucceeded;
  final DateTime evaluatedAt;
  final String? dismissedFingerprint;

  ServiceAdvisoryPresentation? get visibleAdvisory {
    if (placement == ServiceAdvisoryPlacement.hidden || !latestFetchSucceeded) {
      return null;
    }
    final advisory = confirmedAdvisory;
    final phase = advisory?.phaseAt(evaluatedAt);
    if (advisory == null ||
        phase == null ||
        (phase == ServiceAdvisoryPhase.scheduled &&
            !placement.showsScheduledMaintenance)) {
      return null;
    }
    return ServiceAdvisoryPresentation(advisory: advisory, phase: phase);
  }

  String? get visibleFingerprint {
    final visible = visibleAdvisory;
    return visible == null ? null : jsonEncode(visible.fingerprintData);
  }

  ServiceAdvisoryPresentation? get presentedAdvisory {
    final visible = visibleAdvisory;
    if (visible == null ||
        jsonEncode(visible.fingerprintData) == dismissedFingerprint) {
      return null;
    }
    return visible;
  }

  ServiceAdvisoryState copyWith({
    ServiceAdvisoryPlacement? placement,
    ServiceAdvisoryActivity? activity,
    ServiceAdvisory? confirmedAdvisory,
    bool clearConfirmedAdvisory = false,
    bool? latestFetchSucceeded,
    DateTime? evaluatedAt,
    String? dismissedFingerprint,
    bool clearDismissedFingerprint = false,
  }) => ServiceAdvisoryState(
    placement: placement ?? this.placement,
    activity: activity ?? this.activity,
    confirmedAdvisory: clearConfirmedAdvisory
        ? null
        : confirmedAdvisory ?? this.confirmedAdvisory,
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
    confirmedAdvisory,
    latestFetchSucceeded,
    evaluatedAt,
    dismissedFingerprint,
  ];
}
