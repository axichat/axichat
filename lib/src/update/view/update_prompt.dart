// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/update/bloc/update_cubit.dart';
import 'package:axichat/src/update/update_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class UpdatePromptOverlay extends StatelessWidget {
  const UpdatePromptOverlay({
    super.key,
    required this.child,
    required this.canPresentPrompt,
    this.backButtonDispatcher,
  });

  final Widget child;
  final bool canPresentPrompt;
  final BackButtonDispatcher? backButtonDispatcher;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateCubit, UpdateState>(
      builder: (context, state) => _UpdatePromptPresentation(
        state: state,
        offer: canPresentPrompt ? state.pendingOffer : null,
        backButtonDispatcher: backButtonDispatcher,
        child: child,
      ),
    );
  }
}

class UpdatePromptNavigationScope extends InheritedWidget {
  const UpdatePromptNavigationScope._({
    required this.presented,
    required _UpdatePromptPresentationState owner,
    required super.child,
  }) : _owner = owner;

  final bool presented;
  final _UpdatePromptPresentationState _owner;

  static UpdatePromptNavigationScope? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdatePromptNavigationScope>();

  static bool isPresentedOf(BuildContext context) =>
      _maybeOf(context)?.presented == true;

  @override
  bool updateShouldNotify(UpdatePromptNavigationScope oldWidget) =>
      oldWidget.presented != presented || oldWidget._owner != _owner;
}

class UpdatePromptRouteGuard extends StatefulWidget {
  const UpdatePromptRouteGuard({super.key, required this.child});

  final Widget child;

  @override
  State<UpdatePromptRouteGuard> createState() => _UpdatePromptRouteGuardState();
}

class _UpdatePromptRouteGuardState extends State<UpdatePromptRouteGuard> {
  _UpdatePromptPresentationState? _owner;
  NavigatorState? _navigator;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = UpdatePromptNavigationScope._maybeOf(context)?._owner;
    final navigator = ModalRoute.of(context)?.navigator;
    if (owner == _owner && navigator == _navigator) return;
    final previousNavigator = _navigator;
    if (previousNavigator != null) {
      _owner?._unregisterNavigator(previousNavigator);
    }
    _owner = owner;
    _navigator = navigator;
    if (navigator != null) owner?._registerNavigator(navigator);
  }

  @override
  void dispose() {
    final navigator = _navigator;
    if (navigator != null) _owner?._unregisterNavigator(navigator);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !UpdatePromptNavigationScope.isPresentedOf(context),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _owner?._dismiss();
    },
    child: widget.child,
  );
}

class _UpdatePromptPresentation extends StatefulWidget {
  const _UpdatePromptPresentation({
    required this.state,
    required this.offer,
    required this.backButtonDispatcher,
    required this.child,
  });

  final UpdateState state;
  final UpdateOffer? offer;
  final BackButtonDispatcher? backButtonDispatcher;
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
  ChildBackButtonDispatcher? _backDispatcher;
  final Map<NavigatorState, int> _navigators = {};
  bool _navigationGestureInProgress = false;

  bool get _presented => widget.offer != null && !_navigationGestureInProgress;

  @override
  void initState() {
    super.initState();
    _attachBackDispatcher();
  }

  void _attachBackDispatcher() {
    _backDispatcher?.removeCallback(_handleBack);
    _backDispatcher =
        widget.backButtonDispatcher?.createChildBackButtonDispatcher()
          ?..addCallback(_handleBack);
  }

  Future<bool> _handleBack() {
    if (!_presented) return SynchronousFuture(false);
    _dismiss();
    return SynchronousFuture(true);
  }

  void _dismiss() {
    if (_presented) context.read<UpdateCubit>().dismissCurrentOffer();
  }

  void _takeBackPriority() {
    if (_presented && widget.backButtonDispatcher?.hasCallbacks == true) {
      _backDispatcher?.takePriority();
    }
  }

  void _registerNavigator(NavigatorState navigator) {
    final registrations = _navigators[navigator];
    if (registrations != null) {
      _navigators[navigator] = registrations + 1;
      return;
    }
    _navigators[navigator] = 1;
    navigator.userGestureInProgressNotifier.addListener(
      _navigationGestureChanged,
    );
    _takeBackPriority();
  }

  void _unregisterNavigator(NavigatorState navigator) {
    final registrations = _navigators[navigator];
    if (registrations == null) return;
    if (registrations > 1) {
      _navigators[navigator] = registrations - 1;
      return;
    }
    _navigators.remove(navigator);
    navigator.userGestureInProgressNotifier.removeListener(
      _navigationGestureChanged,
    );
  }

  void _navigationGestureChanged() {
    final inProgress = _navigators.keys.any(
      (navigator) => navigator.userGestureInProgress,
    );
    if (inProgress == _navigationGestureInProgress) return;
    final wasPresented = _presented;
    if (wasPresented && inProgress) _leavePrompt();
    setState(() => _navigationGestureInProgress = inProgress);
    if (!wasPresented && _presented) _enterPrompt();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_enclosingScope == null) {
      _enclosingScope = FocusScope.of(context);
      if (_presented) _enterPrompt();
    }
  }

  @override
  void didUpdateWidget(covariant _UpdatePromptPresentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backButtonDispatcher != widget.backButtonDispatcher) {
      _attachBackDispatcher();
    }
    if (oldWidget.offer == null && _presented) {
      _enterPrompt();
    } else if (oldWidget.offer != null &&
        widget.offer == null &&
        !_navigationGestureInProgress) {
      _leavePrompt();
    }
  }

  void _enterPrompt() {
    _returnFocus = _enclosingScope?.focusedControlInTree;
    _backgroundFocus.descendantsAreFocusable = false;
    _initialFocus.requestFocus();
    _takeBackPriority();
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
    _backDispatcher?.removeCallback(_handleBack);
    for (final navigator in _navigators.keys) {
      navigator.userGestureInProgressNotifier.removeListener(
        _navigationGestureChanged,
      );
    }
    _navigators.clear();
    _backgroundFocus.dispose();
    _promptFocus.dispose();
    _initialFocus.dispose();
    _modalShortcuts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offer = _presented ? widget.offer : null;
    return UpdatePromptNavigationScope._(
      presented: offer != null,
      owner: this,
      child: Stack(
        children: [
          Focus(
            focusNode: _backgroundFocus,
            canRequestFocus: false,
            includeSemantics: false,
            descendantsAreFocusable: offer == null,
            child: ExcludeSemantics(
              excluding: offer != null,
              child: AxiRouteVisibility(
                current:
                    offer == null && AxiRouteVisibility.isCurrentOf(context),
                child: widget.child,
              ),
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
                  child: Actions(
                    actions: {
                      DismissIntent: CallbackAction<DismissIntent>(
                        onInvoke: (_) => _dismiss(),
                      ),
                    },
                    child: SafeArea(
                      child: Padding(
                        padding: MediaQuery.viewInsetsOf(context),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: context.sizing.dialogMaxWidth,
                            ),
                            child: SingleChildScrollView(
                              reverse: true,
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
                ),
              ),
            ),
          ],
        ],
      ),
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
                  onPressed: () =>
                      context.read<UpdateCubit>().dismissCurrentOffer(),
                  child: Text(l10n.updateActionOk),
                )
              else ...[
                AxiButton.secondary(
                  focusNode: initialFocusNode,
                  onPressed: () =>
                      context.read<UpdateCubit>().dismissCurrentOffer(),
                  child: Text(
                    state.isPerformingAction
                        ? l10n.commonClose
                        : l10n.updateActionLater,
                  ),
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
        final currentOffer = state.statusOffer;
        return AxiAnimatedSize(
          duration: baseAnimationDuration,
          curve: Curves.easeInOut,
          child: currentOffer == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: EdgeInsets.all(context.spacing.xs),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          state.isPerformingAction
                              ? context.l10n.updateStatusInProgress
                              : state.actionFailure != null
                              ? switch (state.actionFailure!) {
                                  UpdateActionFailure.openStoreFailed =>
                                    context.l10n.updateActionOpenFailed,
                                  UpdateActionFailure.startUpdateFailed =>
                                    context.l10n.updateActionFailed,
                                  UpdateActionFailure.userDeclined =>
                                    context.l10n.updateActionDeclined,
                                }
                              : _bannerLabel(context, currentOffer),
                          style: context.textTheme.small,
                        ),
                      ),
                      AxiButton.ghost(
                        onPressed: () =>
                            context.read<UpdateCubit>().showCurrentOffer(),
                        child: Text(context.l10n.updateActionShowStatus),
                      ),
                    ],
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
