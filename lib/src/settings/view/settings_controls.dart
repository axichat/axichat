// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/accessibility/view/desktop_shortcuts.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
import 'package:axichat/src/profile/view/hosted_access_dialog.dart';
import 'dart:async';
import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/accessibility/view/shortcut_hint.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/email/bloc/email_encryption_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/email/view/email_contact_import_dialog.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/view/language_selector.dart';
import 'package:axichat/src/common/notification_privacy.dart';
import 'package:axichat/src/notifications/view/notification_request.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_export_cubit.dart';
import 'package:axichat/src/profile/utils/contact_exporter.dart';
import 'package:axichat/src/profile/view/contact_export_sheet.dart';
import 'package:axichat/src/profile/view/profile_fingerprint.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/settings/app_icon_service.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart'
    show XTypeGroup, getSaveLocation;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/link.dart';

class SettingsSectionAnchors {
  final FocusNode important = FocusNode(debugLabel: 'Settings: important');
  final FocusNode account = FocusNode(debugLabel: 'Settings: account');
  final FocusNode data = FocusNode(debugLabel: 'Settings: data');
  final FocusNode appearance = FocusNode(debugLabel: 'Settings: appearance');
  final FocusNode notifications = FocusNode(
    debugLabel: 'Settings: notifications',
  );
  final FocusNode security = FocusNode(debugLabel: 'Settings: security');
  final FocusNode chatPreferences = FocusNode(debugLabel: 'Settings: chats');
  final FocusNode confirmations = FocusNode(
    debugLabel: 'Settings: confirmations',
  );
  final FocusNode emailPreferences = FocusNode(debugLabel: 'Settings: email');
  final FocusNode about = FocusNode(debugLabel: 'Settings: about');

  void dispose() {
    for (final node in [
      important,
      account,
      data,
      appearance,
      notifications,
      security,
      chatPreferences,
      confirmations,
      emailPreferences,
      about,
    ]) {
      node.dispose();
    }
  }
}

enum _ProfileExportStatus {
  empty,
  failed,
  incomplete;

  bool get isError => this == failed;

  String resolve(AppLocalizations l10n, ProfileExportKind kind) {
    final label = kind.label(l10n);
    return switch (this) {
      empty => l10n.profileExportEmptyMessage(label),
      failed => l10n.profileExportFailedMessage(label),
      incomplete => l10n.profileExportIncompleteMessage(label),
    };
  }
}

class SettingsControls extends StatefulWidget {
  const SettingsControls({
    super.key,
    required this.locate,
    required this.onAccountRecovery,
    required this.onExternalEmailAccounts,
    required this.onLinkedXmppAccounts,
    required this.onAttachments,
    required this.onChangePassword,
    required this.onDeleteAccount,
    required this.applicationVersion,
    this.showDivider = false,
    this.anchors,
    this.onAvatar,
    this.onBlocklist,
    this.onArchives,
    this.githubStarCount,
  });

  final bool showDivider;
  final SettingsSectionAnchors? anchors;
  final T Function<T>() locate;
  final VoidCallback onAccountRecovery;
  final VoidCallback onExternalEmailAccounts;
  final VoidCallback? onLinkedXmppAccounts;
  final VoidCallback onAttachments;
  final VoidCallback? onAvatar;
  final VoidCallback? onBlocklist;
  final VoidCallback? onArchives;
  final VoidCallback onChangePassword;
  final VoidCallback onDeleteAccount;
  final String? applicationVersion;
  final int? githubStarCount;

  @override
  State<SettingsControls> createState() => _SettingsControlsState();
}

class _SettingsControlsState extends State<SettingsControls> {
  Future<void>? _exportOperation;
  Future<bool>? _hidingDonation;

  Future<void> _openDonationDialog(String accountJid) async {
    final action = await showFadeScaleDialog<_DonationAction>(
      context: context,
      builder: (_) => const _DonationDialog(),
    );
    if (action == null || !mounted) return;
    final saving = context.read<SettingsCubit>().hideDonationPrompt(
      accountJid: accountJid,
    );
    setState(() {
      _hidingDonation = saving;
    });
    try {
      final hidden = await saving;
      if (!mounted || context.read<ProfileCubit>().state.jid != accountJid) {
        return;
      }
      ShadToaster.maybeOf(context)?.show(
        hidden
            ? FeedbackToast.success(
                message: switch (action) {
                  _DonationAction.donated =>
                    context.l10n.settingsDonationThanks,
                  _DonationAction.hide => context.l10n.settingsDonationHidden,
                },
              )
            : FeedbackToast.error(message: context.l10n.transferFailed),
      );
    } finally {
      if (mounted) setState(() => _hidingDonation = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SettingsCubit, SettingsState>(
      buildWhen: (previous, current) {
        if (previous.copyWith(
              globalSettingStatuses: current.globalSettingStatuses,
            ) !=
            current) {
          return true;
        }
        return GlobalSettingId.values.any(
          (id) =>
              !_SettingsSwitchRow.settingIds.contains(id) &&
              previous.globalSettingStatuses[id] !=
                  current.globalSettingStatuses[id],
        );
      },
      listenWhen: _appIconUpdateFailed,
      listener: (context, _) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(
            message: context.l10n.settingsAppIconChangeFailure,
          ),
        );
        context.read<SettingsCubit>().clearAppIconUpdateFailure();
      },
      builder: (context, state) {
        final spacing = context.spacing;
        final sizing = context.sizing;
        final env = EnvScope.of(context);
        final sectionHeaderPadding = EdgeInsets.symmetric(
          horizontal: spacing.m,
          vertical: spacing.s,
        );
        final exportState = context
            .select<ProfileExportCubit, ProfileExportState>(
              (cubit) => cubit.state,
            );
        final exportBusy = _exportOperation != null || exportState.isBusy;
        String exportActionLabel(ProfileExportKind kind) {
          final label = context.l10n.profileExportActionLabel(
            kind.label(context.l10n),
          );
          if (exportState.activeKind == kind && exportState.totalItems > 0) {
            return '$label (${exportState.completedItems}/${exportState.totalItems})';
          }
          return label;
        }

        bool exportLoading(ProfileExportKind kind) =>
            exportBusy && exportState.activeKind == kind;

        final canChangeAppIcon = context.select<SettingsCubit, bool>(
          (cubit) => cubit.canChangeAppIcon,
        );
        final chatItems = context.select<ChatsCubit, List<Chat>>(
          (cubit) => cubit.state.items ?? const <Chat>[],
        );
        final emailEnabled = state.endpointConfig.smtpEnabled;
        final hasActiveEmailSession = context.select<ConnectivityCubit, bool>(
          (cubit) => cubit.state.hasActiveEmailSession,
        );
        final xmppEnabled = state.endpointConfig.xmppEnabled;
        final profileJid = context.select<ProfileCubit, String>(
          (cubit) => cubit.state.jid,
        );
        final hostedPrincipal =
            state.endpointConfig.isAxiImDomain && isAxiJid(profileJid);
        final canRequestNotifications = context
            .watch<Capability>()
            .canRequestNotificationPermission;
        final unknownSenderDestination = env.navPlacement == NavPlacement.rail
            ? context.l10n.messageRequestsTitle
            : '${context.l10n.homeTabNew} → ${context.l10n.messageRequestsTitle}';
        return Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            if (emailEnabled)
              SizedBox(
                width: sizing.desktopListMaxWidth,
                child: _FeedbackFormCard(
                  visible: state.feedbackPromptVisible,
                  recipientAddress: feedbackEmail,
                  accountJid: profileJid,
                  promptActionsVisible: true,
                ),
              ),
            _SettingsSection(
              focusNode: widget.anchors?.important,
              label: context.l10n.settingsSectionImportant,
              showDivider: widget.showDivider,
              children: [
                if (state.donationPromptEligible &&
                    context.select<SettingsCubit, bool>(
                      (cubit) => cubit.showsDonationPromptFor(profileJid),
                    ))
                  _SettingsActionButton(
                    label: context.l10n.settingsSupportProject,
                    leading: _DonationHeart(key: ValueKey(profileJid)),
                    trailing: Icon(
                      LucideIcons.chevronRight,
                      size: sizing.menuItemIconSize,
                    ),
                    busy: _hidingDonation != null,
                    onPressed: _hidingDonation == null
                        ? () => _openDonationDialog(profileJid)
                        : null,
                  ),
                if (canRequestNotifications &&
                    context.watch<Capability>().canForegroundService)
                  const NotificationRequest(),
                _SettingsSwitchRow(
                  title: context.l10n.settingsUnknownSendersChats,
                  subtitle: context.l10n.settingsUnknownSendersChatsDescription(
                    unknownSenderDestination,
                  ),
                  subtitleHighlight: unknownSenderDestination,
                  state: state,
                  settingId: GlobalSettingId.unknownSenderPolicy,
                  value: state.unknownSenderPolicy == UnknownSenderPolicy.chats,
                  chats: chatItems,
                  onChanged: (enabled) =>
                      context.read<SettingsCubit>().setUnknownSenderPolicy(
                        enabled
                            ? UnknownSenderPolicy.chats
                            : UnknownSenderPolicy.requests,
                      ),
                ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.account,
              label: context.l10n.settingsSectionAccount,
              children: [
                const HostedAccountAccessButton(),
                _SettingsActionButton(
                  iconData: LucideIcons.link,
                  label: context.l10n.profileConnectChatAccounts,
                  onPressed: xmppEnabled ? widget.onLinkedXmppAccounts : null,
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.mailPlus,
                  label: context.l10n.profileConnectEmailAccounts,
                  onPressed: emailEnabled
                      ? widget.onExternalEmailAccounts
                      : null,
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.user,
                  label: context.l10n.profileEditAvatar,
                  onPressed:
                      widget.onAvatar ??
                      () => context.push(
                        const AvatarEditorRoute().location,
                        extra: widget.locate,
                      ),
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.keyRound,
                  label: context.l10n.profileChangePassword,
                  onPressed: widget.onChangePassword,
                ),
                if (hostedPrincipal)
                  _SettingsActionButton(
                    iconData: LucideIcons.shieldCheck,
                    label: context.l10n.recoverySettingsTitle,
                    onPressed: widget.onAccountRecovery,
                  ),
                if (hostedPrincipal)
                  _SettingsActionButton(
                    iconData: LucideIcons.trash2,
                    label: context.l10n.profileDeleteAccount,
                    destructive: true,
                    onPressed: widget.onDeleteAccount,
                  )
                else
                  Padding(
                    padding: sectionHeaderPadding,
                    child: Text(
                      context.l10n.authSelfHostedAccountDeletionNotice,
                      style: context.textTheme.supporting,
                    ),
                  ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.data,
              label: context.l10n.settingsSectionData,
              children: [
                _SettingsActionButton(
                  iconData: LucideIcons.image,
                  label: context.l10n.draftAttachmentsLabel,
                  onPressed: widget.onAttachments,
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.archive,
                  label: context.l10n.profileArchives,
                  onPressed:
                      widget.onArchives ??
                      () => const ArchivesRoute().push<void>(context),
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.history,
                  label: context.l10n.historyImportTitle,
                  onPressed: () => showHistoryImport(context),
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.userRoundPlus,
                  label: context.l10n.emailContactsImportTitle,
                  onPressed: emailEnabled
                      ? () => EmailContactImportDialog.show(context)
                      : null,
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.messagesSquare,
                  label: exportActionLabel(ProfileExportKind.xmppMessages),
                  loading: exportLoading(ProfileExportKind.xmppMessages),
                  busy: _exportOperation != null,
                  onPressed: exportBusy
                      ? null
                      : () async => await _handleXmppMessageExport(context),
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.mail,
                  label: exportActionLabel(ProfileExportKind.emailMessages),
                  loading: exportLoading(ProfileExportKind.emailMessages),
                  busy: _exportOperation != null,
                  onPressed: exportBusy || !emailEnabled
                      ? null
                      : () async => await _handleEmailMessageExport(context),
                ),
                ContactExportFormatMenuButton(
                  iconData: LucideIcons.users,
                  label: exportActionLabel(ProfileExportKind.xmppContacts),
                  loading: exportLoading(ProfileExportKind.xmppContacts),
                  busy: _exportOperation != null,
                  onSelected: exportBusy
                      ? null
                      : (format) async =>
                            await _handleXmppContactsExport(context, format),
                ),
                ContactExportFormatMenuButton(
                  iconData: LucideIcons.userRound,
                  label: exportActionLabel(ProfileExportKind.emailContacts),
                  loading: exportLoading(ProfileExportKind.emailContacts),
                  busy: _exportOperation != null,
                  onSelected: exportBusy || !emailEnabled
                      ? null
                      : (format) async =>
                            await _handleEmailContactsExport(context, format),
                ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.appearance,
              label: context.l10n.settingsSectionAppearance,
              children: [
                _SettingsControlRow(
                  title: context.l10n.settingsLanguage,
                  state: state,
                  settingId: GlobalSettingId.language,
                  chats: chatItems,
                  trailing: LanguageSelector(
                    busy: state.isGlobalSettingLoading(
                      GlobalSettingId.language,
                    ),
                    allowReselect: true,
                  ),
                ),
                _SettingsControlRow(
                  title: context.l10n.meetingTimeZoneLabel,
                  state: state,
                  settingId: GlobalSettingId.calendarTimeZone,
                  chats: chatItems,
                  trailing: AxiButton.outline(
                    onPressed: () => showCalendarTimeZonePreference(
                      context,
                      date: state.displayTimeZone.display(DateTime.now()),
                    ),
                    child: Text(
                      state.calendarTimeZoneId?.replaceAll('_', ' ') ??
                          context.l10n.calendarUseDeviceTimeZone,
                    ),
                  ),
                ),
                ThemeAndColorSettings(state: state),
                _SettingsControlRow(
                  title: context.l10n.settingsMessageTextSize,
                  state: state,
                  settingId: GlobalSettingId.messageTextSize,
                  chats: chatItems,
                  trailing: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                    child: AxiDropdown<MessageTextSize>(
                      allowReselect: true,
                      value: state.messageTextSize,
                      maxWidth: sizing.menuMaxWidth,
                      busy: state.isGlobalSettingLoading(
                        GlobalSettingId.messageTextSize,
                      ),
                      onChanged: (messageTextSize) {
                        context.read<SettingsCubit>().updateMessageTextSize(
                          messageTextSize,
                        );
                      },
                      options: MessageTextSize.values
                          .map(
                            (messageTextSize) =>
                                AxiDropdownOption<MessageTextSize>(
                                  value: messageTextSize,
                                  label: messageTextSize.label(context.l10n),
                                  child: _MessageTextSizeOptionLabel(
                                    value: messageTextSize,
                                  ),
                                ),
                          )
                          .toList(),
                      selectedBuilder:
                          (BuildContext _, MessageTextSize value) =>
                              _MessageTextSizeOptionLabel(value: value),
                    ),
                  ),
                ),
                _SettingsControlRow(
                  title: context.l10n.settingsMessageAlignment,
                  state: state,
                  settingId: GlobalSettingId.messageAlignment,
                  chats: chatItems,
                  trailing: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                    child: AxiDropdown<MessageAlignment>(
                      allowReselect: true,
                      value: state.messageAlignment,
                      maxWidth: sizing.menuMaxWidth,
                      busy: state.isGlobalSettingLoading(
                        GlobalSettingId.messageAlignment,
                      ),
                      onChanged: (alignment) => context
                          .read<SettingsCubit>()
                          .updateMessageAlignment(alignment),
                      options: MessageAlignment.values
                          .map(
                            (alignment) => AxiDropdownOption<MessageAlignment>(
                              value: alignment,
                              label: alignment.label(context.l10n),
                              child: Text(
                                alignment.label(context.l10n),
                                style: context.textTheme.small,
                              ),
                            ),
                          )
                          .toList(),
                      selectedBuilder: (context, alignment) => Text(
                        alignment.label(context.l10n),
                        style: context.textTheme.small,
                      ),
                    ),
                  ),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsLowMotion,
                  subtitle: context.l10n.settingsLowMotionDescription,
                  state: state,
                  settingId: GlobalSettingId.lowMotion,
                  value: state.lowMotion,
                  chats: chatItems,
                  onChanged: (lowMotion) =>
                      context.read<SettingsCubit>().setLowMotion(lowMotion),
                ),
                _SettingsControlRow(
                  title: context.l10n.settingsSyncNotices,
                  subtitle: context.l10n.settingsSyncNoticesDescription,
                  state: state,
                  settingId: GlobalSettingId.reconnectOverlayVisibility,
                  chats: chatItems,
                  trailing: AxiDropdown<ReconnectOverlayVisibility>(
                    value: state.reconnectOverlayVisibility,
                    maxWidth: sizing.menuMaxWidth,
                    busy: state.isGlobalSettingLoading(
                      GlobalSettingId.reconnectOverlayVisibility,
                    ),
                    onChanged: (visibility) => context
                        .read<SettingsCubit>()
                        .setReconnectOverlayVisibility(visibility),
                    options: [
                      for (final visibility
                          in ReconnectOverlayVisibility.values)
                        AxiDropdownOption(
                          value: visibility,
                          label: visibility.label(context.l10n),
                          child: Text(visibility.label(context.l10n)),
                        ),
                    ],
                    selectedBuilder: (context, visibility) =>
                        Text(visibility.label(context.l10n)),
                  ),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsColorfulAvatars,
                  subtitle: context.l10n.settingsColorfulAvatarsDescription,
                  state: state,
                  settingId: GlobalSettingId.colorfulAvatars,
                  value: state.colorfulAvatars,
                  chats: chatItems,
                  onChanged: (colorfulAvatars) => context
                      .read<SettingsCubit>()
                      .setColorfulAvatars(colorfulAvatars),
                ),
                if (canChangeAppIcon)
                  _SettingsControlRow(
                    title: context.l10n.settingsAppIcon,
                    state: state,
                    settingId: GlobalSettingId.appIcon,
                    chats: chatItems,
                    trailing: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: sizing.menuMaxWidth,
                      ),
                      child: AxiDropdown<AppIconStyle>(
                        value: state.appIconStyle,
                        maxWidth: sizing.menuMaxWidth,
                        busy: state.isGlobalSettingLoading(
                          GlobalSettingId.appIcon,
                        ),
                        onChanged: (appIconStyle) => context
                            .read<SettingsCubit>()
                            .updateAppIconStyle(appIconStyle),
                        options: AppIconStyle.values
                            .map(
                              (appIconStyle) => AxiDropdownOption<AppIconStyle>(
                                value: appIconStyle,
                                label: appIconStyle.label(context.l10n),
                                child: Text(
                                  appIconStyle.label(context.l10n),
                                  style: context.textTheme.small,
                                ),
                              ),
                            )
                            .toList(),
                        selectedBuilder: (context, appIconStyle) => Text(
                          appIconStyle.label(context.l10n),
                          style: context.textTheme.small,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.notifications,
              label: context.l10n.settingsSectionNotifications,
              children: [
                if (canRequestNotifications) const NotificationRequest(),
                _SettingsTile(
                  child: AxiSettingsRow(
                    title: context.l10n.settingsMuteAllNotifications,
                    description:
                        context.l10n.settingsMuteAllNotificationsDescription,
                    status: const _SettingsStatusChip(
                      kind: _SettingsStatusKind.deviceOnly,
                    ),
                    control: AxiSwitch(
                      value: state.allNotificationsMuted,
                      onChanged: (muted) => context
                          .read<SettingsCubit>()
                          .setAllNotificationsMuted(muted),
                    ),
                  ),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsMuteChatNotifications,
                  subtitle:
                      context.l10n.settingsMuteChatNotificationsDescription,
                  state: state,
                  settingId: GlobalSettingId.chatNotificationsMuted,
                  value: state.chatNotificationsMuted,
                  chats: chatItems,
                  onChanged: (muted) => context
                      .read<SettingsCubit>()
                      .setChatNotificationsMuted(muted),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsMuteEmailNotifications,
                  subtitle:
                      context.l10n.settingsMuteEmailNotificationsDescription,
                  state: state,
                  settingId: GlobalSettingId.emailNotificationsMuted,
                  value: state.emailNotificationsMuted,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (muted) => context
                      .read<SettingsCubit>()
                      .setEmailNotificationsMuted(muted),
                ),
                if (defaultTargetPlatform.supportsNotificationPreviewControls)
                  _SettingsSwitchRow(
                    title: context.l10n.settingsNotificationPreviews,
                    subtitle:
                        context.l10n.settingsNotificationPreviewsDescription,
                    state: state,
                    settingId: GlobalSettingId.notificationPreviews,
                    value: state.notificationPreviewsEnabled,
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setNotificationPreviews(enabled),
                  ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.security,
              label: context.l10n.settingsSectionSecurity,
              children: [
                const OfflineAccessSetting(),
                _EmailEncryptionBetaRow(
                  settingsState: state,
                  emailEnabled: emailEnabled,
                  chats: chatItems,
                ),
                _SettingsActionButton(
                  iconData: LucideIcons.userX,
                  label: context.l10n.profileBlocklistTitle,
                  onPressed:
                      widget.onBlocklist ??
                      () => context.push(const BlocklistRoute().location),
                ),
                const ProfileFingerprint(),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.chatPreferences,
              label: context.l10n.settingsSectionChats,
              children: [
                _SettingsSwitchRow(
                  title: context.l10n.settingsChatSendOnEnter,
                  subtitle: context.l10n.settingsChatSendOnEnterDescription,
                  state: state,
                  settingId: GlobalSettingId.chatSendOnEnter,
                  value: state.chatSendOnEnter,
                  chats: chatItems,
                  onChanged: (enabled) =>
                      context.read<SettingsCubit>().setChatSendOnEnter(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsChatReadReceipts,
                  subtitle: context.l10n.settingsChatReadReceiptsDescription,
                  state: state,
                  settingId: GlobalSettingId.chatReadReceipts,
                  value: state.chatReadReceipts,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setChatReadReceipts(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsTypingIndicators,
                  subtitle: context.l10n.settingsTypingIndicatorsDescription,
                  state: state,
                  settingId: GlobalSettingId.typingIndicators,
                  value: state.indicateTyping,
                  chats: chatItems,
                  onChanged: (indicateTyping) => context
                      .read<SettingsCubit>()
                      .setIndicateTyping(indicateTyping),
                ),
                if (xmppEnabled) ...[
                  _SettingsSwitchRow(
                    title: context.l10n.settingsAutoDownloadImages,
                    subtitle: context.l10n.attachmentImagesInChatsHint,
                    state: state,
                    settingId: GlobalSettingId.attachmentAutoDownloadImages,
                    value: state.autoDownloadImages,
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setAttachmentAutoDownloadSettings(
                          imagesEnabled: enabled,
                          videosEnabled: state.autoDownloadVideos,
                          documentsEnabled: state.autoDownloadDocuments,
                          archivesEnabled: state.autoDownloadArchives,
                        ),
                  ),
                  _SettingsSwitchRow(
                    title: context.l10n.settingsAutoDownloadVideos,
                    state: state,
                    settingId: GlobalSettingId.attachmentAutoDownloadVideos,
                    value: state.autoDownloadVideos,
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setAttachmentAutoDownloadSettings(
                          imagesEnabled: state.autoDownloadImages,
                          videosEnabled: enabled,
                          documentsEnabled: state.autoDownloadDocuments,
                          archivesEnabled: state.autoDownloadArchives,
                        ),
                  ),
                  _SettingsSwitchRow(
                    title: context.l10n.settingsAutoDownloadDocuments,
                    state: state,
                    settingId: GlobalSettingId.attachmentAutoDownloadDocuments,
                    value: state.autoDownloadDocuments,
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setAttachmentAutoDownloadSettings(
                          imagesEnabled: state.autoDownloadImages,
                          videosEnabled: state.autoDownloadVideos,
                          documentsEnabled: enabled,
                          archivesEnabled: state.autoDownloadArchives,
                        ),
                  ),
                  _SettingsSwitchRow(
                    title: context.l10n.settingsAutoDownloadArchives,
                    state: state,
                    settingId: GlobalSettingId.attachmentAutoDownloadArchives,
                    value: state.autoDownloadArchives,
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setAttachmentAutoDownloadSettings(
                          imagesEnabled: state.autoDownloadImages,
                          videosEnabled: state.autoDownloadVideos,
                          documentsEnabled: state.autoDownloadDocuments,
                          archivesEnabled: enabled,
                        ),
                  ),
                  _SettingsOverrideSummary(
                    chats: _chatOverridesFor(
                      ChatSettingId.attachmentAutoDownload,
                      chatItems,
                    ),
                    padding: sectionHeaderPadding,
                  ),
                ],
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.confirmations,
              label: context.l10n.settingsSectionConfirmations,
              children: [
                for (final prompt in ConfirmationPrompt.values)
                  _SettingsSwitchRow(
                    title: prompt.label(context.l10n),
                    state: state,
                    settingId: GlobalSettingId.confirmationPrompts,
                    value: !state.skippedConfirmations.contains(prompt),
                    chats: chatItems,
                    onChanged: (enabled) => context
                        .read<SettingsCubit>()
                        .setConfirmationEnabled(prompt, enabled),
                  ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.emailPreferences,
              label: context.l10n.settingsSectionEmail,
              children: [
                _EmailSenderDisplayNameRow(
                  settingsState: state,
                  hasActiveEmailSession: hasActiveEmailSession,
                  chats: chatItems,
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsEmailSendConfirmation,
                  subtitle:
                      context.l10n.settingsEmailSendConfirmationDescription,
                  state: state,
                  settingId: GlobalSettingId.emailSendConfirmation,
                  value: state.emailSendConfirmationEnabled,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setEmailSendConfirmation(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsEmailSendOnEnter,
                  subtitle: context.l10n.settingsEmailSendOnEnterDescription,
                  state: state,
                  settingId: GlobalSettingId.emailSendOnEnter,
                  value: state.emailSendOnEnter,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setEmailSendOnEnter(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsEmailReadReceipts,
                  subtitle: context.l10n.settingsEmailReadReceiptsDescription,
                  state: state,
                  settingId: GlobalSettingId.emailReadReceipts,
                  value: state.emailReadReceipts,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setEmailReadReceipts(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsAutoLoadEmailImages,
                  subtitle: context.l10n.settingsAutoLoadEmailImagesDescription,
                  state: state,
                  settingId: GlobalSettingId.emailImageAutoload,
                  value: state.autoLoadEmailImages,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setAutoLoadEmailImages(enabled),
                ),
                _SettingsSwitchRow(
                  title: context.l10n.settingsEmailComposerWatermark,
                  subtitle:
                      context.l10n.settingsEmailComposerWatermarkDescription,
                  state: state,
                  settingId: GlobalSettingId.emailComposerWatermark,
                  value: state.emailComposerWatermarkEnabled,
                  enabled: emailEnabled,
                  chats: chatItems,
                  onChanged: (enabled) => context
                      .read<SettingsCubit>()
                      .setEmailComposerWatermark(enabled),
                ),
              ],
            ),
            _SettingsSection(
              focusNode: widget.anchors?.about,
              label: context.l10n.settingsSectionAbout,
              children: [
                _SettingsActionButton(
                  iconData: LucideIcons.info,
                  label: context.l10n.settingsAboutAxichat,
                  onPressed: () => _showAboutAxichatDialog(context),
                ),
                if (env.supportsDesktopShortcuts)
                  _SettingsActionButton(
                    iconData: LucideIcons.keyboard,
                    label: context.l10n.accessibilityKeyboardShortcutsTitle,
                    onPressed: () => showAdaptiveBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      surfacePadding: .zero,
                      semanticsLabel:
                          context.l10n.accessibilityKeyboardShortcutsTitle,
                      builder: (_) =>
                          KeyboardShortcutSettings(platform: env.platform),
                    ),
                  ),
                _SettingsLinkButton(
                  label: context.l10n.settingsGithubLabel,
                  link: githubUrl,
                  leading: FaIcon(
                    FontAwesomeIcons.github,
                    size: sizing.menuItemIconSize,
                  ),
                  trailing: switch (widget.githubStarCount) {
                    final count? => _GithubStarCount(count: count),
                    null => null,
                  },
                ),
                _SettingsLinkButton(
                  label: context.l10n.settingsMastodonLabel,
                  link: mastodonUrl,
                  leading: FaIcon(
                    FontAwesomeIcons.mastodon,
                    size: sizing.menuItemIconSize,
                  ),
                ),
                if (context.watch<Capability>().canShowDonationRequest)
                  _SettingsLinkButton(
                    label: context.l10n.settingsDonateLabel,
                    link: donateUrl,
                    leading: const _DonationHeartIcon(),
                  ),
                if (emailEnabled)
                  _FeedbackAboutAction(
                    recipientAddress: feedbackEmail,
                    accountJid: profileJid,
                  ),
                _SettingsLinkButton(
                  label: context.l10n.settingsWebsiteLabel,
                  link: websiteUrl,
                  iconData: LucideIcons.link,
                ),
                _SettingsLinkButton(
                  label: context.l10n.settingsTermsLabel,
                  link: termsUrl,
                  iconData: LucideIcons.link,
                ),
                _SettingsLinkButton(
                  label: context.l10n.settingsPrivacyLabel,
                  link: privacyUrl,
                  iconData: LucideIcons.link,
                ),
                _SettingsLinkButton(
                  label: context.l10n.settingsLicenseAgpl,
                  link: licenseUrl,
                  iconData: LucideIcons.link,
                ),
                SizedBox(height: spacing.l),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAboutAxichatDialog(BuildContext context) {
    final legalese = context.l10n.settingsAboutLegalese;
    final licensesLabel = MaterialLocalizations.of(
      context,
    ).viewLicensesButtonLabel;
    final closeLabel = MaterialLocalizations.of(context).closeButtonLabel;
    final version = widget.applicationVersion?.trim();
    return showFadeScaleDialog<void>(
      context: context,
      builder: (dialogContext) => AxiDialog(
        mobileActionDirection: VerticalDirection.down,
        title: const Text(appDisplayName),
        actions: [
          AxiButton.outline(
            onPressed: () => showLicensePage(
              context: dialogContext,
              applicationName: appDisplayName,
              applicationVersion: version,
              applicationLegalese: legalese,
            ),
            child: Text(licensesLabel),
          ),
          AxiButton.secondary(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(closeLabel),
          ),
        ],
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            if (version != null && version.isNotEmpty) ...[
              Text(version, style: dialogContext.textTheme.small),
              SizedBox(height: dialogContext.spacing.xs),
            ],
            Text(legalese, style: dialogContext.textTheme.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _handleXmppMessageExport(BuildContext context) async {
    final locate = context.read;
    await _runExport(
      (report) =>
          locate<ProfileExportCubit>().exportXmppMessages(onProgress: report),
      kind: ProfileExportKind.xmppMessages,
      extension: 'txt',
      confirmMessages: true,
    );
  }

  Future<void> _handleEmailMessageExport(BuildContext context) async {
    final locate = context.read;
    await _runExport(
      (report) =>
          locate<ProfileExportCubit>().exportEmailMessages(onProgress: report),
      kind: ProfileExportKind.emailMessages,
      extension: 'zip',
      confirmMessages: true,
    );
  }

  Future<void> _runExport(
    Future<ProfileExportResult> Function(
      void Function(ExportStage, int?, int?) report,
    )
    export, {
    required ProfileExportKind kind,
    required String extension,
    bool confirmMessages = false,
  }) {
    if (_exportOperation case final pending?) return pending;
    final operation = _completeExport(
      export,
      kind: kind,
      extension: extension,
      confirmMessages: confirmMessages,
    );
    setState(() {
      _exportOperation = operation;
    });
    return operation;
  }

  Future<void> _completeExport(
    Future<ProfileExportResult> Function(
      void Function(ExportStage, int?, int?) report,
    )
    export, {
    required ProfileExportKind kind,
    required String extension,
    required bool confirmMessages,
  }) async {
    try {
      if (confirmMessages && !await _confirmMessageExport(context)) return;
      if (!mounted) return;
      ProfileExportResult? result;
      final saved = await saveExportWithProgress(
        context,
        filename:
            '${kind.fileLabel}-${DateTime.now().millisecondsSinceEpoch}.$extension',
        format: kind == ProfileExportKind.emailMessages
            ? 'EML / ZIP'
            : extension.toUpperCase(),
        prepare: (report) async {
          result = await export(report);
          return result!.file;
        },
      );
      if (saved.outcome == ExportSaveOutcome.cancelled) return;
      if (result case final exported?) {
        if (exported.outcome.isEmpty) {
          _setExportFeedback(kind, _ProfileExportStatus.empty);
        }
        if (exported.outcome.isFailure) {
          _setExportFeedback(kind, _ProfileExportStatus.failed);
        }
        if (exported.outcome.isIncomplete) {
          _setExportFeedback(
            kind,
            exported.hasFile
                ? _ProfileExportStatus.incomplete
                : _ProfileExportStatus.failed,
          );
        }
      }
    } on FileSystemException {
      _setExportFeedback(kind, _ProfileExportStatus.failed);
    } on PlatformException {
      _setExportFeedback(kind, _ProfileExportStatus.failed);
    } finally {
      if (mounted) setState(() => _exportOperation = null);
    }
  }

  ContactExportLabels _contactExportLabels(AppLocalizations l10n) =>
      ContactExportLabels(
        csvHeaderName: l10n.profileExportCsvHeaderName,
        csvHeaderAddress: l10n.profileExportCsvHeaderAddress,
        fallbackLabel: l10n.profileExportContactsFilenameFallback,
      );

  Future<void> _handleXmppContactsExport(
    BuildContext context,
    ContactExportFormat format,
  ) async {
    final labels = _contactExportLabels(context.l10n);
    final locate = context.read;
    await _runExport(
      (report) => locate<ProfileExportCubit>().exportXmppContacts(
        format,
        labels,
        onProgress: report,
      ),
      kind: ProfileExportKind.xmppContacts,
      extension: format.fileExtension,
    );
  }

  Future<void> _handleEmailContactsExport(
    BuildContext context,
    ContactExportFormat format,
  ) async {
    final labels = _contactExportLabels(context.l10n);
    final locate = context.read;
    await _runExport(
      (report) => locate<ProfileExportCubit>().exportEmailContacts(
        format,
        labels,
        onProgress: report,
      ),
      kind: ProfileExportKind.emailContacts,
      extension: format.fileExtension,
    );
  }

  Future<bool> _confirmMessageExport(BuildContext context) =>
      confirmRoutineAction(
        context,
        prompt: ConfirmationPrompt.exportMessages,
        title: context.l10n.profileMessageExportWarningTitle,
        message: context.l10n.profileMessageExportWarningMessage,
        confirmLabel: context.l10n.commonExport,
      );

  void _setExportFeedback(ProfileExportKind kind, _ProfileExportStatus status) {
    if (mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast(
          tone: status.isError ? FeedbackTone.error : FeedbackTone.info,
          message: status.resolve(context.l10n, kind),
        ),
      );
    }
  }
}

class _EmailSenderDisplayNameRow extends StatelessWidget {
  const _EmailSenderDisplayNameRow({
    required this.settingsState,
    required this.hasActiveEmailSession,
    required this.chats,
  });

  final SettingsState settingsState;
  final bool hasActiveEmailSession;
  final List<Chat> chats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final defaultName = context.select<ConnectivityCubit, String?>(
      (cubit) => cubit.defaultEmailSenderDisplayName,
    );
    return _SettingsControlRow(
      title: l10n.settingsEmailSenderDisplayName,
      titleChipLabel:
          hasActiveEmailSession &&
              settingsState.emailSenderDisplayNameApplicationStatus.isFailure
          ? l10n.settingsEmailSenderDisplayNameNotApplied
          : null,
      titleChipTone: AxiStatusChipTone.warning,
      subtitle: switch (settingsState.emailSenderDisplayName) {
        final String displayName => l10n.settingsEmailSenderDisplayNameCurrent(
          displayName,
        ),
        null when defaultName != null => l10n.settingsSenderNameDefault(
          defaultName,
        ),
        null => l10n.settingsEmailSenderDisplayNameDescription,
      },
      state: settingsState,
      settingId: GlobalSettingId.emailSenderDisplayName,
      chats: chats,
      trailing: AxiButton.outline(
        size: AxiButtonSize.sm,
        onPressed: hasActiveEmailSession ? () => _handlePressed(context) : null,
        child: Text(l10n.settingsEmailSenderDisplayNameEdit),
      ),
    );
  }

  Future<void> _handlePressed(BuildContext context) =>
      showEmailSenderNameDialog(
        context,
        address: context.read<ConnectivityCubit>().activeEmailAddress,
      );
}

Future<void> showEmailSenderNameDialog(
  BuildContext context, {
  required String? address,
}) {
  final initial = context.read<SettingsCubit>().state.emailSenderDisplayName;
  return showFadeScaleDialog<void>(
    context: context,
    builder: (_) => _EmailSenderDisplayNameDialog(
      address: address,
      initialDisplayName: initial ?? '',
    ),
  );
}

enum _EmailSenderDisplayNameSubmission { save, reset }

enum _EmailSenderDisplayNameFailure {
  invalidName,
  tooLong,
  application;

  String resolve(AppLocalizations l10n) => switch (this) {
    invalidName => l10n.settingsEmailSenderDisplayNameInvalid,
    tooLong => l10n.settingsEmailSenderDisplayNameTooLong(
      emailHeaderMaxBytes,
      l10n.commonFileSizeUnitBytes,
    ),
    application => l10n.settingsEmailSenderDisplayNameApplyFailure,
  };
}

class _EmailSenderDisplayNameDialog extends StatefulWidget {
  const _EmailSenderDisplayNameDialog({
    required this.initialDisplayName,
    required this.address,
  });

  final String? address;

  final String initialDisplayName;

  @override
  State<_EmailSenderDisplayNameDialog> createState() =>
      _EmailSenderDisplayNameDialogState();
}

class _EmailSenderDisplayNameDialogState
    extends State<_EmailSenderDisplayNameDialog> {
  late final TextEditingController _controller;
  _EmailSenderDisplayNameSubmission? _submission;
  _EmailSenderDisplayNameFailure? _failure;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialDisplayName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final saveButton = AxiButton.primary(
      widthBehavior: context.dialogSubmitWidth,
      loading: _submission == _EmailSenderDisplayNameSubmission.save,
      disabledReason: context.settingOfflineReason,
      onPressed: _submission == null && context.canEditSynced ? _save : null,
      child: Text(l10n.commonSave),
    );
    return AxiDialog(
      canPop: _submission == null,
      title: Text(
        l10n.settingsEmailSenderDisplayNameDialogTitle,
        style: context.modalHeaderTextStyle,
      ),
      description: widget.address == null ? null : Text(widget.address!),
      actions: [
        if (context.isMobilePlatform) saveButton,
        AxiModalDismissRegion(
          enabled: _submission == null,
          child: AxiButton.secondary(
            widthBehavior: context.isMobilePlatform
                ? AxiButtonWidth.expand
                : AxiButtonWidth.fit,
            onPressed: _submission == null
                ? () => closeSheetWithKeyboardDismiss(
                    context,
                    () => Navigator.of(context).maybePop(),
                  )
                : null,
            child: Text(l10n.commonCancel),
          ),
        ),
        AxiButton.outline(
          widthBehavior: context.dialogSubmitWidth,
          loading: _submission == _EmailSenderDisplayNameSubmission.reset,
          disabledReason: context.settingOfflineReason,
          onPressed: _submission == null && context.canEditSynced
              ? _reset
              : null,
          child: Text(l10n.settingsEmailSenderDisplayNameReset),
        ),
        if (!context.isMobilePlatform) saveButton,
      ],
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          Text(
            l10n.settingsEmailSenderDisplayNameDialogDescription,
            style: context.textTheme.small,
          ),
          SizedBox(height: context.spacing.s),
          AxiTextFormField(
            controller: _controller,
            label: l10n.contactsDisplayNameLabel,
            semanticsLabel: l10n.settingsEmailSenderDisplayName,
            readOnly: _submission != null,
            autofocus: false,
            keyboardType: TextInputType.name,
            textInputAction: .done,
            maxLines: 1,

            onSubmitted: (_) {
              if (_submission == null) {
                _save();
              }
            },
          ),
          if (_failure case final failure?) ...[
            SizedBox(height: context.spacing.s),
            Semantics(
              liveRegion: true,
              child: AxiErrorText(failure.resolve(l10n)),
            ),
          ],
        ],
      ),
    );
  }

  void _finishSubmission(
    bool applied,
    ModalRoute<Object?>? route,
    NavigatorState navigator,
  ) {
    if (!mounted) return;
    if (!applied) {
      setState(() => _failure = _EmailSenderDisplayNameFailure.application);
      return;
    }
    if (route?.isCurrent == true) {
      navigator.pop();
    } else if (route?.isActive == true) {
      navigator.removeRoute(route!);
    }
  }

  Future<void> _save() async {
    if (context.explainDisabledEdit(context.settingOfflineReason)) return;
    if (!isEmailSenderDisplayNameWithinLimit(_controller.text)) {
      setState(() => _failure = _EmailSenderDisplayNameFailure.tooLong);
      return;
    }
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _submission = _EmailSenderDisplayNameSubmission.save;
      _failure = null;
    });
    try {
      final applied = await context
          .read<SettingsCubit>()
          .updateEmailSenderDisplayName(_controller.text);
      _finishSubmission(applied, route, navigator);
    } on ArgumentError {
      if (mounted) {
        setState(() {
          _failure = _EmailSenderDisplayNameFailure.invalidName;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _submission = null;
        });
      }
    }
  }

  Future<void> _reset() async {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _submission = _EmailSenderDisplayNameSubmission.reset;
      _failure = null;
    });
    try {
      final applied = await context
          .read<SettingsCubit>()
          .resetEmailSenderDisplayName();
      _finishSubmission(applied, route, navigator);
    } finally {
      if (mounted) {
        setState(() {
          _submission = null;
        });
      }
    }
  }
}

enum _EmailEncryptionActivationAction { importKey, createKey }

class _KeyPassphraseDialog extends StatefulWidget {
  const _KeyPassphraseDialog({required this.exporting, this.retry = false});

  final bool exporting;
  final bool retry;

  @override
  State<_KeyPassphraseDialog> createState() => _KeyPassphraseDialogState();
}

class _KeyPassphraseDialogState extends State<_KeyPassphraseDialog> {
  final _secret = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _secret.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([_secret, _confirmation]),
      builder: (context, _) {
        final mismatch =
            widget.exporting &&
            _confirmation.text.isNotEmpty &&
            _secret.text != _confirmation.text;
        final valid = widget.exporting
            ? _secret.text.trim().runes.length >=
                      EmailService.minimumKeyPassphraseLength &&
                  _secret.text == _confirmation.text
            : _secret.text.isNotEmpty;
        void submit() {
          if (valid) Navigator.of(context).pop(_secret.text);
        }

        return AxiDialog(
          constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
          title: Text(
            widget.exporting
                ? l10n.emailEncryptionBetaExportAction
                : l10n.emailEncryptionBetaUnlockTitle,
            style: context.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.secondary(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            AxiButton.primary(
              onPressed: valid ? submit : null,
              child: Text(
                widget.exporting
                    ? l10n.commonExport
                    : l10n.emailEncryptionBetaImportAction,
              ),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.exporting) ...[
                Text(
                  l10n.emailEncryptionBetaProtectHelp,
                  style: context.textTheme.small,
                ),
                SizedBox(height: context.spacing.m),
              ],
              if (widget.retry) ...[
                Text(
                  l10n.emailEncryptionBetaUnlockFailed,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.destructive,
                  ),
                ),
                SizedBox(height: context.spacing.m),
              ],
              PasswordInput(
                controller: _secret,
                autofocus: true,
                maxLength: null,
                semanticsLabel: l10n.emailEncryptionBetaPassphrase,
                confirmValidator: (_) => null,
                textInputAction: widget.exporting
                    ? TextInputAction.next
                    : TextInputAction.done,
                onSubmitted: widget.exporting ? null : (_) => submit(),
              ),
              if (widget.exporting) ...[
                SizedBox(height: context.spacing.m),
                PasswordInput(
                  controller: _confirmation,
                  maxLength: null,
                  semanticsLabel: l10n.emailEncryptionBetaConfirmPassphrase,
                  confirmValidator: (_) => null,
                  onSubmitted: (_) => submit(),
                ),
                if (mismatch)
                  Text(
                    l10n.authPasswordsMismatch,
                    style: context.textTheme.small.copyWith(
                      color: context.colorScheme.destructive,
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _EmailEncryptionBetaRow extends StatefulWidget {
  const _EmailEncryptionBetaRow({
    required this.settingsState,
    required this.emailEnabled,
    required this.chats,
  });

  final SettingsState settingsState;
  final bool emailEnabled;
  final List<Chat> chats;

  @override
  State<_EmailEncryptionBetaRow> createState() =>
      _EmailEncryptionBetaRowState();
}

class _EmailEncryptionBetaRowState extends State<_EmailEncryptionBetaRow> {
  EmailEncryptionAccountInfo? _account;
  var _refreshed = false;
  Future<void>? _preparation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshIfNeeded();
  }

  @override
  void didUpdateWidget(covariant _EmailEncryptionBetaRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emailEnabled != widget.emailEnabled) {
      _refreshed = false;
      if (!widget.emailEnabled) {
        _account = null;
        return;
      }
      _refreshIfNeeded();
    }
  }

  void _refreshIfNeeded() {
    if (_refreshed || !widget.emailEnabled) {
      return;
    }
    _refreshed = true;
    context.read<EmailEncryptionCubit>().refreshActiveAccount();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.emailEnabled) {
      return const SizedBox.shrink();
    }
    return BlocConsumer<EmailEncryptionCubit, EmailEncryptionState>(
      listener: _handleState,
      builder: (context, encryptionState) {
        final account = switch (encryptionState) {
          EmailEncryptionIdle(account: final activeAccount) => activeAccount,
          _ => _account,
        };
        if (account == null) {
          return const SizedBox.shrink();
        }
        final enabled =
            widget.settingsState.emailEncryptionBetaEnabledByAddress[account
                .normalizedAddress] ==
            true;
        final busy =
            _preparation != null ||
            (encryptionState is! EmailEncryptionIdle &&
                encryptionState is! EmailEncryptionFailure);
        return _SettingsControlRow(
          title: context.l10n.emailEncryptionBetaLabel,
          titleChipLabel: context.l10n.emailEncryptionBetaChip,
          titleChipTone: AxiStatusChipTone.info,
          subtitle: enabled
              ? context.l10n.emailEncryptionBetaEnabledStatus(
                  account.normalizedAddress,
                )
              : account.hasSelfKey
              ? context.l10n.emailEncryptionBetaDisabledExistingKeyStatus(
                  account.normalizedAddress,
                )
              : context.l10n.emailEncryptionBetaDisabledStatus(
                  account.normalizedAddress,
                ),
          state: widget.settingsState,
          settingId: GlobalSettingId.emailEncryptionBeta,
          chats: widget.chats,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (account.hasSelfKey)
                AxiIconButton.ghost(
                  semanticLabel: context.l10n.emailEncryptionBetaExportAction,
                  tooltip: context.l10n.emailEncryptionBetaExportAction,
                  iconData: LucideIcons.download,
                  onPressed: busy
                      ? null
                      : () =>
                            _changeEncryption(true, account, backupOnly: true),
                ),
              Semantics(
                enabled: !busy,
                value: busy ? context.l10n.accessibilityLoadingLabel : null,
                child: ExcludeFocusTraversal(
                  excluding: busy,
                  child: AxiSwitch(
                    value: enabled,
                    enabled: !busy,
                    onChanged: busy
                        ? null
                        : (value) => _changeEncryption(value, account),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _changeEncryption(
    bool enabled,
    EmailEncryptionAccountInfo account, {
    bool backupOnly = false,
  }) {
    if (_preparation case final pending?) return pending;
    setState(() {
      _account = account;
    });
    if (!enabled) {
      context.read<EmailEncryptionCubit>().disable(account.normalizedAddress);
      return Future<void>.value();
    }
    final operation = _prepareEncryption(account, backupOnly: backupOnly);
    setState(() {
      _preparation = operation;
    });
    return operation;
  }

  Future<void> _prepareEncryption(
    EmailEncryptionAccountInfo account, {
    required bool backupOnly,
  }) async {
    try {
      if (backupOnly) {
        await _exportKey(account);
      } else {
        await _startActivation(context, account);
      }
    } finally {
      if (mounted) setState(() => _preparation = null);
    }
  }

  Future<void> _handleState(
    BuildContext context,
    EmailEncryptionState state,
  ) async {
    if (state is EmailEncryptionIdle) {
      if (_account != state.account && mounted) {
        setState(() {
          _account = state.account;
        });
      }
      return;
    }
    if (state is EmailEncryptionActivationReady) {
      await context.read<SettingsCubit>().setEmailEncryptionBetaEnabled(
        state.normalizedAddress,
        true,
      );
      if (!context.mounted) {
        return;
      }
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.success(
          message: context.l10n.emailEncryptionBetaActivationSuccess,
        ),
      );
      await context.read<EmailEncryptionCubit>().refreshActiveAccount();
      return;
    }
    if (state is EmailEncryptionDisableReady) {
      await context.read<SettingsCubit>().setEmailEncryptionBetaEnabled(
        state.normalizedAddress,
        false,
      );
      if (!context.mounted) {
        return;
      }
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.success(
          message: context.l10n.emailEncryptionBetaDisableSuccess,
        ),
      );
      await context.read<EmailEncryptionCubit>().refreshActiveAccount();
      return;
    }
    if (state is EmailEncryptionPassphraseRequired) {
      final password = await showFadeScaleDialog<String>(
        context: context,
        builder: (_) =>
            _KeyPassphraseDialog(exporting: false, retry: state.retry),
      );
      if (!context.mounted) return;
      if (password == null) {
        await context.read<EmailEncryptionCubit>().cancelPrivateKeyImport();
      } else {
        await context.read<EmailEncryptionCubit>().confirmPrivateKeyImport(
          passphrase: password,
        );
      }
      return;
    }
    if (state is EmailEncryptionSelfKeyConfirmationRequired) {
      await _confirmSelfKeyIdentity(context, state);
      return;
    }
    if (state is EmailEncryptionFailure) {
      _showFailure(context, state.reason);
      if (state.reason == EmailEncryptionFailureReason.saveFailed ||
          state.reason == EmailEncryptionFailureReason.exportFailed) {
        await context.read<EmailEncryptionCubit>().refreshActiveAccount();
      }
    }
  }

  Future<void> _startActivation(
    BuildContext context,
    EmailEncryptionAccountInfo account,
  ) async {
    final accepted = await confirm(
      context,
      title: context.l10n.emailEncryptionBetaWarningTitle,
      titleChipLabel: context.l10n.emailEncryptionBetaChip,
      titleChipTone: AxiStatusChipTone.info,
      message: account.hasSelfKey
          ? context.l10n.emailEncryptionBetaExistingKeyWarningBody
          : context.l10n.emailEncryptionBetaWarningBody,
      confirmLabel: account.hasSelfKey
          ? context.l10n.emailEncryptionEnableAction
          : context.l10n.emailEncryptionBetaChooseActionTitle,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: false,
    );
    if (!context.mounted || accepted != true) {
      return;
    }
    if (account.hasSelfKey) {
      await context.read<EmailEncryptionCubit>().activateExistingKey(account);
      return;
    }
    final action = await _chooseActivationAction(context);
    if (!context.mounted || action == null) {
      return;
    }
    switch (action) {
      case _EmailEncryptionActivationAction.importKey:
        await _pickAndImportKey(context, account);
      case _EmailEncryptionActivationAction.createKey:
        await _exportKey(account);
    }
  }

  Future<_EmailEncryptionActivationAction?> _chooseActivationAction(
    BuildContext context,
  ) {
    return showFadeScaleDialog<_EmailEncryptionActivationAction>(
      context: context,
      builder: (dialogContext) {
        final pop = Navigator.of(dialogContext).pop;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: dialogContext.sizing.dialogMaxWidth,
          ),
          mobileActionDirection: VerticalDirection.up,
          title: Text(
            dialogContext.l10n.emailEncryptionBetaChooseActionTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.secondary(
              autofocus: true,
              onPressed: () => pop(null),
              child: Text(dialogContext.l10n.commonCancel),
            ),
            AxiButton.outline(
              onPressed: () => pop(_EmailEncryptionActivationAction.importKey),
              child: Text(dialogContext.l10n.emailEncryptionBetaImportAction),
            ),
            AxiButton.primary(
              onPressed: () => pop(_EmailEncryptionActivationAction.createKey),
              child: Text(dialogContext.l10n.emailEncryptionBetaCreateAction),
            ),
          ],
          child: Text(
            dialogContext.l10n.emailEncryptionBetaChooseActionBody,
            style: dialogContext.textTheme.small,
          ),
        );
      },
    );
  }

  Future<void> _pickAndImportKey(
    BuildContext context,
    EmailEncryptionAccountInfo account,
  ) async {
    final PlatformFile? result;
    try {
      result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['asc', 'pgp', 'gpg', 'zip'],
      );
    } on PlatformException {
      if (!context.mounted) {
        return;
      }
      _showFailure(context, EmailEncryptionFailureReason.importFailed);
      return;
    }
    if (!context.mounted || result == null) {
      return;
    }
    final path = result.path;
    if (path == null || path.trim().isEmpty) {
      _showFailure(context, EmailEncryptionFailureReason.importFailed);
      return;
    }
    await context.read<EmailEncryptionCubit>().importPrivateKey(
      File(path),
      account,
    );
  }

  Future<void> _exportKey(EmailEncryptionAccountInfo account) async {
    final password = await showFadeScaleDialog<String>(
      context: context,
      builder: (_) => const _KeyPassphraseDialog(exporting: true),
    );
    if (!mounted || password == null) return;
    await context.read<EmailEncryptionCubit>().exportPrivateKey(
      account: account,
      passphrase: password,
      save: _saveKey,
    );
  }

  Future<bool> _saveKey(Uint8List bytes) async {
    if (!mounted) return false;
    final filename = context.l10n.emailEncryptionBetaExportFilename;
    if (Platform.isAndroid || Platform.isIOS) {
      final uri = await FilePicker.saveFile(
        fileName: filename,
        bytes: bytes,
        mimeType: 'application/pgp-keys',
      );
      return uri != null && uri.toString().isNotEmpty;
    }
    final location = await getSaveLocation(
      suggestedName: filename,
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'OpenPGP',
          extensions: ['asc'],
          uniformTypeIdentifiers: ['public.data'],
        ),
      ],
    );
    if (!mounted || location == null || location.path.isEmpty) return false;
    await context.read<EmailEncryptionCubit>().saveProtectedKey(
      location.path,
      bytes,
      confirmOverwrite: (path) async =>
          mounted && await confirmExportOverwrite(context, path),
    );
    return true;
  }

  Future<void> _confirmSelfKeyIdentity(
    BuildContext context,
    EmailEncryptionSelfKeyConfirmationRequired state,
  ) async {
    final identities = state.metadata.userIds.isEmpty
        ? context.l10n.emailEncryptionKeyIdentityNoIdentities
        : state.metadata.userIds.join(', ');
    final confirmed = await confirm(
      context,
      title: context.l10n.emailEncryptionKeyIdentityWarningTitle,
      message: context.l10n.emailEncryptionKeyIdentityWarningBody(
        state.metadata.fingerprint,
        identities,
      ),
      confirmLabel: context.l10n.emailEncryptionBetaImportAction,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: false,
    );
    if (!context.mounted) {
      return;
    }
    if (confirmed == true) {
      await context.read<EmailEncryptionCubit>().confirmPrivateKeyImport();
      return;
    }
    await context.read<EmailEncryptionCubit>().cancelPrivateKeyImport();
  }

  void _showFailure(BuildContext context, EmailEncryptionFailureReason reason) {
    ShadToaster.of(
      context,
    ).show(FeedbackToast.error(message: _failureMessage(context, reason)));
  }

  String _failureMessage(
    BuildContext context,
    EmailEncryptionFailureReason reason,
  ) => switch (reason) {
    EmailEncryptionFailureReason.noActiveAccount =>
      context.l10n.emailEncryptionBetaNoActiveAccount,
    EmailEncryptionFailureReason.unsupportedKeyFormat =>
      context.l10n.emailEncryptionBetaUnsupportedFormat,
    EmailEncryptionFailureReason.noPrivateKeyFound =>
      context.l10n.emailEncryptionBetaNoPrivateKeyFound,
    EmailEncryptionFailureReason.ambiguousKeyArchive =>
      context.l10n.emailEncryptionBetaAmbiguousArchive,
    EmailEncryptionFailureReason.exportFailed =>
      context.l10n.emailEncryptionBetaExportFailed,
    EmailEncryptionFailureReason.saveFailed =>
      context.l10n.emailEncryptionBetaSaveFailed,
    EmailEncryptionFailureReason.importFailed =>
      context.l10n.emailEncryptionBetaImportFailed,
  };
}

bool _appIconUpdateFailed(SettingsState previous, SettingsState current) {
  return previous.globalSettingStatuses[GlobalSettingId.appIcon]?.isLoading ==
          true &&
      current.globalSettingStatuses[GlobalSettingId.appIcon]?.isFailure == true;
}

enum _SettingsStatusKind { notSaved, notSynced, deviceOnly }

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final desktop =
        !AxiSettingsLayout.isSinglePage(context) &&
        EnvScope.of(context).formFactor == FormFactor.desktop;
    return AxiListTile(
      paintSurface: false,
      titleWidget: child,
      minTileHeight: context.sizing.listButtonHeight,
      minVerticalPadding: desktop ? 0 : null,
      contentPadding: desktop
          ? EdgeInsets.symmetric(horizontal: spacing.m)
          : null,
    );
  }
}

class _SettingsControlRow extends StatelessWidget {
  const _SettingsControlRow({
    required this.title,
    required this.state,
    required this.settingId,
    required this.trailing,
    required this.chats,
    this.onSave,
    this.statusOverride,
    this.titleChipLabel,
    this.titleChipTone = AxiStatusChipTone.neutral,
    this.subtitle,
    this.subtitleHighlight,
  });

  final String title;
  final SettingsState state;
  final GlobalSettingId settingId;
  final Widget trailing;
  final List<Chat> chats;
  final VoidCallback? onSave;
  final RequestStatus? statusOverride;
  final String? titleChipLabel;
  final AxiStatusChipTone titleChipTone;
  final String? subtitle;
  final String? subtitleHighlight;

  @override
  Widget build(BuildContext context) {
    final chatSettingId = _chatOverrideSettingFor(settingId);
    final overrideChats = chatSettingId == null
        ? const <Chat>[]
        : _chatOverridesFor(chatSettingId, chats);
    final status =
        statusOverride ??
        state.globalSettingStatuses[settingId] ??
        RequestStatus.none;
    final statusKind = _settingsStatusKind(state, settingId, status);
    final text = AxiSettingsRow(
      title: title,
      titleAccessory: titleChipLabel == null
          ? null
          : AxiStatusChip(
              label: titleChipLabel!,
              tone: titleChipTone,
              maxLines: null,
            ),
      description: subtitle,
      descriptionHighlight: subtitleHighlight,
      loading: onSave == null && status.isLoading,
      control: trailing,
      status: statusKind == null || onSave != null
          ? null
          : _SettingsStatusChip(kind: statusKind),
    );
    return _SettingsTile(
      child: Column(
        crossAxisAlignment: .start,
        children: [
          SyncedEditControl(
            reason: settingId.isSynced ? context.settingOfflineReason : null,
            child: text,
          ),
          if (onSave != null)
            Wrap(
              spacing: context.spacing.s,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AxiButton.outline(
                  size: AxiButtonSize.sm,
                  loading: status.isLoading,
                  disabledReason: context.settingOfflineReason,
                  onPressed: context.canEditSynced ? onSave : null,
                  child: Text(context.l10n.commonSave),
                ),
                if (statusKind != null) _SettingsStatusChip(kind: statusKind),
              ],
            ),
          if (overrideChats.isNotEmpty)
            _SettingsOverrideSummary(chats: overrideChats),
        ],
      ),
    );
  }
}

class _SettingsOverrideSummary extends StatefulWidget {
  const _SettingsOverrideSummary({required this.chats, this.padding});

  final List<Chat> chats;
  final EdgeInsetsGeometry? padding;

  @override
  State<_SettingsOverrideSummary> createState() =>
      _SettingsOverrideSummaryState();
}

class _SettingsOverrideSummaryState extends State<_SettingsOverrideSummary> {
  static const _inlineLimit = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.chats.isEmpty) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    final l10n = context.l10n;
    final showChats = widget.chats.length <= _inlineLimit || _expanded;
    final labels = <({String text, String? account})>[];
    final labelCounts = <String, int>{};
    if (showChats) {
      for (final chat in widget.chats) {
        final identity = chat.chatSettingsSyncIdentity;
        final text = sanitizeUnicodeControls(
          identity == null
              ? chat.localizedDisplayName(l10n)
              : identity.addressKey,
        ).value;
        labels.add((text: text, account: identity?.accountJid));
        labelCounts.update(text, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final countLabel = l10n.settingsOverridesCount(widget.chats.length);
    return Padding(
      padding: widget.padding ?? EdgeInsets.only(top: spacing.xs),
      child: Column(
        crossAxisAlignment: .start,
        spacing: spacing.xxs,
        children: [
          if (widget.chats.length > _inlineLimit)
            AxiDisclosureButton(
              label: countLabel,
              expanded: _expanded,
              onPressed: () => setState(() => _expanded = !_expanded),
            )
          else
            Text(countLabel, style: context.textTheme.metadata),
          for (final (:text, :account) in labels)
            AxiSelectionArea(
              child: Text(
                account != null && labelCounts[text]! > 1
                    ? '$text · ${l10n.chatsAccountLabel(sanitizeUnicodeControls(account).value)}'
                    : text,
                style: context.textTheme.metadata,
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsStatusChip extends StatelessWidget {
  const _SettingsStatusChip({required this.kind});

  final _SettingsStatusKind kind;

  @override
  Widget build(BuildContext context) {
    return AxiSelectionArea(
      child: AxiStatusChip(
        maxLines: null,
        style: context.textTheme.metadata,
        label: switch (kind) {
          _SettingsStatusKind.notSaved =>
            context.l10n.settingsSaveStatusNotSaved,
          _SettingsStatusKind.notSynced =>
            context.l10n.settingsSyncStatusNotSynced,
          _SettingsStatusKind.deviceOnly =>
            context.l10n.settingsSyncStatusDeviceOnly,
        },
        tone: switch (kind) {
          _SettingsStatusKind.notSaved => AxiStatusChipTone.warning,
          _SettingsStatusKind.notSynced => AxiStatusChipTone.warning,
          _SettingsStatusKind.deviceOnly => AxiStatusChipTone.neutral,
        },
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({
    required this.title,
    required this.state,
    required this.settingId,
    required this.value,
    required this.onChanged,
    required this.chats,
    this.subtitle,
    this.subtitleHighlight,
    this.enabled = true,
  });

  final String title;
  final SettingsState state;
  final GlobalSettingId settingId;
  final bool value;
  final ValueChanged<bool> onChanged;
  final List<Chat> chats;
  final String? subtitle;
  final String? subtitleHighlight;
  final bool enabled;

  static const Set<GlobalSettingId> settingIds = {
    GlobalSettingId.unknownSenderPolicy,
    GlobalSettingId.lowMotion,
    GlobalSettingId.colorfulAvatars,
    GlobalSettingId.chatNotificationsMuted,
    GlobalSettingId.emailNotificationsMuted,
    GlobalSettingId.notificationPreviews,
    GlobalSettingId.chatSendOnEnter,
    GlobalSettingId.chatReadReceipts,
    GlobalSettingId.typingIndicators,
    GlobalSettingId.attachmentAutoDownloadImages,
    GlobalSettingId.attachmentAutoDownloadVideos,
    GlobalSettingId.attachmentAutoDownloadDocuments,
    GlobalSettingId.attachmentAutoDownloadArchives,
    GlobalSettingId.confirmationPrompts,
    GlobalSettingId.emailSendConfirmation,
    GlobalSettingId.emailSendOnEnter,
    GlobalSettingId.emailReadReceipts,
    GlobalSettingId.emailImageAutoload,
    GlobalSettingId.emailComposerWatermark,
  };

  @override
  Widget build(BuildContext context) {
    return BlocSelector<SettingsCubit, SettingsState, RequestStatus?>(
      selector: (current) => current.globalSettingStatuses[settingId],
      builder: (context, status) {
        final selectedStatus = status ?? RequestStatus.none;
        final switchEnabled = enabled && !selectedStatus.isLoading;
        return _SettingsControlRow(
          title: title,
          subtitle: subtitle,
          subtitleHighlight: subtitleHighlight,
          state: state,
          statusOverride: selectedStatus,
          settingId: settingId,
          chats: chats,
          onSave: enabled && state.hasPendingDisplayedValue(settingId)
              ? () => context.read<SettingsCubit>().saveDisplayedSetting(
                  settingId,
                )
              : null,
          trailing: Semantics(
            enabled: switchEnabled,
            child: ExcludeFocus(
              excluding: !enabled,
              child: AxiSwitch(
                value: value,
                enabled: switchEnabled,
                onChanged: switchEnabled ? onChanged : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

_SettingsStatusKind? _settingsStatusKind(
  SettingsState state,
  GlobalSettingId settingId,
  RequestStatus status,
) {
  if (status.isLoading) {
    return null;
  }
  if (status.isFailure) {
    return _SettingsStatusKind.notSaved;
  }
  if (settingId.isDeviceOnly) {
    return _SettingsStatusKind.deviceOnly;
  }
  if (state.isGlobalSettingNotSynced(settingId, statusOverride: status)) {
    return _SettingsStatusKind.notSynced;
  }
  return null;
}

ChatSettingId? _chatOverrideSettingFor(GlobalSettingId settingId) {
  return switch (settingId) {
    GlobalSettingId.chatReadReceipts => ChatSettingId.readReceipts,
    GlobalSettingId.typingIndicators => ChatSettingId.typingIndicators,
    GlobalSettingId.emailImageAutoload => ChatSettingId.emailImageAutoload,
    GlobalSettingId.emailReadReceipts => ChatSettingId.emailReadReceipts,
    GlobalSettingId.emailComposerWatermark =>
      ChatSettingId.emailComposerWatermark,
    GlobalSettingId.notificationPreviews => ChatSettingId.notificationPreview,
    GlobalSettingId.chatNotificationsMuted ||
    GlobalSettingId.emailNotificationsMuted =>
      ChatSettingId.notificationBehavior,
    _ => null,
  };
}

List<Chat> _chatOverridesFor(ChatSettingId settingId, List<Chat> chats) {
  final overrides = chats
      .where((chat) {
        if (settingId == ChatSettingId.notificationBehavior) {
          return chat.effectiveNotificationBehavior != null;
        }
        return settingId.syncValueFrom(chat) != null;
      })
      .toList(growable: false);
  return overrides;
}

class _FeedbackFormCard extends StatefulWidget {
  const _FeedbackFormCard({
    required this.visible,
    required this.recipientAddress,
    required this.accountJid,
    required this.promptActionsVisible,
    this.onSent,
  });

  final bool visible;
  final String recipientAddress;
  final String accountJid;
  final bool promptActionsVisible;
  final VoidCallback? onSent;

  @override
  State<_FeedbackFormCard> createState() => _FeedbackFormCardState();
}

class _FeedbackFormCardState extends State<_FeedbackFormCard> {
  final TextEditingController _issueFeedbackController =
      TextEditingController();
  final TextEditingController _featureFeedbackController =
      TextEditingController();
  Future<void>? _pendingAction;
  bool _dontAskAgain = false;
  bool _showContentRequiredError = false;
  bool _sendFailed = false;
  final FocusNode _issueFocusNode = FocusNode(debugLabel: 'Feedback issue');

  bool get _hasFeedback =>
      _issueFeedbackController.text.trim().isNotEmpty ||
      _featureFeedbackController.text.trim().isNotEmpty;

  @override
  void didUpdateWidget(_FeedbackFormCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountJid == widget.accountJid) {
      return;
    }
    _issueFeedbackController.clear();
    _featureFeedbackController.clear();
    _dontAskAgain = false;
    _showContentRequiredError = false;
    _sendFailed = false;
  }

  Future<void> _runAction(Future<void> Function() action) {
    if (_pendingAction case final pending?) return pending;
    final operation = _completeAction(action);
    setState(() {
      _pendingAction = operation;
    });
    return operation;
  }

  Future<void> _completeAction(Future<void> Function() operation) async {
    try {
      await operation();
    } finally {
      if (mounted) {
        setState(() {
          _pendingAction = null;
        });
      }
    }
  }

  void _clearFeedback() {
    _issueFeedbackController.clear();
    _featureFeedbackController.clear();
    setState(() {
      _showContentRequiredError = false;
      _sendFailed = false;
    });
  }

  void _handleFeedbackChanged(String _) {
    if (_showContentRequiredError && _hasFeedback) {
      setState(() {
        _showContentRequiredError = false;
      });
    }
  }

  Future<void> _sendFeedback() async {
    final issueFeedback = _issueFeedbackController.text.trim();
    final featureFeedback = _featureFeedbackController.text.trim();
    if (issueFeedback.isEmpty && featureFeedback.isEmpty) {
      setState(() {
        _showContentRequiredError = true;
      });
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _issueFocusNode,
      );
      return;
    }
    final accountJid = widget.accountJid;
    setState(() => _sendFailed = false);
    await _runAction(() async {
      final recipientAddresses = <String>[widget.recipientAddress];
      final body = <String>[
        if (issueFeedback.isNotEmpty)
          '${context.l10n.profileFeedbackIssueQuestion}\n$issueFeedback',
        if (featureFeedback.isNotEmpty)
          '${context.l10n.profileFeedbackFeatureQuestion}\n$featureFeedback',
      ].join('\n\n');
      final accounts = await context
          .read<ChatsCubit>()
          .conversationAccountChoices(transports: {MessageTransport.email});
      if (!mounted || widget.accountJid != accountJid) return;
      final sender = await showConversationAccountDialog(
        context,
        accounts: accounts,
        transport: MessageTransport.email,
      );
      if (!mounted || widget.accountJid != accountJid || sender == null) return;
      if (context.read<SettingsCubit>().state.emailSendConfirmationEnabled) {
        final decision = await confirmEmailSend(
          context,
          recipients: recipientAddresses,
          body: body,
          attachmentNames: const <String>[],
        );
        if (!mounted ||
            widget.accountJid != accountJid ||
            decision == null ||
            !decision.confirmed) {
          return;
        }
        if (decision.dontShowAgain) {
          unawaited(
            fireAndForget(
              () =>
                  context.read<SettingsCubit>().setEmailSendConfirmation(false),
              operationName: 'FeedbackPrompt.disableEmailSendConfirmation',
            ),
          );
        }
      }
      final sent = await context.read<FeedbackEmailCubit>().sendFeedback(
        accountAddress: sender,
        recipientAddresses: recipientAddresses,
        body: body,
        subject: context.l10n.profileFeedbackEmailSubject,
      );
      if (!mounted || widget.accountJid != accountJid) {
        return;
      }
      if (sent) {
        _clearFeedback();
        widget.onSent?.call();
        return;
      }
      setState(() => _sendFailed = true);
    });
  }

  Future<void> _confirmAlreadyResponded() async {
    final accountJid = widget.accountJid;
    await _runAction(() async {
      await context.read<SettingsCubit>().dismissFeedbackPrompt(
        accountJid: accountJid,
      );
      if (!mounted || widget.accountJid != accountJid) return;
      _clearFeedback();
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.success(message: context.l10n.profileFeedbackThankYou),
      );
    });
  }

  Future<void> _hide() async {
    final accountJid = widget.accountJid;
    await _runAction(() async {
      if (_dontAskAgain) {
        await context.read<SettingsCubit>().dismissFeedbackPrompt(
          accountJid: accountJid,
        );
      } else {
        await context.read<SettingsCubit>().snoozeFeedbackPrompt();
      }
      if (mounted && widget.accountJid == accountJid) _clearFeedback();
    });
  }

  @override
  void dispose() {
    _issueFocusNode.dispose();
    _issueFeedbackController.dispose();
    _featureFeedbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sending = context.select<FeedbackEmailCubit, bool>(
      (cubit) => cubit.state.sendStatus.isLoading,
    );
    final busy = _pendingAction != null || sending;
    return Padding(
      padding: .fromLTRB(spacing.m, spacing.m, spacing.m, spacing.s),
      child: AxiModalSurface(
        padding: .all(spacing.m),
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            Text(l10n.profileFeedbackPromptTitle, style: context.textTheme.h4),
            SizedBox(height: spacing.xs),
            Text(l10n.profileFeedbackReadAll, style: context.textTheme.muted),
            SizedBox(height: spacing.xs),
            Text(
              '${l10n.commonRecipients}: ${widget.recipientAddress}',
              style: context.textTheme.small,
            ),
            SizedBox(height: spacing.m),
            Text(
              l10n.profileFeedbackIssueQuestion,
              style: context.textTheme.small.strong,
            ),
            SizedBox(height: spacing.xs),
            AxiTextInput(
              semanticsLabel: l10n.profileFeedbackIssueQuestion,
              controller: _issueFeedbackController,
              focusNode: _issueFocusNode,
              autofocus: false,
              readOnly: busy,
              variant: AxiInputVariant.outlined,
              keyboardType: TextInputType.multiline,
              textInputAction: .newline,
              textCapitalization: .sentences,
              minLines: 3,
              maxLines: 6,
              placeholder: Text(l10n.profileFeedbackAnswerPlaceholder),
              onChanged: _handleFeedbackChanged,
            ),
            SizedBox(height: spacing.m),
            Text(
              l10n.profileFeedbackFeatureQuestion,
              style: context.textTheme.small.strong,
            ),
            SizedBox(height: spacing.xs),
            AxiTextInput(
              semanticsLabel: l10n.profileFeedbackFeatureQuestion,
              controller: _featureFeedbackController,
              readOnly: busy,
              variant: AxiInputVariant.outlined,
              keyboardType: TextInputType.multiline,
              textInputAction: .newline,
              textCapitalization: .sentences,
              minLines: 3,
              maxLines: 6,
              placeholder: Text(l10n.profileFeedbackAnswerPlaceholder),
              onChanged: _handleFeedbackChanged,
            ),
            if (_showContentRequiredError) ...[
              SizedBox(height: spacing.xs),
              Semantics(
                liveRegion: true,
                child: AxiErrorText(l10n.profileFeedbackAnswerRequired),
              ),
            ],
            if (_sendFailed) ...[
              SizedBox(height: spacing.xs),
              Semantics(
                liveRegion: true,
                child: AxiErrorText(l10n.profileFeedbackSendFailed),
              ),
            ],
            SizedBox(height: spacing.m),
            BlocBuilder<FeedbackEmailCubit, FeedbackEmailState>(
              buildWhen: (previous, current) =>
                  previous.sendStatus != current.sendStatus,
              builder: (context, emailState) {
                final canAct =
                    _pendingAction == null && !emailState.sendStatus.isLoading;
                return Column(
                  crossAxisAlignment: .stretch,
                  spacing: spacing.s,
                  children: [
                    AxiButton.primary(
                      leading: Icon(
                        LucideIcons.send,
                        size: context.sizing.iconButtonIconSize,
                      ),
                      loading: emailState.sendStatus.isLoading,
                      busy: _pendingAction != null,
                      onPressed: canAct ? _sendFeedback : null,
                      child: Text(l10n.commonSend),
                    ),
                    if (widget.promptActionsVisible) ...[
                      AxiButton.outline(
                        busy: _pendingAction != null,
                        onPressed: canAct ? _confirmAlreadyResponded : null,
                        child: Text(l10n.profileFeedbackAlreadyResponded),
                      ),
                      AxiButton.secondary(
                        busy: _pendingAction != null,
                        onPressed: canAct ? _hide : null,
                        child: Text(l10n.profileFeedbackHide),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: IntrinsicWidth(
                          child: AxiCheckboxFormField(
                            initialValue: _dontAskAgain,
                            enabled: canAct,
                            inputLabel: Text(l10n.profileFeedbackDontAskAgain),
                            onChanged: (value) {
                              setState(() {
                                _dontAskAgain = value;
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackAboutAction extends StatefulWidget {
  const _FeedbackAboutAction({
    required this.recipientAddress,
    required this.accountJid,
  });

  final String recipientAddress;
  final String accountJid;

  @override
  State<_FeedbackAboutAction> createState() => _FeedbackAboutActionState();
}

class _FeedbackAboutActionState extends State<_FeedbackAboutAction> {
  bool _expanded = false;
  final FocusNode _actionFocus = FocusNode(debugLabel: 'Open feedback');
  final FocusScopeNode _formFocus = FocusScopeNode(
    debugLabel: 'Feedback form',
    traversalEdgeBehavior: .parentScope,
  );

  ScrollNotificationObserverState? _scrollObserver;

  @override
  void dispose() {
    _stopWaitingForLayout();
    _actionFocus.dispose();
    _formFocus.dispose();
    super.dispose();
  }

  void _stopWaitingForLayout() {
    _scrollObserver?.removeListener(_revealForm);
    _scrollObserver = null;
  }

  void _revealForm(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.scrollDelta != null ||
        notification.context !=
            Scrollable.maybeOf(context)?.notificationContext) {
      return;
    }
    _stopWaitingForLayout();
    final form = _formFocus.context;
    if (form == null || !_expanded) return;
    unawaited(
      Scrollable.ensureVisible(
        form,
        duration: context.reduceOrnamentalMotion
            ? Duration.zero
            : context.motion.composerBannerTransitionDuration,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  void _toggleFeedback() {
    if (_expanded) {
      _stopWaitingForLayout();
    } else {
      _scrollObserver = ScrollNotificationObserver.maybeOf(context);
      _scrollObserver?.addListener(_revealForm);
    }
    setState(() {
      _expanded = !_expanded;
    });
  }

  void _handleSent() {
    if (_formFocus.hasFocus) {
      if (FocusManager.instance.highlightMode ==
          FocusHighlightMode.traditional) {
        _actionFocus.requestFocus();
      } else {
        _formFocus.unfocus();
      }
    }
    setState(() {
      _expanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        _SettingsActionButton(
          iconData: LucideIcons.messageCircle,
          label: context.l10n.profileFeedbackAction,
          onPressed: _toggleFeedback,
          focusNode: _actionFocus,
        ),
        FocusScope(
          node: _formFocus,
          child: _FeedbackFormCard(
            visible: _expanded,
            recipientAddress: widget.recipientAddress,
            accountJid: widget.accountJid,
            promptActionsVisible: false,
            onSent: _handleSent,
          ),
        ),
      ],
    );
  }
}

enum _DonationAction { donated, hide }

class _DonationDialog extends StatefulWidget {
  const _DonationDialog();

  @override
  State<_DonationDialog> createState() => _DonationDialogState();
}

class _DonationDialogState extends State<_DonationDialog> {
  Future<void>? _opening;

  Future<void> _donate() async {
    if (_opening != null) return;
    final opening = openAxiLink(
      context,
      link: donateUrl,
      confirmBeforeOpen: false,
    );
    setState(() {
      _opening = opening;
    });
    try {
      await opening;
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) => AxiDialog(
    title: Text(context.l10n.settingsSupportAxichat),
    child: Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        AxiSelectionArea(
          child: Text(
            context.l10n.settingsDonationDescription,
            style: context.textTheme.supporting,
          ),
        ),
        SizedBox(height: context.spacing.m),
        AxiFormActions(
          primaryAction: AxiButton.primary(
            widthBehavior: context.isMobilePlatform
                ? AxiButtonWidth.expand
                : AxiButtonWidth.fit,
            trailing: Icon(
              LucideIcons.externalLink,
              size: context.sizing.menuItemIconSize,
            ),
            busy: _opening != null,
            onPressed: _opening == null ? _donate : null,
            child: Text(context.l10n.settingsDonateLabel),
          ),
          children: [
            AxiButton.outline(
              widthBehavior: context.isMobilePlatform
                  ? AxiButtonWidth.expand
                  : AxiButtonWidth.fit,
              onPressed: () =>
                  Navigator.of(context).pop(_DonationAction.donated),
              child: Text(context.l10n.settingsDonationDonated),
            ),
            AxiButton.secondary(
              widthBehavior: context.isMobilePlatform
                  ? AxiButtonWidth.expand
                  : AxiButtonWidth.fit,
              onPressed: () => Navigator.of(context).pop(_DonationAction.hide),
              child: Text(context.l10n.commonHide),
            ),
          ],
        ),
      ],
    ),
  );
}

class _DonationHeartIcon extends StatelessWidget {
  const _DonationHeartIcon();

  @override
  Widget build(BuildContext context) => Icon(
    LucideIcons.heart,
    color: context.colorScheme.red,
    size: context.sizing.menuItemIconSize,
  );
}

class _DonationHeart extends StatefulWidget {
  const _DonationHeart({super.key});

  @override
  State<_DonationHeart> createState() => _DonationHeartState();
}

class _DonationHeartState extends State<_DonationHeart>
    with SingleTickerProviderStateMixin, AxiVisibilityState<_DonationHeart> {
  late final _controller = AnimationController(vsync: this);
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = context.motion.statusPulseDuration;
    if (context.reduceOrnamentalMotion) _controller.reset();
  }

  @override
  void onAxiVisibilityChanged(bool visible) {
    if (!visible) _controller.reset();
  }

  void _playOnce() {
    if (_played || !isAxiVisible) return;
    _played = true;
    scheduleMicrotask(() {
      if (mounted && isAxiVisible && !context.reduceOrnamentalMotion) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    return _DonationHeartViewport(
      onVisible:
          context.reduceOrnamentalMotion ||
              !AxiRouteVisibility.isCurrentOf(context)
          ? null
          : _playOnce,
      child: ScaleTransition(
        scale: _controller.drive(
          TweenSequence<double>([
            TweenSequenceItem(
              tween: Tween(
                begin: 1.0,
                end: 1 / motion.iconButtonBounceScale,
              ).chain(CurveTween(curve: Curves.easeOut)),
              weight: 1,
            ),
            TweenSequenceItem(
              tween: Tween(
                begin: 1 / motion.iconButtonBounceScale,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.easeInOut)),
              weight: 1,
            ),
            TweenSequenceItem(
              tween: Tween(
                begin: 1.0,
                end: 1 / motion.tapBounceScale,
              ).chain(CurveTween(curve: Curves.easeOut)),
              weight: 1,
            ),
            TweenSequenceItem(
              tween: Tween(
                begin: 1 / motion.tapBounceScale,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.easeInOut)),
              weight: 1,
            ),
          ]),
        ),
        child: const _DonationHeartIcon(),
      ),
    );
  }
}

class _DonationHeartViewport extends SingleChildRenderObjectWidget {
  const _DonationHeartViewport({required this.onVisible, required super.child});

  final VoidCallback? onVisible;

  @override
  _RenderDonationHeartViewport createRenderObject(BuildContext context) =>
      _RenderDonationHeartViewport(onVisible);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDonationHeartViewport renderObject,
  ) {
    renderObject.onVisible = onVisible;
  }
}

class _RenderDonationHeartViewport extends RenderProxyBox {
  _RenderDonationHeartViewport(this._onVisible);

  VoidCallback? _onVisible;

  set onVisible(VoidCallback? callback) {
    if (_onVisible == callback) return;
    _onVisible = callback;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final onVisible = _onVisible;
    if (onVisible == null) return;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport == null ||
        MatrixUtils.transformRect(
          getTransformTo(viewport),
          paintBounds,
        ).overlaps(viewport.paintBounds)) {
      onVisible();
    }
  }
}

class KeyboardShortcutSettings extends StatelessWidget {
  const KeyboardShortcutSettings({super.key, required this.platform});

  final TargetPlatform platform;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = DesktopShortcuts.maybeOf(context);
    return AxiDialogScaffold.scroll(
      header: AxiDialogHeader(
        title: Text(l10n.accessibilityKeyboardShortcutsTitle),
        onClose: () => Navigator.of(context).maybePop(),
      ),
      children: [
        Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: context.spacing.s,
          children: [
            if (state != null)
              MergeSemantics(
                child: AxiAdaptiveRow(
                  allowLeadingWrap: true,
                  leading: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Text(l10n.shortcutEnable, style: context.textTheme.body),
                      Text(
                        l10n.settingsSyncStatusDeviceOnly,
                        style: context.textTheme.supporting,
                      ),
                    ],
                  ),
                  trailing: AxiSwitch(
                    value: state.enabled == true,
                    onChanged: (enabled) => context
                        .read<DesktopShortcutsCubit>()
                        .setEnabled(enabled),
                  ),
                ),
              ),
            for (final group in [
              (
                l10n.appTitle,
                {
                  DesktopCommand.compose: l10n.draftCompose,
                  DesktopCommand.search: l10n.commonSearch,
                  DesktopCommand.calendar: l10n.homeRailCalendar,
                  if (DesktopCommand.actions.availableOn(platform))
                    DesktopCommand.actions: l10n.commonActions,
                  if (DesktopCommand.settings.availableOn(platform))
                    DesktopCommand.settings: l10n.settingsButtonLabel,
                },
              ),
              (
                l10n.homeRailCalendar,
                {
                  DesktopCommand.today: l10n.calendarToday,
                  DesktopCommand.previous: l10n.calendarPreviousDate,
                  DesktopCommand.next: l10n.calendarNextDate,
                  DesktopCommand.undo: l10n.commonUndo,
                  DesktopCommand.redo: l10n.commonRedo,
                  DesktopCommand.zoomIn: l10n.attachmentZoomIn,
                  DesktopCommand.zoomOut: l10n.attachmentZoomOut,
                  DesktopCommand.resetZoom: l10n.shortcutZoomReset,
                },
              ),
              (
                l10n.attachmentGalleryImagesLabel,
                {
                  DesktopCommand.imageZoomIn: l10n.attachmentZoomIn,
                  DesktopCommand.imageZoomOut: l10n.attachmentZoomOut,
                  DesktopCommand.fitImage: l10n.attachmentFitImage,
                },
              ),
            ]) ...[
              Divider(
                height: context.spacing.s,
                thickness: context.borderSide.width,
                color: context.borderSide.color,
              ),
              Semantics(
                header: true,
                child: Text(group.$1, style: context.textTheme.sectionTitle),
              ),
              for (final entry in group.$2.entries)
                _ShortcutBindingRow(
                  command: entry.key,
                  label: entry.value,
                  platform: platform,
                  state: state,
                ),
            ],
            if (state != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AxiButton.ghost(
                  onPressed: state.overrides.isEmpty
                      ? null
                      : () => context
                            .read<DesktopShortcutsCubit>()
                            .restoreDefaults(),
                  child: Text(l10n.shortcutRestore),
                ),
              ),
            Divider(
              height: context.spacing.s,
              thickness: context.borderSide.width,
              color: context.borderSide.color,
            ),
            Text(
              l10n.shortcutNavigation,
              style: context.textTheme.sectionTitle,
            ),
            _KeyboardShortcutRow(
              label: l10n.commonMoreOptions,
              shortcuts: const [
                SingleActivator(LogicalKeyboardKey.contextMenu),
                SingleActivator(LogicalKeyboardKey.f10, shift: true),
              ],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutNextControl,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.tab)],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutPreviousControl,
              shortcuts: const [
                SingleActivator(LogicalKeyboardKey.tab, shift: true),
              ],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutNextRegion,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.f6)],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutPreviousRegion,
              shortcuts: const [
                SingleActivator(LogicalKeyboardKey.f6, shift: true),
              ],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutMoveWithinList,
              shortcuts: const [
                SingleActivator(LogicalKeyboardKey.arrowUp),
                SingleActivator(LogicalKeyboardKey.arrowDown),
                SingleActivator(LogicalKeyboardKey.arrowLeft),
                SingleActivator(LogicalKeyboardKey.arrowRight),
              ],
            ),
            _KeyboardShortcutRow(
              label: l10n.accessibilityShortcutFirstItem,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.home)],
            ),
            _KeyboardShortcutRow(
              label: l10n.accessibilityShortcutLastItem,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.end)],
            ),
            _KeyboardShortcutRow(
              label: l10n.accessibilityShortcutActivateItem,
              shortcuts: const [
                SingleActivator(LogicalKeyboardKey.enter),
                SingleActivator(LogicalKeyboardKey.space),
              ],
            ),
            _KeyboardShortcutRow(
              label: l10n.chatHistoryEnterMessage,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.enter)],
            ),
            _KeyboardShortcutRow(
              label: l10n.chatHistoryReturnToMessage,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.escape)],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutCloseSurface,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.escape)],
            ),
            _KeyboardShortcutRow(
              label: l10n.keyboardShortcutAddRecipient,
              shortcuts: const [SingleActivator(LogicalKeyboardKey.enter)],
            ),
          ],
        ),
      ],
    );
  }
}

class _ShortcutBindingRow extends StatelessWidget {
  const _ShortcutBindingRow({
    required this.command,
    required this.label,
    required this.platform,
    required this.state,
  });

  final DesktopCommand command;
  final String label;
  final TargetPlatform platform;
  final DesktopShortcutsState? state;

  @override
  Widget build(BuildContext context) {
    final keys = state?.keys(command) ?? command.defaults;
    final shortcut = keys.firstOrNull?.activator(platform);
    final display = shortcut == null
        ? context.l10n.shortcutUnassigned
        : shortcutLabel(context, shortcut);
    return AxiAdaptiveRow(
      leading: Text(label, style: context.textTheme.body),
      trailing: AxiButton.outline(
        key: ValueKey(command),
        semanticLabel: context.l10n.commonShortcutTooltip(label, display),
        onPressed: state == null
            ? null
            : () async {
                final locate = context.read;
                await showFadeScaleDialog<void>(
                  context: context,
                  builder: (_) => BlocProvider.value(
                    value: locate<DesktopShortcutsCubit>(),
                    child: _ShortcutRecorder(
                      command: command,
                      label: label,
                      platform: platform,
                    ),
                  ),
                );
              },
        child: Text(display),
      ),
    );
  }
}

class _ShortcutRecorder extends StatefulWidget {
  const _ShortcutRecorder({
    required this.command,
    required this.label,
    required this.platform,
  });
  final DesktopCommand command;
  final String label;
  final TargetPlatform platform;

  @override
  State<_ShortcutRecorder> createState() => _ShortcutRecorderState();
}

class _ShortcutRecorderState extends State<_ShortcutRecorder> {
  BindingError? _error;

  KeyEventResult _record(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    if (key.synonyms.isNotEmpty &&
        const [
          LogicalKeyboardKey.control,
          LogicalKeyboardKey.meta,
          LogicalKeyboardKey.shift,
          LogicalKeyboardKey.alt,
        ].any(key.synonyms.contains)) {
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    final apple = widget.platform == TargetPlatform.macOS;
    final result =
        keyboard.isAltPressed ||
            keyboard.isMetaPressed != apple ||
            keyboard.isControlPressed == apple
        ? BindingError.reserved
        : context.read<DesktopShortcutsCubit>().assign(
            widget.command,
            ShortcutKey(key, shift: keyboard.isShiftPressed),
          );
    if (result == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = result);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Focus(
      autofocus: true,
      onKeyEvent: _record,
      child: AxiDialog(
        constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
        title: Text(widget.label, style: context.modalHeaderTextStyle),
        actions: [
          AxiButton.outline(
            onPressed: () {
              context.read<DesktopShortcutsCubit>().assign(
                widget.command,
                null,
              );
              Navigator.of(context).pop();
            },
            child: Text(l10n.commonClear),
          ),
          AxiButton.secondary(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
        ],
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          spacing: context.spacing.s,
          children: [
            Text(l10n.shortcutRecord),
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error == BindingError.duplicate
                      ? l10n.shortcutDuplicate
                      : l10n.shortcutReserved,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.destructive,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KeyboardShortcutRow extends StatelessWidget {
  const _KeyboardShortcutRow({required this.label, required this.shortcuts});

  final String label;
  final List<MenuSerializableShortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        spacing: context.spacing.m,
        overflowSpacing: context.spacing.s,
        children: [
          Text(label, style: context.textTheme.small),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              for (final shortcut in shortcuts)
                ShortcutHint(shortcut: shortcut),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsActionButton extends StatelessWidget {
  const _SettingsActionButton({
    required this.label,
    required this.onPressed,
    this.leading,
    this.iconData,
    this.destructive = false,
    this.loading = false,
    this.busy = false,
    this.trailing,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? leading;
  final IconData? iconData;
  final bool destructive;
  final bool loading;
  final bool busy;
  final Widget? trailing;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final resolvedLeading =
        leading ??
        (iconData == null
            ? null
            : Icon(iconData, size: sizing.menuItemIconSize));
    final button = destructive
        ? AxiListButton.destructiveGhost(
            leading: resolvedLeading,
            trailing: trailing,
            onPressed: onPressed,
            focusNode: focusNode,
            loading: loading,
            busy: busy,
            child: Text(label),
          )
        : AxiListButton(
            leading: resolvedLeading,
            trailing: trailing,
            onPressed: onPressed,
            focusNode: focusNode,
            loading: loading,
            busy: busy,
            child: Text(label),
          );
    return button;
  }
}

class _SettingsLinkButton extends StatelessWidget {
  const _SettingsLinkButton({
    required this.label,
    required this.link,
    this.iconData,
    this.leading,
    this.trailing,
  });

  final String label;
  final String link;
  final IconData? iconData;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Link(
      uri: Uri.parse(link),
      builder: (_, followLink) => _SettingsActionButton(
        label: label,
        leading: leading,
        iconData: iconData,
        onPressed: followLink,
        trailing: trailing,
      ),
    );
  }
}

class _GithubStarCount extends StatelessWidget {
  const _GithubStarCount({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final formattedCount = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(count);
    return Row(
      mainAxisSize: .min,
      children: [
        Icon(
          LucideIcons.star,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.mutedForeground,
        ),
        SizedBox(width: context.spacing.xs),
        Text(formattedCount, style: context.textTheme.muted),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.label,
    required this.children,
    this.focusNode,
    this.showDivider = true,
  });

  final FocusNode? focusNode;
  final String label;
  final bool showDivider;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final heading =
        EnvScope.maybeOf(context)?.isDesktopPlatform == true &&
            !AxiSettingsLayout.isSinglePage(context)
        ? textTheme.sectionLabelM.copyWith(height: textTheme.metadata.height)
        : textTheme.sectionLabelM;
    final header = ShadFocusable(
      focusNode: focusNode,
      skipTraversal: true,
      builder: (context, focused, child) => Semantics(
        header: true,
        label: label,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: focused
                ? Border.fromBorderSide(
                    context.borderSide.copyWith(
                      color: context.colorScheme.ring,
                    ),
                  )
                : null,
          ),
          child: child,
        ),
      ),
      child: Padding(
        padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
        child: AxiSelectionArea(
          child: Text(label.toUpperCase(), style: heading),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: .start,
      children: [
        if (showDivider) ...[
          SizedBox(height: spacing.m),
          ShadSeparator.horizontal(
            color: context.borderSide.color,
            thickness: context.borderSide.width,
            margin: EdgeInsets.zero,
          ),
        ],
        header,
        SizedBox(
          width: context.sizing.desktopListMaxWidth,
          child: Column(crossAxisAlignment: .stretch, children: children),
        ),
      ],
    );
  }
}

class _MessageTextSizeOptionLabel extends StatelessWidget {
  const _MessageTextSizeOptionLabel({required this.value});

  final MessageTextSize value;

  @override
  Widget build(BuildContext context) {
    return Text(
      value.label(context.l10n),
      style: context.textTheme.small.copyWith(
        fontSize: value.fontSize,
        height: 1.0,
      ),
    );
  }
}

extension ThemeModeLocalization on ThemeMode {
  String label(AppLocalizations l10n) {
    switch (this) {
      case ThemeMode.system:
        return l10n.settingsThemeModeSystem;
      case ThemeMode.light:
        return l10n.settingsThemeModeLight;
      case ThemeMode.dark:
        return l10n.settingsThemeModeDark;
    }
  }
}

extension MessageTextSizeLocalization on MessageTextSize {
  String label(AppLocalizations l10n) =>
      l10n.settingsMessageTextSizeOption(pixels);
}

extension ProfileExportKindLabels on ProfileExportKind {
  String label(AppLocalizations l10n) => switch (this) {
    ProfileExportKind.xmppMessages => l10n.profileExportXmppMessagesLabel,
    ProfileExportKind.xmppContacts => l10n.profileExportXmppContactsLabel,
    ProfileExportKind.emailMessages => l10n.profileExportEmailMessagesLabel,
    ProfileExportKind.emailContacts => l10n.profileExportEmailContactsLabel,
  };
}

class ThemeAndColorSettings extends StatelessWidget {
  const ThemeAndColorSettings({super.key, required this.state});

  final SettingsState state;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;

    return Column(
      crossAxisAlignment: .stretch,
      mainAxisSize: .min,
      children: [
        _SettingsControlRow(
          title: context.l10n.settingsThemeMode,
          state: state,
          settingId: GlobalSettingId.themeMode,
          chats: const [],
          trailing: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
            child: AxiDropdown<ThemeMode>(
              value: state.themeMode,
              maxWidth: sizing.menuMaxWidth,
              busy: state.isGlobalSettingLoading(GlobalSettingId.themeMode),
              onChanged: (themeMode) =>
                  context.read<SettingsCubit>().updateThemeMode(themeMode),
              options: ThemeMode.values
                  .map(
                    (themeMode) => AxiDropdownOption<ThemeMode>(
                      value: themeMode,
                      label: themeMode.label(context.l10n),
                      child: Text(
                        themeMode.label(context.l10n),
                        style: context.textTheme.small,
                      ),
                    ),
                  )
                  .toList(),
              selectedBuilder: (BuildContext context, mode) => Text(
                mode.label(context.l10n),
                style: context.textTheme.small,
              ),
            ),
          ),
        ),
        _SettingsControlRow(
          title: context.l10n.settingsColorScheme,
          state: state,
          settingId: GlobalSettingId.colorScheme,
          chats: const [],
          trailing: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
            child: AxiDropdown<ShadColor>(
              value: state.shadColor,
              maxWidth: sizing.menuMaxWidth,
              busy: state.isGlobalSettingLoading(GlobalSettingId.colorScheme),
              onChanged: (colorScheme) =>
                  context.read<SettingsCubit>().updateColorScheme(colorScheme),
              options: ShadColor.values
                  .map(
                    (colorScheme) => AxiDropdownOption<ShadColor>(
                      value: colorScheme,
                      label: context.l10n.settingsPaletteName(colorScheme.name),
                      child: Text(
                        context.l10n.settingsPaletteName(colorScheme.name),
                        style: context.textTheme.small,
                      ),
                    ),
                  )
                  .toList(),
              selectedBuilder: (BuildContext context, ShadColor value) => Text(
                context.l10n.settingsPaletteName(value.name),
                style: context.textTheme.small,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class OfflineAccessSetting extends StatelessWidget {
  const OfflineAccessSetting({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        AuthenticationCubit,
        AuthenticationState,
        SavedLoginAvailability
      >(
        selector: (state) => state is AuthenticationComplete
            ? state.savedLoginAvailability
            : SavedLoginAvailability.incomplete,
        builder: (_, availability) => BlocBuilder<SettingsCubit, SettingsState>(
          builder: (context, state) {
            final choice = state.allowOfflineAccess;
            if (choice == null) {
              return _SettingsControlRow(
                title: context.l10n.settingsAllowOfflineAccess,
                state: state,
                settingId: GlobalSettingId.allowOfflineAccess,
                chats: const [],
                trailing: AxiButton.outline(
                  onPressed:
                      state.isGlobalSettingLoading(
                        GlobalSettingId.allowOfflineAccess,
                      )
                      ? null
                      : () => context
                            .read<SettingsCubit>()
                            .refreshOfflineAccess(),
                  child: Text(context.l10n.commonRefresh),
                ),
              );
            }
            return _SettingsSwitchRow(
              title: context.l10n.settingsAllowOfflineAccess,
              subtitle:
                  availability.description(context.l10n) ??
                  context.l10n.settingsAllowOfflineAccessDescription,
              state: state,
              settingId: GlobalSettingId.allowOfflineAccess,
              value: choice,
              enabled: enabled && (choice || availability.allowsOfflineAccess),
              chats: const [],
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setAllowOfflineAccess(enabled),
            );
          },
        ),
      );
}
