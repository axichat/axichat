// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/view/compose_draft_content.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/xmpp_operation_overlay.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key, required this.seed});

  final ComposeDraftSeed seed;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final GlobalKey<DraftFormState> _draftFormKey = GlobalKey<DraftFormState>();
  var _allowPop = false;

  Future<bool> _requestClose() async {
    final draftFormState = _draftFormKey.currentState;
    if (draftFormState == null) {
      return _popScreen();
    }
    return draftFormState.handleCloseRequest();
  }

  bool _popScreen() {
    if (!mounted) {
      return false;
    }
    setState(() {
      _allowPop = true;
    });
    Navigator.of(context).pop();
    return true;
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
                leadingWidth: sizing.iconButtonTapTarget + spacing.m,
                leading: Navigator.canPop(context)
                    ? Padding(
                        padding: EdgeInsets.only(left: spacing.m),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: sizing.iconButtonSize,
                            height: sizing.iconButtonSize,
                            child: AxiIconButton.ghost(
                              iconData: LucideIcons.arrowLeft,
                              tooltip: l10n.commonBack,
                              onPressed: () {
                                unawaited(_requestClose());
                              },
                            ),
                          ),
                        ),
                      )
                    : null,
                title: Text(
                  l10n.composeTitle,
                  style: context.modalHeaderTextStyle,
                ),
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
