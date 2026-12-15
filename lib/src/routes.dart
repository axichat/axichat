// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';

import 'package:axichat/src/blocklist/view/blocklist_screen.dart';
import 'package:axichat/src/calendar/view/shell/guest_calendar_widget.dart';
import 'package:axichat/src/calendar/view/meeting/meetings_page.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart'
    show MessageTransportBehavior;
import 'package:axichat/src/chats/view/archived_chat_screen.dart';
import 'package:axichat/src/chats/view/archives_screen.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/email/demo/email_demo_screen.dart';
import 'package:axichat/src/authentication/view/login_screen.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/avatar/view/avatar_editor_screen.dart';
import 'package:axichat/src/home/view/home_screen.dart';
import 'package:axichat/src/profile/view/profile_screen.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/service_advisory/view/service_advisory_notice.dart';
import 'package:axichat/src/update/view/update_prompt.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

part 'routes.g.dart';

typedef ServiceLocator = T Function<T>();

mixin AuthenticationRouteData on GoRouteData {
  bool get authenticationRequired;
}

T Function<T>() _resolveLocate(BuildContext context, GoRouterState state) {
  final extra = state.extra;
  if (extra is T Function<T>()) {
    return extra;
  }
  return context.read;
}

final appNavigatorKey = GlobalKey<NavigatorState>();

final routeLocations = UnmodifiableMapView(<String, AuthenticationRouteData>{
  const HomeRoute().location: const HomeRoute(),
  const MeetingsRoute().location: const MeetingsRoute(),
  const ProfileRoute().location: const ProfileRoute(),
  const HistoryImportRoute().location: const HistoryImportRoute(),
  const AvatarEditorRoute().location: const AvatarEditorRoute(),
  const ArchivesRoute().location: const ArchivesRoute(),
  const BlocklistRoute().location: const BlocklistRoute(),
  const GuestCalendarRoute().location: const GuestCalendarRoute(),
  const LoginRoute().location: const LoginRoute(),
  const EmailDemoRoute().location: const EmailDemoRoute(),
});

final List<_RouteLocationPattern> _routeLocationPatterns =
    <_RouteLocationPattern>[
      _RouteLocationPattern(
        template: ArchivedChatRoute.path,
        route: const ArchivedChatRoute(jid: ''),
      ),
    ];

AuthenticationRouteData? resolveRouteLocation(String location) {
  final direct = routeLocations[location];
  if (direct != null) {
    return direct;
  }
  final normalized = location.trim();
  if (normalized.isEmpty) {
    return null;
  }
  for (final pattern in _routeLocationPatterns) {
    if (pattern.matches(normalized)) {
      return pattern.route;
    }
  }
  return null;
}

class _RouteLocationPattern {
  _RouteLocationPattern({required this.template, required this.route})
    : _regexp = _compileTemplate(template);

  final String template;
  final AuthenticationRouteData route;
  final RegExp _regexp;

  bool matches(String location) => _regexp.hasMatch(location);

  static RegExp _compileTemplate(String template) {
    final segments = template.split('/');
    final encoded = segments
        .map((segment) {
          if (segment.isEmpty) {
            return '';
          }
          if (segment.startsWith(':')) {
            return '[^/]+';
          }
          return RegExp.escape(segment);
        })
        .join('/');
    return RegExp('^$encoded\$');
  }
}

class TransitionGoRouteData extends GoRouteData {
  const TransitionGoRouteData();

  LocalKey _pageKey(GoRouterState state) => ValueKey(state.uri.toString());

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    final child = UpdatePromptRouteGuard(child: build(context, state));
    return AxiPage<void>(key: _pageKey(state), child: child);
  }
}

@TypedShellRoute<AuthenticatedShellRoute>(
  routes: [
    TypedStatefulShellRoute<HomeShellRoute>(
      branches: <TypedStatefulShellBranch<StatefulShellBranchData>>[
        TypedStatefulShellBranch<HomeShellBranchData>(
          routes: <TypedRoute<RouteData>>[
            TypedGoRoute<HomeRoute>(path: HomeRoute.path),
          ],
        ),
        TypedStatefulShellBranch<ProfileShellBranchData>(
          routes: <TypedRoute<RouteData>>[
            TypedGoRoute<ProfileRoute>(
              path: ProfileRoute.path,
              routes: [TypedGoRoute<HistoryImportRoute>(path: 'history')],
            ),
            TypedGoRoute<ArchivesRoute>(path: ArchivesRoute.path),
            TypedGoRoute<BlocklistRoute>(path: BlocklistRoute.path),
            TypedGoRoute<ArchivedChatRoute>(path: ArchivedChatRoute.path),
          ],
        ),
        TypedStatefulShellBranch<MeetingsShellBranchData>(
          routes: <TypedRoute<RouteData>>[
            TypedGoRoute<MeetingsRoute>(path: MeetingsRoute.path),
          ],
        ),
      ],
    ),
    TypedGoRoute<AvatarEditorRoute>(path: AvatarEditorRoute.path),
    TypedGoRoute<EmailDemoRoute>(path: EmailDemoRoute.path),
  ],
)
class AuthenticatedShellRoute extends ShellRouteData {
  const AuthenticatedShellRoute();

  @override
  Widget builder(BuildContext context, GoRouterState state, Widget navigator) =>
      AxiShellVisibility(
        child: MessageOperationOverlayHost(
          enabled: context.select(
            (AuthenticationCubit cubit) => cubit.state.allowsForegroundAccess,
          ),
          child: AuthenticatedActionLayer(
            child: NavigatorPopHandler<void>(child: navigator),
          ),
        ),
      );
}

class HomeShellRoute extends StatefulShellRouteData {
  const HomeShellRoute();

  static Widget $navigatorContainerBuilder(
    BuildContext context,
    StatefulNavigationShell navigationShell,
    List<Widget> children,
  ) {
    return HomeShellBranchTransitionContainer(
      navigationShell: navigationShell,
      children: children,
    );
  }

  @override
  Widget builder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) {
    return AxiShellVisibility(
      child: HomeRouteHost(navigationShell: navigationShell),
    );
  }
}

class HomeShellBranchData extends StatefulShellBranchData {
  const HomeShellBranchData();
}

class ProfileShellBranchData extends StatefulShellBranchData {
  const ProfileShellBranchData();

  static const bool $preload = true;
}

class HomeRoute extends TransitionGoRouteData
    with $HomeRoute, AuthenticationRouteData {
  const HomeRoute();

  static final screenKey = GlobalKey();

  static const String path = '/';

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ServiceAdvisoryOverlay(child: HomeScreen(key: screenKey));
}

class MeetingsShellBranchData extends StatefulShellBranchData {
  const MeetingsShellBranchData();
}

class MeetingsRoute extends TransitionGoRouteData
    with $MeetingsRoute, AuthenticationRouteData {
  const MeetingsRoute();

  static const path = '/meetings';

  @override
  bool get authenticationRequired => true;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    final showBack = EnvScope.of(context).navPlacement == NavPlacement.bottom;
    if (!context.watch<CalendarStorageManager>().isAuthStorageReady) {
      return SafeArea(
        child: Column(
          children: [
            if (showBack) const MeetingsHeader(showBack: true),
            const Expanded(child: Center(child: AxiProgressIndicator())),
          ],
        ),
      );
    }
    return ServiceAdvisoryOverlay(child: MeetingsPage(showBack: showBack));
  }
}

class ProfileRoute extends TransitionGoRouteData
    with $ProfileRoute, AuthenticationRouteData {
  const ProfileRoute();

  static const path = '/profile';
  static const accountRecoverySection = 'account-recovery';
  static const linkedXmppAccountsSection = 'linked-xmpp-accounts';
  static const externalEmailAccountsSection = 'linked-email-accounts';
  static const _sectionQueryKey = 'section';
  static const accountRecoveryLocation =
      '$path?$_sectionQueryKey=$accountRecoverySection';
  static const linkedXmppAccountsLocation =
      '$path?$_sectionQueryKey=$linkedXmppAccountsSection';
  static const externalEmailAccountsLocation =
      '$path?$_sectionQueryKey=$externalEmailAccountsSection';

  @override
  LocalKey _pageKey(GoRouterState state) => state.pageKey;

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ServiceAdvisoryOverlay(
        child: ProfileScreen(
          initialPage: switch (state.uri.queryParameters[_sectionQueryKey]) {
            accountRecoverySection => ProfilePage.accountRecovery,
            linkedXmppAccountsSection => ProfilePage.linkedXmppAccounts,
            externalEmailAccountsSection => ProfilePage.externalEmailAccounts,
            _ => ProfilePage.main,
          },
        ),
      );
}

class HistoryImportRoute extends GoRouteData
    with $HistoryImportRoute, AuthenticationRouteData {
  const HistoryImportRoute({this.transport, this.address});

  static final $parentNavigatorKey = appNavigatorKey;
  final MessageTransport? transport;
  final String? address;

  @override
  bool get authenticationRequired => true;

  @override
  String? redirect(BuildContext context, GoRouterState state) {
    final parameters = state.uri.queryParametersAll;
    if (parameters.isEmpty) return null;
    final account = address;
    if (parameters['transport']?.length != 1 ||
        parameters['address']?.length != 1 ||
        account == null ||
        account != account.trim() ||
        transport?.acceptsRecipientAddress(account) != true) {
      return const ProfileRoute().location;
    }
    return null;
  }

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      HistoryImportPage(
        key: state.pageKey,
        source: switch ((transport, address)) {
          (final transport?, final address?) => HistorySource(
            transport,
            address,
          ),
          _ => null,
        },
      );
}

class AvatarEditorRoute extends TransitionGoRouteData
    with $AvatarEditorRoute, AuthenticationRouteData {
  const AvatarEditorRoute();

  static const path = '/profile/avatar';

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      AvatarEditorScreen(locate: _resolveLocate(context, state));
}

class ArchivesRoute extends TransitionGoRouteData
    with $ArchivesRoute, AuthenticationRouteData {
  const ArchivesRoute();

  static const path = '/profile/archives';

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ArchivesScreen(locate: _resolveLocate(context, state));
}

class BlocklistRoute extends TransitionGoRouteData
    with $BlocklistRoute, AuthenticationRouteData {
  const BlocklistRoute();

  static const path = '/profile/blocklist';

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const BlocklistScreen();
}

class ArchivedChatRoute extends TransitionGoRouteData
    with $ArchivedChatRoute, AuthenticationRouteData {
  const ArchivedChatRoute({required this.jid});

  static const path = '/profile/archives/chat/:jid';

  final String jid;

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(
    '/profile/archives/chat/${Uri.encodeComponent(jid)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      ArchivedChatScreen(locate: _resolveLocate(context, state), chatId: jid);
}

@TypedGoRoute<GuestCalendarRoute>(path: '/guest-calendar')
class GuestCalendarRoute extends TransitionGoRouteData
    with $GuestCalendarRoute, AuthenticationRouteData {
  const GuestCalendarRoute();

  @override
  bool get authenticationRequired => false;

  @override
  String get location => GoRouteData.$location('/guest-calendar');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const GuestCalendarWidget();
}

class EmailDemoRoute extends TransitionGoRouteData
    with $EmailDemoRoute, AuthenticationRouteData {
  const EmailDemoRoute();

  static const path = '/email-demo';

  @override
  bool get authenticationRequired => true;

  @override
  String get location => GoRouteData.$location(path);

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const EmailDemoScreen();
}

@TypedGoRoute<LoginRoute>(path: '/login')
class LoginRoute extends TransitionGoRouteData
    with $LoginRoute, AuthenticationRouteData {
  const LoginRoute();

  static final screenKey = GlobalKey<LoginScreenState>();

  @override
  bool get authenticationRequired => false;

  @override
  String get location => GoRouteData.$location('/login');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      LoginScreen(key: screenKey);
}
