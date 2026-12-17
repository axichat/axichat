// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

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
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/demo/demo_mode.dart';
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
import 'package:axichat/src/update/view/update_prompt.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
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
  final ValueNotifier<FocusNode?> _visibleSection = ValueNotifier(null);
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

  Future<void> _jumpTo(BuildContext menuContext, FocusNode target) async {
    final duration = menuContext.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    if (_profileRoute != ProfilePage.main) {
      final route = ModalRoute.of(menuContext);
      if (route == null || !route.isCurrent) return;
      _popSubpage();
      await route.completed;
      if (!mounted || _profileRoute != ProfilePage.main) return;
    }
    final heading = target.context;
    if (heading == null || !target.canRequestFocus || !heading.mounted) return;
    target.requestFocus();
    await Scrollable.ensureVisible(
      heading,
      duration: duration,
      curve: _profileFadeCurve,
    );
    if (mounted &&
        heading.mounted &&
        target.hasPrimaryFocus &&
        Scrollable.of(heading).position.extentAfter == 0) {
      _visibleSection.value = target;
    }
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
    _visibleSection.dispose();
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
            final sizing = context.sizing;
            final demoOffline = connectivityState.demoOffline;
            final profileSidebarColor = colors.background;
            return LayoutBuilder(
              builder: (context, constraints) {
                final emailEnabled = context
                    .watch<SettingsCubit>()
                    .state
                    .endpointConfig
                    .smtpEnabled;
                final l10n = context.l10n;
                final sections = [
                  (_settingsAnchors.important, l10n.settingsSectionImportant),
                  (_settingsAnchors.account, l10n.settingsSectionAccount),
                  (_settingsAnchors.data, l10n.settingsSectionData),
                  (_settingsAnchors.appearance, l10n.settingsSectionAppearance),
                  (
                    _settingsAnchors.notifications,
                    l10n.settingsSectionNotifications,
                  ),
                  (_settingsAnchors.security, l10n.settingsSectionSecurity),
                  (_settingsAnchors.chatPreferences, l10n.settingsSectionChats),
                  if (emailEnabled)
                    (
                      _settingsAnchors.emailPreferences,
                      l10n.settingsSectionEmail,
                    ),
                  (_settingsAnchors.about, l10n.settingsSectionAbout),
                ];
                final sidebarSpace =
                    constraints.maxWidth -
                    sizing.profileWideSettingsMinWidth -
                    context.borderSide.width;
                final sidebarWidth =
                    sidebarSpace < sizing.profileWideSidebarMinWidth
                    ? null
                    : sidebarSpace.clamp(
                        sizing.profileWideSidebarMinWidth,
                        sizing.profileWideSidebarMaxWidth,
                      );
                final desktop =
                    EnvScope.maybeOf(context)?.isDesktopPlatform == true;
                final pageInset = desktop
                    ? sizing.desktopColumnInset(constraints.maxWidth)
                    : 0.0;
                final splitForm =
                    desktop &&
                    constraints.maxWidth >=
                        sizing.profileWideSidebarMaxWidth +
                            context.borderSide.width +
                            sizing.profileCompactMaxWidth &&
                    switch (_profileRoute) {
                      ProfilePage.accountRecovery ||
                      ProfilePage.changePassword ||
                      ProfilePage.delete ||
                      ProfilePage.linkedXmppAccounts ||
                      ProfilePage.externalEmailAccounts => true,
                      _ => false,
                    };
                final card = _ProfileCardSection(
                  connectivityState: connectivityState,
                  demoOffline: demoOffline,
                  isWideLayout: sidebarWidth != null,
                  locate: widget.locate,
                  onNavigate: _setRoute,
                );

                final sidebar = _ProfileSidebar(
                  pageInset: pageInset,
                  card: card,
                  jumpMenu: _SettingsJumpMenu(
                    sections: sections,
                    visibleSection: _visibleSection,
                    selected: splitForm ? _settingsAnchors.account : null,
                    onSelected: _jumpTo,
                  ),
                );
                final formSidebar = splitForm ? sidebar : null;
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
                  ProfilePage.accountRecovery => _ProfileFormPage(
                    sidebar: formSidebar,
                    child: const AccountRecoverySettingsPage(active: true),
                  ),
                  ProfilePage.attachments => AttachmentGalleryScreen(
                    locate: widget.locate,
                    onBack: _popSubpage,
                  ),
                  ProfilePage.changePassword => _ProfileFormPage(
                    sidebar: formSidebar,
                    child: const ChangePasswordForm(),
                  ),
                  ProfilePage.delete => _ProfileFormPage(
                    sidebar: formSidebar,
                    child: const UnregisterForm(),
                  ),
                  ProfilePage.externalEmailAccounts =>
                    ExternalEmailAccountsPage(
                      pageBuilder: (title, body) => _ProfilePageScaffold(
                        pageInset: pageInset,
                        title: title,
                        onBack: _popSubpage,
                        demoOffline: demoOffline,
                        backgroundColor: profileSidebarColor,
                        body: SafeArea(
                          top: false,
                          child: _ProfileFormPage(
                            sidebar: formSidebar,
                            linkedAccounts: true,
                            child: body,
                          ),
                        ),
                      ),
                    ),
                  ProfilePage.linkedXmppAccounts => LinkedXmppAccountsPage(
                    pageBuilder: (title, body) => _ProfilePageScaffold(
                      pageInset: pageInset,
                      title: title,
                      onBack: _popSubpage,
                      demoOffline: demoOffline,
                      backgroundColor: profileSidebarColor,
                      body: SafeArea(
                        top: false,
                        child: _ProfileFormPage(
                          sidebar: formSidebar,
                          linkedAccounts: true,
                          child: body,
                        ),
                      ),
                    ),
                  ),
                };
                final Widget mainPage = _ProfilePageScaffold(
                  pageInset: pageInset,
                  demoOffline: demoOffline,
                  backgroundColor: profileSidebarColor,
                  body: SafeArea(
                    top: false,
                    child: _ProfileColumns(
                      sidebarWidth: sidebarWidth == null
                          ? null
                          : sidebarWidth + pageInset,
                      sidebar: splitForm ? null : sidebar,
                      child: _ProfileMainView(
                        pageInset: pageInset,
                        isWideLayout: sidebarWidth != null,
                        card: card,
                        sections: sections,
                        applicationVersion: _applicationVersion,
                        githubStarCount: profileState.githubStarCount,
                        sidebarColor: profileSidebarColor,
                        settingsScrollKey: _settingsScrollKey,
                        settingsAnchors: _settingsAnchors,
                        settingsScrollController: _settingsScrollController,
                        visibleSection: _visibleSection,
                        linkedXmppAccountsAvailable:
                            widget.linkedXmppAccountsAvailable,
                        locate: widget.locate,
                        onNavigate: _setRoute,
                      ),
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
                        pageInset: pageInset,
                        onBack: _popSubpage,
                        demoOffline: demoOffline,
                        backgroundColor: profileSidebarColor,
                        body: SafeArea(top: false, child: subpage),
                      );
                return NavigatorPopHandler<void>(
                  onPopWithResult: (_) =>
                      _profileNavigatorKey.currentState?.maybePop(),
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
                );
              },
            );
          },
        );
      },
    );
  }
}

class _ProfilePageScaffold extends StatelessWidget {
  const _ProfilePageScaffold({
    required this.pageInset,
    required this.demoOffline,
    required this.backgroundColor,
    required this.body,
    this.onBack,
    this.title,
  });

  final double pageInset;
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
        titleSpacing: pageInset > 0 && onBack == null ? spacing.m : null,
        actionsPadding: pageInset > 0
            ? EdgeInsetsDirectional.only(end: pageInset)
            : null,
        leadingWidth: onBack == null
            ? null
            : pageInset + sizing.iconButtonTapTarget + spacing.m,
        leading: onBack == null
            ? null
            : Padding(
                padding: EdgeInsetsDirectional.only(
                  start: pageInset + spacing.m,
                ),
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
        title: Padding(
          padding: EdgeInsetsDirectional.only(
            start: onBack == null ? pageInset : 0,
          ),
          child: AxiSelectionArea(
            child: Text(
              title ?? context.l10n.settingsButtonLabel,
              style: context.pageTitleTextStyle,
            ),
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
                semanticLabel: context.l10n.authEndpointReset,
                tooltip: context.l10n.authEndpointReset,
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

class _ProfileColumns extends StatelessWidget {
  const _ProfileColumns({
    required this.sidebarWidth,
    required this.sidebar,
    required this.child,
  });

  final double? sidebarWidth;
  final Widget? sidebar;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (sidebarWidth != null) ...[
        SizedBox(width: sidebarWidth, child: sidebar),
        Container(
          width: context.borderSide.width,
          color: context.colorScheme.border,
        ),
      ],
      Expanded(child: child),
    ],
  );
}

class _ProfileSidebar extends StatelessWidget {
  const _ProfileSidebar({
    required this.card,
    required this.jumpMenu,
    required this.pageInset,
  });

  final double pageInset;

  final Widget card;
  final Widget jumpMenu;

  @override
  Widget build(BuildContext context) {
    final sidebarPadding = EdgeInsets.all(context.spacing.m);
    return ColoredBox(
      color: context.colorScheme.background,
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.only(start: pageInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: sidebarPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [const UpdateStatusBanner(), card],
                ),
              ),
              const AxiModalEdgeDivider(),
              Padding(padding: sidebarPadding, child: jumpMenu),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMainView extends StatelessWidget {
  final double pageInset;
  const _ProfileMainView({
    required this.pageInset,
    required this.isWideLayout,
    required this.card,
    required this.sections,
    required this.applicationVersion,
    required this.githubStarCount,
    required this.sidebarColor,
    required this.settingsScrollKey,
    required this.settingsAnchors,
    required this.settingsScrollController,
    required this.visibleSection,
    required this.linkedXmppAccountsAvailable,
    required this.locate,
    required this.onNavigate,
  });

  final bool isWideLayout;
  final Widget card;
  final List<(FocusNode, String)> sections;
  final String? applicationVersion;
  final int? githubStarCount;
  final Color sidebarColor;
  final Key settingsScrollKey;
  final SettingsSectionAnchors settingsAnchors;
  final ScrollController settingsScrollController;
  final ValueNotifier<FocusNode?> visibleSection;
  final bool linkedXmppAccountsAvailable;
  final T Function<T>() locate;
  final ValueChanged<ProfilePage> onNavigate;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final settings = NotificationListener<Notification>(
      onNotification: (notification) {
        final metrics = switch (notification) {
          ScrollNotification(depth: 0, :final metrics) ||
          ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
          _ => null,
        };
        if (isWideLayout && metrics != null && metrics.axis == Axis.vertical) {
          _trackSection(metrics, sections);
        }
        return false;
      },
      child: SingleChildScrollView(
        key: settingsScrollKey,
        controller: settingsScrollController,
        padding: isWideLayout
            ? EdgeInsetsDirectional.only(
                top: spacing.m,
                bottom: spacing.m,
                end: pageInset,
              )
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
                          spacing: spacing.s,
                          children: [const UpdateStatusBanner(), card],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: spacing.s),
              ],
              _SettingsPanel(
                isWideLayout: isWideLayout,
                applicationVersion: applicationVersion,
                githubStarCount: githubStarCount,
                anchors: settingsAnchors,
                linkedXmppAccountsAvailable: linkedXmppAccountsAvailable,
                locate: locate,
                onNavigate: onNavigate,
              ),
            ],
          ),
        ),
      ),
    );
    return settings;
  }

  void _trackSection(
    ScrollMetrics metrics,
    List<(FocusNode, String)> sections,
  ) {
    if (metrics.maxScrollExtent > 0 && metrics.extentAfter == 0) {
      visibleSection.value = sections.last.$1;
      return;
    }
    FocusNode? current;
    for (final (node, _) in sections) {
      final heading = node.context?.findRenderObject();
      if (heading is! RenderBox || !heading.attached || !heading.hasSize) {
        continue;
      }
      final viewport = RenderAbstractViewport.maybeOf(heading);
      if (viewport == null) continue;
      if (viewport case RenderBox(hasSize: false)) continue;
      if (viewport.getOffsetToReveal(heading, 0).offset > metrics.pixels) break;
      current = node;
    }
    if (current != null || metrics.extentBefore == 0) {
      visibleSection.value = current;
    }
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
        final spacing = context.spacing;
        final sizing = context.sizing;
        final statusFieldMaxWidth = isWideLayout
            ? sizing.profileHeaderWideMaxWidth
            : sizing.profileHeaderCompactMaxWidth;
        final header = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: statusFieldMaxWidth),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _EditableAvatarButton(
                onTap: () => onNavigate(ProfilePage.avatar),
              ),
              SizedBox(width: spacing.m),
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
        );
        return Column(
          spacing: isWideLayout ? spacing.m : spacing.s * 3,
          children: [
            header,
            ConnectionStatusIndicators(
              xmppState: connectionState,
              emailState: _emailStateFor(
                connectivityState,
                demoOffline: demoOffline,
              ),
              emailEnabled: demoOffline ? true : connectivityState.emailEnabled,
              networkUnavailable: connectivityState.isNetworkUnavailable,
              showTransportLabels: true,
            ),
          ],
        );
      },
    );
  }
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
    required this.isWideLayout,
    required this.applicationVersion,
    required this.githubStarCount,
    required this.anchors,
    required this.linkedXmppAccountsAvailable,
    required this.locate,
    required this.onNavigate,
  });

  final bool isWideLayout;
  final String? applicationVersion;
  final int? githubStarCount;
  final SettingsSectionAnchors anchors;
  final bool linkedXmppAccountsAvailable;
  final T Function<T>() locate;
  final ValueChanged<ProfilePage> onNavigate;

  @override
  Widget build(BuildContext context) {
    return AxiSettingsLayout(
      singlePage: !isWideLayout,
      child: SettingsControls(
        showDivider: !isWideLayout,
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
    );
  }
}

class _SettingsJumpMenu extends StatelessWidget {
  const _SettingsJumpMenu({
    required this.sections,
    required this.visibleSection,
    required this.selected,
    required this.onSelected,
  });

  final List<(FocusNode, String)> sections;
  final ValueNotifier<FocusNode?> visibleSection;
  final FocusNode? selected;
  final void Function(BuildContext, FocusNode) onSelected;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FocusNode?>(
      valueListenable: visibleSection,
      builder: (context, current, child) {
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.spacing.xs,
              children: [
                for (final (node, label) in sections)
                  AxiListButton(
                    selected:
                        node == (selected ?? current ?? sections.first.$1),
                    onPressed: () => onSelected(context, node),
                    child: Text(label, textAlign: TextAlign.end),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProfileFormPage extends StatelessWidget {
  const _ProfileFormPage({
    required this.child,
    required this.sidebar,
    this.linkedAccounts = false,
  });

  final _ProfileSidebar? sidebar;

  final Widget child;
  final bool linkedAccounts;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final spacing = context.spacing;
    return _ProfileColumns(
      sidebar: sidebar,
      sidebarWidth: sidebar == null
          ? null
          : sizing.profileWideSidebarMaxWidth + sidebar!.pageInset,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.only(end: sidebar?.pageInset ?? 0),
        child: Align(
          alignment: sidebar == null
              ? Alignment.topCenter
              : AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: sidebar == null || linkedAccounts
                  ? sizing.composeWindowExpandedWidth
                  : sizing.authFormMaxWidth + spacing.xs * 2,
            ),
            child: Padding(
              padding: linkedAccounts
                  ? EdgeInsets.symmetric(vertical: spacing.l)
                  : EdgeInsets.symmetric(
                      horizontal: sidebar == null ? spacing.m : spacing.xs,
                      vertical: spacing.l,
                    ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
