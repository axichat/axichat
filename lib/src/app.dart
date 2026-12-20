// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/accessibility/view/desktop_shortcuts.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';

import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:axichat/main.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/guest/guest_calendar_bloc.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_off_grid_drag_controller.dart';
import 'package:axichat/src/chat/view/chat.dart' show ChatBackController;
import 'package:axichat/src/chat/view/composer_handoff.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/hosted_endpoint_config.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/foreground_runtime_controller.dart';
import 'package:axichat/src/common/foreground_task_messages.dart';
import 'package:axichat/src/common/network_availability.dart';
import 'package:axichat/src/common/policy.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/startup/auth_bootstrap.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_locale_resolution.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:axichat/src/home/view/home_screen.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/settings/app_icon_service.dart';
import 'package:axichat/src/settings/app_language.dart';
import 'package:axichat/src/common/display_time_zone.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/service_advisory/bloc/service_advisory_cubit.dart';
import 'package:axichat/src/service_advisory/service_advisory_service.dart';
import 'package:axichat/src/share/bloc/share_intent_cubit.dart';
import 'package:axichat/src/share/system_share_target_service.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/app_storage.dart';
import 'package:axichat/src/storage/hive_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/state_store.dart';
import 'package:axichat/src/update/bloc/update_cubit.dart';
import 'package:axichat/src/update/update_service.dart';
import 'package:axichat/src/update/view/update_prompt.dart';
import 'package:axichat/src/xmpp/connection/foreground_socket.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp_activity/bloc/xmpp_activity_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:go_router/go_router.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/localization/app_localizations.dart';

class Axichat extends StatefulWidget {
  Axichat({
    super.key,
    required CalendarStorageManager storageManager,
    XmppService? xmppService,
    NotificationService? notificationService,
    Capability? capability,
    Policy? policy,
  }) : _xmppService = xmppService,
       _notificationService = notificationService ?? NotificationService(),
       _capability = capability ?? const Capability(),
       _policy = policy ?? const Policy(),
       _storageManager = storageManager;

  final XmppService? _xmppService;
  final NotificationService _notificationService;
  final Capability _capability;
  final Policy _policy;
  final CalendarStorageManager _storageManager;

  @override
  State<Axichat> createState() => _AxichatState();
}

class _AxichatState extends State<Axichat> {
  late final CalendarReminderController _reminderController =
      CalendarReminderController(
        notificationService: widget._notificationService,
      );
  late final XmppService _xmppService;

  @override
  void initState() {
    super.initState();
    _xmppService =
        widget._xmppService ??
        XmppService(
          buildConnection: () =>
              widget._capability.usesPlatformForegroundService && withForeground
              ? XmppConnection(socketWrapper: ForegroundSocketWrapper())
              : XmppConnection(),
          buildStateStore: (prefix, passphrase) async {
            final logger = Logger('XmppStateStore');
            final hiveDirectory = await prepareAppStorageSubdirectory(prefix);
            Hive.init(hiveDirectory.path);
            if (!Hive.isAdapterRegistered(1)) {
              Hive.registerAdapter(PresenceAdapter());
            }
            await Hive.openBoxWithRetry<dynamic>(
              XmppStateStore.boxName,
              encryptionCipher: HiveAesCipher(utf8.encode(passphrase)),
              logger: logger,
            );
            return XmppStateStore();
          },
          buildDatabase: (prefix, passphrase, principalAccountJid) async {
            await widget._storageManager.ensureAuthStorage(
              accountAddress: principalAccountJid,
              passphrase: passphrase,
              storageRootPath: (await prepareAppStorageDirectory()).path,
            );
            if (kEnableDemoChats && !Platform.isAndroid) {
              return XmppDrift.inMemory(
                principalAccountJid: principalAccountJid,
              );
            }
            return XmppDrift(
              file: await dbFileFor(prefix),
              passphrase: passphrase,
              principalAccountJid: principalAccountJid,
              legacyChatSettingsImporter: _xmppService.importLegacyChatSettings,
            );
          },
          notificationService: widget._notificationService,
          capability: widget._capability,
        );
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        ChangeNotifierProvider<CalendarStorageManager>(
          create: (_) => widget._storageManager,
        ),
        ChangeNotifierProvider<CalendarTaskOffGridDragController>(
          create: (_) => CalendarTaskOffGridDragController(),
        ),
        RepositoryProvider<XmppService>.value(value: _xmppService),
        RepositoryProvider<MessageService>(
          create: (context) => context.read<XmppService>(),
        ),
        RepositoryProvider.value(value: widget._notificationService),
        RepositoryProvider.value(value: widget._capability),
        RepositoryProvider.value(value: widget._policy),
        RepositoryProvider.value(value: _reminderController),
        RepositoryProvider<SystemShareTargetService>(
          create: (_) => SystemShareTargetService(),
        ),
        RepositoryProvider<ChatBackController>(
          create: (_) => ChatBackController(),
          dispose: (controller) => controller.dispose(),
        ),
        RepositoryProvider<ComposerHandoffQueue>(
          create: (_) => ComposerHandoffQueue(),
          dispose: (queue) => queue.dispose(),
        ),
        RepositoryProvider<CredentialStore>(
          create: (context) => CredentialStore(
            capability: context.read<Capability>(),
            policy: context.read<Policy>(),
          ),
        ),
        RepositoryProvider<LinkedXmppAccountService>(
          lazy: false,
          create: (context) {
            final xmppService = context.read<XmppService>();
            final service = LinkedXmppAccountService(
              principalService: xmppService,
              credentialStore: context.read<CredentialStore>(),
              buildConnection: () => XmppConnection(),
              buildEncryptionManagers:
                  xmppService.buildLegacyOmemoManagersForAccount,
            );
            xmppService.bindLinkedXmppConnectionProvider(service);
            return service;
          },
        ),
        RepositoryProvider<http.Client>(
          create: (_) => http.Client(),
          dispose: (client) => client.close(),
        ),
        RepositoryProvider<HostedAccountService>(
          create: (context) => HostedAccountService(
            httpClient: context.read<http.Client>(),
            credentialStore: context.read<CredentialStore>(),
            denialStorage: HydratedBloc.storage,
            environment: HostedEnvironment.current,
          ),
          dispose: (service) => unawaited(service.dispose()),
        ),
      ],
      child: BlocProvider(
        create: (context) {
          final settingsCubit = SettingsCubit(
            xmppService: _xmppService,
            capability: widget._capability,
            credentialStore:
                context.read<AuthBootstrap>().credentialStorageAvailable
                ? context.read<CredentialStore>()
                : null,
            appIconService: AppIconService(),
          )..primeAttachmentAutoDownloadSettings();
          fireAndForget(
            settingsCubit.reconcileAppIconStyle,
            operationName: 'App.reconcileAppIconStyle',
          );
          final settings = settingsCubit.state;
          final messageNotificationsEnabled =
              !widget._capability.canBackgroundMessaging ||
              settings.backgroundMessagingEnabled;
          context.read<NotificationService>().updateRuntimeSettings(
            backgroundMessageNotificationsEnabled: messageNotificationsEnabled,
            chatNotificationsMuted: settings.chatNotificationsMuted,
            emailNotificationsMuted: settings.emailNotificationsMuted,
            notificationPreviewsEnabled: settings.notificationPreviewsEnabled,
          );
          _xmppService.updateForegroundNotificationSettings(
            backgroundMessageNotificationsEnabled: messageNotificationsEnabled,
            chatNotificationsMuted: settings.chatNotificationsMuted,
            emailNotificationsMuted: settings.emailNotificationsMuted,
            notificationPreviewsEnabled: settings.notificationPreviewsEnabled,
          );
          return settingsCubit;
        },
        child: Builder(
          builder: (context) {
            return RepositoryProvider<EmailService>(
              create: (context) {
                final settingsState = context.read<SettingsCubit>().state;
                final emailService = EmailService(
                  credentialStore: context.read<CredentialStore>(),
                  hostedAccountService: context.read<HostedAccountService>(),
                  databaseBuilder: () => context.read<XmppService>().database,
                  notificationService: context.read<NotificationService>(),
                  endpointConfig: settingsState.endpointConfig,
                  emailReadReceiptsEnabled: settingsState.emailReadReceipts,
                  emailEncryptionBetaEnabledByAddress:
                      settingsState.emailEncryptionBetaEnabledByAddress,
                  xmppSelfJidProvider: () => _xmppService.myJid,
                  applyStoredChatSettings: _xmppService.applyStoredChatSettings,
                  onLinkedSenderAddressesChanged:
                      _xmppService.updateLinkedSenderAddresses,
                  xmppSessionEpochProvider: () => _xmppService.lifecycleEpoch,
                  saveManualContact:
                      ({required String address, String? displayName}) async {
                        try {
                          await _xmppService.addManualContact(
                            address: address,
                            displayName: displayName,
                          );
                        } on XmppException {
                          throw const EmailServiceContactSaveException();
                        }
                      },
                  acceptMessageRequestAfterSend: (chatId, epoch) => _xmppService
                      .acceptMessageRequest(chatId, operationEpoch: epoch),
                  mailPushHints: _xmppService.mailPushHintStream,
                );
                context.read<SettingsCubit>().attachEmailService(emailService);
                return emailService;
              },
              child: RepositoryProvider<ForegroundRuntimeController>(
                create: (context) => ForegroundRuntimeController(
                  capability: context.read<Capability>(),
                  notificationService: context.read<NotificationService>(),
                  xmppService: context.read<XmppService>(),
                  emailService: context.read<EmailService>(),
                ),
                dispose: (controller) => unawaited(controller.dispose()),
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider(
                      create: (context) {
                        final cubit = UpdateCubit(
                          updateService: UpdateService(
                            httpClient: context.read<http.Client>(),
                          ),
                        );
                        if (AndroidMessagingRuntime
                            .instance
                            .activityAttached
                            .value) {
                          unawaited(cubit.initialize());
                        }
                        return cubit;
                      },
                    ),
                    BlocProvider(
                      create: (context) => ServiceAdvisoryCubit(
                        initialActivity:
                            WidgetsBinding.instance.lifecycleState ==
                                AppLifecycleState.resumed
                            ? ServiceAdvisoryActivity.foreground
                            : ServiceAdvisoryActivity.background,
                        service: ServiceAdvisoryService(
                          httpClient: context.read<http.Client>(),
                        ),
                      ),
                    ),
                    BlocProvider(
                      create: (context) => NotificationRequestCubit(
                        notificationService: context
                            .read<NotificationService>(),
                        foregroundRuntimeController: context
                            .read<ForegroundRuntimeController>(),
                      )..refreshPermissions(),
                    ),
                    BlocProvider(
                      create: (context) => AuthenticationCubit(
                        credentialStore: context.read<CredentialStore>(),
                        hostedAccountService: context
                            .read<HostedAccountService>(),
                        logoutBarrierStore: context
                            .read<AuthBootstrap>()
                            .logoutBarrierStore,
                        credentialStorageAvailable: context
                            .read<AuthBootstrap>()
                            .credentialStorageAvailable,
                        xmppService: context.read<XmppService>(),
                        linkedXmppAccountService: context
                            .read<LinkedXmppAccountService>(),
                        emailService: context.read<EmailService>(),
                        foregroundRuntimeController: context
                            .read<ForegroundRuntimeController>(),
                        initialEndpointConfig: context
                            .read<SettingsCubit>()
                            .state
                            .endpointConfig,
                        initialState:
                            context
                                .read<AuthBootstrap>()
                                .credentialStorageAvailable
                            ? null
                            : AuthenticationCredentialStorageUnavailable(
                                config: context
                                    .read<SettingsCubit>()
                                    .state
                                    .endpointConfig,
                              ),
                        readStickyReconnectBackgroundPreference: () => context
                            .read<SettingsCubit>()
                            .backgroundMessagingEnabledForAccount(
                              context.read<XmppService>().myJid,
                            ),
                        preserveSessionOnDetach:
                            AndroidMessagingRuntime.instance.isRetainedEngine,
                        checkStoredLoginCurrent: AndroidMessagingRuntime
                            .instance
                            .ensureRestoreCurrent,
                        isBackgroundRestore: () => AndroidMessagingRuntime
                            .instance
                            .requiresBackgroundAuthorization,
                        beforeStoredLogin: (accountJid) async {
                          final locate = context.read;
                          final host = AndroidMessagingRuntime.instance;
                          host.ensureRestoreCurrent();
                          if (!host.requiresBackgroundAuthorization) {
                            return true;
                          }
                          return locate<Capability>().canBackgroundMessaging &&
                              await locate<SettingsCubit>()
                                  .backgroundMessagingEnabledForAccount(
                                    accountJid,
                                  ) &&
                              await locate<NotificationService>()
                                  .hasAllNotificationPermissions();
                        },
                        cancelAccountNotifications: (accountJid) async {
                          await Future.wait([
                            widget._notificationService
                                .dismissAccountNotifications(accountJid),
                            _reminderController.cancelAccount(accountJid),
                          ]);
                        },
                        onLocalSessionReady: (accountJid, config) async {
                          final locate = context.read;
                          final host = AndroidMessagingRuntime.instance;
                          host.ensureRestoreCurrent();
                          final xmpp = locate<XmppService>();
                          if (config.xmppEnabled || config.smtpEnabled) {
                            final db = await xmpp.database;
                            host.ensureRestoreCurrent();
                            await db.configurePrincipalSelfChatTransport(
                              accountJid: accountJid,
                              transport: config.xmppEnabled
                                  ? MessageTransport.xmpp
                                  : MessageTransport.email,
                            );
                            host.ensureRestoreCurrent();
                          }
                          await locate<SettingsCubit>().activateAccountSettings(
                            accountJid,
                          );
                          host.ensureRestoreCurrent();
                          final settings = locate<SettingsCubit>().state;
                          locate<ForegroundRuntimeController>()
                              .updateConfiguration(
                                xmppEnabled:
                                    settings.endpointConfig.xmppEnabled,
                                emailEnabled:
                                    settings.endpointConfig.smtpEnabled,
                              );
                          final notifications = locate<NotificationService>();
                          notifications.activateMessageAccount(accountJid);
                          final messageNotificationsEnabled =
                              !widget._capability.canBackgroundMessaging ||
                              settings.backgroundMessagingEnabled;
                          notifications.updateRuntimeSettings(
                            backgroundMessageNotificationsEnabled:
                                messageNotificationsEnabled,
                            chatNotificationsMuted:
                                settings.chatNotificationsMuted,
                            emailNotificationsMuted:
                                settings.emailNotificationsMuted,
                            notificationPreviewsEnabled:
                                settings.notificationPreviewsEnabled,
                          );
                          xmpp.updateForegroundNotificationSettings(
                            backgroundMessageNotificationsEnabled:
                                messageNotificationsEnabled,
                            chatNotificationsMuted:
                                settings.chatNotificationsMuted,
                            emailNotificationsMuted:
                                settings.emailNotificationsMuted,
                            notificationPreviewsEnabled:
                                settings.notificationPreviewsEnabled,
                          );
                          final override = settings.language.locale;
                          final locale = resolveAppLocale(
                            override == null
                                ? WidgetsBinding
                                      .instance
                                      .platformDispatcher
                                      .locales
                                : [override],
                            AppLocalizations.supportedLocales,
                          );
                          final strings = await AppLocalizations.delegate.load(
                            locale,
                          );
                          final notificationStrings = strings
                              .toNotificationStrings();
                          notifications.updateLocalizations(
                            notificationStrings,
                          );
                          xmpp
                            ..updateLocalizations(strings)
                            ..updateForegroundNotificationStrings(
                              notificationStrings
                                  .toForegroundNotificationStrings(),
                            );
                          locate<EmailService>().updateLocalizations(strings);
                          await locate<ForegroundRuntimeController>()
                              .prepareForNextXmppConnection(
                                desired: settings.backgroundMessagingEnabled,
                              );
                          if (settings.endpointConfig.xmppEnabled) {
                            await host.localSessionRestored();
                          }
                        },
                        onLoginFinished: (restored) async {
                          final locate = context.read;
                          final host = AndroidMessagingRuntime.instance;
                          if (!restored) {
                            await host.rejectRestore();
                            return;
                          }
                          host.ensureRestoreCurrent();
                          final active =
                              await locate<ForegroundRuntimeController>()
                                  .restoreIfPreferred(
                                    desired: locate<SettingsCubit>()
                                        .state
                                        .backgroundMessagingEnabled,
                                  );
                          if (host.requiresBackgroundAuthorization && !active) {
                            await host.rejectRestore();
                          } else {
                            await host.localSessionRestored();
                          }
                        },
                        beforeXmppConnect: (accountJid) async {
                          final settingsCubit = context.read<SettingsCubit>();
                          await context
                              .read<ForegroundRuntimeController>()
                              .prepareForNextXmppConnection(
                                desired: await settingsCubit
                                    .backgroundMessagingEnabledForAccount(
                                      accountJid,
                                    ),
                              );
                        },
                        accountLocalDataCleanup:
                            ({
                              required accountJid,
                              databasePrefix,
                              databasePassphrase,
                            }) async {
                              final storageManager = context
                                  .read<CalendarStorageManager>();
                              final settingsCubit = context
                                  .read<SettingsCubit>();
                              final storageRootDirectory =
                                  await prepareAppStorageDirectory();
                              await storageManager.deleteAuthStorageForAccount(
                                accountAddress: accountJid,
                                storageRootPath: storageRootDirectory.path,
                                passphrase: databasePassphrase,
                              );
                              await settingsCubit.clearAccountLocalData(
                                accountJid,
                              );
                            },
                      ),
                    ),
                    BlocProvider(
                      create: (context) => XmppActivityCubit(
                        xmppBase: context.read<XmppService>(),
                      ),
                    ),
                    BlocProvider(
                      create: (_) => ShareIntentCubit()..initialize(),
                    ),
                    BlocProvider(
                      create: (context) {
                        final xmppService = context.read<XmppService>();
                        return ProfileCubit(
                          hostedAccountService: context
                              .read<HostedAccountService>(),
                          xmppService: xmppService,
                          omemoService: xmppService,
                          httpClient: context.read<http.Client>(),
                        );
                      },
                    ),
                    BlocProvider(
                      create: (context) => BlocklistCubit(
                        xmppEnabled: context
                            .read<SettingsCubit>()
                            .state
                            .endpointConfig
                            .xmppEnabled,
                        xmppService: context.read<XmppService>(),
                        emailService:
                            context
                                .read<SettingsCubit>()
                                .state
                                .endpointConfig
                                .smtpEnabled
                            ? context.read<EmailService>()
                            : null,
                      ),
                    ),
                    BlocProvider(
                      create: (context) =>
                          RequestPreviewsCubit(context.read<XmppService>()),
                    ),
                    BlocProvider(
                      create: (context) => ChatsCubit(
                        linkedXmpp: context.read<LinkedXmppAccountService>(),
                        prepareChatSwitch: context
                            .read<ChatBackController>()
                            .prepareSwitch,
                        xmppService: context.read<XmppService>(),
                        emailService:
                            context
                                .read<SettingsCubit>()
                                .state
                                .endpointConfig
                                .smtpEnabled
                            ? context.read<EmailService>()
                            : null,
                      ),
                    ),
                    BlocProvider(
                      create: (context) => RosterCubit(
                        rosterService:
                            context.read<XmppService>() as RosterService,
                      ),
                    ),
                    BlocProvider(
                      create: (context) => DraftCubit(
                        messageService: context.read<MessageService>(),
                        emailService:
                            context
                                .read<SettingsCubit>()
                                .state
                                .endpointConfig
                                .smtpEnabled
                            ? context.read<EmailService>()
                            : null,
                      ),
                    ),
                    BlocProvider(
                      create: (context) {
                        final endpointConfig = context
                            .read<SettingsCubit>()
                            .state
                            .endpointConfig;
                        final emailEnabled = endpointConfig.smtpEnabled;
                        return ConnectivityCubit(
                          xmppEnabled: endpointConfig.xmppEnabled,
                          linkedXmpp: context.read<LinkedXmppAccountService>(),
                          xmppBase: context.read<XmppService>(),
                          emailEnabled: emailEnabled,
                          emailService: emailEnabled
                              ? context.read<EmailService>()
                              : null,
                        );
                      },
                    ),
                    if (widget._storageManager.guestStorage != null)
                      BlocProvider(
                        lazy: false,
                        create: (context) => GuestCalendarBloc(
                          initialDisplayTimeZone: context
                              .read<SettingsCubit>()
                              .state
                              .displayTimeZone,
                          storage: widget._storageManager.guestStorage!,
                          reminderController: _reminderController,
                        )..add(const CalendarStarted()),
                        key: const Key('guest_calendar_bloc'),
                      ),
                  ],
                  child: MultiBlocListener(
                    listeners: [
                      if (widget._storageManager.guestStorage != null)
                        BlocListener<
                          NotificationRequestCubit,
                          NotificationRequestState
                        >(
                          listenWhen: (previous, current) =>
                              (previous.hasNotificationDisplayPermission ==
                                      false &&
                                  current.hasNotificationDisplayPermission ==
                                      true) ||
                              (previous.hasReminderSchedulingPermission ==
                                      false &&
                                  current.hasReminderSchedulingPermission ==
                                      true),
                          listener: (context, _) => context
                              .read<GuestCalendarBloc>()
                              .add(const CalendarEvent.dataChanged()),
                        ),
                      BlocListener<SettingsCubit, SettingsState>(
                        listenWhen: (previous, current) =>
                            previous.endpointConfig != current.endpointConfig,
                        listener: (context, settings) async {
                          final config = settings.endpointConfig;
                          final authenticationCubit = context
                              .read<AuthenticationCubit>();
                          final blocklistCubit = context.read<BlocklistCubit>();
                          final chatsCubit = context.read<ChatsCubit>();
                          final draftCubit = context.read<DraftCubit>();
                          final connectivityCubit = context
                              .read<ConnectivityCubit>();
                          final emailService = context.read<EmailService>();
                          final foregroundRuntimeController = context
                              .read<ForegroundRuntimeController>();
                          final activeEmailService = config.smtpEnabled
                              ? emailService
                              : null;
                          await authenticationCubit.updateEndpointConfig(
                            config,
                          );
                          if (!context.mounted) return;
                          blocklistCubit.updateEmailService(
                            activeEmailService,
                            xmppEnabled: config.xmppEnabled,
                          );
                          await chatsCubit.updateEmailService(
                            activeEmailService,
                          );
                          if (!context.mounted) return;
                          draftCubit.updateEmailService(activeEmailService);
                          emailService.updateEndpointConfig(config);
                          await connectivityCubit.updateTransportContext(
                            xmppEnabled: config.xmppEnabled,
                            emailEnabled: config.smtpEnabled,
                            emailService: activeEmailService,
                          );
                          if (!context.mounted) return;
                          if (!authenticationCubit
                              .state
                              .allowsAuthenticatedOperations) {
                            if (authenticationCubit.state
                                is! AuthenticationExplicitLogoutInProgress) {
                              await foregroundRuntimeController
                                  .prepareForNextXmppConnection(
                                    desired:
                                        settings.backgroundMessagingEnabled,
                                  );
                            }
                            return;
                          }
                          if (!config.smtpEnabled) {
                            await emailService.shutdown(
                              clearCredentials: false,
                            );
                            await emailService.handleNetworkLost();
                          } else {
                            await emailService.handleNetworkAvailable();
                          }
                          if (!authenticationCubit
                              .state
                              .allowsAuthenticatedOperations) {
                            return;
                          }
                          await foregroundRuntimeController.restoreIfPreferred(
                            desired: settings.backgroundMessagingEnabled,
                          );
                        },
                      ),
                      BlocListener<SettingsCubit, SettingsState>(
                        listenWhen: (previous, current) =>
                            previous.backgroundMessagingEnabled !=
                            current.backgroundMessagingEnabled,
                        listener: (context, settings) async {
                          final authenticationCubit = context
                              .read<AuthenticationCubit>();
                          final foregroundRuntimeController = context
                              .read<ForegroundRuntimeController>();
                          if (authenticationCubit.state
                              is AuthenticationExplicitLogoutInProgress) {
                            return;
                          }
                          if (authenticationCubit
                              .state
                              .allowsAuthenticatedOperations) {
                            await foregroundRuntimeController
                                .restoreIfPreferred(
                                  desired: settings.backgroundMessagingEnabled,
                                );
                          } else {
                            await foregroundRuntimeController
                                .prepareForNextXmppConnection(
                                  desired: settings.backgroundMessagingEnabled,
                                );
                          }
                        },
                      ),
                      BlocListener<SettingsCubit, SettingsState>(
                        listenWhen: (previous, current) =>
                            previous.emailEncryptionBetaEnabledByAddress !=
                            current.emailEncryptionBetaEnabledByAddress,
                        listener: (context, settings) {
                          context
                              .read<EmailService>()
                              .updateEmailEncryptionBetaSettings(
                                settings.emailEncryptionBetaEnabledByAddress,
                              );
                        },
                      ),
                      BlocListener<SettingsCubit, SettingsState>(
                        listenWhen: (previous, current) =>
                            previous.emailReadReceipts !=
                            current.emailReadReceipts,
                        listener: (context, settings) async {
                          await context
                              .read<EmailService>()
                              .updateEmailReadReceiptsEnabled(
                                settings.emailReadReceipts,
                              );
                        },
                      ),
                    ],
                    child: StreamBuilder<Map<String, LinkedXmppAccountStatus>>(
                      stream: context
                          .read<LinkedXmppAccountService>()
                          .statusStream,
                      builder: (_, _) => SyncedEditScope(
                        ready: _xmppService.syncedEditsReady,
                        chatReady: (chat) =>
                            _xmppService.canEditSettingsForChat(chat),
                        rosterReady: _xmppService.canEditRosterForAccount,
                        child: const MaterialAxichat(),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class MaterialAxichat extends StatefulWidget {
  const MaterialAxichat({super.key});

  static const ChatNeutrals _chatNeutrals = ChatNeutrals();

  static ThemeData materialTheme(
    BuildContext context,
    ThemeData theme,
    ShadThemeData shadTheme,
  ) {
    final env = Env(size: MediaQuery.sizeOf(context), platform: theme.platform);
    final baseSpacing = env.isDesktopPlatform ? axiCompactSpacing : axiSpacing;
    final spacing = baseSpacing.copyWith(xxs: 4);
    final baseSizing = env.isDesktopPlatform ? axiCompactSizing : axiSizing;
    double lineHeight(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(style: style),
        textDirection: .ltr,
        textScaler: MediaQuery.textScalerOf(context),
      );
      final height = painter.preferredLineHeight;
      painter.dispose();
      return height;
    }

    final sizing = baseSizing.copyWith(
      appBarHeight: env.isDesktopPlatform
          ? math.max(
              baseSizing.appBarHeight,
              lineHeight(shadTheme.textTheme.pageTitle) +
                  lineHeight(shadTheme.textTheme.metadata) +
                  spacing.s * 2,
            )
          : baseSizing.appBarHeight,
      iconButtonTapTarget: env.isDesktopPlatform ? 40 : 48,
      chatTileMinHeight: env.isDesktopPlatform
          ? baseSizing.chatTileMinHeight
          : 56,
      buttonHeightRegular: env.isDesktopPlatform ? 40 : 48,
      popupMenuItemHeight: env.isDesktopPlatform ? 32 : 48,
      popupMenuItemIconSize: env.isDesktopPlatform ? 16 : 20,
      popupMenuMaxHeight: env.isDesktopPlatform ? 320 : 512,
      compactControlTapTarget: env.isDesktopPlatform ? 32 : 48,
    );
    final baseMotion = env.isDesktopPlatform ? axiDesktopMotion : axiMotion;
    final motion = baseMotion.copyWith(
      buttonBounceScale: 0.98,
      buttonCompactBounceScale: 0.97,
      iconButtonBounceScale: 0.97,
      iconButtonCompactBounceScale: 0.97,
    );
    final useAppleSystemTypography = theme.platform.isApple;
    final chatTokens = AppTheme.tokens(
      brightness: theme.brightness,
      neutrals: _chatNeutrals,
    );
    final materialColors = shadTheme.colorScheme;
    final globalRadius = shadTheme.radius;
    final radii = env.isDesktopPlatform ? axiCompactRadii : axiRadii;
    final buttonShape = SquircleBorder(cornerRadius: radii.button);
    final defaultShape = SquircleBorder(cornerRadius: radii.squircle);
    final outlineInputBorder = OutlineInputBorder(
      borderRadius: globalRadius,
      borderSide: BorderSide(
        color: materialColors.border,
        width: axiBorders.width,
      ),
    );
    final focusedInputBorder = outlineInputBorder.copyWith(
      borderSide: BorderSide(
        color: materialColors.primary,
        width: axiBorders.width,
      ),
    );
    final errorBorder = outlineInputBorder.copyWith(
      borderSide: BorderSide(color: materialColors.destructive, width: 1),
    );
    final selectionOverlay = materialColors.primary.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.12 : 0.06,
    );
    final focusRingColor = materialColors.primary.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.25 : 0.15,
    );
    final baseTextTheme = TextTheme(
      displayLarge: shadTheme.textTheme.h1Large,
      displayMedium: shadTheme.textTheme.h1,
      displaySmall: shadTheme.textTheme.h2,
      titleLarge: shadTheme.textTheme.h3,
      titleMedium: shadTheme.textTheme.large,
      titleSmall: shadTheme.textTheme.small,
      bodyLarge: shadTheme.textTheme.p,
      bodyMedium: shadTheme.textTheme.small,
      bodySmall: shadTheme.textTheme.muted,
      labelLarge: shadTheme.textTheme.muted,
      labelMedium: shadTheme.textTheme.muted,
      labelSmall: shadTheme.textTheme.muted,
    );
    final textThemeWithEmojiFallback = useAppleSystemTypography
        ? baseTextTheme
        : baseTextTheme.apply(
            fontFamily: interFontFamily,
            fontFamilyFallback: interFontFallback,
          );
    final appBarTitleStyle = shadTheme.textTheme.pageTitle;
    final modalTitleStyle = shadTheme.textTheme.sectionTitle;
    return theme.copyWith(
      iconTheme: const IconThemeData(size: axiIconSize),
      textTheme: textThemeWithEmojiFallback,
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: appBarTitleStyle,
        toolbarTextStyle: appBarTitleStyle,
        toolbarHeight: sizing.appBarHeight,
        elevation: sizing.appBarElevation,
        scrolledUnderElevation: sizing.appBarScrolledUnderElevation,
      ),
      dialogTheme: theme.dialogTheme.copyWith(titleTextStyle: modalTitleStyle),
      scaffoldBackgroundColor: materialColors.background,
      dividerColor: materialColors.border,
      cardColor: materialColors.card,
      listTileTheme: ListTileThemeData(
        shape: defaultShape,
        tileColor: materialColors.card,
        selectedTileColor: Color.alphaBlend(
          selectionOverlay,
          materialColors.card,
        ),
        textColor: materialColors.foreground,
        iconColor: materialColors.foreground,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: materialColors.card,
        focusColor: focusRingColor,
        hoverColor: materialColors.card,
        border: outlineInputBorder,
        enabledBorder: outlineInputBorder,
        disabledBorder: outlineInputBorder.copyWith(
          borderSide: BorderSide(
            color: materialColors.border.withValues(alpha: 0.6),
            width: axiBorders.width,
          ),
        ),
        focusedBorder: focusedInputBorder,
        errorBorder: errorBorder,
        focusedErrorBorder: errorBorder,
        contentPadding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: materialColors.primary,
          foregroundColor: materialColors.primaryForeground,
          shape: buttonShape,
          padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          backgroundColor: materialColors.card,
          foregroundColor: materialColors.foreground,
          shape: buttonShape,
          side: BorderSide(
            color: materialColors.border,
            width: axiBorders.width,
          ),
          padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: materialColors.foreground,
          shape: buttonShape,
          padding: .symmetric(horizontal: spacing.s, vertical: spacing.xs),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: defaultShape,
        materialTapTargetSize: env.isDesktopPlatform
            ? MaterialTapTargetSize.shrinkWrap
            : MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        side: BorderSide(color: materialColors.border, width: axiSpaceXxs),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll<double>(axiSpaceXs),
        radius: const Radius.circular(999),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final hovered =
              states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused) ||
              states.contains(WidgetState.dragged);
          return hovered ? chatTokens.scrollbarHover : chatTokens.scrollbar;
        }),
      ),
      extensions: [
        ...theme.extensions.values.where(
          (extension) => extension is! ChatThemeTokens,
        ),
        chatTokens,
        axiBorders,
        radii,
        spacing,
        sizing,
        motion,
      ],
    );
  }

  @override
  State<MaterialAxichat> createState() => _MaterialAxichatState();
}

class _MaterialAxichatState extends State<MaterialAxichat> {
  final _deviceClock = ValueNotifier<DateTime>(DateTime.now());
  static final Logger _exitLogger = Logger('AppExit');
  static const Duration _exitCleanupTimeout = Duration(seconds: 8);

  bool _shareIntentAwaitingRoute = false;
  bool _notificationIntentHandling = false;
  bool _notificationIntentAwaitingRoute = false;
  StreamSubscription<String?>? _notificationTapSubscription;
  Future<void>? _exitCleanupFuture;
  AuthenticationState? _lastAuthState;
  ({String? payload})? _pendingNotificationIntent;
  ({String accountJid, int epoch, String chatId})? _pendingNotificationChat;
  late final AppLifecycleListener _lifecycleListener = AppLifecycleListener(
    onStateChange: _handleLifecycleStateChange,
    onResume: _handleLifecycleResume,
    onExitRequested: _handleExitRequested,
  );

  late final GoRouter _router = GoRouter(
    navigatorKey: appNavigatorKey,
    restorationScopeId: 'app',
    redirect: (context, routerState) {
      if (!context.read<AuthenticationCubit>().state.allowsForegroundAccess) {
        final location = resolveRouteLocation(routerState.matchedLocation);
        if (location?.authenticationRequired == false) {
          return null;
        }
        final loginLocation = const LoginRoute().location;
        if (context.read<AuthenticationCubit>().state
                is AuthenticationLogInInProgress &&
            (context.read<AuthenticationCubit>().state
                    as AuthenticationLogInInProgress)
                .fromSignup &&
            routerState.matchedLocation == loginLocation) {
          return null;
        }
        return loginLocation;
      }
      return null;
    },
    routes: $appRoutes,
  );
  late final RouterConfig<RouteMatchList> _routerConfig = RouterConfig(
    routeInformationProvider: _router.routeInformationProvider,
    routeInformationParser: _router.routeInformationParser,
    routerDelegate: DesktopMenuRouterDelegate(_router),
    backButtonDispatcher: _router.backButtonDispatcher,
  );

  @override
  void initState() {
    super.initState();
    _lifecycleListener;
    AndroidMessagingRuntime.instance.onShutdownRequested =
        _handleRuntimeShutdown;
    AndroidMessagingRuntime.instance.onShutdownCommitted =
        _disposeRuntimeAfterHostShutdown;
    AndroidMessagingRuntime.instance.activityAttached.addListener(
      _handleActivityAttachment,
    );
    unawaited(AndroidMessagingRuntime.instance.appReady());
    _router.routerDelegate.addListener(_handleRouteChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notificationTapSubscription ??= context
        .read<NotificationService>()
        .notificationTapPayloads
        .listen(_handleNotificationTapPayload);
    _updateDonationForeground(WidgetsBinding.instance.lifecycleState);
    _syncSystemShareTargets(context, null);
  }

  @override
  void dispose() {
    final notificationTapSubscription = _notificationTapSubscription;
    _notificationTapSubscription = null;
    if (notificationTapSubscription != null) {
      unawaited(notificationTapSubscription.cancel());
    }
    _deviceClock.dispose();
    _lifecycleListener.dispose();
    AndroidMessagingRuntime.instance.activityAttached.removeListener(
      _handleActivityAttachment,
    );
    AndroidMessagingRuntime.instance.onShutdownRequested = null;
    AndroidMessagingRuntime.instance.onShutdownCommitted = null;
    _router.routerDelegate.removeListener(_handleRouteChange);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SettingsCubit, SettingsState>(
      buildWhen: (previous, current) =>
          previous.language != current.language ||
          previous.shadColor != current.shadColor ||
          previous.themeMode != current.themeMode ||
          previous.lowMotion != current.lowMotion ||
          previous.calendarTimeZoneId != current.calendarTimeZoneId ||
          previous.endpointConfig.smtpEnabled !=
              current.endpointConfig.smtpEnabled,
      listenWhen: (previous, current) =>
          previous.endpointConfig != current.endpointConfig ||
          previous.backgroundMessagingEnabled !=
              current.backgroundMessagingEnabled ||
          previous.chatNotificationsMuted != current.chatNotificationsMuted ||
          previous.emailNotificationsMuted != current.emailNotificationsMuted ||
          previous.notificationPreviewsEnabled !=
              current.notificationPreviewsEnabled,
      listener: (context, state) {
        final capability = context.read<Capability>();
        context.read<ForegroundRuntimeController>().updateConfiguration(
          xmppEnabled: state.endpointConfig.xmppEnabled,
          emailEnabled: state.endpointConfig.smtpEnabled,
        );
        final messageNotificationsEnabled =
            !capability.canBackgroundMessaging ||
            state.backgroundMessagingEnabled;
        context.read<NotificationService>().updateRuntimeSettings(
          backgroundMessageNotificationsEnabled: messageNotificationsEnabled,
          chatNotificationsMuted: state.chatNotificationsMuted,
          emailNotificationsMuted: state.emailNotificationsMuted,
          notificationPreviewsEnabled: state.notificationPreviewsEnabled,
        );
        context.read<XmppService>().updateForegroundNotificationSettings(
          backgroundMessageNotificationsEnabled: messageNotificationsEnabled,
          chatNotificationsMuted: state.chatNotificationsMuted,
          emailNotificationsMuted: state.emailNotificationsMuted,
          notificationPreviewsEnabled: state.notificationPreviewsEnabled,
        );
      },
      builder: (_, state) {
        final localeOverride = state.language.locale;
        final lightTheme = AppTheme.build(
          shadColor: state.shadColor,
          brightness: .light,
          platform: defaultTargetPlatform,
          neutrals: MaterialAxichat._chatNeutrals,
        );
        final darkTheme = AppTheme.build(
          shadColor: state.shadColor,
          brightness: .dark,
          platform: defaultTargetPlatform,
          neutrals: MaterialAxichat._chatNeutrals,
        );
        final app = ShadApp.router(
          locale: localeOverride,
          localeListResolutionCallback: resolveAppLocale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: state.themeMode,
          materialThemeBuilder: (context, theme) =>
              MaterialAxichat.materialTheme(
                context,
                theme,
                theme.brightness == Brightness.light ? lightTheme : darkTheme,
              ),
          routerConfig: _routerConfig,
          builder: (context, child) {
            final notificationStrings = AppLocalizations.of(
              context,
            )!.toNotificationStrings();
            context.read<NotificationService>().updateLocalizations(
              notificationStrings,
            );
            context.read<XmppService>().updateLocalizations(
              AppLocalizations.of(context)!,
            );
            context.read<XmppService>().updateForegroundNotificationStrings(
              notificationStrings.toForegroundNotificationStrings(),
            );
            context.read<CalendarReminderController>().updateLocalizations(
              AppLocalizations.of(context)!,
            );
            final endpointConfig = context
                .read<SettingsCubit>()
                .state
                .endpointConfig;
            if (endpointConfig.smtpEnabled) {
              context.read<EmailService>().updateLocalizations(
                AppLocalizations.of(context)!,
              );
            }
            final shadTheme = ShadTheme.of(context);
            final brightness = Theme.of(context).brightness;
            CalendarPalette.update(
              scheme: shadTheme.colorScheme,
              brightness: brightness,
            );
            final overlayStyle = _systemUiOverlayStyleFor(
              brightness: brightness,
              backgroundColor: context.materialTheme.scaffoldBackgroundColor,
            );
            final routedContent = MultiBlocListener(
              listeners: [
                BlocListener<ConnectivityCubit, ConnectivityState>(
                  listenWhen: (previous, current) =>
                      previous is! ConnectivityConnected &&
                      current is ConnectivityConnected,
                  listener: (context, _) {
                    if (AndroidMessagingRuntime
                        .instance
                        .activityAttached
                        .value) {
                      context.read<UpdateCubit>().refresh();
                    }
                  },
                ),
                BlocListener<ConnectivityCubit, ConnectivityState>(
                  listenWhen: (previous, current) =>
                      previous is ConnectivityConnected &&
                      (current is ConnectivityNotConnected ||
                          current is ConnectivityError),
                  listener: (context, state) {
                    final xmppService = context.read<XmppService>();
                    final authenticationState = context
                        .read<AuthenticationCubit>()
                        .state;
                    if (state.demoOffline ||
                        state.networkAvailability.isUnavailable ||
                        !isAxiJid(xmppService.myJid) ||
                        authenticationState is! AuthenticationComplete ||
                        !authenticationState.config.isAxiImDomain) {
                      return;
                    }
                    context.read<ServiceAdvisoryCubit>().connectionFailed();
                  },
                ),
                BlocListener<ConnectivityCubit, ConnectivityState>(
                  listenWhen: (previous, current) =>
                      previous.networkAvailability !=
                      current.networkAvailability,
                  listener: (context, state) {
                    if (!context
                        .read<AuthenticationCubit>()
                        .state
                        .allowsAuthenticatedOperations) {
                      return;
                    }
                    if (!state.demoOffline &&
                        state.networkAvailability.isAvailable) {
                      unawaited(context.read<HostedAccountService>().refresh());
                      final xmppService = context.read<XmppService>();
                      fireAndForget(
                        () => xmppService.requestReconnect(
                          ReconnectTrigger.networkAvailable,
                        ),
                        operationName: 'App.xmppNetworkAvailable',
                      );
                    }
                    if (!state.emailEnabled) return;
                    final emailService = context.read<EmailService>();
                    if (state.networkAvailability.isAvailable) {
                      fireAndForget(
                        emailService.handleNetworkAvailable,
                        operationName: 'App.emailNetworkAvailable',
                      );
                    } else if (state.networkAvailability.isUnavailable) {
                      fireAndForget(
                        emailService.handleNetworkLost,
                        operationName: 'App.emailNetworkLost',
                      );
                    }
                  },
                ),
                BlocListener<BlocklistCubit, BlocklistState>(
                  listenWhen: (previous, current) =>
                      switch ((previous, current)) {
                        (BlocklistSuccess before, BlocklistSuccess after) =>
                          before.notice != after.notice ||
                              before.operation != after.operation,
                        (BlocklistFailure before, BlocklistFailure after) =>
                          before.notice != after.notice ||
                              before.operation != after.operation,
                        (_, BlocklistSuccess() || BlocklistFailure()) => true,
                        _ => false,
                      },
                  listener: (context, state) {
                    if (!context
                        .read<AuthenticationCubit>()
                        .state
                        .allowsAuthenticatedOperations) {
                      return;
                    }
                    if (state case BlocklistFailure(
                      :final notice,
                      :final operation,
                    )) {
                      final epoch = context.read<BlocklistCubit>().sessionEpoch;
                      final failures = operation?.failures;
                      final canRetry =
                          failures?.values.any((failure) => failure.canRetry) ==
                          true;
                      ShadToaster.maybeOf(context)?.show(
                        FeedbackToast.error(
                          message: failures != null && failures.isNotEmpty
                              ? failures.describe(context.l10n)
                              : notice.resolve(context.l10n),
                          actionLabel: canRetry
                              ? context.l10n.commonRetry
                              : null,
                          onAction: canRetry
                              ? () => context
                                    .read<BlocklistCubit>()
                                    .retryFailedTargets(
                                      state,
                                      expectedSessionEpoch: epoch,
                                    )
                              : null,
                        ),
                      );
                    } else if (state case BlocklistSuccess(
                      :final notice,
                      :final operation,
                    )) {
                      final epoch = context.read<BlocklistCubit>().sessionEpoch;
                      ShadToaster.maybeOf(context)?.show(
                        FeedbackToast.success(
                          message: [
                            if (!notice.emailProjectionPending ||
                                notice.removedEmailRule != null)
                              notice.resolve(context.l10n),
                            if (notice.emailProjectionPending)
                              context.l10n.emailBlockProjectionPending,
                          ].join(' '),
                          actionLabel:
                              notice.emailProjectionPending && operation != null
                              ? context.l10n.commonRetry
                              : null,
                          onAction:
                              notice.emailProjectionPending && operation != null
                              ? () => context
                                    .read<BlocklistCubit>()
                                    .retryEmailProjection(
                                      operation,
                                      expectedSessionEpoch: epoch,
                                    )
                              : null,
                        ),
                      );
                    }
                  },
                ),
                BlocListener<ChatsCubit, ChatsState>(
                  listenWhen: (previous, current) =>
                      !listEquals(previous.items, current.items),
                  listener: _syncSystemShareTargets,
                ),
                BlocListener<SettingsCubit, SettingsState>(
                  listenWhen: (previous, current) =>
                      previous.endpointConfig.smtpEnabled !=
                          current.endpointConfig.smtpEnabled ||
                      previous.language != current.language,
                  listener: _syncSystemShareTargets,
                ),
                BlocListener<SettingsCubit, SettingsState>(
                  listenWhen: (previous, current) =>
                      previous.isGlobalSettingLoading(
                        GlobalSettingId.appIcon,
                      ) &&
                      !current.isGlobalSettingLoading(
                        GlobalSettingId.appIcon,
                      ) &&
                      current
                              .globalSettingStatuses[GlobalSettingId.appIcon]
                              ?.isFailure !=
                          true,
                  listener: (context, state) =>
                      _syncSystemShareTargets(context, state, force: true),
                ),
                BlocListener<AuthenticationCubit, AuthenticationState>(
                  listener: (context, state) async {
                    _updateDonationForeground(
                      WidgetsBinding.instance.lifecycleState,
                    );
                    final locate = context.read;
                    final profileCubit = locate<ProfileCubit>();
                    final settingsCubit = locate<SettingsCubit>();
                    final previousAuthState = _lastAuthState;
                    _lastAuthState = state;
                    if (state is AuthenticationExplicitLogoutInProgress ||
                        state is AuthenticationSessionEnding ||
                        (previousAuthState is AuthenticationComplete &&
                            state is! AuthenticationComplete)) {
                      AxiToaster.clear(context);
                    }
                    final xmppService = locate<XmppService>();
                    final accountJid = xmppService.myJid;
                    if (accountJid != null &&
                        state.allowsAuthenticatedOperations &&
                        previousAuthState?.allowsAuthenticatedOperations !=
                            true) {
                      final reminders = locate<CalendarReminderController>();
                      fireAndForget(
                        () => reminders.activateAccount(accountJid),
                        operationName:
                            'CalendarReminderController.activateAccount',
                      );
                    }
                    if (state is AuthenticationComplete) {
                      locate<ServiceAdvisoryCubit>().setAccount(
                        HostedAccountService.normalizedAccountJid(
                          xmppService.myJid,
                        ),
                      );
                      locate<ServiceAdvisoryCubit>().setPlacement(
                        !xmppService.demoOfflineMode &&
                                state.config.isAxiImDomain &&
                                isAxiJid(xmppService.myJid)
                            ? ServiceAdvisoryPlacement.app
                            : ServiceAdvisoryPlacement.hidden,
                      );
                    } else if (previousAuthState is AuthenticationComplete ||
                        state is AuthenticationSessionFailure) {
                      locate<ServiceAdvisoryCubit>().setPlacement(
                        ServiceAdvisoryPlacement.hidden,
                      );
                      locate<ServiceAdvisoryCubit>().setAccount(null);
                    }
                    final currentLocation =
                        _router.routeInformationProvider.value.uri.path;
                    final matchList =
                        _router.routerDelegate.currentConfiguration;
                    final matchedLocation = matchList.matches.isEmpty
                        ? null
                        : matchList.uri.path;
                    final currentRoute = resolveRouteLocation(currentLocation);
                    final matchedRoute = matchedLocation == null
                        ? null
                        : resolveRouteLocation(matchedLocation);
                    final effectiveRoute = currentRoute ?? matchedRoute;
                    final authRequired =
                        effectiveRoute?.authenticationRequired ?? true;
                    final onLoginRoute =
                        currentLocation == const LoginRoute().location ||
                        matchedLocation == const LoginRoute().location;
                    final onGuestRoute = onLoginRoute || !authRequired;
                    if ((state is AuthenticationNone ||
                            state is AuthenticationSessionFailure) &&
                        (previousAuthState
                                is AuthenticationExplicitLogoutInProgress ||
                            previousAuthState is AuthenticationSessionEnding)) {
                      await _discardAuthenticationIntents();
                      if (!context.mounted ||
                          !identical(
                            locate<AuthenticationCubit>().state,
                            state,
                          )) {
                        return;
                      }
                    }
                    _syncSystemShareTargets(context, state);
                    if (state is AuthenticationSessionEnding) {
                      if (!onLoginRoute && authRequired) {
                        _router.go(const LoginRoute().location);
                      }
                    } else if (state is AuthenticationNone ||
                        state is AuthenticationSessionFailure) {
                      if (!onLoginRoute && authRequired) {
                        _router.go(const LoginRoute().location);
                      }
                      profileCubit.clearSessionIdentity();
                      await settingsCubit.activateAccountSettings(null);
                      if (!context.mounted) {
                        return;
                      }
                    } else {
                      if (state is AuthenticationComplete &&
                          state.allowsForegroundAccess &&
                          previousAuthState
                              is! AuthenticationExplicitLogoutInProgress &&
                          previousAuthState?.allowsForegroundAccess != true) {
                        final noticeText = state.notice?.resolve(
                          AppLocalizations.of(context)!,
                        );
                        final scaffoldMessenger = noticeText == null
                            ? null
                            : ScaffoldMessenger.of(context);
                        final noticeDuration =
                            context.motion.longSnackBarDuration;
                        void showCompletionNotice() {
                          if (noticeText == null) {
                            return;
                          }
                          scaffoldMessenger?.showSnackBar(
                            AxiSnackBar(
                              duration: noticeDuration,
                              content: Text(noticeText),
                            ),
                          );
                        }

                        profileCubit.syncSessionIdentity();
                        if (onGuestRoute) {
                          final login = LoginRoute.screenKey.currentState;
                          if (onLoginRoute &&
                              login != null &&
                              !await login.finishLoginProgress()) {
                            return;
                          }
                          if (!mounted ||
                              !this.context
                                  .read<AuthenticationCubit>()
                                  .state
                                  .allowsForegroundAccess) {
                            return;
                          }
                          if (_matchedRouteLocation !=
                              const HomeRoute().location) {
                            _router.go(const HomeRoute().location);
                          }
                        }
                        showCompletionNotice();
                      }
                    }
                    await _handleNotificationIntent();
                    await _handleShareIntent();
                  },
                ),
                BlocListener<ShareIntentCubit, ShareIntentState>(
                  listener: (_, _) async {
                    await _handleShareIntent();
                  },
                ),
              ],
              child: switch (child) {
                ShadToaster(:final child) => child,
                final child? => child,
                null => const SizedBox.shrink(),
              },
            );
            final authenticatedOperationsAllowed = context
                .select<AuthenticationCubit, bool>(
                  (cubit) => cubit.state.allowsForegroundAccess,
                );
            Widget content = AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: AxiToaster(child: routedContent),
            );
            content = KeyboardDismissScope(child: content);
            content = ScrollConfiguration(
              behavior: const AxiDragScrollBehavior(),
              child: content,
            );
            final routedApp = content;
            content = Builder(
              builder: (context) {
                final updatePromptPresented =
                    UpdatePromptNavigationScope.isPresentedOf(context);
                return EnvScope(
                  child: _ShortcutBindings(
                    enabled:
                        authenticatedOperationsAllowed &&
                        !updatePromptPresented,
                    child: routedApp,
                  ),
                );
              },
            );
            content = UpdatePromptOverlay(
              backButtonDispatcher: _router.backButtonDispatcher,
              canPresentPrompt: _canPresentUpdatePrompt(
                authComplete: authenticatedOperationsAllowed,
              ),
              child: content,
            );
            content = _AxiMotionPreferenceScope(
              lowMotion: state.lowMotion,
              child: content,
            );
            return content;
          },
        );

        return ScaffoldMessenger(
          child: _DisplayClock(
            zone: state.displayTimeZone,
            notifier: state.displayTimeZone.followsDevice ? _deviceClock : null,
            child: app,
          ),
        );
      },
    );
  }

  void _handleLifecycleResume() {
    _deviceClock.value = DateTime.now();
    if (!AndroidMessagingRuntime.instance.activityAttached.value) return;
    _restoreAndroidSystemUi();
    unawaited(context.read<HostedAccountService>().refresh());
    context.read<UpdateCubit>().refresh();
    fireAndForget(
      context.read<CalendarReminderController>().reconcile,
      operationName: 'CalendarReminderController.reconcileOnResume',
    );
    fireAndForget(
      () => context.read<NotificationRequestCubit>().handleLifecycleResume(),
      operationName: 'NotificationRequestCubit.handleLifecycleResume',
    );
    _syncSystemShareTargets(context, null);
    fireAndForget(
      _handleNotificationIntent,
      operationName: 'MaterialAxichat.handleNotificationIntentOnResume',
    );
    fireAndForget(
      _handleShareIntent,
      operationName: 'MaterialAxichat.handleShareIntentOnResume',
    );
  }

  void _restoreAndroidSystemUi() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final mode = context.read<SettingsCubit>().state.themeMode;
    final brightness = switch (mode) {
      ThemeMode.system => View.of(
        context,
      ).platformDispatcher.platformBrightness,
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
    };
    unawaited(SystemChrome.restoreSystemUIOverlays());
    SystemChrome.setSystemUIOverlayStyle(
      _systemUiOverlayStyleFor(
        brightness: brightness,
        backgroundColor: brightness == Brightness.dark
            ? MaterialAxichat._chatNeutrals.backgroundDark
            : MaterialAxichat._chatNeutrals.backgroundLight,
      ),
    );
  }

  void _updateDonationForeground(AppLifecycleState? state) {
    context.read<SettingsCubit>().setDonationForeground(
      state == AppLifecycleState.resumed &&
          AndroidMessagingRuntime.instance.activityAttached.value &&
          context.read<AuthenticationCubit>().state.allowsForegroundAccess,
    );
  }

  void _handleLifecycleStateChange(AppLifecycleState state) {
    _updateDonationForeground(state);
    if (state == AppLifecycleState.resumed) {
      context.read<ServiceAdvisoryCubit>().foregrounded();
      return;
    }
    context.read<ServiceAdvisoryCubit>().backgrounded();
  }

  void _handleActivityAttachment() {
    _updateDonationForeground(WidgetsBinding.instance.lifecycleState);
    if (AndroidMessagingRuntime.instance.activityAttached.value) {
      _router.refresh();
      unawaited(context.read<AuthenticationCubit>().restoreForegroundAccess());
      _handleLifecycleResume();
    }
  }

  Future<bool> _handleRuntimeShutdown() async {
    if (!mounted) return false;
    final host = AndroidMessagingRuntime.instance;
    return context.read<AuthenticationCubit>().suspendForHostShutdown(
      hasActivity: () => host.activityAttached.value,
    );
  }

  Future<void> _disposeRuntimeAfterHostShutdown() async {
    final locate = context.read;
    await locate<AuthenticationCubit>().close();
    await locate<ForegroundRuntimeController>().dispose();
    await locate<LinkedXmppAccountService>().close();
    await locate<EmailService>().close();
    await locate<XmppService>().close();
    await locate<CredentialStore>().close();
    await locate<SettingsCubit>().close();
    await HydratedBloc.storage.close();
    await NetworkAvailabilityService.instance.stop();
  }

  Future<AppExitResponse> _handleExitRequested() async {
    _exitCleanupFuture ??= _runExitCleanup();
    try {
      await _exitCleanupFuture!.timeout(_exitCleanupTimeout);
    } on TimeoutException catch (error, stackTrace) {
      _exitLogger.warning(
        'Timed out while preparing app exit; allowing termination.',
        error,
        stackTrace,
      );
    }
    return AppExitResponse.exit;
  }

  Future<void> _runExitCleanup() async {
    if (!mounted) return;

    context.read<SettingsCubit>().setDonationForeground(false);
    await _runExitStep('prepare authentication for exit', () {
      return context.read<AuthenticationCubit>().prepareForAppExit();
    });
    await _runExitStep('close linked XMPP account runtime', () {
      return context.read<LinkedXmppAccountService>().close();
    });
    await _runExitStep('stop email runtime', () {
      return context.read<EmailService>().close();
    });
    await _runExitStep('close XMPP runtime', () {
      return context.read<XmppService>().close();
    });
    await _runExitStep('close credential store', () {
      return context.read<CredentialStore>().close();
    });
    await _runExitStep('stop network availability listener', () {
      return NetworkAvailabilityService.instance.stop();
    });
  }

  Future<void> _runExitStep(
    String label,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on Object catch (error, stackTrace) {
      _exitLogger.warning('Failed to $label.', error, stackTrace);
    }
  }

  void _discardPendingNotificationIntent() {
    clearLaunchedNotification();
    _pendingNotificationIntent = null;
    _pendingNotificationChat = null;
    _notificationIntentAwaitingRoute = false;
  }

  Future<void> _discardAuthenticationIntents() async {
    _discardPendingNotificationIntent();
    _shareIntentAwaitingRoute = false;
    context.read<ComposerHandoffQueue>().clear();
    await context.read<ShareIntentCubit>().discardAll();
  }

  Future<void> _handleNotificationIntent() async {
    if (!AndroidMessagingRuntime.instance.activityAttached.value) return;
    if (!mounted || _notificationIntentHandling) return;
    final authenticationState = context.read<AuthenticationCubit>().state;
    if (!authenticationState.allowsForegroundAccess) {
      return;
    }
    _notificationIntentHandling = true;
    try {
      final launchIntent = _pendingNotificationIntent == null
          ? await _takePendingNotificationIntent()
          : null;
      _pendingNotificationIntent ??= launchIntent;
      if (!mounted ||
          !context.read<AuthenticationCubit>().state.allowsForegroundAccess) {
        return;
      }
      final xmppService = context.read<XmppService>();
      final chatsCubit = context.read<ChatsCubit>();
      final intent = _pendingNotificationIntent;
      if (intent != null) {
        final payload = intent.payload;
        final accountJid = xmppService.myJid;
        final codec = NotificationPayloadCodec.forAccount(accountJid);
        final epoch = xmppService.lifecycleEpoch;
        if (payload == null ||
            accountJid == null ||
            codec == null ||
            !codec.isChatPayload(payload)) {
          _pendingNotificationIntent = null;
          _pendingNotificationChat = null;
          if (payload != null && payload == codec?.emailInboxPayload) {
            _refreshEmailForNotificationOpen();
          }
          await _routeHomeForNotificationIntent();
          return;
        }
        final chatId = await xmppService.resolveNotificationPayload(payload);
        if (!mounted ||
            !context.read<AuthenticationCubit>().state.allowsForegroundAccess) {
          return;
        }
        if (_pendingNotificationIntent != intent) {
          return;
        }
        _pendingNotificationIntent = null;
        if (chatId != null &&
            accountJid == xmppService.myJid &&
            epoch == xmppService.lifecycleEpoch) {
          _pendingNotificationChat = (
            accountJid: accountJid,
            epoch: epoch,
            chatId: chatId,
          );
        } else {
          _pendingNotificationChat = null;
          await _routeHomeForNotificationIntent();
          return;
        }
      }
      final pendingChat = _pendingNotificationChat;
      if (pendingChat == null ||
          pendingChat.accountJid != xmppService.myJid ||
          pendingChat.epoch != xmppService.lifecycleEpoch) {
        _pendingNotificationChat = null;
        _notificationIntentAwaitingRoute = false;
        return;
      }
      if (!_isOnHomeRoute()) {
        _notificationIntentAwaitingRoute = true;
        _router.go(const HomeRoute().location);
        await Future<void>.delayed(Duration.zero);
        if (!mounted ||
            !_isOnHomeRoute() ||
            !context.read<AuthenticationCubit>().state.allowsForegroundAccess) {
          return;
        }
      }
      _notificationIntentAwaitingRoute = false;
      if (HomeRoute.screenKey.currentContext == null) {
        await WidgetsBinding.instance.endOfFrame;
      }
      final home = HomeRoute.screenKey.currentContext;
      if (!mounted ||
          home == null ||
          !home.mounted ||
          !context.read<AuthenticationCubit>().state.allowsForegroundAccess ||
          _pendingNotificationChat != pendingChat ||
          pendingChat.accountJid != xmppService.myJid ||
          pendingChat.epoch != xmppService.lifecycleEpoch ||
          !HomeScreen.revealChatsForIntent(home)) {
        return;
      }
      await chatsCubit.openChat(jid: pendingChat.chatId);
      if (_pendingNotificationChat == pendingChat) {
        _pendingNotificationChat = null;
      }
    } finally {
      _notificationIntentHandling = false;
      if (mounted &&
          _pendingNotificationIntent != null &&
          context.read<AuthenticationCubit>().state.allowsForegroundAccess) {
        scheduleMicrotask(_handleNotificationIntent);
      }
    }
  }

  Future<bool> _routeHomeForNotificationIntent() async {
    if (_isOnHomeRoute()) {
      _notificationIntentAwaitingRoute = false;
      return true;
    }
    _notificationIntentAwaitingRoute = true;
    _router.go(const HomeRoute().location);
    await Future<void>.delayed(Duration.zero);
    if (!mounted || !_isOnHomeRoute()) {
      return false;
    }
    _notificationIntentAwaitingRoute = false;
    return true;
  }

  void _refreshEmailForNotificationOpen() {
    fireAndForget(
      context.read<EmailService>().handleForegroundResumeNetworkAvailable,
      operationName: 'MaterialAxichat.notificationOpenEmailRefresh',
    );
  }

  void _handleNotificationTapPayload(String? payload) {
    if (!mounted) return;
    clearLaunchedNotification();
    _pendingNotificationIntent = (
      payload: _normalizedNotificationPayload(payload),
    );
    _pendingNotificationChat = null;
    if (context.read<AuthenticationCubit>().state
        is AuthenticationExplicitLogoutInProgress) {
      return;
    }
    fireAndForget(
      _handleNotificationIntent,
      operationName: 'MaterialAxichat.handleNotificationTapPayload',
    );
  }

  String? _normalizedNotificationPayload(String? payload) {
    final normalized = payload?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  Future<({String? payload})?> _takePendingNotificationIntent() async {
    final launch = await context
        .read<NotificationService>()
        .takeAppNotificationLaunch();
    return launch == null
        ? null
        : (payload: _normalizedNotificationPayload(launch.payload));
  }

  Future<void> _handleShareIntent() async {
    if (!AndroidMessagingRuntime.instance.activityAttached.value) return;
    if (!mounted) return;
    final locate = context.read;
    if (!locate<ShareIntentCubit>().state.hasPending) {
      _shareIntentAwaitingRoute = false;
      return;
    }
    if (!locate<AuthenticationCubit>().state.allowsForegroundAccess) {
      _shareIntentAwaitingRoute = false;
      return;
    }
    if (_isOnHomeRoute()) {
      _shareIntentAwaitingRoute = false;
      return;
    }
    if (_shareIntentAwaitingRoute) {
      return;
    }
    _shareIntentAwaitingRoute = true;
    _router.go(const HomeRoute().location);
  }

  void _syncSystemShareTargets(
    BuildContext context,
    Object? _, {
    bool force = false,
  }) {
    final locate = context.read;
    final shareTargetService = locate<SystemShareTargetService>();
    if (!locate<AuthenticationCubit>().state.allowsAuthenticatedOperations) {
      fireAndForget(
        shareTargetService.clearShareTargets,
        operationName: 'MaterialAxichat.clearSystemShareTargets',
        loggerName: 'MaterialAxichat',
      );
      return;
    }
    final chats = locate<ChatsCubit>().state.items;
    if (chats == null) {
      return;
    }
    final settings = locate<SettingsCubit>().state;
    final language = settings.language.locale;
    final locale =
        language ??
        resolveAppLocale(
          WidgetsBinding.instance.platformDispatcher.locales,
          AppLocalizations.supportedLocales,
        );
    final xmppService = locate<XmppService>();
    fireAndForget(
      () => shareTargetService.publishTargets(
        chats: List<Chat>.unmodifiable(chats),
        selfTitle: lookupAppLocalizations(locale).chatSelfTitle,
        smtpEnabled: settings.endpointConfig.smtpEnabled,
        loadAvatarBytes: (path) =>
            xmppService.resolveSafeAvatarBytes(avatarPath: path),
        force: force,
      ),
      operationName: 'MaterialAxichat.publishSystemShareTargets',
      loggerName: 'MaterialAxichat',
    );
  }

  String? get _matchedRouteLocation {
    if (_router.routerDelegate.currentConfiguration.isEmpty) {
      return null;
    }
    return _router.state.matchedLocation;
  }

  bool _isOnHomeRoute() {
    final homeLocation = const HomeRoute().location;
    final currentLocation = _router.routeInformationProvider.value.uri.path;
    final matchedLocation = _matchedRouteLocation;
    if (currentLocation == homeLocation || matchedLocation == homeLocation) {
      return true;
    }
    return false;
  }

  bool _canPresentUpdatePrompt({required bool authComplete}) {
    if (!authComplete) {
      return false;
    }
    final currentLocation = _router.routeInformationProvider.value.uri.path;
    final matchedLocation = _matchedRouteLocation;
    final currentRoute = resolveRouteLocation(currentLocation);
    final matchedRoute = matchedLocation == null || matchedLocation.isEmpty
        ? null
        : resolveRouteLocation(matchedLocation);
    final effectiveRoute = currentRoute ?? matchedRoute;
    return effectiveRoute?.authenticationRequired ?? true;
  }

  void _handleRouteChange() {
    if (!mounted) return;
    final currentLocation = _router.routeInformationProvider.value.uri.path;
    final matchedLocation = _matchedRouteLocation;
    final loginLocation = const LoginRoute().location;
    if (currentLocation != loginLocation && matchedLocation != loginLocation) {
      if (context.read<ServiceAdvisoryCubit>().state.placement ==
          ServiceAdvisoryPlacement.login) {
        context.read<ServiceAdvisoryCubit>().setPlacement(
          ServiceAdvisoryPlacement.hidden,
        );
      }
    }
    if (_notificationIntentAwaitingRoute && _isOnHomeRoute()) {
      if (_notificationIntentHandling) {
        return;
      }
      fireAndForget(
        _handleNotificationIntent,
        operationName: 'MaterialAxichat.handleNotificationIntentAfterRoute',
      );
    }
    if (!_shareIntentAwaitingRoute || !_isOnHomeRoute()) {
      return;
    }
    _shareIntentAwaitingRoute = false;
  }
}

class _AxiMotionPreferenceScope extends StatefulWidget {
  const _AxiMotionPreferenceScope({
    required this.lowMotion,
    required this.child,
  });

  final bool lowMotion;
  final Widget child;

  @override
  State<_AxiMotionPreferenceScope> createState() =>
      _AxiMotionPreferenceScopeState();
}

class _AxiMotionPreferenceScopeState extends State<_AxiMotionPreferenceScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAccessibilityFeatures() {
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AxiMotionPreferenceData(
    lowMotion: widget.lowMotion,
    platformReduceMotion: View.of(
      context,
    ).platformDispatcher.accessibilityFeatures.reduceMotion,
    child: widget.child,
  );
}

class _AxiMotionPreferenceData extends InheritedWidget {
  const _AxiMotionPreferenceData({
    required this.lowMotion,
    required this.platformReduceMotion,
    required super.child,
  });

  final bool lowMotion;
  final bool platformReduceMotion;

  @override
  bool updateShouldNotify(_AxiMotionPreferenceData oldWidget) {
    return lowMotion != oldWidget.lowMotion ||
        platformReduceMotion != oldWidget.platformReduceMotion;
  }
}

class _DisplayClock extends InheritedNotifier<ValueNotifier<DateTime>> {
  const _DisplayClock({
    required this.zone,
    required super.notifier,
    required super.child,
  });

  final DisplayTimeZone zone;

  @override
  bool updateShouldNotify(_DisplayClock oldWidget) => zone != oldWidget.zone;
}

extension ThemeExtension on BuildContext {
  DisplayTimeZone get displayTimeZone =>
      dependOnInheritedWidgetOfExactType<_DisplayClock>()?.zone ??
      watch<SettingsCubit?>()?.state.displayTimeZone ??
      const DisplayTimeZone.device();

  String compactTimestamp(DateTime timestamp, {DateTime? now}) {
    final localTimestamp = displayTimeZone.display(timestamp);
    final localNow = displayTimeZone.display(now ?? DateTime.now());
    final material = MaterialLocalizations.of(this);
    if (localTimestamp.year == localNow.year &&
        localTimestamp.month == localNow.month &&
        localTimestamp.day == localNow.day) {
      return material.formatTimeOfDay(
        TimeOfDay.fromDateTime(localTimestamp),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(this),
      );
    }
    return localTimestamp.year == localNow.year
        ? material.formatShortMonthDay(localTimestamp)
        : material.formatShortDate(localTimestamp);
  }

  String formatTimestamp(DateTime instant, {bool showOffset = false}) {
    final value = displayTimeZone.display(instant);
    final material = MaterialLocalizations.of(this);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(this),
    );
    return l10n.commonDateTimeLabel(
      material.formatMediumDate(value),
      showOffset
          ? '$time (${DisplayTimeZone.formatOffset(value.timeZoneOffset)})'
          : time,
    );
  }

  ThemeData get materialTheme => Theme.of(this);

  ShadColorScheme get colorScheme => ShadTheme.of(this).colorScheme;

  ShadTextTheme get textTheme => ShadTheme.of(this).textTheme;

  Brightness get brightness => ShadTheme.of(this).brightness;

  IconThemeData get iconTheme => IconTheme.of(this);

  BorderRadius get radius => BorderRadius.circular(radii.container);

  ChatThemeTokens get chatTheme =>
      Theme.of(this).extension<ChatThemeTokens>() ??
      AppTheme.tokens(brightness: Theme.of(this).brightness);

  AxiSpacing get spacing =>
      Theme.of(this).extension<AxiSpacing>() ?? axiSpacing;

  AxiSizing get sizing => Theme.of(this).extension<AxiSizing>() ?? axiSizing;

  AxiMotion get motion => Theme.of(this).extension<AxiMotion>() ?? axiMotion;

  bool get reducePlatformMotion =>
      MediaQuery.disableAnimationsOf(this) ||
      (dependOnInheritedWidgetOfExactType<_AxiMotionPreferenceData>()
              ?.platformReduceMotion ??
          View.maybeOf(
            this,
          )?.platformDispatcher.accessibilityFeatures.reduceMotion ??
          false);

  bool get reduceOrnamentalMotion =>
      dependOnInheritedWidgetOfExactType<_AxiMotionPreferenceData>()
              ?.lowMotion ==
          true ||
      reducePlatformMotion;

  Color get dialogBarrierColor =>
      Theme.of(this).dialogTheme.barrierColor ?? defaultDialogBarrierColor;

  AxiBorders get borders =>
      Theme.of(this).extension<AxiBorders>() ?? axiBorders;

  AxiRadii get radii => Theme.of(this).extension<AxiRadii>() ?? axiRadii;

  BorderSide get borderSide =>
      BorderSide(color: colorScheme.border, width: borders.width);
}

extension TargetPlatformExtension on TargetPlatform {
  bool get isApple =>
      this == TargetPlatform.macOS || this == TargetPlatform.iOS;

  bool get isMobile =>
      this == TargetPlatform.android || this == TargetPlatform.iOS;
}

class ToggleSearchIntent extends Intent {
  const ToggleSearchIntent();
}

class ToggleCalendarIntent extends Intent {
  const ToggleCalendarIntent();
}

class OpenFindActionIntent extends Intent {
  const OpenFindActionIntent();
}

class BlockWindowShortcuts extends StatelessWidget {
  const BlockWindowShortcuts({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      EnableShortcutIntent: DoNothingAction(),
      _SettingsIntent: DoNothingAction(),
      ComposeIntent: DoNothingAction(),
      ToggleSearchIntent: DoNothingAction(),
      OpenFindActionIntent: DoNothingAction(),
      ToggleCalendarIntent: DoNothingAction(),
    },
    child: child,
  );
}

class _ShortcutBindings extends StatelessWidget {
  const _ShortcutBindings({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final env = EnvScope.of(context);
    final bindings = Builder(
      builder: (context) => Shortcuts(
        shortcuts: enabled
            ? DesktopShortcuts.bindings(context, const {
                DesktopCommand.compose: ComposeIntent(),
              })
            : const {},
        child: child,
      ),
    );
    return FocusRegionTraversal(
      child: env.supportsDesktopShortcuts
          ? BlocProvider(
              create: (_) => DesktopShortcutsCubit(platform: env.platform),
              child: DesktopShortcutHost(child: bindings),
            )
          : bindings,
    );
  }
}

class _SettingsIntent extends Intent {
  const _SettingsIntent();
}

@visibleForTesting
class DesktopMenuRouterDelegate extends RouterDelegate<RouteMatchList> {
  DesktopMenuRouterDelegate(this.router);

  final GoRouter router;
  final GlobalKey _menuKey = GlobalKey();

  @override
  RouteMatchList get currentConfiguration =>
      router.routerDelegate.currentConfiguration;

  @override
  void addListener(VoidCallback listener) =>
      router.routerDelegate.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      router.routerDelegate.removeListener(listener);

  @override
  Future<void> setInitialRoutePath(RouteMatchList configuration) =>
      router.routerDelegate.setInitialRoutePath(configuration);

  @override
  Future<void> setRestoredRoutePath(RouteMatchList configuration) =>
      router.routerDelegate.setRestoredRoutePath(configuration);

  @override
  Future<void> setNewRoutePath(RouteMatchList configuration) =>
      router.routerDelegate.setNewRoutePath(configuration);

  @override
  Future<bool> popRoute() => router.routerDelegate.popRoute();

  @override
  Widget build(BuildContext context) =>
      BlocSelector<AuthenticationCubit, AuthenticationState, bool>(
        selector: (state) => state.allowsForegroundAccess,
        builder: (context, authenticatedOperationsAllowed) {
          final updatePromptPresented =
              UpdatePromptNavigationScope.isPresentedOf(context);
          return DesktopMenuShell(
            menuKey: _menuKey,
            actionsEnabled:
                authenticatedOperationsAllowed && !updatePromptPresented,
            homeActionsAvailable:
                currentConfiguration.isNotEmpty &&
                router.state.matchedLocation == const HomeRoute().location,
            onOpenSettings:
                authenticatedOperationsAllowed && !updatePromptPresented
                ? () => router.go(const ProfileRoute().location)
                : null,
            child: router.routerDelegate.build(context),
          );
        },
      );
}

@visibleForTesting
class DesktopMenuShell extends StatelessWidget {
  const DesktopMenuShell({
    super.key,
    required this.actionsEnabled,
    required this.homeActionsAvailable,
    required this.onOpenSettings,
    required this.child,
    this.menuKey,
  });

  final bool actionsEnabled;
  final Key? menuKey;
  final bool homeActionsAvailable;
  final VoidCallback? onOpenSettings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final env = EnvScope.maybeOf(context);
    if (env == null || !env.usesDesktopMenu) {
      return child;
    }
    if (kIsWeb || env.platform != TargetPlatform.macOS) {
      return child;
    }
    final l10n = AppLocalizations.of(context)!;
    final materialLocalizations = MaterialLocalizations.of(context);
    return ListenableBuilder(
      listenable: FocusManager.instance,
      child: Shortcuts(
        shortcuts: DesktopShortcuts.bindings(context, {
          if (actionsEnabled && onOpenSettings != null)
            DesktopCommand.settings: const _SettingsIntent(),
        }),
        child: Actions(
          actions: {
            _SettingsIntent: CallbackAction<_SettingsIntent>(
              onInvoke: (_) {
                onOpenSettings?.call();
                return null;
              },
            ),
          },
          child: child,
        ),
      ),
      builder: (context, content) {
        final focus = FocusManager.instance.primaryFocus;
        final target = focus?.context;
        final blocked =
            focus?.isTextInputFocused == true ||
            (target != null &&
                target.mounted &&
                (ModalRoute.of(target) is PopupRoute ||
                    Actions.maybeFind<Intent>(
                          target,
                          intent: const ComposeIntent(),
                        )
                        is DoNothingAction));
        SingleActivator? shortcut(DesktopCommand command) =>
            blocked ? null : DesktopShortcuts.hint(context, command);
        return PlatformMenuBar(
          key: menuKey,
          menus: <PlatformMenuItem>[
            PlatformMenu(
              label: l10n.appTitle,
              menus: <PlatformMenuItem>[
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.about,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.about,
                  ),
                if (actionsEnabled && onOpenSettings != null)
                  PlatformMenuItem(
                    label: l10n.desktopMenuSettings,
                    shortcut: shortcut(DesktopCommand.settings),
                    onSelected: onOpenSettings,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.servicesSubmenu,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.servicesSubmenu,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.hide,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hide,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.hideOtherApplications,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hideOtherApplications,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.showAllApplications,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.showAllApplications,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.quit,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.quit,
                  ),
              ],
            ),
            if (actionsEnabled && homeActionsAvailable)
              PlatformMenu(
                label: l10n.desktopMenuFile,
                menus: <PlatformMenuItem>[
                  PlatformMenuItem(
                    label: l10n.composeTitle,
                    shortcut: shortcut(DesktopCommand.compose),
                    onSelectedIntent: const ComposeIntent(),
                  ),
                ],
              ),
            PlatformMenu(
              label: l10n.desktopMenuEdit,
              menus: <PlatformMenuItem>[
                PlatformMenuItemGroup(
                  members: <PlatformMenuItem>[
                    PlatformMenuItem(
                      label: l10n.commonUndo,
                      shortcut: focus?.isTextInputFocused == true
                          ? const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              meta: true,
                            )
                          : null,
                      onSelectedIntent: const UndoTextIntent(
                        SelectionChangedCause.keyboard,
                      ),
                    ),
                    PlatformMenuItem(
                      label: l10n.commonRedo,
                      shortcut: focus?.isTextInputFocused == true
                          ? const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              shift: true,
                              meta: true,
                            )
                          : null,
                      onSelectedIntent: const RedoTextIntent(
                        SelectionChangedCause.keyboard,
                      ),
                    ),
                  ],
                ),
                PlatformMenuItemGroup(
                  members: <PlatformMenuItem>[
                    PlatformMenuItem(
                      label: materialLocalizations.cutButtonLabel,
                      shortcut: const SingleActivator(
                        LogicalKeyboardKey.keyX,
                        meta: true,
                      ),
                      onSelectedIntent: const CopySelectionTextIntent.cut(
                        SelectionChangedCause.keyboard,
                      ),
                    ),
                    PlatformMenuItem(
                      label: materialLocalizations.copyButtonLabel,
                      shortcut: const SingleActivator(
                        LogicalKeyboardKey.keyC,
                        meta: true,
                      ),
                      onSelectedIntent: CopySelectionTextIntent.copy,
                    ),
                    PlatformMenuItem(
                      label: materialLocalizations.pasteButtonLabel,
                      shortcut: const SingleActivator(
                        LogicalKeyboardKey.keyV,
                        meta: true,
                      ),
                      onSelectedIntent: const PasteTextIntent(
                        SelectionChangedCause.keyboard,
                      ),
                    ),
                    PlatformMenuItem(
                      label: l10n.commonDelete,
                      onSelectedIntent: const DeleteCharacterIntent(
                        forward: false,
                      ),
                    ),
                    PlatformMenuItem(
                      label: materialLocalizations.selectAllButtonLabel,
                      shortcut: const SingleActivator(
                        LogicalKeyboardKey.keyA,
                        meta: true,
                      ),
                      onSelectedIntent: const SelectAllTextIntent(
                        SelectionChangedCause.keyboard,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            PlatformMenu(
              label: l10n.desktopMenuView,
              menus: <PlatformMenuItem>[
                if (actionsEnabled &&
                    homeActionsAvailable) ...<PlatformMenuItem>[
                  PlatformMenuItem(
                    label: l10n.commonSearch,
                    shortcut: shortcut(DesktopCommand.search),
                    onSelectedIntent: const ToggleSearchIntent(),
                  ),
                  if (env.supportsDesktopShortcuts)
                    PlatformMenuItem(
                      label: l10n.homeRailCalendar,
                      shortcut: shortcut(DesktopCommand.calendar),
                      onSelectedIntent: const ToggleCalendarIntent(),
                    ),
                ],
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.toggleFullScreen,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.toggleFullScreen,
                  ),
              ],
            ),
            PlatformMenu(
              label: l10n.desktopMenuWindow,
              menus: <PlatformMenuItem>[
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.minimizeWindow,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.minimizeWindow,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.zoomWindow,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.zoomWindow,
                  ),
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.arrangeWindowsInFront,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.arrangeWindowsInFront,
                  ),
              ],
            ),
          ],
          child: content!,
        );
      },
    );
  }
}

class AxiDragScrollBehavior extends MaterialScrollBehavior {
  const AxiDragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => defaultTargetPlatform.isMobile
      ? <PointerDeviceKind>{...super.dragDevices, PointerDeviceKind.mouse}
      : super.dragDevices;
}

SystemUiOverlayStyle _systemUiOverlayStyleFor({
  required Brightness brightness,
  required Color backgroundColor,
}) {
  final isDark = brightness == Brightness.dark;
  final baseStyle = isDark
      ? SystemUiOverlayStyle.light
      : SystemUiOverlayStyle.dark;
  final iconBrightness = isDark ? Brightness.light : Brightness.dark;
  return baseStyle.copyWith(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: iconBrightness,
    statusBarBrightness: brightness,
    systemNavigationBarColor: backgroundColor,
    systemNavigationBarIconBrightness: iconBrightness,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  );
}
