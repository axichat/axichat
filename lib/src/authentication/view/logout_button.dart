// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/view/compose_window.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/routes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key});

  static String title(AppLocalizations l10n) => l10n.authLogoutTitle;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    return BlocBuilder<AuthenticationCubit, AuthenticationState>(
      builder: (context, state) {
        return AxiIconButton(
          semanticLabel: context.l10n.authLogoutTitle,
          tooltip: context.l10n.authLogoutTitle,
          iconData: LucideIcons.logOut,
          onPressed:
              !state.allowsAuthenticatedOperations ||
                  state is AuthenticationPasswordChangeInProgress ||
                  state is AuthenticationUnregisterInProgress
              ? null
              : () {
                  final authentication = locate<AuthenticationCubit>();
                  final windows = locate<ComposeWindowCubit>();
                  showFadeScaleDialog<void>(
                    context: context,
                    builder: (dialogContext) => BlocProvider.value(
                      value: authentication,
                      child: _LogoutDialog(
                        onLogout: () async {
                          if (windows.state.windows.isNotEmpty) {
                            Navigator.of(dialogContext).pop();
                            const HomeRoute().go(context);
                            await WidgetsBinding.instance.endOfFrame;
                            final host =
                                ComposeWindowOverlay.hostKey.currentState;
                            if (host == null || !await host.closeAll()) return;
                          }
                          await authentication.logout(
                            severity: LogoutSeverity.normal,
                          );
                        },
                      ),
                    ),
                  );
                },
        );
      },
    );
  }
}

class _LogoutDialog extends StatelessWidget {
  const _LogoutDialog({required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      listener: (context, state) {
        if (state is AuthenticationNone && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) {
        final loading = state is AuthenticationExplicitLogoutInProgress;
        return AxiInputDialog(
          title: Text(LogoutButton.title(context.l10n)),
          content: Text(
            loading
                ? context.l10n.authLogoutInProgressDescription
                : context.l10n.authLogoutNormalDescription,
            style: context.textTheme.small,
          ),
          callbackText: context.l10n.authLogoutTitle,
          cancelLabel: context.l10n.commonGoBack,
          callback:
              !state.allowsAuthenticatedOperations ||
                  state is AuthenticationPasswordChangeInProgress ||
                  state is AuthenticationUnregisterInProgress
              ? null
              : onLogout,
          loading: loading,
          canPop: !loading,
          showCloseButton: !loading,
        );
      },
    );
  }
}
