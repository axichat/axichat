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
import 'package:axichat/src/notifications/view/operation_overlay.dart';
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
  final _surfaces = AxiSurfaceController();
  var _allowPop = false;
  var _minimizing = false;

  @override
  void dispose() {
    _surfaces.dispose();
    super.dispose();
  }

  Future<bool> _requestClose() async {
    if (_surfaces.dismissTopSurface()) return false;
    final route = ModalRoute.of(context);
    final onReturnToSource = widget.onReturnToSource;
    final draftFormState = _draftFormKey.currentState;
    final closed = draftFormState == null
        ? _popScreen()
        : await draftFormState.handleCloseRequest();
    if (closed && route != null && onReturnToSource != null) {
      await route.completed;
      await onReturnToSource();
    }
    return closed;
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
    final keyboardOverlap = math.max(
      0.0,
      MediaQuery.viewInsetsOf(context).bottom -
          MediaQuery.viewPaddingOf(context).bottom,
    );
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _allowPop) {
          return;
        }
        unawaited(_requestClose());
      },
      child: AxiSurfaceScope(
        controller: _surfaces,
        child: AxiIosEdgeSwipeDismiss(
          enabled: Navigator.canPop(context),
          onDismissRequested: _requestClose,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Scaffold(
                resizeToAvoidBottomInset: true,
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
                                busy: _minimizing,
                                onPressed: _minimizing ? null : _minimize,
                              ),
                            ],
                          ),
                        )
                      : null,
                  title: AxiSelectionArea(
                    child: Text(
                      l10n.composeTitle,
                      style: context.pageTitleTextStyle,
                    ),
                  ),
                ),
                body: SafeArea(
                  top: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final minimumContentHeight =
                          defaultTargetPlatform.isMobile
                          ? constraints.maxHeight + keyboardOverlap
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
              ),
              const Material(
                type: MaterialType.transparency,
                child: OperationOverlay(
                  visibleKinds: {XmppOperationKind.draftSave},
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
