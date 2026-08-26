// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/chat/bloc/chat_bloc.dart';
import 'package:axichat/src/chat/bloc/chat_search_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ChatSessionProviders extends StatelessWidget {
  const ChatSessionProviders({
    super.key,
    required this.chatId,
    required this.settings,
    required this.emailService,
    required this.locate,
    required this.child,
    this.sessionMode = ChatSessionMode.live,
  });

  final String chatId;
  final SettingsState settings;
  final EmailService? emailService;
  final T Function<T>() locate;
  final Widget child;
  final ChatSessionMode sessionMode;

  ChatSettingsSnapshot get _settingsSnapshot => ChatSettingsSnapshot(
    language: settings.language,
    chatReadReceipts: settings.chatReadReceipts,
    emailReadReceipts: settings.emailReadReceipts,
    shareTokenSignatureEnabled: settings.shareTokenSignatureEnabled,
    autoLoadEmailImages: settings.autoLoadEmailImages,
    autoDownloadImages: settings.autoDownloadImages,
    autoDownloadVideos: settings.autoDownloadVideos,
    autoDownloadDocuments: settings.autoDownloadDocuments,
    autoDownloadArchives: settings.autoDownloadArchives,
  );

  @override
  Widget build(BuildContext context) {
    final xmppService = locate<XmppService>();
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => ChatBloc(
            chatId: chatId,
            sessionMode: sessionMode,
            messageService: xmppService,
            chatsService: xmppService,
            mucService: xmppService,
            notificationService: locate<NotificationService>(),
            linkedXmppAccountService: sessionMode.allowsRemoteActivity
                ? locate<LinkedXmppAccountService>()
                : null,
            emailService: emailService,
            settings: _settingsSnapshot,
          ),
        ),
        BlocProvider(
          create: (_) => ChatSearchCubit(
            chatId: chatId,
            messageService: xmppService,
            allowRemoteSearch: sessionMode.allowsRemoteActivity,
            emailService: sessionMode.allowsRemoteActivity
                ? emailService
                : null,
          ),
        ),
        BlocProvider(
          create: (_) => FoldersCubit(
            xmppService: xmppService,
            chatId: chatId,
            allowMutations: sessionMode.allowsRemoteActivity,
          ),
        ),
      ],
      child: Builder(
        builder: (context) =>
            BlocListener<AuthenticationCubit, AuthenticationState>(
              listenWhen: (previous, current) {
                return switch ((previous, current)) {
                  (
                    AuthenticationComplete(
                      externalEmailAccounts: final previousAccounts,
                    ),
                    AuthenticationComplete(
                      externalEmailAccounts: final currentAccounts,
                    ),
                  ) =>
                    previousAccounts.accounts != currentAccounts.accounts ||
                        previousAccounts.externalSendingAvailable !=
                            currentAccounts.externalSendingAvailable,
                  (AuthenticationComplete(), _) ||
                  (_, AuthenticationComplete()) => true,
                  _ => false,
                };
              },
              listener: (context, _) {
                context.read<ChatBloc>().add(
                  const ChatEmailAccountSnapshotUpdated(),
                );
              },
              child: child,
            ),
      ),
    );
  }
}
