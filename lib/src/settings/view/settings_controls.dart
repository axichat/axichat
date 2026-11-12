// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/settings/view/design_preview_controls.dart';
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
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/email/bloc/email_contact_import_cubit.dart';
import 'package:axichat/src/email/bloc/email_encryption_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/email/view/email_contact_import_tile.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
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
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/link.dart';
import 'package:delta_ffi/delta_safe.dart';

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
      emailPreferences,
      about,
    ]) {
      node.dispose();
    }
  }
}

@visibleForTesting
const int profileExportPickerBytesMaxSize = defaultExportPickerBytesMaxSize;

class ProfileExportSaveFileTooLargeException implements Exception {
  const ProfileExportSaveFileTooLargeException({
    required this.byteCount,
    required this.maxBytes,
  });

  final int byteCount;
  final int maxBytes;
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

@visibleForTesting
bool profileExportSaveShouldWriteBytes(TargetPlatform platform) {
  return exportSaveShouldWriteBytes(platform);
}

@visibleForTesting
Future<String?> saveProfileExportFileWithPicker({
  required File file,
  required String filename,
  required TargetPlatform platform,
  FilePicker? filePicker,
}) async {
  try {
    return await saveExportFileWithPicker(
      file: file,
      filename: filename,
      platform: platform,
      filePicker: filePicker,
      maxBytesForBytesSave: profileExportPickerBytesMaxSize,
    );
  } on ExportSaveFileTooLargeException catch (error) {
    throw ProfileExportSaveFileTooLargeException(
      byteCount: error.byteCount,
      maxBytes: error.maxBytes,
    );
  }
}

class SettingsControls extends StatefulWidget {
  const SettingsControls({
    super.key,
    this.showDivider = false,
    this.fullWidthDividers = false,
    this.anchors,
    required this.locate,
    required this.onAccountRecovery,
    required this.onExternalEmailAccounts,
    required this.onLinkedXmppAccounts,
    required this.onAttachments,
    this.onAvatar,
    this.onBlocklist,
    this.onArchives,
    required this.onChangePassword,
    required this.onDeleteAccount,
    required this.applicationVersion,
    this.githubStarCount,
  });

  final bool showDivider;
  final bool fullWidthDividers;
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

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SettingsCubit, SettingsState>(
      listenWhen: _appIconUpdateFailed,
      listener: (context, state) {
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
        final compactTilePadding = EdgeInsets.symmetric(
          horizontal: spacing.m,
          vertical: spacing.s,
        );
        final switchPadding = EdgeInsets.symmetric(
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
        final emailEnabled = context
            .watch<SettingsCubit>()
            .state
            .endpointConfig
            .smtpEnabled;
        final hasActiveEmailSession = context.select<ConnectivityCubit, bool>(
          (cubit) => cubit.state.hasActiveEmailSession,
        );
        final xmppEnabled = state.endpointConfig.xmppEnabled;
        final profileJid = context.select<ProfileCubit, String>(
          (cubit) => cubit.state.jid,
        );
        final hostedPrincipal =
            state.endpointConfig.isAxiImDomain && isAxiJid(profileJid);
        final double dividerIndent = widget.fullWidthDividers
            ? 0.0
            : sectionHeaderPadding.horizontal;
        final canRequestNotifications = context
            .watch<Capability>()
            .canRequestNotificationPermission;
        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (emailEnabled)
              _FeedbackFormCard(
                visible: kDebugMode || state.feedbackPromptVisible,
                recipientAddress: feedbackEmail,
                accountJid: profileJid,
                promptActionsVisible: true,
              ),
            _DonationRequestBanner(settingsState: state),
            _SettingsSectionHeader(
              focusNode: widget.anchors?.important,
              label: context.l10n.settingsSectionImportant,
              showDivider: widget.showDivider,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            if (canRequestNotifications &&
                context.watch<Capability>().canForegroundService)
              const NotificationRequest(),
            _SettingsSwitchRow(
              title: context.l10n.settingsUnknownSendersChats,
              subtitle: context.l10n.settingsUnknownSendersChatsDescription,
              state: state,
              settingId: GlobalSettingId.unknownSenderPolicy,
              value: state.unknownSenderPolicy == UnknownSenderPolicy.chats,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setUnknownSenderPolicy(
                    enabled
                        ? UnknownSenderPolicy.chats
                        : UnknownSenderPolicy.requests,
                  ),
            ),
            if (!context.designMode.isRefined) ...[
              _SettingsActionButton(
                iconData: LucideIcons.link,
                label: context.l10n.profileConnectChatAccounts,
                onPressed: xmppEnabled ? widget.onLinkedXmppAccounts : null,
              ),
              _SettingsActionButton(
                iconData: LucideIcons.mailPlus,
                label: context.l10n.profileConnectEmailAccounts,
                onPressed: emailEnabled ? widget.onExternalEmailAccounts : null,
              ),
            ],
            _SettingsSectionHeader(
              focusNode: widget.anchors?.account,
              label: context.l10n.settingsSectionAccount,
              showDivider: true,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            const _CurrentPlanSettingsRow(),
            _SettingsActionButton(
              iconData: LucideIcons.link,
              label: context.l10n.profileConnectChatAccounts,
              onPressed: xmppEnabled ? widget.onLinkedXmppAccounts : null,
            ),
            _SettingsActionButton(
              iconData: LucideIcons.mailPlus,
              label: context.l10n.profileConnectEmailAccounts,
              onPressed: emailEnabled ? widget.onExternalEmailAccounts : null,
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
                padding: compactTilePadding,
                child: Text(
                  context.l10n.authSelfHostedAccountDeletionNotice,
                  style: context.textTheme.supporting,
                ),
              ),
            _SettingsSectionHeader(
              focusNode: widget.anchors?.data,
              label: context.l10n.settingsSectionData,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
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
                  () => const ArchivesRoute().push(context),
            ),
            BlocBuilder<ConnectivityCubit, ConnectivityState>(
              builder: (context, connectivityState) {
                final importBusy = connectivityState
                    .emailState
                    .historyImportPromptStatus
                    .isImporting;
                return _SettingsActionButton(
                  iconData: LucideIcons.inbox,
                  label: context.l10n.emailHistoryImportTitle,
                  loading: importBusy,
                  onPressed: emailEnabled && !importBusy
                      ? () async => await _handleEmailHistoryImport(context)
                      : null,
                );
              },
            ),
            _SettingsActionButton(
              iconData: LucideIcons.userRoundPlus,
              label: context.l10n.emailContactsImportTitle,
              onPressed: emailEnabled
                  ? () async => await _showEmailContactImportDialog(context)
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
            _SettingsSectionHeader(
              focusNode: widget.anchors?.appearance,
              label: context.l10n.settingsSectionAppearance,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            Padding(
              padding: EdgeInsets.all(spacing.m),
              child: const DesignPreviewControls(),
            ),
            _SettingsControlRow(
              title: context.l10n.settingsLanguage,
              state: state,
              settingId: GlobalSettingId.language,
              chats: chatItems,
              minTileHeight: sizing.listButtonHeight,
              contentPadding: compactTilePadding,
              trailing: LanguageSelector(
                busy: state.isGlobalSettingLoading(GlobalSettingId.language),
              ),
            ),
            _SettingsControlRow(
              title: context.l10n.settingsThemeMode,
              state: state,
              settingId: GlobalSettingId.themeMode,
              chats: chatItems,
              minTileHeight: sizing.listButtonHeight,
              contentPadding: compactTilePadding,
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
              chats: chatItems,
              minTileHeight: sizing.listButtonHeight,
              contentPadding: compactTilePadding,
              trailing: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                child: AxiDropdown<ShadColor>(
                  value: state.shadColor,
                  maxWidth: sizing.menuMaxWidth,
                  busy: state.isGlobalSettingLoading(
                    GlobalSettingId.colorScheme,
                  ),
                  onChanged: (colorScheme) => context
                      .read<SettingsCubit>()
                      .updateColorScheme(colorScheme),
                  options: ShadColor.values
                      .map(
                        (colorScheme) => AxiDropdownOption<ShadColor>(
                          value: colorScheme,
                          label: colorScheme.name,
                          child: Text(
                            colorScheme.name,
                            style: context.textTheme.small,
                          ),
                        ),
                      )
                      .toList(),
                  selectedBuilder: (BuildContext context, ShadColor value) =>
                      Text(value.name, style: context.textTheme.small),
                ),
              ),
            ),
            _SettingsControlRow(
              title: context.l10n.settingsMessageTextSize,
              state: state,
              settingId: GlobalSettingId.messageTextSize,
              chats: chatItems,
              minTileHeight: sizing.listButtonHeight,
              contentPadding: compactTilePadding,
              trailing: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                child: AxiDropdown<MessageTextSize>(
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
                        (messageTextSize) => AxiDropdownOption<MessageTextSize>(
                          value: messageTextSize,
                          label: messageTextSize.label(context.l10n),
                          child: _MessageTextSizeOptionLabel(
                            value: messageTextSize,
                          ),
                        ),
                      )
                      .toList(),
                  selectedBuilder:
                      (BuildContext context, MessageTextSize value) =>
                          _MessageTextSizeOptionLabel(value: value),
                ),
              ),
            ),
            _SettingsControlRow(
              title: context.l10n.settingsMessageAlignment,
              state: state,
              settingId: GlobalSettingId.messageAlignment,
              chats: chatItems,
              minTileHeight: sizing.listButtonHeight,
              contentPadding: compactTilePadding,
              trailing: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                child: AxiDropdown<MessageAlignment>(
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
              contentPadding: switchPadding,
              onChanged: (lowMotion) =>
                  context.read<SettingsCubit>().setLowMotion(lowMotion),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsColorfulAvatars,
              subtitle: context.l10n.settingsColorfulAvatarsDescription,
              state: state,
              settingId: GlobalSettingId.colorfulAvatars,
              value: state.colorfulAvatars,
              chats: chatItems,
              contentPadding: switchPadding,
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
                minTileHeight: sizing.listButtonHeight,
                contentPadding: compactTilePadding,
                trailing: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                  child: AxiDropdown<AppIconStyle>(
                    value: state.appIconStyle,
                    maxWidth: sizing.menuMaxWidth,
                    busy: state.isGlobalSettingLoading(GlobalSettingId.appIcon),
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
            _SettingsSectionHeader(
              focusNode: widget.anchors?.notifications,
              label: context.l10n.settingsSectionNotifications,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            if (canRequestNotifications) const NotificationRequest(),
            _SettingsShortcutSwitchRow(
              title: context.l10n.settingsMuteAllNotifications,
              subtitle: context.l10n.settingsMuteAllNotificationsDescription,
              value: state.allNotificationsMuted,
              statusKind: _SettingsStatusKind.deviceOnly,
              contentPadding: switchPadding,
              onChanged: (muted) =>
                  context.read<SettingsCubit>().setAllNotificationsMuted(muted),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsMuteChatNotifications,
              subtitle: context.l10n.settingsMuteChatNotificationsDescription,
              state: state,
              settingId: GlobalSettingId.chatNotificationsMuted,
              value: state.chatNotificationsMuted,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (muted) => context
                  .read<SettingsCubit>()
                  .setChatNotificationsMuted(muted),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsMuteEmailNotifications,
              subtitle: context.l10n.settingsMuteEmailNotificationsDescription,
              state: state,
              settingId: GlobalSettingId.emailNotificationsMuted,
              value: state.emailNotificationsMuted,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (muted) => context
                  .read<SettingsCubit>()
                  .setEmailNotificationsMuted(muted),
            ),
            if (defaultTargetPlatform.supportsNotificationPreviewControls)
              _SettingsSwitchRow(
                title: context.l10n.settingsNotificationPreviews,
                subtitle: context.l10n.settingsNotificationPreviewsDescription,
                state: state,
                settingId: GlobalSettingId.notificationPreviews,
                value: state.notificationPreviewsEnabled,
                chats: chatItems,
                contentPadding: switchPadding,
                onChanged: (enabled) => context
                    .read<SettingsCubit>()
                    .setNotificationPreviews(enabled),
              ),
            _SettingsSectionHeader(
              focusNode: widget.anchors?.security,
              label: context.l10n.settingsSectionSecurity,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            _SettingsActionButton(
              iconData: LucideIcons.userX,
              label: context.l10n.profileBlocklistTitle,
              onPressed:
                  widget.onBlocklist ??
                  () => context.push(const BlocklistRoute().location),
            ),
            OfflineAccessSetting(contentPadding: switchPadding),
            const ProfileFingerprint(),
            _EmailEncryptionBetaRow(
              settingsState: state,
              emailEnabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
            ),
            _SettingsSectionHeader(
              focusNode: widget.anchors?.chatPreferences,
              label: context.l10n.settingsSectionChats,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsChatSendOnEnter,
              subtitle: context.l10n.settingsChatSendOnEnterDescription,
              state: state,
              settingId: GlobalSettingId.chatSendOnEnter,
              value: state.chatSendOnEnter,
              chats: chatItems,
              contentPadding: switchPadding,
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
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setChatReadReceipts(enabled),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsTypingIndicators,
              subtitle: context.l10n.settingsTypingIndicatorsDescription,
              state: state,
              settingId: GlobalSettingId.typingIndicators,
              value: state.indicateTyping,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (indicateTyping) => context
                  .read<SettingsCubit>()
                  .setIndicateTyping(indicateTyping),
            ),
            if (xmppEnabled) ...[
              Padding(
                padding: compactTilePadding,
                child: AxiSelectionArea(
                  child: Text(
                    context.l10n.settingsAttachmentDownloadDefaultsDescription,
                    style: context.textTheme.supporting,
                  ),
                ),
              ),
              _SettingsSwitchRow(
                title: context.l10n.settingsAutoDownloadImages,
                state: state,
                settingId: GlobalSettingId.attachmentAutoDownloadImages,
                value: state.autoDownloadImages,
                chats: chatItems,
                contentPadding: switchPadding,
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
                contentPadding: switchPadding,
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
                contentPadding: switchPadding,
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
                contentPadding: switchPadding,
                onChanged: (enabled) => context
                    .read<SettingsCubit>()
                    .setAttachmentAutoDownloadSettings(
                      imagesEnabled: state.autoDownloadImages,
                      videosEnabled: state.autoDownloadVideos,
                      documentsEnabled: state.autoDownloadDocuments,
                      archivesEnabled: enabled,
                    ),
              ),
            ],
            _SettingsSectionHeader(
              focusNode: widget.anchors?.emailPreferences,
              label: context.l10n.settingsSectionEmail,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
            _EmailSenderDisplayNameRow(
              settingsState: state,
              hasActiveEmailSession: hasActiveEmailSession,
              chats: chatItems,
              contentPadding: switchPadding,
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsEmailSendConfirmation,
              subtitle: context.l10n.settingsEmailSendConfirmationDescription,
              state: state,
              settingId: GlobalSettingId.emailSendConfirmation,
              value: state.emailSendConfirmationEnabled,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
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
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setEmailSendOnEnter(enabled),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsEmailReadReceipts,
              subtitle: context.l10n.settingsEmailReadReceiptsDescription,
              state: state,
              settingId: GlobalSettingId.emailReadReceipts,
              value: state.emailReadReceipts,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setEmailReadReceipts(enabled),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsAutoLoadEmailImages,
              subtitle: context.l10n.settingsAutoLoadEmailImagesDescription,
              state: state,
              settingId: GlobalSettingId.emailImageAutoload,
              value: state.autoLoadEmailImages,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setAutoLoadEmailImages(enabled),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsEmailComposerWatermark,
              subtitle: context.l10n.settingsEmailComposerWatermarkDescription,
              state: state,
              settingId: GlobalSettingId.emailComposerWatermark,
              value: state.emailComposerWatermarkEnabled,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (enabled) => context
                  .read<SettingsCubit>()
                  .setEmailComposerWatermark(enabled),
            ),
            _SettingsSwitchRow(
              title: context.l10n.settingsShareTokenFooter,
              subtitle: context.l10n.settingsShareTokenFooterDescription,
              state: state,
              settingId: GlobalSettingId.shareSignature,
              value: state.shareTokenSignatureEnabled,
              enabled: emailEnabled,
              chats: chatItems,
              contentPadding: switchPadding,
              onChanged: (enabled) =>
                  context.read<SettingsCubit>().setShareTokenSignature(enabled),
            ),
            _SettingsSectionHeader(
              focusNode: widget.anchors?.about,
              label: context.l10n.settingsSectionAbout,
              dividerIndent: dividerIndent,
              padding: sectionHeaderPadding,
            ),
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
                  showCloseButton: true,
                  semanticsLabel:
                      context.l10n.accessibilityKeyboardShortcutsTitle,
                  builder: (context) =>
                      _KeyboardNavigationHelp(platform: env.platform),
                ),
              ),
            _SettingsLinkButton(
              label: context.l10n.settingsGithubLabel,
              link: githubUrl,
              faIconData: FontAwesomeIcons.github,
              trailing: switch (widget.githubStarCount) {
                final count? => _GithubStarCount(count: count),
                null => null,
              },
            ),
            _SettingsLinkButton(
              label: context.l10n.settingsMastodonLabel,
              link: mastodonUrl,
              faIconData: FontAwesomeIcons.mastodon,
            ),
            _SettingsLinkButton(
              label: context.l10n.settingsDonateLabel,
              link: donateUrl,
              faIconData: FontAwesomeIcons.heart,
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
            if (emailEnabled)
              _FeedbackAboutAction(
                recipientAddress: feedbackEmail,
                accountJid: profileJid,
              ),
            SizedBox(height: spacing.l),
          ],
        );
      },
    );
  }

  Future<void> _showAboutAxichatDialog(BuildContext context) {
    final String legalese = context.l10n.settingsAboutLegalese;
    final String licensesLabel = MaterialLocalizations.of(
      context,
    ).viewLicensesButtonLabel;
    final String closeLabel = MaterialLocalizations.of(
      context,
    ).closeButtonLabel;
    final String? version = widget.applicationVersion?.trim();
    return showFadeScaleDialog<void>(
      context: context,
      builder: (dialogContext) => AxiDialog(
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
          AxiButton.ghost(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(closeLabel),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
      await saveExportWithProgress(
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

  Future<void> _handleEmailHistoryImport(BuildContext context) async {
    try {
      await context.read<ConnectivityCubit>().importExistingEmailHistory(
        force: true,
      );
    } on EmailProvisioningException {
      if (!context.mounted) {
        return;
      }
      _showEmailHistoryImportFailed(context);
      return;
    } on EmailServiceException {
      if (!context.mounted) {
        return;
      }
      _showEmailHistoryImportFailed(context);
      return;
    } on DeltaSafeException {
      if (!context.mounted) {
        return;
      }
      _showEmailHistoryImportFailed(context);
      return;
    }
  }

  void _showEmailHistoryImportFailed(BuildContext context) {
    if (!context.mounted) {
      return;
    }
    ShadToaster.of(context).show(
      FeedbackToast.error(
        message: context.l10n.emailHistoryImportFailedMessage,
      ),
    );
  }

  Future<void> _handleXmppContactsExport(
    BuildContext context,
    ContactExportFormat format,
  ) async {
    final labels = ContactExportLabels(
      csvHeaderName: context.l10n.profileExportCsvHeaderName,
      csvHeaderAddress: context.l10n.profileExportCsvHeaderAddress,
      fallbackLabel: context.l10n.profileExportContactsFilenameFallback,
    );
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
    final labels = ContactExportLabels(
      csvHeaderName: context.l10n.profileExportCsvHeaderName,
      csvHeaderAddress: context.l10n.profileExportCsvHeaderAddress,
      fallbackLabel: context.l10n.profileExportContactsFilenameFallback,
    );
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

  Future<bool> _confirmMessageExport(BuildContext context) async {
    final bool? confirmed = await confirm(
      context,
      title: context.l10n.profileMessageExportWarningTitle,
      message: context.l10n.profileMessageExportWarningMessage,
      confirmLabel: context.l10n.commonExport,
      cancelLabel: context.l10n.commonCancel,
      destructiveConfirm: false,
    );
    return confirmed == true;
  }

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

  Future<void> _showEmailContactImportDialog(BuildContext context) async {
    final locate = context.read;
    locate<EmailContactImportCubit>().reset();
    await showFadeScaleDialog<void>(
      context: context,
      builder: (dialogContext) => BlocProvider.value(
        value: locate<EmailContactImportCubit>(),
        child: const EmailContactImportDialog(),
      ),
    );
  }
}

enum _EmailEncryptionActivationAction { importKey, createKey }

class _EmailSenderDisplayNameRow extends StatelessWidget {
  const _EmailSenderDisplayNameRow({
    required this.settingsState,
    required this.hasActiveEmailSession,
    required this.chats,
    required this.contentPadding,
  });

  final SettingsState settingsState;
  final bool hasActiveEmailSession;
  final List<Chat> chats;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
        null => l10n.settingsEmailSenderDisplayNameDescription,
      },
      state: settingsState,
      settingId: GlobalSettingId.emailSenderDisplayName,
      chats: chats,
      contentPadding: contentPadding,
      trailing: AxiButton.outline(
        size: AxiButtonSize.sm,
        onPressed: hasActiveEmailSession ? () => _handlePressed(context) : null,
        child: Text(l10n.settingsEmailSenderDisplayNameEdit),
      ),
    );
  }

  Future<void> _handlePressed(BuildContext context) async {
    final locate = context.read;
    await showFadeScaleDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: locate<SettingsCubit>(),
        child: _EmailSenderDisplayNameDialog(
          initialDisplayName: settingsState.emailSenderDisplayName ?? '',
        ),
      ),
    );
  }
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
  const _EmailSenderDisplayNameDialog({required this.initialDisplayName});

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
    return AxiDialog(
      canPop: _submission == null,
      title: Text(
        l10n.settingsEmailSenderDisplayNameDialogTitle,
        style: context.modalHeaderTextStyle,
      ),
      actions: [
        AxiModalDismissRegion(
          enabled: _submission == null,
          child: AxiButton.outline(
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
          loading: _submission == _EmailSenderDisplayNameSubmission.reset,
          onPressed: _submission == null ? _reset : null,
          child: Text(l10n.settingsEmailSenderDisplayNameReset),
        ),
        AxiButton.primary(
          loading: _submission == _EmailSenderDisplayNameSubmission.save,
          onPressed: _submission == null ? _save : null,
          child: Text(l10n.commonSave),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.settingsEmailSenderDisplayNameDialogDescription,
            style: context.textTheme.small,
          ),
          SizedBox(height: context.spacing.s),
          AxiTextFormField(
            controller: _controller,
            semanticsLabel: l10n.settingsEmailSenderDisplayName,
            readOnly: _submission != null,
            autofocus: false,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.done,
            maxLines: 1,
            placeholder: Text(l10n.settingsEmailSenderDisplayNamePlaceholder),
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

  Future<void> _save() async {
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
      if (!mounted) {
        return;
      }
      if (!applied) {
        setState(() {
          _failure = _EmailSenderDisplayNameFailure.application;
        });
        return;
      }
      if (route?.isCurrent == true) {
        navigator.pop();
      } else if (route?.isActive == true) {
        navigator.removeRoute(route!);
      }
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
      if (!mounted) {
        return;
      }
      if (!applied) {
        setState(() {
          _failure = _EmailSenderDisplayNameFailure.application;
        });
        return;
      }
      if (route?.isCurrent == true) {
        navigator.pop();
      } else if (route?.isActive == true) {
        navigator.removeRoute(route!);
      }
    } finally {
      if (mounted) {
        setState(() {
          _submission = null;
        });
      }
    }
  }
}

class _EmailEncryptionBetaRow extends StatefulWidget {
  const _EmailEncryptionBetaRow({
    required this.settingsState,
    required this.emailEnabled,
    required this.chats,
    this.contentPadding,
  });

  final SettingsState settingsState;
  final bool emailEnabled;
  final List<Chat> chats;
  final EdgeInsetsGeometry? contentPadding;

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
          EmailEncryptionIdle(account: final activeAccount?) => activeAccount,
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
          keepControlInline: true,
          chats: widget.chats,
          contentPadding: widget.contentPadding,
          trailing: Semantics(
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
        );
      },
    );
  }

  Future<void> _changeEncryption(
    bool enabled,
    EmailEncryptionAccountInfo account,
  ) {
    if (_preparation case final pending?) return pending;
    setState(() {
      _account = account;
    });
    if (!enabled) {
      context.read<EmailEncryptionCubit>().disable(account.normalizedAddress);
      return Future<void>.value();
    }
    final operation = _prepareEncryption(account);
    setState(() {
      _preparation = operation;
    });
    return operation;
  }

  Future<void> _prepareEncryption(EmailEncryptionAccountInfo account) async {
    try {
      await _startActivation(context, account);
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
    if (state is EmailEncryptionExportReady) {
      await _saveExport(context, state);
      return;
    }
    if (state is EmailEncryptionSelfKeyConfirmationRequired) {
      await _confirmSelfKeyIdentity(context, state);
      return;
    }
    if (state is EmailEncryptionFailure) {
      _showFailure(context, state.reason);
      await context.read<EmailEncryptionCubit>().refreshActiveAccount();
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
          : context.l10n.emailEncryptionChooseKeyAction,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: false,
    );
    if (!context.mounted || accepted != true) {
      return;
    }
    if (account.hasSelfKey) {
      await context.read<EmailEncryptionCubit>().activateExistingKey();
      return;
    }
    final action = await _chooseActivationAction(context);
    if (!context.mounted || action == null) {
      return;
    }
    switch (action) {
      case _EmailEncryptionActivationAction.importKey:
        await _pickAndImportKey(context);
      case _EmailEncryptionActivationAction.createKey:
        await context.read<EmailEncryptionCubit>().createExport();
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
          title: Text(
            dialogContext.l10n.emailEncryptionBetaChooseActionTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.outline(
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

  Future<void> _pickAndImportKey(BuildContext context) async {
    final FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowMultiple: false,
        allowedExtensions: const ['asc', 'pgp', 'gpg', 'zip'],
      );
    } on PlatformException {
      if (!context.mounted) {
        return;
      }
      _showFailure(context, EmailEncryptionFailureReason.importFailed);
      return;
    }
    if (!context.mounted || result == null || result.files.isEmpty) {
      return;
    }
    final path = result.files.single.path;
    if (path == null || path.trim().isEmpty) {
      _showFailure(context, EmailEncryptionFailureReason.importFailed);
      return;
    }
    await context.read<EmailEncryptionCubit>().importPrivateKey(File(path));
  }

  Future<void> _saveExport(
    BuildContext context,
    EmailEncryptionExportReady state,
  ) async {
    if (!context.mounted) {
      return;
    }
    final locate = context.read;
    final exportFilename = context.l10n.emailEncryptionBetaExportFilename;
    try {
      final exportBytes = await locate<EmailEncryptionCubit>()
          .exportBytesForSave(state);
      if (exportBytes == null) {
        return;
      }
      if (!mounted) {
        return;
      }
      final savePath = await FilePicker.platform.saveFile(
        fileName: exportFilename,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        bytes: Platform.isAndroid || Platform.isIOS ? exportBytes : null,
      );
      if (!mounted) {
        return;
      }
      if (savePath == null || savePath.trim().isEmpty) {
        await locate<EmailEncryptionCubit>().cancelExport();
        return;
      }
      if (Platform.isAndroid || Platform.isIOS) {
        await locate<EmailEncryptionCubit>().completePlatformSavedExport(
          savePath,
        );
        return;
      }
      await locate<EmailEncryptionCubit>().saveExport(savePath);
    } on FileSystemException {
      if (!mounted) {
        return;
      }
      await locate<EmailEncryptionCubit>().failExportSave();
    } on PlatformException {
      if (!mounted) {
        return;
      }
      await locate<EmailEncryptionCubit>().failExportSave();
    }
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
    EmailEncryptionFailureReason.importFailed =>
      context.l10n.emailEncryptionBetaImportFailed,
    EmailEncryptionFailureReason.exportFailed =>
      context.l10n.emailEncryptionBetaExportFailed,
    EmailEncryptionFailureReason.saveFailed =>
      context.l10n.emailEncryptionBetaSaveFailed,
  };
}

bool _appIconUpdateFailed(SettingsState previous, SettingsState current) {
  return previous.globalSettingStatuses[GlobalSettingId.appIcon]?.isLoading ==
          true &&
      current.globalSettingStatuses[GlobalSettingId.appIcon]?.isFailure == true;
}

enum _SettingsStatusKind { notSaved, notSynced, deviceOnly }

class _SettingsControlRow extends StatelessWidget {
  const _SettingsControlRow({
    required this.title,
    required this.state,
    required this.settingId,
    required this.trailing,
    required this.chats,
    this.titleChipLabel,
    this.titleChipTone = AxiStatusChipTone.neutral,
    this.subtitle,
    this.contentPadding,
    this.minTileHeight,
    this.keepControlInline = false,
  });

  final String title;
  final SettingsState state;
  final GlobalSettingId settingId;
  final Widget trailing;
  final List<Chat> chats;
  final String? titleChipLabel;
  final AxiStatusChipTone titleChipTone;
  final String? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  final double? minTileHeight;
  final bool keepControlInline;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final chatSettingId = _chatOverrideSettingFor(settingId);
    final overrideChats = chatSettingId == null
        ? const <Chat>[]
        : _chatOverridesFor(chatSettingId, chats);
    final statusKind = _settingsStatusKind(state, settingId);
    final text = _SettingsControlText(
      title: title,
      titleChipLabel: titleChipLabel,
      titleChipTone: titleChipTone,
      subtitle: subtitle,
      statusKind: statusKind,
      onRetry: statusKind == _SettingsStatusKind.notSaved
          ? () => context.read<SettingsCubit>().retrySettingSave(settingId)
          : null,
    );
    final control = _SettingsTrailingControl(
      loading: state.isGlobalSettingLoading(settingId),
      child: trailing,
    );
    return AxiListTile(
      paintSurface: false,
      titleWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: keepControlInline
                ? Row(
                    children: [
                      Expanded(child: text),
                      SizedBox(width: spacing.m),
                      control,
                    ],
                  )
                : OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: spacing.m,
                    overflowSpacing: spacing.s,
                    overflowAlignment: OverflowBarAlignment.end,
                    children: [text, control],
                  ),
          ),
          if (chatSettingId != null)
            _SettingsOverrideSummary(
              chats: overrideChats,
              resetSettingId: chatSettingId,
              hasPendingSync: chats.any(
                (chat) => chat.isChatSettingNotSynced(chatSettingId),
              ),
            ),
        ],
      ),
      minTileHeight: minTileHeight ?? context.sizing.listButtonHeight,
      contentPadding: contentPadding,
    );
  }
}

class _SettingsControlText extends StatelessWidget {
  const _SettingsControlText({
    required this.title,
    required this.statusKind,
    this.titleChipLabel,
    this.titleChipTone = AxiStatusChipTone.neutral,
    this.subtitle,
    this.onRetry,
  });

  final String title;
  final String? titleChipLabel;
  final AxiStatusChipTone titleChipTone;
  final String? subtitle;
  final _SettingsStatusKind? statusKind;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final trimmedSubtitle = subtitle?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AxiSelectionArea(
          child: Wrap(
            spacing: spacing.s,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(title, style: context.textTheme.small.strong),
              if (titleChipLabel != null) ...[
                AxiStatusChip(
                  label: titleChipLabel!,
                  tone: titleChipTone,
                  maxLines: null,
                ),
              ],
            ],
          ),
        ),
        if (trimmedSubtitle != null && trimmedSubtitle.isNotEmpty) ...[
          SizedBox(height: spacing.xs),
          AxiSelectionArea(
            child: Text(trimmedSubtitle, style: context.textTheme.muted),
          ),
        ],
        if (statusKind != null) ...[
          SizedBox(height: spacing.s),
          Wrap(
            spacing: spacing.s,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SettingsStatusChip(kind: statusKind!),
              if (onRetry != null)
                AxiButton.outline(
                  onPressed: onRetry,
                  child: Text(context.l10n.commonRetry),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SettingsOverrideSummary extends StatefulWidget {
  const _SettingsOverrideSummary({
    required this.chats,
    required this.resetSettingId,
    required this.hasPendingSync,
  });

  final List<Chat> chats;
  final ChatSettingId? resetSettingId;
  final bool hasPendingSync;

  @override
  State<_SettingsOverrideSummary> createState() =>
      _SettingsOverrideSummaryState();
}

class _SettingsOverrideSummaryState extends State<_SettingsOverrideSummary> {
  bool _resetting = false;
  bool _resetFailed = false;

  @override
  Widget build(BuildContext context) {
    if (widget.chats.isEmpty &&
        !_resetting &&
        !_resetFailed &&
        !widget.hasPendingSync) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    final chatNames = widget.chats.map(_chatOverrideLabel).join(', ');
    return Padding(
      padding: EdgeInsets.only(top: spacing.s),
      child: Wrap(
        spacing: spacing.s,
        runSpacing: spacing.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (widget.chats.isNotEmpty)
            AxiSelectionArea(
              child: Text(
                context.l10n.settingsOverridesList(chatNames),
                style: context.textTheme.muted.copyWith(
                  color: context.colorScheme.mutedForeground,
                ),
              ),
            ),
          if (!_resetting && (_resetFailed || widget.hasPendingSync))
            _SettingsStatusChip(
              kind: _resetFailed
                  ? _SettingsStatusKind.notSaved
                  : _SettingsStatusKind.notSynced,
            ),
          if (widget.resetSettingId != null &&
              (widget.chats.isNotEmpty || _resetting))
            AxiButton.outline(
              size: AxiButtonSize.sm,
              loading: _resetting,
              onPressed: _resetting ? null : _resetOverrides,
              child: Text(context.l10n.settingsOverridesResetAll),
            ),
        ],
      ),
    );
  }

  Future<void> _resetOverrides() async {
    final settingId = widget.resetSettingId;
    if (settingId == null || widget.chats.isEmpty || _resetting) {
      return;
    }
    setState(() {
      _resetting = true;
      _resetFailed = false;
    });
    try {
      await context.read<ChatsCubit>().resetChatSettingOverrides(
        settingId,
        chatIds: widget.chats.map((chat) => chat.chatId),
      );
    } on XmppUnknownException catch (error) {
      if (error.wrapped is! FileSystemException) rethrow;
      if (mounted) {
        setState(() {
          _resetFailed = true;
        });
      }
    } on FileSystemException {
      if (mounted) {
        setState(() {
          _resetFailed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _resetting = false;
        });
      }
    }
  }
}

class _SettingsTrailingControl extends StatelessWidget {
  const _SettingsTrailingControl({required this.loading, required this.child});

  final bool loading;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeFocusTraversal(
      excluding: loading,
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          Offstage(offstage: loading, child: child),
          if (loading)
            SizedBox.square(
              dimension: context.sizing.iconButtonSize,
              child: Center(
                child: AxiProgressIndicator(
                  semanticsLabel: context.l10n.settingsSyncStatusSyncing,
                ),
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

class _SettingsShortcutSwitchRow extends StatelessWidget {
  const _SettingsShortcutSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.statusKind,
    this.contentPadding,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;
  final _SettingsStatusKind? statusKind;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return AxiListTile(
      paintSurface: false,
      titleWidget: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _SettingsControlText(
                title: title,
                subtitle: subtitle,
                statusKind: statusKind,
              ),
            ),
            SizedBox(width: context.spacing.m),
            AxiSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
      minTileHeight: context.sizing.listButtonHeight,
      contentPadding: contentPadding,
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
    this.enabled = true,
    this.contentPadding,
  });

  final String title;
  final SettingsState state;
  final GlobalSettingId settingId;
  final bool value;
  final ValueChanged<bool> onChanged;
  final List<Chat> chats;
  final String? subtitle;
  final bool enabled;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final loading = state.isGlobalSettingLoading(settingId);
    return _SettingsControlRow(
      title: title,
      subtitle: subtitle,
      keepControlInline: true,
      state: state,
      settingId: settingId,
      chats: chats,
      contentPadding: contentPadding,
      trailing: Semantics(
        enabled: enabled && !loading,
        child: ExcludeFocus(
          excluding: !enabled,
          child: AxiSwitch(
            value: value,
            enabled: enabled && !loading,
            onChanged: enabled && !loading ? onChanged : null,
          ),
        ),
      ),
    );
  }
}

_SettingsStatusKind? _settingsStatusKind(
  SettingsState state,
  GlobalSettingId settingId,
) {
  if (state.isGlobalSettingLoading(settingId)) {
    return null;
  }
  if (state.globalSettingStatuses[settingId] == RequestStatus.failure) {
    return _SettingsStatusKind.notSaved;
  }
  if (settingId.isDeviceOnly) {
    return _SettingsStatusKind.deviceOnly;
  }
  if (state.isGlobalSettingNotSynced(settingId)) {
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
    GlobalSettingId.emailSendConfirmation =>
      ChatSettingId.emailSendConfirmation,
    GlobalSettingId.emailComposerWatermark =>
      ChatSettingId.emailComposerWatermark,
    GlobalSettingId.shareSignature => ChatSettingId.shareSignature,
    GlobalSettingId.attachmentAutoDownloadImages ||
    GlobalSettingId.attachmentAutoDownloadVideos ||
    GlobalSettingId.attachmentAutoDownloadDocuments ||
    GlobalSettingId.attachmentAutoDownloadArchives =>
      ChatSettingId.attachmentAutoDownload,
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

String _chatOverrideLabel(Chat chat) {
  final displayName = chat.displayName.trim();
  if (displayName.isNotEmpty) {
    return displayName;
  }
  return chat.chatId;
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
      padding: EdgeInsets.fromLTRB(spacing.m, spacing.m, spacing.m, spacing.s),
      child: AxiModalSurface(
        padding: EdgeInsets.all(spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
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
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (widget.promptActionsVisible) ...[
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AxiButton.outline(
                                busy: _pendingAction != null,
                                onPressed:
                                    _pendingAction == null &&
                                        !emailState.sendStatus.isLoading
                                    ? _confirmAlreadyResponded
                                    : null,
                                child: Text(
                                  l10n.profileFeedbackAlreadyResponded,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: spacing.s),
                        ] else
                          const Spacer(),
                        AxiButton.primary(
                          leading: Icon(
                            LucideIcons.send,
                            size: context.sizing.iconButtonIconSize,
                          ),
                          loading: emailState.sendStatus.isLoading,
                          busy: _pendingAction != null,
                          onPressed:
                              _pendingAction == null &&
                                  !emailState.sendStatus.isLoading
                              ? _sendFeedback
                              : null,
                          child: Text(l10n.commonSend),
                        ),
                      ],
                    ),
                    if (widget.promptActionsVisible) ...[
                      SizedBox(height: spacing.xs),
                      Row(
                        children: [
                          AxiButton.ghost(
                            busy: _pendingAction != null,
                            onPressed:
                                _pendingAction == null &&
                                    !emailState.sendStatus.isLoading
                                ? _hide
                                : null,
                            child: Text(l10n.profileFeedbackHide),
                          ),
                          SizedBox(width: spacing.s),
                          Flexible(
                            child: IntrinsicWidth(
                              child: AxiCheckboxFormField(
                                initialValue: _dontAskAgain,
                                enabled:
                                    _pendingAction == null &&
                                    !emailState.sendStatus.isLoading,
                                inputLabel: Text(
                                  l10n.profileFeedbackDontAskAgain,
                                ),
                                onChanged: (value) {
                                  setState(() {
                                    _dontAskAgain = value;
                                  });
                                },
                              ),
                            ),
                          ),
                        ],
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
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  @override
  void dispose() {
    _actionFocus.dispose();
    _formFocus.dispose();
    super.dispose();
  }

  void _toggleFeedback() {
    setState(() {
      _expanded = !_expanded;
    });
  }

  void _handleSent() {
    if (_formFocus.hasFocus) _actionFocus.requestFocus();
    setState(() {
      _expanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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

class _DonationRequestBanner extends StatelessWidget {
  const _DonationRequestBanner({required this.settingsState});

  final SettingsState settingsState;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, profileState) {
        if (!settingsState.showsDonationPrompt(
          accountJid: profileState.jid,
          storedConversationMessageCount:
              profileState.storedConversationMessageCount,
        )) {
          return const SizedBox.shrink();
        }
        final l10n = context.l10n;
        final spacing = context.spacing;
        final sizing = context.sizing;
        final colors = context.colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            spacing.m,
            spacing.m,
            spacing.m,
            spacing.s,
          ),
          child: AxiModalSurface(
            padding: EdgeInsets.all(spacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: FaIcon(
                    FontAwesomeIcons.solidHeart,
                    color: colors.destructive,
                    size: sizing.iconButtonSize,
                  ),
                ),
                SizedBox(height: spacing.m),
                Text(
                  l10n.profileDonationPromptMessage,
                  style: context.textTheme.muted,
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: spacing.m),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: spacing.s,
                  runSpacing: spacing.s,
                  children: [
                    Link(
                      uri: Uri.parse(donateUrl),
                      builder: (_, followLink) => AxiButton.primary(
                        size: AxiButtonSize.lg,
                        onPressed: followLink,
                        child: Text(l10n.settingsDonateLabel),
                      ),
                    ),
                    AxiButton.outline(
                      size: AxiButtonSize.lg,
                      onPressed: () =>
                          context.read<SettingsCubit>().hideDonationPrompt(
                            accountJid: profileState.jid,
                            storedConversationMessageCount:
                                profileState.storedConversationMessageCount,
                          ),
                      child: Text(l10n.commonHide),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KeyboardNavigationHelp extends StatelessWidget {
  const _KeyboardNavigationHelp({required this.platform});

  final TargetPlatform platform;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.spacing.m,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.accessibilityKeyboardShortcutsTitle,
              style: context.textTheme.h3,
            ),
          ),
          _KeyboardShortcutRow(
            label: l10n.draftCompose,
            shortcuts: [composeShortcutActivator(platform)],
          ),
          _KeyboardShortcutRow(
            label: l10n.commonSearch,
            shortcuts: [searchShortcutActivator(platform)],
          ),
          _KeyboardShortcutRow(
            label: l10n.homeRailCalendar,
            shortcuts: [calendarShortcutActivator(platform)],
          ),
          _KeyboardShortcutRow(
            label: l10n.accessibilityShortcutOpenMenu,
            shortcuts: [findActionShortcut(platform)],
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
                ShortcutHint(shortcut: shortcut, dense: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _CurrentPlanSettingsRow extends StatelessWidget {
  const _CurrentPlanSettingsRow();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) => AxiListButton(
        leading: Icon(
          LucideIcons.badgeCheck,
          size: context.sizing.menuItemIconSize,
        ),
        trailing: Icon(
          LucideIcons.chevronRight,
          size: context.sizing.menuItemIconSize,
        ),
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          spacing: context.spacing.m,
          overflowSpacing: context.spacing.xs,
          overflowAlignment: OverflowBarAlignment.start,
          children: [
            Text(context.l10n.settingsCurrentPlan),
            Text(
              state.hostedAccount.statusLabel(context.l10n),
              style: context.textTheme.supporting,
            ),
          ],
        ),
        onPressed: () {
          final locate = context.read;
          unawaited(
            showFadeScaleDialog<void>(
              context: context,
              builder: (context) => BlocProvider.value(
                value: locate<ProfileCubit>(),
                child: _HostedAccessDialog(accountJid: state.jid),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HostedAccessDialog extends StatefulWidget {
  const _HostedAccessDialog({required this.accountJid});

  final String accountJid;

  @override
  State<_HostedAccessDialog> createState() => _HostedAccessDialogState();
}

class _HostedAccessDialogState extends State<_HostedAccessDialog> {
  final _password = TextEditingController();
  final _xmppPassword = TextEditingController();

  @override
  void dispose() {
    _password.clear();
    _xmppPassword.clear();
    _password.dispose();
    _xmppPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ProfileCubit, ProfileState>(
      listener: (context, state) {
        if (state.jid != widget.accountJid) {
          _password.clear();
          _xmppPassword.clear();
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) => AxiDialog(
        title: Text(context.l10n.settingsCurrentPlan),
        description:
            state.usesHostedPolicy && !Capability.canOpenExternalAccountPages
            ? Text(context.l10n.settingsSubscriptionManagement)
            : null,
        actions: [
          if (Capability.canOpenHostedAccountPages(state.jid))
            AxiLink(
              text: context.l10n.accountWebsiteBillingAction,
              link: billingUrl,
              inline: true,
              confirmBeforeOpen: false,
            ),
          if (state.usesHostedPolicy)
            AxiButton.primary(
              loading: state.hostedAccount.refreshing,
              onPressed: state.hostedAccount.refreshing
                  ? null
                  : () => context.read<ProfileCubit>().refreshHostedAccess(
                      password: _password.text.isEmpty ? null : _password.text,
                      xmppPassword: _xmppPassword.text.isEmpty
                          ? null
                          : _xmppPassword.text,
                    ),
              child: Text(context.l10n.hostedAccessRefresh),
            ),
          AxiButton.secondary(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonClose),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(state.hostedAccount.statusLabel(context.l10n)),
            if (state.hostedAccount.failure case final failure?) ...[
              SizedBox(height: context.spacing.s),
              Text(failure.resolve(context.l10n)),
            ],
            if (state.hostedAccount.entitlement?.billingSynced == false) ...[
              SizedBox(height: context.spacing.s),
              Text(context.l10n.hostedAccessSyncPending),
            ],
            if (state.hostedAccount.failure ==
                    HostedRefreshFailure.credentialsRequired ||
                state.hostedAccount.failure ==
                    HostedRefreshFailure.authentication) ...[
              SizedBox(height: context.spacing.m),
              PasswordInput(
                controller: _password,
                semanticsLabel: context.l10n.hostedAccessMailPassword,
                enabled: !state.hostedAccount.refreshing,
              ),
              SizedBox(height: context.spacing.s),
              PasswordInput(
                controller: _xmppPassword,
                semanticsLabel: context.l10n.hostedAccessXmppPassword,
                enabled: !state.hostedAccount.refreshing,
              ),
            ],
          ],
        ),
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
    final Widget? resolvedLeading =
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
    this.faIconData,
    this.trailing,
  });

  final String label;
  final String link;
  final IconData? iconData;
  final FaIconData? faIconData;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    return Link(
      uri: Uri.parse(link),
      builder: (_, followLink) => _SettingsActionButton(
        label: label,
        leading: faIconData == null
            ? null
            : FaIcon(faIconData, size: sizing.menuItemIconSize),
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
      mainAxisSize: MainAxisSize.min,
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

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({
    this.focusNode,
    required this.label,
    this.showDivider = true,
    required this.dividerIndent,
    required this.padding,
  });

  final FocusNode? focusNode;
  final String label;
  final bool showDivider;
  final double dividerIndent;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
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
        padding: padding,
        child: AxiSelectionArea(
          child: Text(
            label.toUpperCase(),
            style: context.textTheme.sectionLabelM,
          ),
        ),
      ),
    );
    if (!showDivider) {
      return header;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: spacing.m),
        ShadSeparator.horizontal(
          color: context.borderSide.color,
          thickness: context.borderSide.width,
          margin: EdgeInsetsDirectional.only(
            start: dividerIndent,
            end: dividerIndent,
          ),
        ),
        header,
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

class OfflineAccessSetting extends StatelessWidget {
  const OfflineAccessSetting({
    super.key,
    this.contentPadding,
    this.enabled = true,
  });

  final EdgeInsetsGeometry? contentPadding;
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
        builder: (context, availability) =>
            BlocBuilder<SettingsCubit, SettingsState>(
              builder: (context, state) => _SettingsSwitchRow(
                title: context.l10n.settingsAllowOfflineAccess,
                subtitle:
                    availability.description(context.l10n) ??
                    context.l10n.settingsAllowOfflineAccessDescription,
                state: state,
                settingId: GlobalSettingId.allowOfflineAccess,
                value: state.allowOfflineAccess,
                enabled:
                    enabled &&
                    (state.allowOfflineAccess ||
                        availability.allowsOfflineAccess),
                chats: const [],
                contentPadding: contentPadding,
                onChanged: (enabled) => context
                    .read<SettingsCubit>()
                    .setAllowOfflineAccess(enabled),
              ),
            ),
      );
}
