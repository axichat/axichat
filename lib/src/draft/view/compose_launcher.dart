// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/interop/calendar_task_attachment_import_source.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_off_grid_drag_controller.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_screen.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'mobile_minimized_compose.dart';

class ComposeIntent extends Intent {
  const ComposeIntent();
}

class MobileComposeDraftHostScope extends InheritedWidget {
  MobileComposeDraftHostScope({
    super.key,
    required this.onDraftOpened,
    required this.onDraftMinimized,
    required Widget child,
  }) : super(child: _MobileComposeDraftActions(child: child));

  final ValueChanged<int> onDraftOpened;
  final ValueChanged<int> onDraftMinimized;

  static MobileComposeDraftHostScope? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<MobileComposeDraftHostScope>();
  }

  static MobileComposeDraftHostScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No mobile compose draft host is available.');
    return scope!;
  }

  @override
  bool updateShouldNotify(MobileComposeDraftHostScope oldWidget) {
    return onDraftOpened != oldWidget.onDraftOpened ||
        onDraftMinimized != oldWidget.onDraftMinimized;
  }
}

class _MobileComposeDraftActions extends StatelessWidget {
  const _MobileComposeDraftActions({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        ComposeIntent: CallbackAction<ComposeIntent>(
          onInvoke: (_) {
            openComposeDraft(context, attachmentMetadataIds: const <String>[]);
            return null;
          },
        ),
      },
      child: child,
    );
  }
}

void openComposeDraft(
  BuildContext context, {
  ComposeDraftSeed? seed,
  int? id,
  DraftCausalToken? causalToken,
  List<String> jids = const [''],
  String body = '',
  String subject = '',
  DraftQuoteTarget? quoteTarget,
  List<String> attachmentMetadataIds = const <String>[],
  List<DraftForwardedBlock> forwardedBlocks = const <DraftForwardedBlock>[],
  List<String> forwardedSourceAttachmentMetadataIds = const <String>[],
  Map<String, MessageTransport> recipientTransportOverrides = const {},
  bool autosaveEnabled = false,
}) {
  final env = EnvScope.maybeOf(context);
  final platform = env?.platform ?? defaultTargetPlatform;
  final bool isDesktopPlatform =
      env?.isDesktopPlatform ??
      (platform == TargetPlatform.macOS ||
          platform == TargetPlatform.linux ||
          platform == TargetPlatform.windows);
  final resolvedSeed = switch (seed) {
    final seed? => seed,
    null => ComposeDraftSeed(
      id: id,
      causalToken: causalToken,
      jids: jids,
      body: body,
      subject: subject,
      quoteTarget: quoteTarget,
      attachmentMetadataIds: attachmentMetadataIds,
      forwardedBlocks: forwardedBlocks,
      forwardedSourceAttachmentMetadataIds:
          forwardedSourceAttachmentMetadataIds,
      recipientTransportOverrides: recipientTransportOverrides,
      autosaveEnabled: autosaveEnabled,
    ),
  };
  if (isDesktopPlatform ||
      resolveCommandSurface(context) != CommandSurface.sheet) {
    context.read<ComposeWindowCubit>().openDraft(seed: resolvedSeed);
    return;
  }
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  if (navigator == null) {
    return;
  }
  final hostScope = MobileComposeDraftHostScope.of(context);
  final composeRouteOpaque = !axiShouldEnableIosEdgeSwipe(platform);
  final draftId = resolvedSeed.id;
  final animationDuration = context.reduceOrnamentalMotion
      ? Duration.zero
      : baseAnimationDuration;
  final route = axiVerticalPageRoute<int>(
    platform: platform,
    duration: animationDuration,
    opaque: composeRouteOpaque,
    builder: (_) => ComposeScreen(seed: resolvedSeed),
  );
  final popped = navigator.push<int>(route);
  if (draftId != null) {
    hostScope.onDraftOpened(draftId);
  }
  unawaited(
    _completeComposeRoute(
      popped: popped,
      route: route,
      onDraftMinimized: hostScope.onDraftMinimized,
    ),
  );
}

Future<void> _completeComposeRoute({
  required Future<int?> popped,
  required TransitionRoute<int> route,
  required ValueChanged<int> onDraftMinimized,
}) async {
  final minimizedDraftId = await popped;
  await route.completed;
  if (minimizedDraftId != null) {
    onDraftMinimized(minimizedDraftId);
  }
}
