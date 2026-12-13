// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp_activity/bloc/xmpp_activity_cubit.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class OperationOverlay extends StatelessWidget {
  const OperationOverlay({
    super.key,
    this.visibleKinds,
    this.padding,
    this.embeddedInScrollView = false,
    this.operationFilter,
  });

  final Set<XmppOperationKind>? visibleKinds;
  final EdgeInsetsGeometry? padding;
  final bool embeddedInScrollView;
  final bool Function(XmppOperation)? operationFilter;

  @override
  Widget build(BuildContext context) {
    final current = AxiRouteVisibility.isCurrentOf(context);
    return Offstage(
      offstage: !current,
      child: TickerMode(
        enabled: current,
        child: _OperationOverlay(
          visibleKinds: visibleKinds,
          padding: padding,
          embeddedInScrollView: embeddedInScrollView,
          operationFilter: operationFilter,
          visibility: context
              .watch<SettingsCubit>()
              .state
              .reconnectOverlayVisibility,
        ),
      ),
    );
  }
}

class _OperationOverlay extends StatefulWidget {
  const _OperationOverlay({
    required this.visibleKinds,
    required this.padding,
    required this.embeddedInScrollView,
    required this.visibility,
    required this.operationFilter,
  });

  final Set<XmppOperationKind>? visibleKinds;
  final EdgeInsetsGeometry? padding;
  final bool embeddedInScrollView;
  final ReconnectOverlayVisibility visibility;
  final bool Function(XmppOperation)? operationFilter;

  @override
  State<_OperationOverlay> createState() => _OperationOverlayState();
}

class _OperationOverlayState extends State<_OperationOverlay>
    with TickerProviderStateMixin, AxiVisibilityState<_OperationOverlay> {
  static const _entryCurve = Curves.easeOutCubic;
  static const _exitCurve = Curves.easeInCubic;
  static const _entryOpacity = 0.0;
  static const _entrySize = 0.0;
  static const _exitMotionPhaseEnd = 0.72;

  static const _completionExitDelay = Duration(seconds: 1);
  static const _toastSlideOffset = Offset(0.22, 0.0);

  final _listKey = GlobalKey<SliverAnimatedListState>();
  final List<_ToastEntry> _entries = <_ToastEntry>[];
  final List<_ToastEntry> _removingEntries = <_ToastEntry>[];
  final List<_PendingInsertion> _pendingInsertions = <_PendingInsertion>[];
  final Map<String, Timer> _removalDisposalTimers = <String, Timer>{};
  final Map<String, Timer> _statusRevealTimers = <String, Timer>{};
  Timer? _insertCooldownTimer;
  bool _isInsertAnimating = false;
  final List<String> _pendingRemovals = <String>[];
  Timer? _removalCooldownTimer;
  bool _isRemoving = false;

  @override
  void onAxiVisibilityChanged(bool visible) {
    if (!visible) {
      _pendingInsertions.clear();
      _pendingRemovals.clear();
      for (final timer in _statusRevealTimers.values) {
        timer.cancel();
      }
      _statusRevealTimers.clear();
      for (final entry in _entries) {
        entry
          ..pauseExit()
          ..pendingFinalOperation = null;
      }
    }
    _syncOperations(
      context.read<XmppActivityCubit>().state.operations,
      becameVisible: visible,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncOperations(context.read<XmppActivityCubit>().state.operations);
  }

  @override
  void didUpdateWidget(_OperationOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visibleKinds != widget.visibleKinds ||
        oldWidget.operationFilter != widget.operationFilter ||
        oldWidget.visibility != widget.visibility) {
      _syncOperations(context.read<XmppActivityCubit>().state.operations);
    }
  }

  @override
  void dispose() {
    for (final timer in _removalDisposalTimers.values.toList(growable: false)) {
      timer.cancel();
    }
    _removalDisposalTimers.clear();
    for (final timer in _statusRevealTimers.values.toList(growable: false)) {
      timer.cancel();
    }
    _statusRevealTimers.clear();
    _insertCooldownTimer?.cancel();
    _removalCooldownTimer?.cancel();
    for (final entry in _entries) {
      entry.dispose();
    }
    _entries.clear();
    for (final entry in _removingEntries) {
      entry.dispose();
    }
    _removingEntries.clear();
    super.dispose();
  }

  void _syncOperations(
    List<XmppOperation> operations, {
    bool becameVisible = false,
  }) {
    final listState = _listKey.currentState;
    if (listState == null) {
      for (final entry in _entries) {
        entry.dispose();
      }
      _entries.clear();
    }
    if (!isAxiVisible && _entries.isEmpty) return;
    final List<XmppOperation> visibleOperations = operations
        .where(_shouldDisplayOperation)
        .toList(growable: false);
    final List<XmppOperation> coalesced = _coalesceOperations(
      visibleOperations,
    );
    final Map<String, XmppOperation> incoming = <String, XmppOperation>{
      for (final operation in coalesced) operation.id: operation,
    };
    final Set<String> rawOperationIds = {
      for (final operation in visibleOperations) operation.id,
    };
    var shouldRebuild = false;
    final List<String> removalQueue = <String>[];

    for (final entry in _entries) {
      final updated = incoming.remove(entry.operation.id);
      if (updated == null) {
        if (entry.exitRemaining != null &&
            entry.operation.kind != XmppOperationKind.draftSave &&
            entry.exitWasPaused &&
            TickerMode.getValuesNotifier(context).value.enabled &&
            _shouldDisplayOperation(entry.operation) &&
            (entry.operation.kind != XmppOperationKind.pubSubFetch ||
                !coalesced.any(
                  (op) => op.kind == XmppOperationKind.pubSubFetch,
                )) &&
            !rawOperationIds.contains(entry.operation.id)) {
          _updateExitTimer(entry);
          continue;
        }
        if (!rawOperationIds.contains(entry.operation.id) ||
            entry.operation.kind == XmppOperationKind.pubSubFetch) {
          removalQueue.add(entry.operation.id);
        }
        continue;
      }
      shouldRebuild = _updateEntryOperation(entry, updated) || shouldRebuild;
    }

    for (final id in removalQueue) {
      if (isAxiVisible) {
        _queueRemoval(id);
      } else {
        _removeEntry(id, animated: false);
      }
    }

    if (listState == null || becameVisible) {
      for (final operation in incoming.values) {
        final index = _entries.length;
        _entries.add(_ToastEntry(operation: operation, vsync: this));
        listState?.insertItem(index, duration: Duration.zero);
        if (operation.status != XmppOperationStatus.inProgress) {
          _ensureExitScheduled(operation);
        }
      }
    } else if (isAxiVisible) {
      _syncPendingInsertions(coalesced);
      for (final operation in incoming.values) {
        _queueInsertion(operation);
      }
    }

    if (shouldRebuild) {
      setState(() {});
    }
    _processInsertQueue();
    _processRemovalQueue();
  }

  bool _updateEntryOperation(_ToastEntry entry, XmppOperation updated) {
    final changed = updated != entry.operation;
    entry.operation = updated;
    if (updated.status == XmppOperationStatus.inProgress) {
      _cancelExitTimer(updated.id);
      _cancelPendingRemoval(updated.id);
    } else {
      _ensureExitScheduled(updated);
    }
    return changed;
  }

  bool _insertEntry(_PendingInsertion pending) {
    final operation = pending.operation;
    if (operation.status != XmppOperationStatus.inProgress &&
        operation.status != XmppOperationStatus.failure) {
      return true;
    }
    if (_entries.any((entry) => entry.operation.id == operation.id)) {
      return true;
    }
    if (_removalDisposalTimers.containsKey(operation.id)) return false;
    final listState = _listKey.currentState;
    if (listState == null) {
      return false;
    }
    final index = _entries.length;
    final entry = _ToastEntry(operation: operation, vsync: this);
    _entries.add(entry);
    listState.insertItem(index, duration: _resolveAnimationDuration());
    final finalOperation = pending.finalOperation;
    if (finalOperation != null) {
      _scheduleStatusReveal(entry, finalOperation);
    } else if (operation.status == XmppOperationStatus.failure) {
      _ensureExitScheduled(operation);
    }
    return true;
  }

  void _syncPendingInsertions(List<XmppOperation> operations) {
    final Map<String, XmppOperation> incoming = <String, XmppOperation>{
      for (final operation in operations) operation.id: operation,
    };
    _pendingInsertions.removeWhere((pending) {
      final XmppOperation? updated = incoming[pending.operation.id];
      if (pending.operation.status == XmppOperationStatus.failure &&
          pending.operation.failure is XmppPubSubOperation) {
        return !_shouldDisplayOperation(pending.operation);
      }
      if (updated == null) {
        return pending.finalOperation == null;
      }
      return updated.status != XmppOperationStatus.inProgress &&
          updated.kind != XmppOperationKind.draftSave;
    });
    for (var index = 0; index < _pendingInsertions.length; index += 1) {
      final pending = _pendingInsertions[index];
      final XmppOperation? updated = incoming[pending.operation.id];
      if (updated != null) {
        pending.updateFrom(updated);
      }
    }
  }

  void _queueInsertion(XmppOperation operation) {
    if (operation.status != XmppOperationStatus.inProgress &&
        operation.kind != XmppOperationKind.draftSave) {
      if (operation.status == XmppOperationStatus.failure) {
        _queuePendingInsertion(operation);
      }
      return;
    }
    _queuePendingInsertion(operation);
  }

  void _queuePendingInsertion(XmppOperation operation) {
    if (_entries.any((entry) => entry.operation.id == operation.id)) {
      return;
    }
    final int pendingIndex = _pendingInsertions.indexWhere(
      (entry) => entry.operation.id == operation.id,
    );
    if (pendingIndex != -1) {
      _pendingInsertions[pendingIndex].updateFrom(operation);
      return;
    }
    _pendingInsertions.add(
      _PendingInsertion.fromOperation(
        operation,
        showFailureProgress:
            widget.visibility != ReconnectOverlayVisibility.errorsOnly &&
            operation.failure is! XmppPubSubOperation,
      ),
    );
    _processInsertQueue();
  }

  void _processInsertQueue() {
    if (!mounted ||
        !isAxiVisible ||
        _isInsertAnimating ||
        _pendingInsertions.isEmpty) {
      return;
    }
    final pending = _pendingInsertions.removeAt(0);
    _isInsertAnimating = true;
    final inserted = _insertEntry(pending);
    if (!inserted) {
      _isInsertAnimating = false;
      _pendingInsertions.insert(0, pending);
      return;
    }
    _startInsertCooldown();
  }

  void _startInsertCooldown() {
    _insertCooldownTimer?.cancel();
    final duration = _resolveAnimationDuration();
    if (duration == Duration.zero) {
      _isInsertAnimating = false;
      _processInsertQueue();
      return;
    }
    _insertCooldownTimer = Timer(duration, () {
      if (!mounted) {
        return;
      }
      _isInsertAnimating = false;
      _processInsertQueue();
    });
  }

  void _ensureExitScheduled(XmppOperation operation) {
    if ((operation.retainFailure || operation.retryable) &&
        operation.status == XmppOperationStatus.failure) {
      _cancelExitTimer(operation.id);
      _cancelPendingRemoval(operation.id);
      return;
    }
    if (!isAxiVisible) return;
    final entry = _entries
        .where((e) => e.operation.id == operation.id)
        .firstOrNull;
    if (entry == null) return;
    entry.exitRemaining ??= operation.kind == XmppOperationKind.draftSave
        ? XmppActivityCubit.saveConfirmationRetention
        : _completionExitDelay;
    _updateExitTimer(entry);
  }

  void _updateExitTimer(_ToastEntry entry) {
    final remaining = entry.exitRemaining;
    if (remaining == null) return;
    if (!isAxiVisible) {
      entry.pauseExit();
      return;
    }
    if (entry.hovered || entry.focused || entry.heldPointers.isNotEmpty) {
      entry.exitWasPaused = true;
      entry.pauseExit();
      return;
    }
    if (entry.exitTimer != null) return;
    entry.exitElapsed.start();
    entry.exitTimer = Timer(remaining, () {
      entry.clearExit();
      if (entry.operation.kind == XmppOperationKind.draftSave) {
        context.read<XmppActivityCubit>().dismissSaveConfirmation(
          entry.operation.id,
        );
      }
      _queueRemoval(entry.operation.id);
    });
  }

  void _cancelExitTimer(String id) {
    _entries
        .where((entry) => entry.operation.id == id)
        .firstOrNull
        ?.clearExit();
  }

  void _cancelPendingRemoval(String id) {
    _pendingRemovals.removeWhere((pendingId) => pendingId == id);
  }

  void _queueRemoval(String id) {
    if (_pendingRemovals.contains(id)) {
      return;
    }
    if (_entries.indexWhere((entry) => entry.operation.id == id) == -1) {
      return;
    }
    _pendingRemovals.add(id);
    _processRemovalQueue();
  }

  void _processRemovalQueue() {
    if (!mounted || !isAxiVisible || _isRemoving || _pendingRemovals.isEmpty) {
      return;
    }
    final id = _pendingRemovals.removeAt(0);
    if (_entries.indexWhere((entry) => entry.operation.id == id) == -1) {
      _processRemovalQueue();
      return;
    }
    _isRemoving = true;
    _removeEntry(id, animated: true);
    _startRemovalCooldown();
  }

  void _startRemovalCooldown() {
    _removalCooldownTimer?.cancel();
    final duration = _resolveAnimationDuration();
    if (duration == Duration.zero) {
      _isRemoving = false;
      _processRemovalQueue();
      return;
    }
    _removalCooldownTimer = Timer(duration, () {
      if (!mounted) {
        return;
      }
      _isRemoving = false;
      _processRemovalQueue();
    });
  }

  void _removeEntry(String id, {required bool animated}) {
    _cancelExitTimer(id);
    _cancelStatusReveal(id);
    final index = _entries.indexWhere((entry) => entry.operation.id == id);
    if (index == -1) {
      return;
    }
    final removedEntry = _entries.removeAt(index);
    final listState = _listKey.currentState;
    if (!animated || listState == null) {
      listState?.removeItem(
        index,
        (_, _) => const SizedBox.shrink(),
        duration: Duration.zero,
      );
      removedEntry.dispose();
      setState(() {});
      return;
    }
    final duration = _resolveAnimationDuration();
    _removingEntries.add(removedEntry);
    listState.removeItem(index, (context, animation) {
      if (_entries.any((entry) => entry.operation.id == id)) {
        return const SizedBox.shrink();
      }
      return _RemovingToastListItem(
        operation: removedEntry.operation,
        animation: animation,
        spinnerController: removedEntry.spinnerController,
      );
    }, duration: duration);
    _removalDisposalTimers[removedEntry.operation.id] = Timer(duration, () {
      _removalDisposalTimers.remove(removedEntry.operation.id);
      _removingEntries.remove(removedEntry);
      removedEntry.dispose();
      _processInsertQueue();
    });
  }

  void _scheduleStatusReveal(_ToastEntry entry, XmppOperation finalOperation) {
    _cancelPendingRemoval(finalOperation.id);
    entry.pendingFinalOperation = finalOperation;
    if (entry.spinnerMinimumElapsed) {
      _revealStatus(finalOperation);
      return;
    }
    if (!_statusRevealTimers.containsKey(finalOperation.id)) {
      _restartStatusRevealTimer(entry);
      if (entry.spinnerMinimumElapsed) {
        _revealStatus(finalOperation);
        return;
      }
      entry.pendingFinalOperation = finalOperation;
    }
  }

  void _revealStatus(XmppOperation finalOperation) {
    final index = _entries.indexWhere(
      (entry) => entry.operation.id == finalOperation.id,
    );
    if (index == -1) {
      return;
    }
    final entry = _entries[index];
    if (entry.operation.triggerRevision != finalOperation.triggerRevision) {
      return;
    }
    entry.operation = finalOperation;
    entry.pendingFinalOperation = null;
    _cancelStatusReveal(finalOperation.id);
    _cancelPendingRemoval(finalOperation.id);
    _ensureExitScheduled(finalOperation);
    setState(() {});
  }

  void _cancelStatusReveal(String id) {
    final timer = _statusRevealTimers.remove(id);
    timer?.cancel();
    final index = _entries.indexWhere((entry) => entry.operation.id == id);
    if (index != -1) {
      _entries[index].pendingFinalOperation = null;
    }
  }

  void _restartStatusRevealTimer(_ToastEntry entry) {
    final operation = entry.operation;
    _cancelStatusReveal(operation.id);
    entry
      ..pendingFinalOperation = null
      ..spinnerMinimumElapsed = false;
    final minimumDuration = _resolveMinimumStatusRevealDuration();
    if (minimumDuration == Duration.zero) {
      entry.spinnerMinimumElapsed = true;
      return;
    }
    _statusRevealTimers[operation.id] = Timer(minimumDuration, () {
      if (!mounted) {
        return;
      }
      _statusRevealTimers.remove(operation.id);
      final index = _entries.indexWhere(
        (entry) => entry.operation.id == operation.id,
      );
      if (index == -1) {
        return;
      }
      final currentEntry = _entries[index];
      if (currentEntry.operation.triggerRevision != operation.triggerRevision) {
        return;
      }
      currentEntry.spinnerMinimumElapsed = true;
      final pendingFinalOperation = currentEntry.pendingFinalOperation;
      if (pendingFinalOperation != null) {
        _revealStatus(pendingFinalOperation);
      }
    });
  }

  Duration _resolveMinimumStatusRevealDuration() {
    return baseAnimationDuration * 2;
  }

  Duration _resolveAnimationDuration() {
    return baseAnimationDuration;
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<XmppActivityCubit, XmppActivityState>(
      listener: (context, state) => _syncOperations(state.operations),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding:
              widget.padding ??
              EdgeInsets.only(
                left:
                    context.spacing.m + MediaQuery.of(context).viewPadding.left,
                right:
                    context.spacing.m +
                    MediaQuery.of(context).viewPadding.right,
                bottom: context.spacing.l + _resolveBottomInset(context),
              ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.sizing.toastMaxWidth,
              maxHeight: widget.embeddedInScrollView
                  ? double.infinity
                  : context.sizing.menuMaxHeight,
            ),
            child: CustomScrollView(
              scrollBehavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              shrinkWrap: true,
              primary: widget.embeddedInScrollView ? false : null,
              physics: const NeverScrollableScrollPhysics(),
              clipBehavior: Clip.none,
              hitTestBehavior: HitTestBehavior.deferToChild,
              slivers: [
                SliverAnimatedList(
                  key: _listKey,
                  initialItemCount: _entries.length,
                  findChildIndexCallback: (key) {
                    if (key is! ValueKey<String>) return null;
                    final index = _entries.indexWhere(
                      (entry) => entry.operation.id == key.value,
                    );
                    return index < 0 ? null : index;
                  },
                  itemBuilder: (context, index, animation) {
                    final entry = _entries[index];
                    return _EnteringToastListItem(
                      key: ValueKey(entry.operation.id),
                      animation: animation,
                      child: MouseRegion(
                        onEnter: (_) {
                          entry.hovered = true;
                          _updateExitTimer(entry);
                        },
                        onExit: (_) {
                          entry.hovered = false;
                          _updateExitTimer(entry);
                        },
                        child: Focus(
                          onFocusChange: (value) {
                            entry.focused = value;
                            _updateExitTimer(entry);
                          },
                          child: Listener(
                            onPointerDown: (event) {
                              entry.heldPointers.add(event.pointer);
                              _updateExitTimer(entry);
                            },
                            onPointerUp: (event) {
                              entry.heldPointers.remove(event.pointer);
                              _updateExitTimer(entry);
                            },
                            onPointerCancel: (event) {
                              entry.heldPointers.remove(event.pointer);
                              _updateExitTimer(entry);
                            },
                            child: _OperationToast(
                              operation: entry.operation,
                              spinnerController: entry.spinnerController,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _shouldDisplayOperation(XmppOperation operation) {
    if (widget.operationFilter?.call(operation) == false) {
      return false;
    }
    final visibleKinds = widget.visibleKinds;
    if (visibleKinds != null && !visibleKinds.contains(operation.kind)) {
      return false;
    }
    switch (operation.kind) {
      case XmppOperationKind.pubSubBookmarks:
      case XmppOperationKind.pubSubConversations:
      case XmppOperationKind.pubSubDrafts:
      case XmppOperationKind.pubSubSpam:
      case XmppOperationKind.pubSubAddressBlock:
      case XmppOperationKind.pubSubCalendarSnapshot:
      case XmppOperationKind.pubSubAvatarMetadata:
      case XmppOperationKind.pubSubFetch:
      case XmppOperationKind.mamGlobalSync:
      case XmppOperationKind.mamMucSync:
        if (widget.visibility == ReconnectOverlayVisibility.hidden ||
            (widget.visibility == ReconnectOverlayVisibility.errorsOnly &&
                operation.status != XmppOperationStatus.failure)) {
          return false;
        }
      default:
        break;
    }
    if (operation.status == XmppOperationStatus.failure) {
      return true;
    }
    return switch (operation.kind) {
      XmppOperationKind.pubSubDrafts ||
      XmppOperationKind.pubSubFetch ||
      XmppOperationKind.pubSubAvatarMetadata => operation.manualRefresh,
      XmppOperationKind.mamFetch => false,
      _ => true,
    };
  }

  double _resolveBottomInset(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final viewPadding = MediaQuery.of(context).viewPadding.bottom;
    if (viewInsets > viewPadding) {
      return viewInsets;
    }
    return viewPadding;
  }

  List<XmppOperation> _coalesceOperations(List<XmppOperation> operations) {
    XmppOperation? pubSubFetchOperation;
    final List<XmppOperation> resolved = <XmppOperation>[];
    final folderOperations = <String, XmppOperation>{};
    for (final operation in operations) {
      if (operation.accountJid case final String accountJid
          when operation.pubSubOperation?.isFolderSync == true) {
        final previous = folderOperations[accountJid];
        if (previous == null ||
            !operation.startedAt.isBefore(previous.startedAt)) {
          folderOperations[accountJid] = operation;
        }
        continue;
      }
      if (operation.kind != XmppOperationKind.pubSubFetch ||
          operation.pubSubOperation?.featureLabel(context.l10n) != null ||
          operation.failure is XmppPubSubOperation) {
        resolved.add(operation);
        continue;
      }
      if (pubSubFetchOperation == null) {
        pubSubFetchOperation = operation;
        continue;
      }
      if (pubSubFetchOperation.status != XmppOperationStatus.inProgress &&
          operation.status == XmppOperationStatus.inProgress) {
        pubSubFetchOperation = operation;
        continue;
      }
      if (pubSubFetchOperation.status == XmppOperationStatus.inProgress &&
          operation.status != XmppOperationStatus.inProgress) {
        continue;
      }
      if (operation.startedAt.isAfter(pubSubFetchOperation.startedAt)) {
        pubSubFetchOperation = operation;
      }
    }
    if (pubSubFetchOperation != null) {
      resolved.add(pubSubFetchOperation);
    }
    resolved.addAll(folderOperations.values);
    return resolved;
  }
}

class _OperationToast extends StatelessWidget {
  const _OperationToast({
    required this.operation,
    required this.spinnerController,
  });

  final XmppOperation operation;
  final AnimationController spinnerController;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final l10n = context.l10n;
    final feature = operation.pubSubOperation?.featureLabel(l10n);
    final operationLabel = switch (operation.failure) {
      final XmppPubSubOperation cause
          when operation.status == XmppOperationStatus.failure =>
        cause.failureMessage(l10n),
      _ when feature != null =>
        '$feature · ${_resolveOperationLabel(l10n, operation.labelKey)}',
      _ => _resolveOperationLabel(l10n, operation.labelKey),
    };
    final statusLabel = switch (operation.targetProgress) {
      (:final succeeded, :final total) => l10n.xmppOperationProgressSummary(
        operationLabel,
        succeeded,
        total,
      ),
      null => operationLabel,
    };
    final isFailure = operation.status == XmppOperationStatus.failure;
    final surfaceColor = isFailure ? colorScheme.destructive : colorScheme.card;
    final textColor = isFailure
        ? colorScheme.destructiveForeground
        : colorScheme.foreground;

    return Semantics(
      liveRegion: true,
      child: AxiModalSurface(
        backgroundColor: surfaceColor,
        cornerRadius: context.radii.containerSm,
        padding: EdgeInsets.all(context.spacing.s),
        child: _OperationToastContent(
          leading: _OperationStatusIcon(
            status: operation.status,
            spinnerController: spinnerController,
          ),
          title: Text(
            statusLabel,
            textAlign: TextAlign.start,
            style: context.textTheme.small.copyWith(color: textColor),
          ),
          detailSpacing: context.spacing.xxs,
          details: [
            if (operation.accountLabel case final accountLabel?)
              Text(
                accountLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: isFailure
                    ? context.textTheme.metadata.copyWith(color: textColor)
                    : context.textTheme.metadata,
              ),
            if (operation.retryable && isFailure)
              _PublicationRetryActions(operation: operation),
          ],
        ),
      ),
    );
  }
}

class _OperationToastContent extends StatelessWidget {
  const _OperationToastContent({
    required this.leading,
    required this.title,
    required this.details,
    this.detailSpacing = 0,
  });

  final Widget leading;
  final Widget title;
  final List<Widget> details;
  final double detailSpacing;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: detailSpacing,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.spacing.xs,
        children: [
          leading,
          Flexible(child: title),
        ],
      ),
      if (details.isNotEmpty)
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: context.sizing.menuItemIconSize + context.spacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: detailSpacing,
            children: details,
          ),
        ),
    ],
  );
}

class _PublicationRetryActions extends StatelessWidget {
  const _PublicationRetryActions({required this.operation});

  final XmppOperation operation;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocSelector<XmppActivityCubit, XmppActivityState, bool>(
      selector: (state) =>
          state.retryingAccounts.contains(operation.accountJid),
      builder: (context, retrying) => Wrap(
        spacing: context.spacing.xs,
        runSpacing: context.spacing.xxs,
        children: [
          AxiButton.secondary(
            size: AxiButtonSize.sm,
            loading: retrying,
            onPressed: retrying
                ? null
                : () => context.read<XmppActivityCubit>().retryOperation(
                    operation.id,
                  ),
            child: Text(l10n.commonRetry),
          ),
          AxiButton.ghost(
            size: AxiButtonSize.sm,
            foregroundColor: context.colorScheme.destructiveForeground,
            onPressed: retrying
                ? null
                : () => context.read<XmppActivityCubit>().dismissOperation(
                    operation.id,
                  ),
            child: Text(l10n.commonDismiss),
          ),
        ],
      ),
    );
  }
}

class _OperationStatusIcon extends StatelessWidget {
  const _OperationStatusIcon({
    required this.status,
    required this.spinnerController,
  });

  final XmppOperationStatus status;
  final AnimationController spinnerController;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return switch (status) {
      XmppOperationStatus.inProgress => SizedBox.square(
        dimension: context.sizing.menuItemIconSize,
        child: AxiProgressIndicator(
          color: colorScheme.primary,
          controller: spinnerController,
        ),
      ),
      XmppOperationStatus.success => Icon(
        Icons.check_circle_rounded,
        size: context.sizing.menuItemIconSize,
        color: colorScheme.primary,
      ),
      XmppOperationStatus.failure => Icon(
        Icons.error_rounded,
        size: context.sizing.menuItemIconSize,
        color: colorScheme.destructiveForeground,
      ),
    };
  }
}

class _PendingInsertion {
  _PendingInsertion({
    required this.operation,
    required this.finalOperation,
    required this.showFailureProgress,
  });

  factory _PendingInsertion.fromOperation(
    XmppOperation operation, {
    bool showFailureProgress = true,
  }) {
    if (operation.status == XmppOperationStatus.inProgress ||
        (!showFailureProgress &&
            operation.status == XmppOperationStatus.failure)) {
      return _PendingInsertion(
        operation: operation,
        finalOperation: null,
        showFailureProgress: showFailureProgress,
      );
    }
    return _PendingInsertion(
      operation: operation.copyWith(status: XmppOperationStatus.inProgress),
      finalOperation: operation,
      showFailureProgress: showFailureProgress,
    );
  }

  XmppOperation operation;
  XmppOperation? finalOperation;
  final bool showFailureProgress;

  void updateFrom(XmppOperation updated) {
    if (updated.status == XmppOperationStatus.inProgress ||
        (!showFailureProgress &&
            updated.status == XmppOperationStatus.failure)) {
      operation = updated;
      finalOperation = null;
      return;
    }
    operation = updated.copyWith(status: XmppOperationStatus.inProgress);
    finalOperation = updated;
  }
}

class _ToastEntry {
  _ToastEntry({required XmppOperation operation, required TickerProvider vsync})
    : _operation = operation,
      spinnerController = AnimationController(
        duration: CircularProgressIndicator.defaultAnimationDuration,
        vsync: vsync,
      ) {
    spinnerController.value = _initialSpinnerPhaseFor(operation);
    _syncSpinner();
  }

  XmppOperation _operation;
  XmppOperation get operation => _operation;

  set operation(XmppOperation value) {
    _operation = value;
    _syncSpinner();
  }

  void _syncSpinner() {
    if (operation.status == XmppOperationStatus.inProgress) {
      if (!spinnerController.isAnimating) spinnerController.repeat();
    } else {
      spinnerController.stop();
    }
  }

  bool hovered = false;
  bool focused = false;
  final heldPointers = <int>{};
  final exitElapsed = Stopwatch();
  Timer? exitTimer;
  Duration? exitRemaining;
  bool exitWasPaused = false;

  void pauseExit() {
    final remaining = exitRemaining;
    if (exitTimer == null || remaining == null) return;
    exitTimer!.cancel();
    exitTimer = null;
    exitElapsed.stop();
    final left = remaining - exitElapsed.elapsed;
    exitRemaining = left.isNegative ? Duration.zero : left;
    exitElapsed.reset();
  }

  void clearExit() {
    pauseExit();
    exitRemaining = null;
    exitWasPaused = false;
  }

  bool spinnerMinimumElapsed = false;
  XmppOperation? pendingFinalOperation;
  final AnimationController spinnerController;

  void dispose() {
    clearExit();
    spinnerController.dispose();
  }

  static double _initialSpinnerPhaseFor(XmppOperation operation) {
    var hash = 0;
    for (final codeUnit in operation.id.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    return hash / 0x7fffffff;
  }
}

class _EnteringToastListItem extends StatelessWidget {
  const _EnteringToastListItem({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Animation<double> curve = animation.drive(
      CurveTween(curve: _OperationOverlayState._entryCurve),
    );
    final Animation<double> fadeAnimation = Tween<double>(
      begin: _OperationOverlayState._entryOpacity,
      end: 1.0,
    ).animate(curve);
    final Animation<Offset> slideAnimation = Tween<Offset>(
      begin: _OperationOverlayState._toastSlideOffset,
      end: Offset.zero,
    ).animate(curve);

    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.xs),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedBuilder(
          animation: curve,
          child: child,
          builder: (context, child) {
            return Align(
              alignment: Alignment.bottomLeft,
              heightFactor:
                  _OperationOverlayState._entrySize +
                  (1.0 - _OperationOverlayState._entrySize) * curve.value,
              child: FadeTransition(
                opacity: fadeAnimation,
                child: SlideTransition(position: slideAnimation, child: child),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RemovingToastListItem extends StatelessWidget {
  const _RemovingToastListItem({
    required this.operation,
    required this.animation,
    required this.spinnerController,
  });

  final XmppOperation operation;
  final Animation<double> animation;
  final AnimationController spinnerController;

  @override
  Widget build(BuildContext context) {
    final removalProgress = ReverseAnimation(animation);
    final Animation<double> motionCurve = removalProgress.drive(
      CurveTween(
        curve: const Interval(
          0.0,
          _OperationOverlayState._exitMotionPhaseEnd,
          curve: _OperationOverlayState._exitCurve,
        ),
      ),
    );
    final Animation<double> collapseCurve = removalProgress.drive(
      CurveTween(
        curve: const Interval(
          _OperationOverlayState._exitMotionPhaseEnd,
          1.0,
          curve: _OperationOverlayState._exitCurve,
        ),
      ),
    );
    final Animation<double> fadeAnimation = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(motionCurve);
    final Animation<Offset> slideAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: _OperationOverlayState._toastSlideOffset,
    ).animate(motionCurve);

    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.xs),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedBuilder(
          animation: removalProgress,
          child: _OperationToast(
            operation: operation,
            spinnerController: spinnerController,
          ),
          builder: (context, child) {
            return Align(
              alignment: Alignment.bottomLeft,
              heightFactor: 1.0 - collapseCurve.value,
              child: FadeTransition(
                opacity: fadeAnimation,
                child: SlideTransition(position: slideAnimation, child: child),
              ),
            );
          },
        ),
      ),
    );
  }
}

String _resolveOperationLabel(
  AppLocalizations l10n,
  XmppOperationLabelKey labelKey,
) {
  return switch (labelKey) {
    XmppOperationLabelKey.pubSubBookmarksStart =>
      l10n.xmppOperationPubSubBookmarksStart,
    XmppOperationLabelKey.pubSubBookmarksSuccess =>
      l10n.xmppOperationPubSubBookmarksSuccess,
    XmppOperationLabelKey.pubSubBookmarksFailure =>
      l10n.xmppOperationPubSubBookmarksFailure,
    XmppOperationLabelKey.pubSubConversationsStart =>
      l10n.xmppOperationPubSubConversationsStart,
    XmppOperationLabelKey.pubSubConversationsSuccess =>
      l10n.xmppOperationPubSubConversationsSuccess,
    XmppOperationLabelKey.pubSubConversationsFailure =>
      l10n.xmppOperationPubSubConversationsFailure,
    XmppOperationLabelKey.pubSubDraftsStart =>
      l10n.xmppOperationPubSubDraftsStart,
    XmppOperationLabelKey.pubSubDraftsSuccess =>
      l10n.xmppOperationPubSubDraftsSuccess,
    XmppOperationLabelKey.pubSubDraftsFailure =>
      l10n.xmppOperationPubSubDraftsFailure,
    XmppOperationLabelKey.draftSaveStart => l10n.xmppOperationDraftSaveStart,
    XmppOperationLabelKey.draftSaveSuccess =>
      l10n.xmppOperationDraftSaveSuccess,
    XmppOperationLabelKey.draftSaveFailure =>
      l10n.xmppOperationDraftSaveFailure,
    XmppOperationLabelKey.pubSubSpamStart => l10n.xmppOperationPubSubSpamStart,
    XmppOperationLabelKey.pubSubSpamSuccess =>
      l10n.xmppOperationPubSubSpamSuccess,
    XmppOperationLabelKey.pubSubSpamFailure =>
      l10n.xmppOperationPubSubSpamFailure,
    XmppOperationLabelKey.pubSubAddressBlockStart =>
      l10n.xmppOperationPubSubEmailBlocklistStart,
    XmppOperationLabelKey.pubSubAddressBlockSuccess =>
      l10n.xmppOperationPubSubEmailBlocklistSuccess,
    XmppOperationLabelKey.pubSubAddressBlockFailure =>
      l10n.xmppOperationPubSubEmailBlocklistFailure,
    XmppOperationLabelKey.pubSubCalendarSnapshotStart =>
      l10n.xmppOperationPubSubCalendarSnapshotStart,
    XmppOperationLabelKey.pubSubCalendarSnapshotSuccess =>
      l10n.xmppOperationPubSubCalendarSnapshotSuccess,
    XmppOperationLabelKey.pubSubCalendarSnapshotFailure =>
      l10n.xmppOperationPubSubCalendarSnapshotFailure,
    XmppOperationLabelKey.pubSubAvatarMetadataStart =>
      l10n.xmppOperationPubSubAvatarMetadataStart,
    XmppOperationLabelKey.pubSubAvatarMetadataSuccess =>
      l10n.xmppOperationPubSubAvatarMetadataSuccess,
    XmppOperationLabelKey.pubSubAvatarMetadataFailure =>
      l10n.xmppOperationPubSubAvatarMetadataFailure,
    XmppOperationLabelKey.pubSubFetchStart =>
      l10n.xmppOperationPubSubFetchStart,
    XmppOperationLabelKey.pubSubFetchSuccess =>
      l10n.xmppOperationPubSubFetchSuccess,
    XmppOperationLabelKey.pubSubFetchFailure =>
      l10n.xmppOperationPubSubFetchFailure,
    XmppOperationLabelKey.mamGlobalStart => l10n.xmppOperationMamGlobalStart,
    XmppOperationLabelKey.mamGlobalSuccess =>
      l10n.xmppOperationMamGlobalSuccess,
    XmppOperationLabelKey.mamGlobalFailure =>
      l10n.xmppOperationMamGlobalFailure,
    XmppOperationLabelKey.mamMucStart => l10n.xmppOperationMamMucStart,
    XmppOperationLabelKey.mamMucSuccess => l10n.xmppOperationMamMucSuccess,
    XmppOperationLabelKey.mamMucFailure => l10n.xmppOperationMamMucFailure,
    XmppOperationLabelKey.mamFetchStart => l10n.xmppOperationMamFetchStart,
    XmppOperationLabelKey.mamFetchSuccess => l10n.xmppOperationMamFetchSuccess,
    XmppOperationLabelKey.mamFetchFailure => l10n.xmppOperationMamFetchFailure,
    XmppOperationLabelKey.mucCreateStart => l10n.xmppOperationMucCreateStart,
    XmppOperationLabelKey.mucCreateSuccess =>
      l10n.xmppOperationMucCreateSuccess,
    XmppOperationLabelKey.mucCreateFailure =>
      l10n.xmppOperationMucCreateFailure,
    XmppOperationLabelKey.mucJoinStart => l10n.xmppOperationMucJoinStart,
    XmppOperationLabelKey.mucJoinSuccess => l10n.xmppOperationMucJoinSuccess,
    XmppOperationLabelKey.mucJoinFailure => l10n.xmppOperationMucJoinFailure,
    XmppOperationLabelKey.selfAvatarPublishStart =>
      l10n.xmppOperationSelfAvatarPublishStart,
    XmppOperationLabelKey.selfAvatarPublishSuccess =>
      l10n.xmppOperationSelfAvatarPublishSuccess,
    XmppOperationLabelKey.selfAvatarPublishFailure =>
      l10n.xmppOperationSelfAvatarPublishFailure,
    XmppOperationLabelKey.omemoInitializationStart =>
      l10n.xmppOperationOmemoInitializationStart,
    XmppOperationLabelKey.omemoInitializationSuccess =>
      l10n.xmppOperationOmemoInitializationSuccess,
    XmppOperationLabelKey.omemoInitializationFailure =>
      l10n.xmppOperationOmemoInitializationFailure,
    XmppOperationLabelKey.omemoDeviceMaintenanceStart =>
      l10n.xmppOperationOmemoDeviceMaintenanceStart,
    XmppOperationLabelKey.omemoDeviceMaintenanceSuccess =>
      l10n.xmppOperationOmemoDeviceMaintenanceSuccess,
    XmppOperationLabelKey.omemoDeviceMaintenanceFailure =>
      l10n.xmppOperationOmemoDeviceMaintenanceFailure,
    XmppOperationLabelKey.omemoDeviceRefreshStart =>
      l10n.xmppOperationOmemoDeviceRefreshStart,
    XmppOperationLabelKey.omemoDeviceRefreshSuccess =>
      l10n.xmppOperationOmemoDeviceRefreshSuccess,
    XmppOperationLabelKey.omemoDeviceRefreshFailure =>
      l10n.xmppOperationOmemoDeviceRefreshFailure,
    XmppOperationLabelKey.omemoSessionStart =>
      l10n.xmppOperationOmemoSessionStart,
    XmppOperationLabelKey.omemoSessionSuccess =>
      l10n.xmppOperationOmemoSessionSuccess,
    XmppOperationLabelKey.omemoSessionFailure =>
      l10n.xmppOperationOmemoSessionFailure,
    XmppOperationLabelKey.omemoPreKeyRotationStart =>
      l10n.xmppOperationOmemoPreKeyRotationStart,
    XmppOperationLabelKey.omemoPreKeyRotationSuccess =>
      l10n.xmppOperationOmemoPreKeyRotationSuccess,
    XmppOperationLabelKey.omemoPreKeyRotationFailure =>
      l10n.xmppOperationOmemoPreKeyRotationFailure,
  };
}

class MessageOperationOverlayHost extends StatefulWidget {
  const MessageOperationOverlayHost({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<MessageOperationOverlayHost> createState() =>
      _MessageOperationOverlayHostState();
}

class _MessageOperationOverlayHostState
    extends State<MessageOperationOverlayHost> {
  final _page = _OperationViewportLink();
  final _timeline = _OperationViewportLink();
  final _obstruction = _OverlayObstructions();
  late final _resizes = Listenable.merge([_page, _timeline, _obstruction]);

  @override
  void dispose() {
    _page.dispose();
    _timeline.dispose();
    _obstruction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return _OperationOverlayLinks(
      page: _page,
      timeline: _timeline,
      obstruction: _obstruction,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (widget.enabled)
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                padding.top + context.sizing.appBarHeight,
                padding.right,
                math.max(padding.bottom, keyboard),
              ),
              child: CompositedTransformFollower(
                link: _page,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.bottomLeft,
                child: CompositedTransformFollower(
                  link: _timeline,
                  targetAnchor: Alignment.bottomLeft,
                  followerAnchor: Alignment.bottomLeft,
                  child: ListenableBuilder(
                    listenable: _resizes,
                    builder: (context, child) => ConstraintsTransformBox(
                      alignment: Alignment.bottomLeft,
                      constraintsTransform: (constraints) {
                        final viewport =
                            _timeline.leaderSize ??
                            _page.leaderSize ??
                            constraints.biggest;
                        return BoxConstraints.tight(
                          constraints.loosen().constrain(viewport),
                        );
                      },
                      child: LayoutBuilder(
                        builder: (context, constraints) => Visibility(
                          visible:
                              _obstruction.isEmpty &&
                              !constraints.biggest.isEmpty,
                          maintainState: true,
                          child: child!,
                        ),
                      ),
                    ),
                    child: Overlay.wrap(
                      clipBehavior: Clip.none,
                      child: const MessageOperationOverlays(),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

mixin _OperationGeometryChanges on ChangeNotifier {
  int? _pendingResize;

  void scheduleChange() {
    _pendingResize ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _pendingResize = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    final pending = _pendingResize;
    if (pending != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(pending);
    }
    super.dispose();
  }
}

class _OperationViewportLink extends LayerLink
    with ChangeNotifier, _OperationGeometryChanges {
  @override
  set leaderSize(Size? size) {
    if (size == super.leaderSize) return;
    super.leaderSize = size;
    scheduleChange();
  }
}

class _OverlayObstructions extends ChangeNotifier
    with _OperationGeometryChanges {
  final _owners = <Object>{};

  bool get isEmpty => _owners.isEmpty;

  void add(Object owner) {
    if (_owners.add(owner) && _owners.length == 1) scheduleChange();
  }

  void remove(Object owner) {
    if (_owners.remove(owner) && _owners.isEmpty) scheduleChange();
  }
}

class _OperationOverlayLinks extends InheritedWidget {
  const _OperationOverlayLinks({
    required this.page,
    required this.timeline,
    required this.obstruction,
    required super.child,
  });

  final _OperationViewportLink page;
  final _OperationViewportLink timeline;
  final _OverlayObstructions obstruction;

  @override
  bool updateShouldNotify(_OperationOverlayLinks oldWidget) => false;
}

class MessageOperationOverlayAnchor extends StatelessWidget {
  const MessageOperationOverlayAnchor.page({super.key, required this.child})
    : _timeline = false;
  const MessageOperationOverlayAnchor.timeline({super.key, required this.child})
    : _timeline = true;

  final bool _timeline;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final links = context
        .dependOnInheritedWidgetOfExactType<_OperationOverlayLinks>();
    if (links == null ||
        !TickerMode.valuesOf(context).enabled ||
        !AxiRouteVisibility.isCurrentOf(context)) {
      return child;
    }
    return _OperationOverlayTarget(
      link: _timeline ? links.timeline : links.page,
      child: child,
    );
  }
}

class _OperationOverlayTarget extends CompositedTransformTarget {
  const _OperationOverlayTarget({required super.link, required super.child});

  @override
  void didUnmountRenderObject(covariant RenderObject renderObject) {
    if (link.leader == null) link.leaderSize = null;
    super.didUnmountRenderObject(renderObject);
  }
}

class MessageOperationOverlayObstruction extends StatefulWidget {
  const MessageOperationOverlayObstruction({super.key});

  @override
  State<MessageOperationOverlayObstruction> createState() =>
      _MessageOperationOverlayObstructionState();
}

class _MessageOperationOverlayObstructionState
    extends State<MessageOperationOverlayObstruction> {
  _OverlayObstructions? _owners;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owners = TickerMode.valuesOf(context).enabled
        ? context
              .dependOnInheritedWidgetOfExactType<_OperationOverlayLinks>()
              ?.obstruction
        : null;
    if (owners == _owners) return;
    _owners?.remove(this);
    _owners = owners;
    _owners?.add(this);
  }

  @override
  void deactivate() {
    _owners?.remove(this);
    _owners = null;
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

bool _isRoutineCalendarSync(XmppOperation operation) =>
    operation.kind == XmppOperationKind.pubSubCalendarSnapshot &&
    !operation.manualRefresh &&
    operation.status != XmppOperationStatus.failure;

bool _isShellOperation(XmppOperation operation) =>
    !_isRoutineCalendarSync(operation);

class CalendarSyncOperationOverlay extends StatelessWidget {
  const CalendarSyncOperationOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final links = context
        .dependOnInheritedWidgetOfExactType<_OperationOverlayLinks>();
    if (links == null) return const SizedBox.shrink();
    return const PrimaryScrollController.none(
      child: OperationOverlay(operationFilter: _isRoutineCalendarSync),
    );
  }
}

class MessageOperationOverlays extends StatelessWidget {
  const MessageOperationOverlays({super.key});

  @override
  Widget build(BuildContext context) {
    final scrollBehavior = ScrollConfiguration.of(context);
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, pane) => Container(
          alignment: Alignment.bottomLeft,
          padding: EdgeInsets.all(context.spacing.m),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: pane.maxWidth < compactDeviceBreakpoint
                  ? context.sizing.toastMaxWidth
                  : math.min(
                      pane.maxWidth * context.sizing.toastWidePaneWidthFraction,
                      context.sizing.toastMaxWidth,
                    ),
              maxHeight: context.sizing.menuMaxHeight,
            ),
            child: ScrollConfiguration(
              behavior: scrollBehavior.copyWith(
                scrollbars: false,
                dragDevices: {
                  ...scrollBehavior.dragDevices,
                  PointerDeviceKind.mouse,
                },
              ),
              child: SingleChildScrollView(
                primary: false,
                reverse: true,
                hitTestBehavior: HitTestBehavior.deferToChild,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const OperationOverlay(
                      padding: EdgeInsets.zero,
                      embeddedInScrollView: true,
                      operationFilter: _isShellOperation,
                    ),
                    const EmailHistoryImportOperationOverlay(inline: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmailHistoryImportOperationOverlay extends StatefulWidget {
  const EmailHistoryImportOperationOverlay({
    super.key,
    this.extraBottomInset = 0,
    this.inline = false,
  });
  final double extraBottomInset;
  final bool inline;

  @override
  State<EmailHistoryImportOperationOverlay> createState() =>
      _HistoryOverlayState();
}

class _HistoryOverlayState extends State<EmailHistoryImportOperationOverlay> {
  late final changes = context.read<ConnectivityCubit>().historyChanges;
  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: changes,
    builder: (context, _) {
      final operations = context.watch<ConnectivityCubit>().historyProgress;
      if (operations.isEmpty) return const SizedBox.shrink();
      final notice = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: context.sizing.toastMaxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.spacing.xs,
          children: [
            for (final progress in operations)
              AxiModalSurface(
                key: ValueKey(progress.source),
                cornerRadius: context.radii.containerSm,
                child: Row(
                  children: [
                    Expanded(
                      child: AxiListButton(
                        padding: EdgeInsets.all(context.spacing.s),
                        onPressed: () =>
                            showHistoryImport(context, source: progress.source),
                        child: _HistoryOperationSummary(progress),
                      ),
                    ),
                    if (!progress.busy)
                      AxiIconButton.ghost(
                        iconData: Icons.close,
                        semanticLabel: context.l10n.commonDismiss,
                        tooltip: context.l10n.commonDismiss,
                        onPressed: () => context
                            .read<ConnectivityCubit>()
                            .dismissHistory(progress.source),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (widget.inline) {
        return Padding(
          padding: EdgeInsets.only(top: context.spacing.s),
          child: notice,
        );
      }
      return Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: EdgeInsets.only(
            left: context.spacing.m,
            right: context.spacing.m,
            bottom:
                context.spacing.l +
                MediaQuery.viewInsetsOf(context).bottom +
                widget.extraBottomInset,
          ),
          child: SingleChildScrollView(primary: false, child: notice),
        ),
      );
    },
  );
}

class _HistoryOperationSummary extends StatelessWidget {
  const _HistoryOperationSummary(this.progress);

  final HistoryProgress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final counts = [
      if (progress.checked > 0 ||
          progress.added > 0 ||
          progress.total != null ||
          progress.sentTotal != null)
        l10n.historyImportedTotal(progress.added),
      if (progress.stage != HistoryStage.queued &&
          !(progress.stage == HistoryStage.checking &&
              progress.checked == 0 &&
              progress.total == null))
        if (progress.source.transport.isEmail &&
            progress.stage == HistoryStage.more)
          ...progress.mailboxCounts(l10n)
        else
          ?progress.activeCountLabel(l10n),
    ];
    return _OperationToastContent(
      leading: SizedBox.square(
        dimension: context.sizing.menuItemIconSize,
        child: progress.busy
            ? AxiProgressIndicator(color: context.colorScheme.primary)
            : Icon(
                switch (progress.stage) {
                  HistoryStage.failed => Icons.error_outline_rounded,
                  HistoryStage.paused => Icons.pause_circle_outline_rounded,
                  HistoryStage.more ||
                  HistoryStage.exhausted => Icons.check_circle_rounded,
                  _ => Icons.info_outline_rounded,
                },
                size: context.sizing.menuItemIconSize,
                color: progress.stage == HistoryStage.failed
                    ? context.colorScheme.destructive
                    : context.colorScheme.primary,
              ),
      ),
      title: Text(
        progress.source.address,
        semanticsLabel:
            '${progress.source.transport.menuLabel(l10n)} · ${progress.source.address}',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.small.strong,
      ),
      details: [
        Text(
          progress.aliases.isNotEmpty && !progress.busy
              ? l10n.historyReviewAliases
              : switch (progress.stage) {
                  HistoryStage.chooseFolder => l10n.historySelectSentFolder,
                  HistoryStage.sentUnavailable => l10n.historyNoSentFolder,
                  HistoryStage.failed => l10n.historySyncFailed,
                  _ => progress.stageLabel(l10n),
                },
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.small,
        ),
        if (counts.isNotEmpty)
          Text(
            counts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.metadata,
          ),
      ],
    );
  }
}
