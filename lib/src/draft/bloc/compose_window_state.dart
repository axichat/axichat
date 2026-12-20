// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'compose_window_cubit.dart';

@immutable
class ComposeWindowState extends Equatable {
  const ComposeWindowState({
    this.windows = const [],
    this.activeId,
    this.minimized = false,
  });

  final List<ComposeWindowEntry> windows;
  final int? activeId;
  final bool minimized;

  ComposeWindowEntry get active =>
      windows.singleWhere((tab) => tab.id == activeId);

  @override
  List<Object?> get props => [windows, activeId, minimized];
}

@immutable
class ComposeWindowEntry extends Equatable {
  const ComposeWindowEntry({
    required this.id,
    required this.seed,
    required this.draftId,
    this.lastSavedAt,
  });

  final int id;
  final ComposeDraftSeed seed;
  final int? draftId;
  final DateTime? lastSavedAt;

  DateTime? get modifiedAt => lastSavedAt ?? seed.modifiedAt;

  @override
  List<Object?> get props => [id, seed, draftId, lastSavedAt];
}
