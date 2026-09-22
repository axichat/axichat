// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/update/bloc/update_cubit.dart';
import 'package:axichat/src/update/update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class UpdatePromptOverlay extends StatelessWidget {
  const UpdatePromptOverlay({
    super.key,
    required this.child,
    required this.canPresentPrompt,
  });

  final Widget child;
  final bool canPresentPrompt;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateCubit, UpdateState>(
      builder: (context, state) => _UpdatePromptPresentation(
        state: state,
        offer: canPresentPrompt ? state.pendingOffer : null,
        child: child,
      ),
    );
  }
}

class _UpdatePromptPresentation extends StatefulWidget {
  const _UpdatePromptPresentation({
    required this.state,
    required this.offer,
    required this.child,
  });

  final UpdateState state;
  final UpdateOffer? offer;
  final Widget child;

  @override
  State<_UpdatePromptPresentation> createState() =>
      _UpdatePromptPresentationState();
}

class _UpdatePromptPresentationState extends State<_UpdatePromptPresentation> {
  final _backgroundFocus = FocusNode(debugLabel: 'Update prompt background');
  final _promptFocus = FocusNode(debugLabel: 'Update prompt');
  final _initialFocus = FocusNode(debugLabel: 'Defer update');
  final _modalShortcuts = ShortcutManager(
    modal: true,
    shortcuts: WidgetsApp.defaultShortcuts,
  );
  FocusScopeNode? _enclosingScope;
  FocusNode? _returnFocus;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_enclosingScope == null) {
      _enclosingScope = FocusScope.of(context);
      if (widget.offer != null) _enterPrompt();
    }
  }

  @override
  void didUpdateWidget(covariant _UpdatePromptPresentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offer == null && widget.offer != null) {
      _enterPrompt();
    } else if (oldWidget.offer != null && widget.offer == null) {
      _leavePrompt();
    }
  }

  void _enterPrompt() {
    _returnFocus = _enclosingScope?.focusedControlInTree;
    _backgroundFocus.descendantsAreFocusable = false;
    _initialFocus.requestFocus();
  }

  void _leavePrompt() {
    final current = _promptFocus.focusedControlInTree;
    final ownsFocus =
        _promptFocus.hasFocus &&
        (current == _promptFocus || _promptFocus.descendants.contains(current));
    _backgroundFocus.descendantsAreFocusable = true;
    final target = _returnFocus;
    _returnFocus = null;
    if (ownsFocus &&
        target?.context?.mounted == true &&
        target!.canRequestFocus) {
      target.requestFocus();
    }
  }

  @override
  void dispose() {
    _backgroundFocus.dispose();
    _promptFocus.dispose();
    _initialFocus.dispose();
    _modalShortcuts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    return Stack(
      children: [
        Focus(
          focusNode: _backgroundFocus,
          canRequestFocus: false,
          includeSemantics: false,
          descendantsAreFocusable: offer == null,
          child: ExcludeSemantics(
            excluding: offer != null,
            child: widget.child,
          ),
        ),
        if (offer != null) ...[
          ModalBarrier(
            dismissible: false,
            color: context.colorScheme.background.withValues(
              alpha: context.motion.compactPaneSwipeScrimOpacityFactor,
            ),
          ),
          Focus(
            focusNode: _promptFocus,
            canRequestFocus: false,
            includeSemantics: false,
            child: AxiModalFocusScope(
              initialFocusNode: _initialFocus,
              semanticsLabel: _UpdatePromptContent.title(context, offer),
              child: Shortcuts.manager(
                manager: _modalShortcuts,
                child: PopScope(
                  canPop: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: context.sizing.dialogMaxWidth,
                      ),
                      child: _UpdatePromptContent(
                        state: widget.state,
                        offer: offer,
                        initialFocusNode: _initialFocus,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _UpdatePromptContent extends StatelessWidget {
  const _UpdatePromptContent({
    required this.state,
    required this.offer,
    required this.initialFocusNode,
  });

  final UpdateState state;
  final UpdateOffer offer;
  final FocusNode initialFocusNode;

  static String title(BuildContext context, UpdateOffer offer) =>
      offer.kind == UpdateOfferKind.shorebirdRestart
      ? context.l10n.updatePromptPatchReadyTitle
      : context.l10n.updatePromptTitle;

  String _dialogMessage(BuildContext context) {
    if (offer.kind == UpdateOfferKind.shorebirdRestart) {
      return context.l10n.updatePromptPatchReadyMessage;
    }
    final availableVersion = offer.availableVersion;
    if (availableVersion != null && availableVersion.isNotEmpty) {
      return context.l10n.updatePromptStoreMessageVersion(availableVersion);
    }
    return context.l10n.updatePromptStoreMessage;
  }

  String _actionFailureLabel(
    BuildContext context,
    UpdateActionFailure actionFailure,
  ) => switch (actionFailure) {
    UpdateActionFailure.openStoreFailed => context.l10n.updateActionOpenFailed,
    UpdateActionFailure.startUpdateFailed => context.l10n.updateActionFailed,
    UpdateActionFailure.userDeclined => context.l10n.updateActionDeclined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.spacing.m,
        children: [
          Text(title(context, offer), style: context.modalHeaderTextStyle),
          Text(_dialogMessage(context), style: context.textTheme.p),
          if (state.actionFailure != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _actionFailureLabel(context, state.actionFailure!),
                style: context.textTheme.small,
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              if (offer.kind == UpdateOfferKind.shorebirdRestart)
                AxiButton.primary(
                  focusNode: initialFocusNode,
                  busy: state.isPerformingAction,
                  onPressed: state.isPerformingAction
                      ? null
                      : () => context.read<UpdateCubit>().dismissCurrentOffer(),
                  child: Text(l10n.updateActionOk),
                )
              else ...[
                AxiButton.secondary(
                  focusNode: initialFocusNode,
                  busy: state.isPerformingAction,
                  onPressed: state.isPerformingAction
                      ? null
                      : () => context.read<UpdateCubit>().dismissCurrentOffer(),
                  child: Text(l10n.updateActionLater),
                ),
                AxiButton.primary(
                  loading: state.isPerformingAction,
                  onPressed: state.isPerformingAction
                      ? null
                      : () => context.read<UpdateCubit>().startUpdate(),
                  child: Text(l10n.updateActionUpdate),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class UpdateStatusBanner extends StatelessWidget {
  const UpdateStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateCubit, UpdateState>(
      builder: (context, state) {
        final currentOffer = state.currentOffer;
        return AxiAnimatedSize(
          duration: baseAnimationDuration,
          curve: Curves.easeInOut,
          child: currentOffer == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: EdgeInsets.all(context.spacing.xs),
                  child: Text(
                    _bannerLabel(context, currentOffer),
                    style: context.textTheme.small,
                  ),
                ),
        );
      },
    );
  }

  String _bannerLabel(BuildContext context, UpdateOffer offer) {
    if (offer.kind == UpdateOfferKind.shorebirdRestart) {
      return context.l10n.updateStatusPatchReady;
    }
    final availableVersion = offer.availableVersion;
    if (availableVersion != null && availableVersion.isNotEmpty) {
      return context.l10n.updateStatusStoreAvailableVersion(availableVersion);
    }
    return context.l10n.updateStatusStoreAvailable;
  }
}
