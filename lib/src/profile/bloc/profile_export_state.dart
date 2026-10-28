// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'profile_export_cubit.dart';

class ProfileExportState {
  const ProfileExportState({
    this.status = RequestStatus.none,
    this.activeKind,
    this.completedItems = 0,
    this.totalItems = 0,
  });

  final RequestStatus status;
  final ProfileExportKind? activeKind;
  final int completedItems;
  final int totalItems;

  bool get isBusy => status.isLoading;

  ProfileExportState copyWith({
    RequestStatus? status,
    ProfileExportKind? activeKind,
    int? completedItems,
    int? totalItems,
    bool clearActiveKind = false,
    bool clearProgress = false,
  }) => ProfileExportState(
    status: status ?? this.status,
    activeKind: clearActiveKind ? null : activeKind ?? this.activeKind,
    completedItems: clearProgress ? 0 : completedItems ?? this.completedItems,
    totalItems: clearProgress ? 0 : totalItems ?? this.totalItems,
  );
}
