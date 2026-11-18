// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/view/avatar_editor_screen.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/blocklist/view/blocklist_screen.dart';
import 'package:axichat/src/chats/view/archives_screen.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/view/change_password_form.dart';
import 'package:axichat/src/authentication/view/unregister_form.dart';
import 'package:axichat/src/attachments/view/attachment_gallery_screen.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/email/bloc/email_contact_import_cubit.dart';
import 'package:axichat/src/email/bloc/email_encryption_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/email/view/external_email_accounts.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_export_cubit.dart';
import 'package:axichat/src/profile/bloc/linked_xmpp_accounts_cubit.dart';
import 'package:axichat/src/profile/view/linked_xmpp_accounts.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/settings/view/account_recovery_settings.dart';
import 'package:axichat/src/settings/view/settings_controls.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/update/view/update_prompt.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/authentication/view/logout_button.dart';

enum ProfilePage {
  main,
  accountRecovery,
  attachments,
  avatar,
  blocklist,
  archives,
  changePassword,
  delete,
  externalEmailAccounts,
  linkedXmppAccounts,
}

ConnectionState _xmppStateFor(
  ConnectivityState state, {
  required bool demoOffline,
}) {
  if (demoOffline) return ConnectionState.connected;
  return switch (state) {
    ConnectivityConnected() => ConnectionState.connected,
    ConnectivityConnecting() => ConnectionState.connecting,
    ConnectivityError() => ConnectionState.error,
    ConnectivityNotConnected() => ConnectionState.notConnected,
  };
}

EmailSyncState _emailStateFor(
  ConnectivityState state, {
  required bool demoOffline,
}) {
  if (demoOffline) return const EmailSyncState.ready();
  return state.emailState;
}

const Curve _profileFadeCurve = Curves.easeInOutCubic;

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.initialPage = ProfilePage.main});

  final ProfilePage initialPage;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final endpointConfig = context.watch<SettingsCubit>().state.endpointConfig;
    final emailEnabled = endpointConfig.smtpEnabled;
    final emailService = locate<EmailService>();
    final EmailService? activeEmailService = emailEnabled ? emailService : null;
    final principalJid = locate<XmppService>().myJid;
    final linkedXmppAccountsAvailable =
        endpointConfig.xmppEnabled && principalJid != null;
    return RepositoryProvider.value(
      value: locate<Capability>(),
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: locate<ProfileCubit>()),
          BlocProvider.value(value: locate<ConnectivityCubit>()),
          BlocProvider(
            create: (context) =>
                EmailContactImportCubit(emailService: emailService),
          ),
          BlocProvider(
            create: (context) =>
                EmailEncryptionCubit(emailService: emailService)
                  ..refreshActiveAccount(),
          ),
          BlocProvider.value(value: locate<SettingsCubit>()),
          BlocProvider.value(value: locate<AuthenticationCubit>()),
          BlocProvider(
            create: (context) => ProfileExportCubit(
              xmppService: locate<XmppService>(),
              emailService: activeEmailService,
            ),
          ),
          if (linkedXmppAccountsAvailable)
            BlocProvider(
              create: (context) => LinkedXmppAccountsCubit(
                service: locate<LinkedXmppAccountService>(),
                principalJid: principalJid,
              ),
            ),
        ],
        child: _ProfileBody(
          locate: locate,
          onVisibilityChanged: locate<ProfileCubit>().setProfileVisible,
          initialPage: switch (initialPage) {
            ProfilePage.linkedXmppAccounts when !linkedXmppAccountsAvailable =>
              ProfilePage.main,
            ProfilePage.externalEmailAccounts when !emailEnabled =>
              ProfilePage.main,
            _ => initialPage,
          },
          linkedXmppAccountsAvailable: linkedXmppAccountsAvailable,
        ),
      ),
    );
  }
}

class _ProfileBody extends StatefulWidget {
  const _ProfileBody({
    required this.locate,
    required this.onVisibilityChanged,
    required this.initialPage,
    required this.linkedXmppAccountsAvailable,
  });

  final T Function<T>() locate;
  final ValueChanged<bool> onVisibilityChanged;
  final ProfilePage initialPage;
  final bool linkedXmppAccountsAvailable;

  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody>
    with AxiVisibilityState<_ProfileBody> {
  String? _applicationVersion;

  var _profileRoute = ProfilePage.main;
  final GlobalKey<NavigatorState> _profileNavigatorKey =
      GlobalKey<NavigatorState>();
  final GlobalKey _settingsScrollKey = GlobalKey();
  final ScrollController _settingsScrollController = ScrollController();
  final ValueNotifier<double> _settingsScrollOffset = ValueNotifier<double>(0);
  final SettingsSectionAnchors _settingsAnchors = SettingsSectionAnchors();

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.locate<SettingsCubit>().verifyEmailSenderDisplayNameApplication(),
    );
    _profileRoute = widget.initialPage;
    _getApplicationVersion();
  }

  @override
  void didUpdateWidget(_ProfileBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPage != widget.initialPage) {
      _setRoute(widget.initialPage);
    }
  }

  Future<void> _getApplicationVersion() async {
    final result = (await PackageInfo.fromPlatform()).version;
    if (!mounted) {
      return;
    }
    setState(() {
      _applicationVersion = result;
    });
  }

  void _setRoute(ProfilePage route) {
    if (_profileRoute == route) {
      return;
    }
    setState(() {
      _profileRoute = route;
    });
  }

  void _popSubpage() {
    final navigator = _profileNavigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) {
      return;
    }
    navigator.pop<void>();
  }

  void _handlePageRemoved(Page<Object?> page) {
    if (!mounted ||
        _profileRoute == ProfilePage.main ||
        page.key != ValueKey<ProfilePage>(_profileRoute)) {
      return;
    }
    setState(() {
      _profileRoute = ProfilePage.main;
    });
  }

  @override
  void onAxiVisibilityChanged(bool visible) =>
      widget.onVisibilityChanged(visible);

  @override
  void dispose() {
    widget.onVisibilityChanged(false);
    _settingsScrollController.dispose();
    _settingsScrollOffset.dispose();
    _settingsAnchors.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, profileState) {
        return BlocBuilder<ConnectivityCubit, ConnectivityState>(
          builder: (context, connectivityState) {
            final colors = context.colorScheme;
            final spacing = context.spacing;
            final sizing = context.sizing;
            final demoOffline = connectivityState.demoOffline;
            final profileSidebarColor = colors.background;
            final showingProfileSubpage = _profileRoute != ProfilePage.main;
            final subpage = switch (_profileRoute) {
              ProfilePage.main => null,
              ProfilePage.avatar => AvatarEditorScreen(
                locate: widget.locate,
                onBack: _popSubpage,
              ),
              ProfilePage.blocklist => BlocProvider.value(
                value: widget.locate<BlocklistCubit>(),
                child: const BlocklistScreen(),
              ),
              ProfilePage.archives => ArchivesScreen(locate: widget.locate),
              ProfilePage.accountRecovery => const _ProfileFormPage(
                child: AccountRecoverySettingsPage(active: true),
              ),
              ProfilePage.attachments => AttachmentGalleryScreen(
                locate: widget.locate,
                onBack: _popSubpage,
              ),
              ProfilePage.changePassword => const _ProfileFormPage(
                child: ChangePasswordForm(),
              ),
              ProfilePage.delete => const _ProfileFormPage(
                child: UnregisterForm(),
              ),
              ProfilePage.externalEmailAccounts => ExternalEmailAccountsPage(
                pageBuilder: (title, body) => _ProfilePageScaffold(
                  title: title,
                  onBack: _popSubpage,
                  demoOffline: demoOffline,
                  backgroundColor: profileSidebarColor,
                  body: SafeArea(
                    top: false,
                    child: _ProfileFormPage(
                      padding: EdgeInsets.symmetric(
                        vertical: context.designMode.isRefined
                            ? spacing.l
                            : spacing.m,
                      ),
                      child: body,
                    ),
                  ),
                ),
              ),
              ProfilePage.linkedXmppAccounts => LinkedXmppAccountsPage(
                pageBuilder: (title, body) => _ProfilePageScaffold(
                  title: title,
                  onBack: _popSubpage,
                  demoOffline: demoOffline,
                  backgroundColor: profileSidebarColor,
                  body: SafeArea(
                    top: false,
                    child: _ProfileFormPage(child: body),
                  ),
                ),
              ),
            };
            final Widget mainPage = _ProfilePageScaffold(
              demoOffline: demoOffline,
              backgroundColor: profileSidebarColor,
              body: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final profileWideLayoutMinWidth =
                        sizing.profileWideSidebarMaxWidth +
                        sizing.profileWideSettingsMinWidth +
                        spacing.m +
                        (spacing.l * 2);
                    return _ProfileMainView(
                      isWideLayout:
                          constraints.maxWidth >= profileWideLayoutMinWidth,
                      connectivityState: connectivityState,
                      demoOffline: demoOffline,
                      applicationVersion: _applicationVersion,
                      githubStarCount: profileState.githubStarCount,
                      sidebarColor: profileSidebarColor,
                      settingsScrollKey: _settingsScrollKey,
                      settingsAnchors: _settingsAnchors,
                      settingsScrollController: _settingsScrollController,
                      settingsScrollOffset: _settingsScrollOffset,
                      linkedXmppAccountsAvailable:
                          widget.linkedXmppAccountsAvailable,
                      locate: widget.locate,
                      onNavigate: _setRoute,
                    );
                  },
                ),
              ),
            );
            final Widget? routedSubpage = subpage == null
                ? null
                : {
                    ProfilePage.attachments,
                    ProfilePage.avatar,
                    ProfilePage.blocklist,
                    ProfilePage.archives,
                    ProfilePage.linkedXmppAccounts,
                    ProfilePage.externalEmailAccounts,
                  }.contains(_profileRoute)
                ? subpage
                : _ProfilePageScaffold(
                    onBack: _popSubpage,
                    demoOffline: demoOffline,
                    backgroundColor: profileSidebarColor,
                    body: SafeArea(top: false, child: subpage),
                  );
            return Stack(
              fit: StackFit.expand,
              children: [
                NavigatorPopHandler<void>(
                  enabled: showingProfileSubpage,
                  onPopWithResult: (_) => _popSubpage(),
                  child: Navigator(
                    key: _profileNavigatorKey,
                    onDidRemovePage: _handlePageRemoved,
                    pages: <Page<void>>[
                      MaterialPage<void>(
                        key: const ValueKey<ProfilePage>(ProfilePage.main),
                        child: mainPage,
                      ),
                      if (routedSubpage != null)
                        AxiPage<void>(
                          key: ValueKey<ProfilePage>(_profileRoute),
                          child: routedSubpage,
                        ),
                    ],
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left:
                            context.spacing.m +
                            MediaQuery.viewPaddingOf(context).left,
                        right:
                            context.spacing.m +
                            MediaQuery.viewPaddingOf(context).right,
                        bottom:
                            context.spacing.l +
                            math.max(
                              MediaQuery.viewInsetsOf(context).bottom,
                              MediaQuery.viewPaddingOf(context).bottom,
                            ),
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: context.sizing.menuMaxWidth,
                        ),
                        child: const SingleChildScrollView(
                          primary: false,
                          reverse: true,
                          hitTestBehavior: HitTestBehavior.translucent,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              OperationOverlay(
                                padding: EdgeInsets.zero,
                                embeddedInScrollView: true,
                              ),
                              EmailHistoryImportOperationOverlay(inline: true),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ProfilePageScaffold extends StatelessWidget {
  const _ProfilePageScaffold({
    required this.demoOffline,
    required this.backgroundColor,
    required this.body,
    this.onBack,
    this.title,
  });

  final String? title;
  final bool demoOffline;
  final Color backgroundColor;
  final Widget body;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final hideLogoutButton = context.select<AuthenticationCubit, bool>(
      (cubit) => cubit.passwordWasSkipped,
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: onBack == null
            ? null
            : sizing.iconButtonTapTarget + spacing.m,
        leading: onBack == null
            ? null
            : Padding(
                padding: EdgeInsets.only(left: spacing.m),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: sizing.iconButtonSize,
                    height: sizing.iconButtonSize,
                    child: AxiIconButton.ghost(
                      iconData: LucideIcons.arrowLeft,
                      semanticLabel: context.l10n.commonBack,
                      tooltip: context.l10n.commonBack,
                      onPressed: onBack,
                    ),
                  ),
                ),
              ),
        title: AxiSelectionArea(
          child: Text(
            title ?? context.l10n.settingsButtonLabel,
            style: context.pageTitleTextStyle,
          ),
        ),
        centerTitle: false,
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: context.borderSide),
        actions: [
          if (onBack == null && !hideLogoutButton)
            Padding(
              padding: EdgeInsets.only(right: spacing.m),
              child: const LogoutButton(),
            ),
          if (kEnableDemoChats && demoOffline)
            Padding(
              padding: EdgeInsets.only(right: spacing.m),
              child: AxiIconButton.ghost(
                iconData: LucideIcons.refreshCcw,
                semanticLabel: context.l10n.commonRetry,
                tooltip: context.l10n.commonRetry,
                onPressed: () async => await context
                    .read<ConnectivityCubit>()
                    .resetDemoInteractivePhase(),
              ),
            ),
        ],
      ),
      body: body,
    );
  }
}

class _ProfileMainView extends StatelessWidget {
  const _ProfileMainView({
    required this.isWideLayout,
    required this.connectivityState,
    required this.demoOffline,
    required this.applicationVersion,
    required this.githubStarCount,
    required this.sidebarColor,
    required this.settingsScrollKey,
    required this.settingsAnchors,
    required this.settingsScrollController,
    required this.settingsScrollOffset,
    required this.linkedXmppAccountsAvailable,
    required this.locate,
    required this.onNavigate,
  });

  final bool isWideLayout;
  final ConnectivityState connectivityState;
  final bool demoOffline;
  final String? applicationVersion;
  final int? githubStarCount;
  final Color sidebarColor;
  final Key settingsScrollKey;
  final SettingsSectionAnchors settingsAnchors;
  final ScrollController settingsScrollController;
  final ValueNotifier<double> settingsScrollOffset;
  final bool linkedXmppAccountsAvailable;
  final T Function<T>() locate;
  final ValueChanged<ProfilePage> onNavigate;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final emailEnabled = context
        .watch<SettingsCubit>()
        .state
        .endpointConfig
        .smtpEnabled;
    final card = _ProfileCardSection(
      connectivityState: connectivityState,
      demoOffline: demoOffline,
      isWideLayout: isWideLayout,
      locate: locate,
      onNavigate: onNavigate,
    );
    final settings = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical) {
          settingsScrollOffset.value = notification.metrics.pixels;
        }
        return false;
      },
      child: SingleChildScrollView(
        key: settingsScrollKey,
        controller: settingsScrollController,
        padding: isWideLayout
            ? EdgeInsets.only(top: spacing.m)
            : EdgeInsets.zero,
        child: FocusTraversalGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isWideLayout) ...[
                ColoredBox(
                  color: sidebarColor,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.s,
                      vertical: spacing.s,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: sizing.profileCompactMaxWidth,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _ProfileStatusHeader(),
                            SizedBox(height: spacing.s),
                            card,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: spacing.s),
              ],
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: isWideLayout
                      ? BoxConstraints(
                          minWidth: sizing.profileWideSettingsMinWidth,
                          maxWidth: sizing.profileCompactMaxWidth,
                        )
                      : const BoxConstraints(),
                  child: _SettingsPanel(
                    showTopDivider: !isWideLayout,
                    isWideLayout: isWideLayout,
                    applicationVersion: applicationVersion,
                    githubStarCount: githubStarCount,
                    anchors: settingsAnchors,
                    linkedXmppAccountsAvailable: linkedXmppAccountsAvailable,
                    locate: locate,
                    onNavigate: onNavigate,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!isWideLayout) {
      return settings;
    }
    final sidebarPadding = EdgeInsets.symmetric(
      horizontal: spacing.l,
      vertical: spacing.m,
    );
    final jumpMenuPadding = EdgeInsetsDirectional.only(
      start: spacing.l,
      end: spacing.l,
      top: spacing.m,
      bottom: spacing.m,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: sizing.profileWideSidebarMaxWidth,
            minWidth: sizing.profileWideSidebarMinWidth,
          ),
          child: ColoredBox(
            color: sidebarColor,
            child: FocusTraversalGroup(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: sidebarPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _ProfileStatusHeader(),
                          SizedBox(height: spacing.m),
                          card,
                          SizedBox(height: spacing.s),
                        ],
                      ),
                    ),
                    ShadSeparator.horizontal(
                      thickness: context.borderSide.width,
                      color: context.colorScheme.border,
                    ),
                    Padding(
                      padding: jumpMenuPadding,
                      child: _SettingsJumpMenu(
                        anchors: settingsAnchors,
                        emailEnabled: emailEnabled,
                        scrollOffsetListenable: settingsScrollOffset,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          width: context.borderSide.width,
          color: context.colorScheme.border,
        ),
        Expanded(child: settings),
      ],
    );
  }
}

class _ProfileCardSection extends StatelessWidget {
  const _ProfileCardSection({
    required this.connectivityState,
    required this.demoOffline,
    required this.isWideLayout,
    required this.locate,
    required this.onNavigate,
  });

  final ConnectivityState connectivityState;
  final bool demoOffline;
  final bool isWideLayout;
  final T Function<T>() locate;
  final ValueChanged<ProfilePage> onNavigate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, profileState) {
        final ConnectionState connectionState = _xmppStateFor(
          connectivityState,
          demoOffline: demoOffline,
        );
        final usernameStyle = context.textTheme.large.copyWith(
          fontWeight: FontWeight.w700,
          color: context.colorScheme.foreground,
        );
        final subtitleStyle = context.textTheme.muted.copyWith(
          color: context.colorScheme.mutedForeground,
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            final spacing = context.spacing;
            final sizing = context.sizing;
            final headerSpacing = spacing.m;
            final bool wideCard =
                isWideLayout &&
                constraints.maxWidth >= sizing.composeWindowMinWidth;
            final double statusFieldMaxWidth = wideCard
                ? sizing.profileHeaderWideMaxWidth
                : sizing.profileHeaderCompactMaxWidth;
            final header = Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: statusFieldMaxWidth),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _EditableAvatarButton(
                      onTap: () => onNavigate(ProfilePage.avatar),
                    ),
                    SizedBox(width: headerSpacing),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Hero(
                            tag: 'title',
                            child: Material(
                              color: Colors.transparent,
                              child: Text(
                                profileState.username,
                                style: usernameStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          SizedBox(height: spacing.xs),
                          SelectionArea(
                            child: AxiTooltip(
                              builder: (_) => ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: sizing.menuMaxWidth,
                                ),
                                child: Text(
                                  l10n.profileJidDescription,
                                  textAlign: TextAlign.left,
                                ),
                              ),
                              child: Hero(
                                tag: 'subtitle',
                                child: Material(
                                  color: Colors.transparent,
                                  child: Text(
                                    profileState.jid,
                                    style: subtitleStyle,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
            final Widget profileCard = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s,
              children: [
                header,
                SizedBox(height: spacing.s),
                Align(
                  alignment: Alignment.center,
                  child: ConnectionStatusIndicators(
                    xmppState: connectionState,
                    emailState: _emailStateFor(
                      connectivityState,
                      demoOffline: demoOffline,
                    ),
                    emailEnabled: demoOffline
                        ? true
                        : connectivityState.emailEnabled,
                    networkUnavailable: connectivityState.isNetworkUnavailable,
                    showTransportLabels: true,
                  ),
                ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s,
              children: [profileCard],
            );
          },
        );
      },
    );
  }
}

class _ProfileStatusHeader extends StatelessWidget {
  const _ProfileStatusHeader();

  @override
  Widget build(BuildContext context) => const UpdateStatusBanner();
}

class _EditableAvatarButton extends StatefulWidget {
  const _EditableAvatarButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_EditableAvatarButton> createState() => _EditableAvatarButtonState();
}

class _EditableAvatarButtonState extends State<_EditableAvatarButton> {
  bool _hovered = false;
  bool _focused = false;
  final AxiTapBounceController _bounceController = AxiTapBounceController();

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final motion = context.motion;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final overlayVisible = _hovered || _focused;
    final avatarSize = sizing.iconButtonTapTarget + spacing.s;
    final overlayTint = colors.background.withValues(
      alpha: motion.tapFocusAlpha + motion.tapHoverAlpha,
    );
    final Duration pressDuration = Duration(
      milliseconds:
          (baseAnimationDuration.inMilliseconds *
                  motion.iconButtonPressDurationFactor)
              .round(),
    );
    final Duration releaseDuration = Duration(
      milliseconds:
          (baseAnimationDuration.inMilliseconds *
                  motion.iconButtonReleaseDurationFactor)
              .round(),
    );
    return AxiButtonInteraction(
      enabled: true,
      busy: false,
      semanticLabel: context.l10n.signupAvatarEdit,
      onPressed: widget.onTap,
      onFocusChange: (value) => setState(() => _focused = value),
      child: ShadGestureDetector(
        cursor: SystemMouseCursors.click,
        hoverStrategies: ShadTheme.of(context).hoverStrategies,
        excludeFromSemantics: true,
        onHoverChange: (value) => setState(() => _hovered = value),
        onTapDown: (details) {
          _bounceController.handleTapDown(details);
          setState(() => _hovered = true);
        },
        onTapUp: (details) {
          _bounceController.handleTapUp(details);
          setState(() => _hovered = false);
        },
        onTapCancel: () {
          _bounceController.handleTapCancel();
          setState(() => _hovered = false);
        },
        onTap: widget.onTap,
        child: AxiTapBounce(
          controller: _bounceController,
          scale: motion.iconButtonBounceScale,
          hoverScale: motion.iconButtonHoverScale,
          pressDuration: pressDuration,
          releaseDuration: releaseDuration,
          child: Material(
            color: Colors.transparent,
            shape: RoundedSuperellipseBorder(
              borderRadius: context.radius,
              side: _focused
                  ? context.borderSide.copyWith(color: colors.ring)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: Hero(
              tag: 'avatar',
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SelfAxiAvatar(size: avatarSize),
                  AnimatedSwitcher(
                    duration: baseAnimationDuration,
                    switchInCurve: _profileFadeCurve,
                    switchOutCurve: _profileFadeCurve,
                    child: overlayVisible
                        ? Container(
                            key: const ValueKey('profile_avatar_overlay'),
                            width: avatarSize,
                            height: avatarSize,
                            decoration: BoxDecoration(
                              color: overlayTint,
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.border),
                            ),
                            child: Icon(
                              LucideIcons.pencil,
                              color: colors.foreground,
                              size: sizing.iconButtonIconSize,
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('profile_avatar_overlay_hidden'),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.showTopDivider,
    required this.isWideLayout,
    required this.applicationVersion,
    required this.githubStarCount,
    required this.anchors,
    required this.linkedXmppAccountsAvailable,
    required this.locate,
    required this.onNavigate,
  });

  final bool showTopDivider;
  final bool isWideLayout;
  final String? applicationVersion;
  final int? githubStarCount;
  final SettingsSectionAnchors anchors;
  final bool linkedXmppAccountsAvailable;
  final T Function<T>() locate;
  final ValueChanged<ProfilePage> onNavigate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsControls(
          showDivider: showTopDivider,
          fullWidthDividers: true,
          anchors: anchors,
          locate: locate,
          onAccountRecovery: () => onNavigate(ProfilePage.accountRecovery),
          onExternalEmailAccounts: () =>
              onNavigate(ProfilePage.externalEmailAccounts),
          onLinkedXmppAccounts: linkedXmppAccountsAvailable
              ? () => onNavigate(ProfilePage.linkedXmppAccounts)
              : null,
          onAttachments: () => onNavigate(ProfilePage.attachments),
          onAvatar: () => onNavigate(ProfilePage.avatar),
          onBlocklist: () => onNavigate(ProfilePage.blocklist),
          onArchives: () => onNavigate(ProfilePage.archives),
          onChangePassword: () => onNavigate(ProfilePage.changePassword),
          onDeleteAccount: () => onNavigate(ProfilePage.delete),
          applicationVersion: applicationVersion,
          githubStarCount: githubStarCount,
        ),
      ],
    );
  }
}

class _SettingsJumpMenu extends StatelessWidget {
  const _SettingsJumpMenu({
    required this.anchors,
    required this.emailEnabled,
    required this.scrollOffsetListenable,
    required this.textAlign,
  });

  final SettingsSectionAnchors anchors;
  final bool emailEnabled;
  final ValueListenable<double> scrollOffsetListenable;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final sectionNodes = <FocusNode>[
      anchors.important,
      anchors.account,
      anchors.data,
      anchors.appearance,
      anchors.notifications,
      anchors.security,
      anchors.chatPreferences,
      if (emailEnabled) anchors.emailPreferences,
      anchors.about,
    ];
    final sectionLabels = <String>[
      context.l10n.settingsSectionImportant,
      context.l10n.settingsSectionAccount,
      context.l10n.settingsSectionData,
      context.l10n.settingsSectionAppearance,
      context.l10n.settingsSectionNotifications,
      context.l10n.settingsSectionSecurity,
      context.l10n.settingsSectionChats,
      if (emailEnabled) context.l10n.settingsSectionEmail,
      context.l10n.settingsSectionAbout,
    ];
    final Alignment menuAlignment = switch (textAlign) {
      TextAlign.right => Alignment.centerRight,
      TextAlign.center => Alignment.center,
      _ => Alignment.centerLeft,
    };
    return LayoutBuilder(
      builder: (context, constraints) => ValueListenableBuilder<double>(
        valueListenable: scrollOffsetListenable,
        builder: (context, scrollOffset, child) {
          final int selectedIndex = _resolveSelectedIndex(
            scrollOffset,
            sectionNodes,
          );
          return Align(
            alignment: menuAlignment,
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.spacing.xs,
                children: [
                  for (final entry in sectionLabels.indexed)
                    _SettingsJumpLink(
                      label: entry.$2,
                      onTap: () => _jumpTo(context, sectionNodes[entry.$1]),
                      textAlign: textAlign,
                      selected: selectedIndex == entry.$1,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _jumpTo(BuildContext context, FocusNode target) {
    if (target.context == null || !target.canRequestFocus) {
      return;
    }
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      target,
      alignment: 0,
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      curve: _profileFadeCurve,
    );
  }

  int _resolveSelectedIndex(double scrollOffset, List<FocusNode> nodes) {
    final double currentOffset = scrollOffset.clamp(0, double.infinity);
    const double sectionThreshold = 2 / 3;
    int selectedIndex = 0;
    for (final entry in nodes.indexed) {
      if (entry.$1 == nodes.length - 1) {
        break;
      }
      final RenderObject? renderObject = entry.$2.context?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) {
        continue;
      }
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (viewport == null) {
        continue;
      }
      if (viewport case RenderBox(hasSize: false)) {
        continue;
      }
      final double revealOffset = viewport
          .getOffsetToReveal(renderObject, 0)
          .offset;
      final double thresholdOffset =
          revealOffset + renderObject.size.height * sectionThreshold;
      if (currentOffset >= thresholdOffset) {
        selectedIndex = entry.$1 + 1;
      } else {
        break;
      }
    }
    return selectedIndex;
  }
}

class _SettingsJumpLink extends StatelessWidget {
  const _SettingsJumpLink({
    required this.label,
    required this.onTap,
    required this.textAlign,
    required this.selected,
  });

  final String label;
  final VoidCallback onTap;
  final TextAlign textAlign;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AxiListButton(
      selected: selected,
      foregroundColor: context.colorScheme.mutedForeground,
      onPressed: onTap,
      child: Text(label, textAlign: textAlign),
    );
  }
}

class _ProfileFormPage extends StatelessWidget {
  const _ProfileFormPage({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final spacing = context.spacing;
    return Align(
      alignment: context.designMode.isRefined
          ? Alignment.topCenter
          : Alignment.center,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: sizing.composeWindowExpandedWidth,
        ),
        child: SingleChildScrollView(
          padding:
              padding ??
              (context.designMode.isRefined
                  ? EdgeInsets.symmetric(
                      horizontal: spacing.m,
                      vertical: spacing.l,
                    )
                  : EdgeInsets.all(spacing.m)),
          child: child,
        ),
      ),
    );
  }
}
