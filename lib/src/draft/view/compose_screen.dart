// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/view/compose_draft_content.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/xmpp_operation_overlay.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key, required this.seed, this.onReturnToSource});

  final ComposeDraftSeed seed;
  final Future<bool> Function()? onReturnToSource;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final GlobalKey<DraftFormState> _draftFormKey = GlobalKey<DraftFormState>();
  var _allowPop = false;
  var _minimizing = false;

  Future<bool> _requestClose() async {
    final draftFormState = _draftFormKey.currentState;
    if (draftFormState == null) {
      return _popScreen();
    }
    return draftFormState.handleCloseRequest();
  }

  bool _popScreen([int? minimizedDraftId]) {
    if (!mounted) {
      return false;
    }
    setState(() {
      _allowPop = true;
    });
    Navigator.of(context).pop<int>(minimizedDraftId);
    return true;
  }

  Future<void> _minimize() async {
    if (_minimizing) {
      return;
    }
    final draftFormState = _draftFormKey.currentState;
    if (draftFormState == null) {
      return;
    }
    setState(() => _minimizing = true);
    try {
      final minimizedDraftId = await draftFormState.persistForMinimize();
      if (minimizedDraftId != null && mounted) {
        _popScreen(minimizedDraftId);
      }
    } on XmppException {
      _showMinimizeFailure();
    } on DraftAttachmentHydrationException {
      _showMinimizeFailure();
    } on ComposerAttachmentStagingException {
      _showMinimizeFailure();
    } on FileSystemException {
      _showMinimizeFailure();
    } on DraftMutationException {
      _showMinimizeFailure();
    } finally {
      if (mounted) {
        setState(() => _minimizing = false);
      }
    }
  }

  Future<void> _returnToSource() async {
    final callback = widget.onReturnToSource;
    final route = ModalRoute.of(context);
    if (callback == null || route == null) return;
    await _minimize();
    if (!_allowPop) return;
    await route.completed;
    await callback();
  }

  void _showMinimizeFailure() {
    if (!mounted) {
      return;
    }
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.chatDraftSaveFailed));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _allowPop) {
          return;
        }
        unawaited(_requestClose());
      },
      child: AxiIosEdgeSwipeDismiss(
        enabled: Navigator.canPop(context),
        onDismissRequested: _requestClose,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              resizeToAvoidBottomInset: false,
              backgroundColor: colors.background,
              appBar: AppBar(
                backgroundColor: colors.background,
                elevation: 0,
                scrolledUnderElevation: 0,
                forceMaterialTransparency: true,
                shape: Border(bottom: context.borderSide),
                leadingWidth: (sizing.iconButtonTapTarget * 2) + spacing.m,
                leading: Navigator.canPop(context)
                    ? Padding(
                        padding: EdgeInsets.only(left: spacing.m),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AxiIconButton.ghost(
                              iconData: LucideIcons.arrowLeft,
                              semanticLabel: l10n.commonBack,
                              tooltip: l10n.commonBack,
                              onPressed: () {
                                unawaited(_requestClose());
                              },
                            ),
                            AxiIconButton.ghost(
                              iconData: Icons.minimize,
                              semanticLabel: l10n.draftMinimize,
                              tooltip: l10n.draftMinimize,
                              onPressed: _minimizing ? null : _minimize,
                            ),
                          ],
                        ),
                      )
                    : null,
                title: Text(
                  l10n.composeTitle,
                  style: context.pageTitleTextStyle,
                ),
                actions: [
                  if (widget.onReturnToSource != null)
                    AxiIconButton.ghost(
                      iconData: LucideIcons.messageSquare,
                      semanticLabel: l10n.chatHistoryReturnToMessage,
                      tooltip: l10n.chatHistoryReturnToMessage,
                      busy: _minimizing,
                      onPressed: _minimizing ? null : _returnToSource,
                    ),
                ],
              ),
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final mediaQuery = MediaQuery.of(context);
                  final minimumContentHeight = defaultTargetPlatform.isMobile
                      ? math.max(
                          0.0,
                          constraints.maxHeight -
                              mediaQuery.viewPadding.bottom -
                              spacing.l,
                        )
                      : null;
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: sizing.composeWindowExpandedWidth,
                      ),
                      child: ComposeDraftContent(
                        seed: widget.seed,
                        draftFormKey: _draftFormKey,
                        onClosed: _popScreen,
                        onDiscarded: _popScreen,
                        minimumContentHeight: minimumContentHeight,
                      ),
                    ),
                  );
                },
              ),
            ),
            const Material(
              type: MaterialType.transparency,
              child: XmppOperationOverlay(
                visibleKinds: {XmppOperationKind.draftSave},
                offsetForOpenChat: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
