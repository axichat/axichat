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
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_screen.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'mobile_minimized_compose.dart';

Future<ComposeDraftSeed> prepareMessageReplyDraft(
  BuildContext context, {
  required Chat chat,
  required Message message,
  required bool replyAll,
}) => context.read<DraftCubit>().prepareReplyDraft(
  chat: chat,
  message: message,
  replyAll: replyAll,
  emailWatermark:
      message.isEmailBacked &&
          (chat.emailComposerWatermarkEnabled ??
              context.read<SettingsCubit>().state.emailComposerWatermarkEnabled)
      ? context.l10n.chatComposerEmailWatermark
      : null,
);

class ComposeIntent extends Intent {
  const ComposeIntent();
}

class ComposeSourceScope extends StatefulWidget {
  const ComposeSourceScope({super.key, required this.child});

  final Widget child;

  static void Function(
    int draftId,
    String draftSyncId,
    String message, {
    bool Function()? revealEditor,
  })?
  sendFailureReporterOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_ComposeSources>()
      ?.owner
      .sendFailureReporter();

  static Future<bool> Function()? forWindow(
    BuildContext context,
    int windowId,
  ) => context
      .dependOnInheritedWidgetOfExactType<_ComposeSources>()
      ?.sources[windowId];

  static void _register(
    BuildContext context,
    int windowId,
    Future<bool> Function() callback,
  ) {
    context.getInheritedWidgetOfExactType<_ComposeSources>()?.owner.register(
      windowId,
      callback,
    );
  }

  @override
  State<ComposeSourceScope> createState() => _ComposeSourceScopeState();
}

class _ComposeSourceScopeState extends State<ComposeSourceScope> {
  final _sources = <int, Future<bool> Function()>{};

  void Function(
    int draftId,
    String draftSyncId,
    String message, {
    bool Function()? revealEditor,
  })?
  sendFailureReporter() {
    final session = context.read<DraftCubit>().sessionIdentity;
    if (session == null) return null;
    bool isCurrent() =>
        mounted && context.read<DraftCubit>().sessionIdentity == session;
    return (draftId, draftSyncId, message, {revealEditor}) {
      if (!isCurrent() || draftSyncId.isEmpty) return;
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast(
          tone: FeedbackTone.error,
          message: message,
          action: _SubmittedDraftReopenButton(
            onOpen: () => _reopenSubmittedDraft(
              draftId,
              draftSyncId: draftSyncId,
              isCurrent: isCurrent,
              revealEditor: revealEditor,
            ),
          ),
        ),
      );
    };
  }

  Future<void> _reopenSubmittedDraft(
    int draftId, {
    required String draftSyncId,
    required bool Function() isCurrent,
    bool Function()? revealEditor,
  }) async {
    if (!mounted || !isCurrent()) return;
    try {
      final draft = await context.read<DraftCubit>().loadDraft(draftId);
      if (!mounted || !isCurrent()) return;
      if (draft == null || draft.draftSyncId != draftSyncId) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.chatDraftUnavailable),
        );
        return;
      }
      if (revealEditor != null && revealEditor()) return;
      if (context.read<ComposeWindowCubit>().showOpenDraft(draftId) != null) {
        return;
      }
      final result = await prepareResolvedDraftForEditing(
        context,
        draftId,
        expectedDraftSyncId: draftSyncId,
        isCurrent: isCurrent,
      );
      if (!mounted || !isCurrent()) return;
      if (result is DraftReadyForEditing) {
        openComposeDraft(
          context,
          seed: ComposeDraftSeed.fromResolvedDraft(
            result.draft,
            causalToken: result.draft.draft.causalToken,
          ),
        );
      } else if (result != DraftNotOpened.cancelled) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.chatDraftUnavailable),
        );
      }
    } on XmppException {
      if (mounted && isCurrent()) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.chatDraftUnavailable),
        );
      }
    }
  }

  void register(int windowId, Future<bool> Function() callback) {
    setState(() => _sources[windowId] = callback);
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocListener<ComposeWindowCubit, ComposeWindowState>(
    listener: (context, state) {
      final windowIds = state.windows.map((window) => window.id).toSet();
      if (_sources.keys.every(windowIds.contains)) return;
      setState(() => _sources.removeWhere((id, _) => !windowIds.contains(id)));
    },
    child: BlocListener<DraftCubit, DraftState>(
      listener: (context, state) {
        if (state case DraftSendComplete(localPersistenceFailed: true)) {
          ShadToaster.maybeOf(context)?.show(
            FeedbackToast.warning(
              message: context.l10n.emailSubmissionLocalRecordFailed,
            ),
          );
        }
        if (state case DraftFailure(
          remainingDraft: final draft?,
          :final partialSend,
        )) {
          sendFailureReporter()?.call(
            draft.id,
            draft.draftSyncId,
            partialSend
                ? context.l10n.draftPartialSendNotice
                : context.l10n.draftSendFailed,
          );
        } else if (state case DraftSendComplete(remainingDraft: final draft?)) {
          sendFailureReporter()?.call(
            draft.id,
            draft.draftSyncId,
            context.l10n.draftSentClearFailed,
          );
        }
      },
      child: _ComposeSources(
        owner: this,
        sources: Map.unmodifiable(_sources),
        child: widget.child,
      ),
    ),
  );
}

class _SubmittedDraftReopenButton extends StatefulWidget {
  const _SubmittedDraftReopenButton({required this.onOpen});

  final Future<void> Function() onOpen;

  @override
  State<_SubmittedDraftReopenButton> createState() =>
      _SubmittedDraftReopenButtonState();
}

class _SubmittedDraftReopenButtonState
    extends State<_SubmittedDraftReopenButton> {
  Future<void>? _opening;

  Future<void> _open() async {
    if (_opening != null) return;
    final operation = widget.onOpen();
    setState(() {
      _opening = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) => AxiButton.outline(
    busy: _opening != null,
    onPressed: _opening == null ? _open : null,
    child: Text(context.l10n.draftOpen),
  );
}

class _ComposeSources extends InheritedWidget {
  const _ComposeSources({
    required this.owner,
    required this.sources,
    required super.child,
  });

  final _ComposeSourceScopeState owner;
  final Map<int, Future<bool> Function()> sources;

  @override
  bool updateShouldNotify(_ComposeSources oldWidget) =>
      !mapEquals(sources, oldWidget.sources);
}

class ComposeSourceReturnButton extends StatefulWidget {
  const ComposeSourceReturnButton({super.key, required this.onReturn});

  final Future<bool> Function() onReturn;

  @override
  State<ComposeSourceReturnButton> createState() =>
      _ComposeSourceReturnButtonState();
}

class _ComposeSourceReturnButtonState extends State<ComposeSourceReturnButton> {
  bool _returning = false;

  Future<void> _returnToSource() async {
    setState(() => _returning = true);
    try {
      await widget.onReturn();
    } finally {
      if (mounted) setState(() => _returning = false);
    }
  }

  @override
  Widget build(BuildContext context) => AxiButton.ghost(
    busy: _returning,
    onPressed: _returning ? null : _returnToSource,
    child: Text(context.l10n.chatHistoryReturnToMessage),
  );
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

Future<void> openComposeDraftForAddress(
  BuildContext context, {
  required String address,
  MessageTransport? transport,
}) async {
  final target = await selectRecipientAddress(
    context,
    Contact.address(address: address, transport: transport),
    offerAlternative: true,
  );
  if (!context.mounted || target == null) return;
  final peer = target.composeAddress;
  final method = target.configuredTransport;
  if (peer == null || method == null) return;
  openComposeDraft(
    context,
    seed: ComposeDraftSeed(
      jids: [peer],
      resolvedRecipients: [
        ResolvedDraftRecipient(
          recipient: DraftRecipientData.address(
            address: peer,
            role: 'to',
            transport: method,
          ),
          chat: target.chat,
          availability: DraftRecipientAvailability.available,
        ),
      ],
    ),
  );
}

bool openComposeDraft(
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
  bool? autosaveEnabled,
  Future<bool> Function()? onReturnToSource,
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
      autosaveEnabled: autosaveEnabled,
    ),
  };
  if (isDesktopPlatform ||
      resolveCommandSurface(context) != CommandSurface.sheet) {
    final windowId = context.read<ComposeWindowCubit>().openDraft(
      seed: resolvedSeed,
    );
    if (onReturnToSource != null) {
      ComposeSourceScope._register(context, windowId, onReturnToSource);
    }
    return true;
  }
  final host = context
      .getElementForInheritedWidgetOfExactType<MobileComposeDraftHostScope>();
  if (host == null) return false;
  final hostScope = host.widget as MobileComposeDraftHostScope;
  final navigator = Navigator.of(host);
  final composeRouteOpaque = !axiShouldEnableIosEdgeSwipe(platform);
  final draftId = resolvedSeed.id;
  final animationDuration = context.reduceOrnamentalMotion
      ? Duration.zero
      : baseAnimationDuration;
  final route = axiVerticalPageRoute<int>(
    platform: platform,
    duration: animationDuration,
    opaque: composeRouteOpaque,
    builder: (_) =>
        ComposeScreen(seed: resolvedSeed, onReturnToSource: onReturnToSource),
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
  return true;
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
