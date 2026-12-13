// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/chat/bloc/chat_bloc.dart';
import 'package:axichat/src/chat/view/chat.dart';
import 'package:axichat/src/chat/view/chat_session_providers.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ArchivedChatScreen extends StatelessWidget {
  const ArchivedChatScreen({
    super.key,
    required this.locate,
    required this.chatId,
  });

  final T Function<T>() locate;
  final String chatId;

  @override
  Widget build(BuildContext context) {
    final settings = locate<SettingsCubit>().state;
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: locate<ProfileCubit>()),
        BlocProvider.value(value: locate<BlocklistCubit>()),
        if (locate<CalendarStorageManager>().isAuthStorageReady)
          BlocProvider.value(value: locate<CalendarBloc>()),
      ],
      child: ChatSessionProviders(
        key: ValueKey(chatId),
        chatId: chatId,
        sessionMode: ChatSessionMode.archive,
        settings: settings,
        emailService: null,
        locate: locate,
        child: const _ArchivedChatBody(),
      ),
    );
  }
}

class _ArchivedChatBody extends StatelessWidget {
  const _ArchivedChatBody();

  @override
  Widget build(BuildContext context) {
    final active =
        TickerMode.valuesOf(context).enabled &&
        AxiRouteVisibility.isCurrentOf(context);
    return Scaffold(
      body: SafeArea(
        child: Chat(
          loadingTitle: context.l10n.chatsArchiveTitle,
          onClose: () => Navigator.of(context).maybePop(),
          readOnly: true,
          active: active,
          calendarSurfaceActive: active,
          syncWithOpenChatRoute: false,
        ),
      ),
    );
  }
}
