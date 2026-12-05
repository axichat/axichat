// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'settings_cubit.dart';

enum ShadColor {
  blue,
  gray,
  green,
  neutral,
  orange,
  red,
  rose,
  slate,
  stone,
  violet,
  yellow,
  zinc,
}

enum MessageTextSize {
  px14(14),
  px16(16),
  px18(18);

  const MessageTextSize(this.pixels);

  final int pixels;

  double get fontSize => pixels.toDouble();
}

enum MessageAlignment {
  alternating,
  left;

  bool alignsRight({required bool isSelf}) => switch (this) {
    MessageAlignment.alternating => isSelf,
    MessageAlignment.left => false,
  };

  String label(AppLocalizations l10n) => switch (this) {
    MessageAlignment.alternating => l10n.settingsMessageAlignmentAlternating,
    MessageAlignment.left => l10n.settingsMessageAlignmentLeft,
  };

  static bool acceptsStoredValue(Object? value) =>
      values.any((alignment) => alignment.name == value);
}

enum CalendarTaskListSortMode {
  manual,
  dateAdded,
  oldestFirst,
  importance;

  String label(AppLocalizations l10n) {
    return switch (this) {
      CalendarTaskListSortMode.manual => l10n.calendarTaskSortManual,
      CalendarTaskListSortMode.dateAdded => l10n.chatSearchSortNewestFirst,
      CalendarTaskListSortMode.oldestFirst => l10n.chatSearchSortOldestFirst,
      CalendarTaskListSortMode.importance => l10n.calendarPriorityLabel,
    };
  }

  bool get allowsManualReorder => this == CalendarTaskListSortMode.manual;
}

enum ReconnectOverlayVisibility {
  all,
  errorsOnly,
  hidden;

  String label(AppLocalizations l10n) => switch (this) {
    all => l10n.settingsSyncNoticesAll,
    errorsOnly => l10n.settingsSyncNoticesErrors,
    hidden => l10n.settingsSyncNoticesHidden,
  };
}

enum GlobalSettingId {
  language,
  themeMode,
  colorScheme,
  desktopLayout,
  appIcon,
  endpointConfig,
  backgroundMessaging,
  allowOfflineAccess,
  chatNotificationsMuted,
  emailNotificationsMuted,
  notificationPreviews,
  unknownSenderPolicy,
  chatReadReceipts,
  emailReadReceipts,
  emailSenderDisplayName,
  chatSendOnEnter,
  emailSendOnEnter,
  emailSendConfirmation,
  typingIndicators,
  lowMotion,
  reconnectOverlayVisibility,
  colorfulAvatars,
  emailForwardingGuideSeen,
  feedbackPromptTracking,
  hideCompletedScheduled,
  hideCompletedUnscheduled,
  hideCompletedReminders,
  hideCompletedCriticalPaths,
  unscheduledSidebarOrder,
  reminderSidebarOrder,
  calendarTaskListSortMode,
  calendarTimeZone,
  messageTextSize,
  messageAlignment,
  emailImageAutoload,
  emailComposerWatermark,
  emailEncryptionBeta,
  donationPromptTracking,
  attachmentAutoDownloadImages,
  attachmentAutoDownloadVideos,
  attachmentAutoDownloadDocuments,
  attachmentAutoDownloadArchives;

  static const Set<GlobalSettingId> syncedSettings = {
    language,
    unknownSenderPolicy,
    chatReadReceipts,
    emailReadReceipts,
    emailSenderDisplayName,
    chatSendOnEnter,
    emailSendOnEnter,
    emailSendConfirmation,
    typingIndicators,
    lowMotion,
    colorfulAvatars,
    unscheduledSidebarOrder,
    reminderSidebarOrder,
    messageTextSize,
    messageAlignment,
    emailImageAutoload,
    emailComposerWatermark,
    attachmentAutoDownloadImages,
    attachmentAutoDownloadVideos,
    attachmentAutoDownloadDocuments,
    attachmentAutoDownloadArchives,
  };

  static const Set<GlobalSettingId> deviceOnlySettings = {
    reconnectOverlayVisibility,
    themeMode,
    colorScheme,
    desktopLayout,
    appIcon,
    endpointConfig,
    backgroundMessaging,
    allowOfflineAccess,
    chatNotificationsMuted,
    emailNotificationsMuted,
    notificationPreviews,
    emailForwardingGuideSeen,
    emailEncryptionBeta,
    donationPromptTracking,
    feedbackPromptTracking,
    hideCompletedScheduled,
    hideCompletedUnscheduled,
    hideCompletedReminders,
    hideCompletedCriticalPaths,
    calendarTaskListSortMode,
    calendarTimeZone,
  };

  bool get isSynced => syncedSettings.contains(this);

  bool get isDeviceOnly => deviceOnlySettings.contains(this);

  static Set<String> get syncedJsonKeys => Set<String>.unmodifiable(
    syncedSettings.map((settingId) => settingId.jsonKey).whereType<String>(),
  );

  String? get jsonKey => switch (this) {
    GlobalSettingId.language => 'language',
    GlobalSettingId.unknownSenderPolicy => 'unknown_sender_policy',
    GlobalSettingId.themeMode => 'theme_mode',
    GlobalSettingId.colorScheme => 'shad_color',
    GlobalSettingId.chatReadReceipts => 'chat_read_receipts',
    GlobalSettingId.emailReadReceipts => 'email_read_receipts',
    GlobalSettingId.emailSenderDisplayName => 'email_sender_display_name',
    GlobalSettingId.chatSendOnEnter => 'chat_send_on_enter',
    GlobalSettingId.emailSendOnEnter => 'email_send_on_enter',
    GlobalSettingId.emailSendConfirmation => 'email_send_confirmation_enabled',
    GlobalSettingId.typingIndicators => 'indicate_typing',
    GlobalSettingId.lowMotion => 'low_motion',
    GlobalSettingId.colorfulAvatars => 'colorful_avatars',
    GlobalSettingId.hideCompletedScheduled => 'hide_completed_scheduled',
    GlobalSettingId.hideCompletedUnscheduled => 'hide_completed_unscheduled',
    GlobalSettingId.hideCompletedReminders => 'hide_completed_reminders',
    GlobalSettingId.hideCompletedCriticalPaths =>
      'hide_completed_critical_paths',
    GlobalSettingId.unscheduledSidebarOrder => 'unscheduled_sidebar_order',
    GlobalSettingId.reminderSidebarOrder => 'reminder_sidebar_order',
    GlobalSettingId.calendarTaskListSortMode => 'calendar_task_list_sort_mode',
    GlobalSettingId.calendarTimeZone => 'calendar_time_zone_id',
    GlobalSettingId.messageTextSize => 'message_text_size',
    GlobalSettingId.messageAlignment => 'message_alignment',
    GlobalSettingId.emailImageAutoload => 'auto_load_email_images',
    GlobalSettingId.emailComposerWatermark =>
      'email_composer_watermark_enabled',
    GlobalSettingId.attachmentAutoDownloadImages => 'auto_download_images',
    GlobalSettingId.attachmentAutoDownloadVideos => 'auto_download_videos',
    GlobalSettingId.attachmentAutoDownloadDocuments =>
      'auto_download_documents',
    GlobalSettingId.attachmentAutoDownloadArchives => 'auto_download_archives',
    _ => null,
  };
}

@freezed
abstract class SettingsState with _$SettingsState {
  const factory SettingsState({
    @Default(AppLanguage.english) AppLanguage language,
    @Default(ThemeMode.system) ThemeMode themeMode,
    @Default(ShadColor.neutral) ShadColor shadColor,
    @Default(0.4) double desktopPrimaryPaneFraction,
    @Default(AppIconStyle.whiteOnBlack) AppIconStyle appIconStyle,
    @Default(EndpointConfig()) EndpointConfig endpointConfig,
    @Default(false) bool backgroundMessagingEnabled,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(false)
    bool allowOfflineAccess,
    @Default(false) bool chatNotificationsMuted,
    @Default(false) bool emailNotificationsMuted,
    @Default(false) bool notificationPreviewsEnabled,
    @Default(UnknownSenderPolicy.requests)
    UnknownSenderPolicy unknownSenderPolicy,
    @Default(true) bool chatReadReceipts,
    @Default(false) bool emailReadReceipts,
    String? emailSenderDisplayName,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(RequestStatus.none)
    RequestStatus emailSenderDisplayNameApplicationStatus,
    @Default(false) bool chatSendOnEnter,
    @Default(false) bool emailSendOnEnter,
    @Default(true) bool emailSendConfirmationEnabled,
    @Default(true) bool indicateTyping,
    @Default(false) bool lowMotion,
    @Default(ReconnectOverlayVisibility.all)
    ReconnectOverlayVisibility reconnectOverlayVisibility,
    @Default(true) bool colorfulAvatars,
    @Default(false) bool emailForwardingGuideSeen,
    @Default(false) bool hideCompletedScheduled,
    @Default(false) bool hideCompletedUnscheduled,
    @Default(false) bool hideCompletedReminders,
    @Default(false) bool hideCompletedCriticalPaths,
    @Default(<String>[]) List<String> unscheduledSidebarOrder,
    @Default(<String>[]) List<String> reminderSidebarOrder,
    @Default(CalendarTaskListSortMode.manual)
    CalendarTaskListSortMode calendarTaskListSortMode,
    String? calendarTimeZoneId,
    @Default(MessageTextSize.px16) MessageTextSize messageTextSize,
    @Default(MessageAlignment.alternating) MessageAlignment messageAlignment,
    @Default(false) bool autoLoadEmailImages,
    @Default(true) bool emailComposerWatermarkEnabled,
    DateTime? feedbackPromptNextDisplayAt,
    @Default(false) bool feedbackPromptDismissed,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(false)
    bool feedbackPromptVisible,
    String? donationPromptAccountJid,
    @Default(100) int donationPromptNextDisplayMessageCount,
    @Default(false) bool donationPromptTrackingInitialized,
    @Default(0) int donationPromptTrackedMessageCount,
    @Default(0) int donationPromptLastObservedStoredMessageCount,
    @Default(false) bool autoDownloadImages,
    @Default(false) bool autoDownloadVideos,
    @Default(false) bool autoDownloadDocuments,
    @Default(false) bool autoDownloadArchives,
    @Default(<String, bool>{})
    Map<String, bool> emailEncryptionBetaEnabledByAddress,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(<GlobalSettingId, RequestStatus>{})
    Map<GlobalSettingId, RequestStatus> globalSettingStatuses,
    // ignore: invalid_annotation_target
    @JsonKey(name: 'settings_sync_pending_patch')
    @Default(<String, dynamic>{})
    Map<String, dynamic> settingsSyncPendingPatch,
  }) = _SettingsState;

  factory SettingsState.fromJson(Map<String, Object?> json) =>
      _$SettingsStateFromJson(json);
}

@freezed
abstract class FeedbackEmailState with _$FeedbackEmailState {
  const factory FeedbackEmailState({
    EmailSendSuccess? lastSuccess,
    @Default(0) int successRevision,
    @Default(RequestStatus.none) RequestStatus sendStatus,
  }) = _FeedbackEmailState;
}

extension SettingsStateAttachmentDefaults on SettingsState {
  String attachmentDownloadDefaultsLabel(AppLocalizations l10n) {
    final types = [
      if (autoDownloadImages) l10n.attachmentGalleryImagesLabel,
      if (autoDownloadVideos) l10n.attachmentGalleryVideosLabel,
      if (autoDownloadDocuments) l10n.attachmentDocumentsLabel,
      if (autoDownloadArchives) l10n.attachmentArchivesLabel,
    ];
    return types.isEmpty
        ? l10n.attachmentNoAutoDownloads
        : l10n.attachmentDefaultTypes(
            types.join(l10n.localeName.startsWith('zh') ? '、' : ', '),
          );
  }
}

extension SettingsStateNotificationSettings on SettingsState {
  bool get allNotificationsMuted =>
      chatNotificationsMuted && emailNotificationsMuted;
}

extension SettingsStateCalendarDisplay on SettingsState {
  CalendarDisplayTimeZone get calendarDisplayTimeZone {
    final id = calendarTimeZoneId;
    if (id == null) return const CalendarDisplayTimeZone.device();
    return CalendarDisplayTimeZone.named(id) ??
        const CalendarDisplayTimeZone.device();
  }
}

extension SettingsStateSync on SettingsState {
  Map<String, dynamic> get syncedSettingsJson {
    final json = toJson();
    return Map<String, dynamic>.unmodifiable({
      for (final key in GlobalSettingId.syncedJsonKeys)
        if (json.containsKey(key)) key: json[key],
    });
  }

  SettingsState mergeSyncedSettingsJson(Map<String, dynamic> incoming) {
    var mergedState = this;
    for (final key in GlobalSettingId.syncedJsonKeys) {
      if (!incoming.containsKey(key)) continue;
      if (key == GlobalSettingId.messageAlignment.jsonKey &&
          !MessageAlignment.acceptsStoredValue(incoming[key])) {
        continue;
      }
      final merged = Map<String, dynamic>.from(mergedState.toJson())
        ..[key] = incoming[key];
      try {
        final parsed = SettingsState.fromJson(merged);
        mergedState = parsed.copyWith(
          feedbackPromptVisible: mergedState.feedbackPromptVisible,
          allowOfflineAccess: mergedState.allowOfflineAccess,
          emailSenderDisplayNameApplicationStatus:
              parsed.emailSenderDisplayName ==
                  mergedState.emailSenderDisplayName
              ? mergedState.emailSenderDisplayNameApplicationStatus
              : RequestStatus.none,
          globalSettingStatuses: mergedState.globalSettingStatuses,
          settingsSyncPendingPatch: mergedState.settingsSyncPendingPatch,
        );
      } on CheckedFromJsonException {
        continue;
      } on FormatException {
        continue;
      }
    }
    return mergedState;
  }

  SettingsState replaceSyncedSettingsJson(Map<String, dynamic> incoming) {
    return mergeSyncedSettingsJson(<String, dynamic>{
      ...const SettingsState().syncedSettingsJson,
      GlobalSettingId.messageAlignment.jsonKey!: messageAlignment.name,
      ...incoming,
    });
  }

  Set<GlobalSettingId> get unsyncedGlobalSettingIds {
    return GlobalSettingId.syncedSettings
        .where(isGlobalSettingNotSynced)
        .toSet();
  }

  bool isGlobalSettingLoading(GlobalSettingId settingId) {
    return globalSettingStatuses[settingId]?.isLoading ?? false;
  }

  bool isGlobalSettingNotSynced(GlobalSettingId settingId) {
    final key = settingId.jsonKey;
    if (!settingId.isSynced ||
        key == null ||
        isGlobalSettingLoading(settingId)) {
      return false;
    }
    return globalSettingStatuses[settingId] == RequestStatus.failure ||
        settingsSyncPendingPatch.containsKey(key);
  }

  Set<GlobalSettingId> changedGlobalSettingIds(
    SettingsState nextState, {
    Iterable<GlobalSettingId> hints = const {},
  }) {
    final hinted = hints.toSet();
    late final currentJson = syncedSettingsJson;
    late final nextJson = nextState.syncedSettingsJson;
    if (hinted.isNotEmpty) {
      return hinted.where((settingId) {
        final key = settingId.jsonKey;
        if (key == null) return true;
        return !const DeepCollectionEquality().equals(
          currentJson[key],
          nextJson[key],
        );
      }).toSet();
    }
    return GlobalSettingId.syncedSettings.where((settingId) {
      final key = settingId.jsonKey;
      if (key == null) return false;
      return !const DeepCollectionEquality().equals(
        currentJson[key],
        nextJson[key],
      );
    }).toSet();
  }

  SettingsState markGlobalSettingsLoading(
    Iterable<GlobalSettingId> settingIds,
  ) {
    final nextStatuses = Map<GlobalSettingId, RequestStatus>.from(
      globalSettingStatuses,
    );
    for (final settingId in settingIds) {
      if (settingId.isSynced ||
          settingId == GlobalSettingId.allowOfflineAccess) {
        nextStatuses[settingId] = RequestStatus.loading;
      }
    }
    return copyWith(
      globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable(
        nextStatuses,
      ),
    );
  }

  SettingsState clearGlobalSettingsLoading(
    Iterable<GlobalSettingId> settingIds,
  ) {
    final nextStatuses = Map<GlobalSettingId, RequestStatus>.from(
      globalSettingStatuses,
    );
    for (final settingId in settingIds) {
      nextStatuses.remove(settingId);
    }
    return copyWith(
      globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable(
        nextStatuses,
      ),
    );
  }

  SettingsState markGlobalSettingsFailed(
    Iterable<GlobalSettingId> settingIds,
  ) => copyWith(
    globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable({
      ...globalSettingStatuses,
      for (final id in settingIds) id: RequestStatus.failure,
    }),
  );
}

extension SettingsStateDonationPrompt on SettingsState {
  String? _normalizedDonationPromptAccountJid(String? accountJid) {
    final normalized = normalizedAddressValue(accountJid);
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  SettingsState _resetDonationPromptTracking({
    required String accountJid,
    required int storedConversationMessageCount,
  }) {
    return copyWith(
      donationPromptAccountJid: accountJid,
      donationPromptNextDisplayMessageCount: 100,
      donationPromptTrackingInitialized: true,
      donationPromptTrackedMessageCount: 0,
      donationPromptLastObservedStoredMessageCount:
          storedConversationMessageCount,
    );
  }

  int _donationPromptNewMessages(int storedConversationMessageCount) {
    final sanitizedStoredMessageCount = storedConversationMessageCount < 0
        ? 0
        : storedConversationMessageCount;
    if (sanitizedStoredMessageCount <=
        donationPromptLastObservedStoredMessageCount) {
      return 0;
    }
    return sanitizedStoredMessageCount -
        donationPromptLastObservedStoredMessageCount;
  }

  int effectiveDonationPromptTrackedMessageCount(
    int storedConversationMessageCount,
  ) {
    final newMessages = _donationPromptNewMessages(
      storedConversationMessageCount,
    );
    if (!donationPromptTrackingInitialized &&
        donationPromptNextDisplayMessageCount <= 100) {
      return donationPromptTrackedMessageCount;
    }
    return donationPromptTrackedMessageCount + newMessages;
  }

  SettingsState syncDonationPromptMessageCount({
    required String? accountJid,
    required int storedConversationMessageCount,
  }) {
    final sanitizedStoredMessageCount = storedConversationMessageCount < 0
        ? 0
        : storedConversationMessageCount;
    final normalizedAccountJid = _normalizedDonationPromptAccountJid(
      accountJid,
    );
    if (normalizedAccountJid == null) {
      return this;
    }
    if (normalizedAccountJid != donationPromptAccountJid) {
      return _resetDonationPromptTracking(
        accountJid: normalizedAccountJid,
        storedConversationMessageCount: sanitizedStoredMessageCount,
      );
    }
    if (!donationPromptTrackingInitialized) {
      final shouldPreserveTrackedCount =
          donationPromptNextDisplayMessageCount > 100;
      final trackedMessageCount = shouldPreserveTrackedCount
          ? effectiveDonationPromptTrackedMessageCount(
              sanitizedStoredMessageCount,
            )
          : 0;
      if (!shouldPreserveTrackedCount &&
          donationPromptTrackedMessageCount == trackedMessageCount &&
          sanitizedStoredMessageCount ==
              donationPromptLastObservedStoredMessageCount) {
        return copyWith(donationPromptTrackingInitialized: true);
      }
      return copyWith(
        donationPromptTrackingInitialized: true,
        donationPromptTrackedMessageCount: trackedMessageCount,
        donationPromptLastObservedStoredMessageCount:
            sanitizedStoredMessageCount,
      );
    }
    final trackedMessageCount = effectiveDonationPromptTrackedMessageCount(
      sanitizedStoredMessageCount,
    );
    if (trackedMessageCount == donationPromptTrackedMessageCount &&
        sanitizedStoredMessageCount ==
            donationPromptLastObservedStoredMessageCount) {
      return this;
    }
    return copyWith(
      donationPromptTrackedMessageCount: trackedMessageCount,
      donationPromptLastObservedStoredMessageCount: sanitizedStoredMessageCount,
    );
  }

  bool showsDonationPrompt({
    required String? accountJid,
    required int storedConversationMessageCount,
  }) => false;
}
