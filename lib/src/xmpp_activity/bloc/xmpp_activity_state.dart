// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'xmpp_activity_cubit.dart';

class XmppActivityState {
  const XmppActivityState({this.operations = const []});

  final List<XmppOperation> operations;

  XmppActivityState copyWith({List<XmppOperation>? operations}) =>
      XmppActivityState(operations: operations ?? this.operations);
}

class XmppOperation {
  XmppOperation({
    required this.id,
    required this.kind,
    required this.startedAt,
    this.accountJid,
    this.status = XmppOperationStatus.inProgress,
    this.triggerRevision = 0,
    this.targetProgress,
  });

  final String id;
  final XmppOperationKind kind;
  final String? accountJid;
  final DateTime startedAt;
  final XmppOperationStatus status;
  final int triggerRevision;
  final ({int succeeded, int total})? targetProgress;

  XmppOperationLabelKey get labelKey => switch (status) {
    XmppOperationStatus.inProgress => switch (kind) {
      XmppOperationKind.pubSubBookmarks =>
        XmppOperationLabelKey.pubSubBookmarksStart,
      XmppOperationKind.pubSubConversations =>
        XmppOperationLabelKey.pubSubConversationsStart,
      XmppOperationKind.pubSubDrafts => XmppOperationLabelKey.pubSubDraftsStart,
      XmppOperationKind.draftSave => XmppOperationLabelKey.draftSaveStart,
      XmppOperationKind.pubSubSpam => XmppOperationLabelKey.pubSubSpamStart,
      XmppOperationKind.pubSubAddressBlock =>
        XmppOperationLabelKey.pubSubAddressBlockStart,
      XmppOperationKind.pubSubCalendarSnapshot =>
        XmppOperationLabelKey.pubSubCalendarSnapshotStart,
      XmppOperationKind.pubSubAvatarMetadata =>
        XmppOperationLabelKey.pubSubAvatarMetadataStart,
      XmppOperationKind.pubSubFetch => XmppOperationLabelKey.pubSubFetchStart,
      XmppOperationKind.mamGlobalSync => XmppOperationLabelKey.mamGlobalStart,
      XmppOperationKind.mamMucSync => XmppOperationLabelKey.mamMucStart,
      XmppOperationKind.mamFetch => XmppOperationLabelKey.mamFetchStart,
      XmppOperationKind.mucCreate => XmppOperationLabelKey.mucCreateStart,
      XmppOperationKind.mucJoin => XmppOperationLabelKey.mucJoinStart,
      XmppOperationKind.selfAvatarPublish =>
        XmppOperationLabelKey.selfAvatarPublishStart,
      XmppOperationKind.omemoInitialization =>
        XmppOperationLabelKey.omemoInitializationStart,
      XmppOperationKind.omemoDeviceMaintenance =>
        XmppOperationLabelKey.omemoDeviceMaintenanceStart,
      XmppOperationKind.omemoDeviceRefresh =>
        XmppOperationLabelKey.omemoDeviceRefreshStart,
      XmppOperationKind.omemoSession || XmppOperationKind.omemoSessionRepair =>
        XmppOperationLabelKey.omemoSessionStart,
      XmppOperationKind.omemoPreKeyRotation =>
        XmppOperationLabelKey.omemoPreKeyRotationStart,
    },
    XmppOperationStatus.success => switch (kind) {
      XmppOperationKind.pubSubBookmarks =>
        XmppOperationLabelKey.pubSubBookmarksSuccess,
      XmppOperationKind.pubSubConversations =>
        XmppOperationLabelKey.pubSubConversationsSuccess,
      XmppOperationKind.pubSubDrafts =>
        XmppOperationLabelKey.pubSubDraftsSuccess,
      XmppOperationKind.draftSave => XmppOperationLabelKey.draftSaveSuccess,
      XmppOperationKind.pubSubSpam => XmppOperationLabelKey.pubSubSpamSuccess,
      XmppOperationKind.pubSubAddressBlock =>
        XmppOperationLabelKey.pubSubAddressBlockSuccess,
      XmppOperationKind.pubSubCalendarSnapshot =>
        XmppOperationLabelKey.pubSubCalendarSnapshotSuccess,
      XmppOperationKind.pubSubAvatarMetadata =>
        XmppOperationLabelKey.pubSubAvatarMetadataSuccess,
      XmppOperationKind.pubSubFetch => XmppOperationLabelKey.pubSubFetchSuccess,
      XmppOperationKind.mamGlobalSync => XmppOperationLabelKey.mamGlobalSuccess,
      XmppOperationKind.mamMucSync => XmppOperationLabelKey.mamMucSuccess,
      XmppOperationKind.mamFetch => XmppOperationLabelKey.mamFetchSuccess,
      XmppOperationKind.mucCreate => XmppOperationLabelKey.mucCreateSuccess,
      XmppOperationKind.mucJoin => XmppOperationLabelKey.mucJoinSuccess,
      XmppOperationKind.selfAvatarPublish =>
        XmppOperationLabelKey.selfAvatarPublishSuccess,
      XmppOperationKind.omemoInitialization =>
        XmppOperationLabelKey.omemoInitializationSuccess,
      XmppOperationKind.omemoDeviceMaintenance =>
        XmppOperationLabelKey.omemoDeviceMaintenanceSuccess,
      XmppOperationKind.omemoDeviceRefresh =>
        XmppOperationLabelKey.omemoDeviceRefreshSuccess,
      XmppOperationKind.omemoSession || XmppOperationKind.omemoSessionRepair =>
        XmppOperationLabelKey.omemoSessionSuccess,
      XmppOperationKind.omemoPreKeyRotation =>
        XmppOperationLabelKey.omemoPreKeyRotationSuccess,
    },
    XmppOperationStatus.failure => switch (kind) {
      XmppOperationKind.pubSubBookmarks =>
        XmppOperationLabelKey.pubSubBookmarksFailure,
      XmppOperationKind.pubSubConversations =>
        XmppOperationLabelKey.pubSubConversationsFailure,
      XmppOperationKind.pubSubDrafts =>
        XmppOperationLabelKey.pubSubDraftsFailure,
      XmppOperationKind.draftSave => XmppOperationLabelKey.draftSaveFailure,
      XmppOperationKind.pubSubSpam => XmppOperationLabelKey.pubSubSpamFailure,
      XmppOperationKind.pubSubAddressBlock =>
        XmppOperationLabelKey.pubSubAddressBlockFailure,
      XmppOperationKind.pubSubCalendarSnapshot =>
        XmppOperationLabelKey.pubSubCalendarSnapshotFailure,
      XmppOperationKind.pubSubAvatarMetadata =>
        XmppOperationLabelKey.pubSubAvatarMetadataFailure,
      XmppOperationKind.pubSubFetch => XmppOperationLabelKey.pubSubFetchFailure,
      XmppOperationKind.mamGlobalSync => XmppOperationLabelKey.mamGlobalFailure,
      XmppOperationKind.mamMucSync => XmppOperationLabelKey.mamMucFailure,
      XmppOperationKind.mamFetch => XmppOperationLabelKey.mamFetchFailure,
      XmppOperationKind.mucCreate => XmppOperationLabelKey.mucCreateFailure,
      XmppOperationKind.mucJoin => XmppOperationLabelKey.mucJoinFailure,
      XmppOperationKind.selfAvatarPublish =>
        XmppOperationLabelKey.selfAvatarPublishFailure,
      XmppOperationKind.omemoInitialization =>
        XmppOperationLabelKey.omemoInitializationFailure,
      XmppOperationKind.omemoDeviceMaintenance =>
        XmppOperationLabelKey.omemoDeviceMaintenanceFailure,
      XmppOperationKind.omemoDeviceRefresh =>
        XmppOperationLabelKey.omemoDeviceRefreshFailure,
      XmppOperationKind.omemoSession || XmppOperationKind.omemoSessionRepair =>
        XmppOperationLabelKey.omemoSessionFailure,
      XmppOperationKind.omemoPreKeyRotation =>
        XmppOperationLabelKey.omemoPreKeyRotationFailure,
    },
  };

  XmppOperation copyWith({
    XmppOperationStatus? status,
    DateTime? startedAt,
    String? accountJid,
    int? triggerRevision,
    ({int succeeded, int total})? targetProgress,
  }) => XmppOperation(
    id: id,
    kind: kind,
    accountJid: accountJid ?? this.accountJid,
    startedAt: startedAt ?? this.startedAt,
    status: status ?? this.status,
    triggerRevision: triggerRevision ?? this.triggerRevision,
    targetProgress: targetProgress ?? this.targetProgress,
  );
}

enum XmppOperationStatus { inProgress, success, failure }

enum XmppOperationLabelKey {
  pubSubBookmarksStart,
  pubSubBookmarksSuccess,
  pubSubBookmarksFailure,
  pubSubConversationsStart,
  pubSubConversationsSuccess,
  pubSubConversationsFailure,
  pubSubDraftsStart,
  pubSubDraftsSuccess,
  pubSubDraftsFailure,
  draftSaveStart,
  draftSaveSuccess,
  draftSaveFailure,
  pubSubSpamStart,
  pubSubSpamSuccess,
  pubSubSpamFailure,
  pubSubAddressBlockStart,
  pubSubAddressBlockSuccess,
  pubSubAddressBlockFailure,
  pubSubCalendarSnapshotStart,
  pubSubCalendarSnapshotSuccess,
  pubSubCalendarSnapshotFailure,
  pubSubAvatarMetadataStart,
  pubSubAvatarMetadataSuccess,
  pubSubAvatarMetadataFailure,
  pubSubFetchStart,
  pubSubFetchSuccess,
  pubSubFetchFailure,
  mamGlobalStart,
  mamGlobalSuccess,
  mamGlobalFailure,
  mamMucStart,
  mamMucSuccess,
  mamMucFailure,
  mamFetchStart,
  mamFetchSuccess,
  mamFetchFailure,
  mucCreateStart,
  mucCreateSuccess,
  mucCreateFailure,
  mucJoinStart,
  mucJoinSuccess,
  mucJoinFailure,
  selfAvatarPublishStart,
  selfAvatarPublishSuccess,
  selfAvatarPublishFailure,
  omemoInitializationStart,
  omemoInitializationSuccess,
  omemoInitializationFailure,
  omemoDeviceMaintenanceStart,
  omemoDeviceMaintenanceSuccess,
  omemoDeviceMaintenanceFailure,
  omemoDeviceRefreshStart,
  omemoDeviceRefreshSuccess,
  omemoDeviceRefreshFailure,
  omemoSessionStart,
  omemoSessionSuccess,
  omemoSessionFailure,
  omemoPreKeyRotationStart,
  omemoPreKeyRotationSuccess,
  omemoPreKeyRotationFailure,
}
