// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_draft_content.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ComposeWindowOverlay extends StatelessWidget {
  const ComposeWindowOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<DraftCubit, DraftState>(
      listenWhen: (previous, current) => previous.items != current.items,
      listener: (context, state) {
        final drafts = state.items;
        if (drafts == null) return;
        context.read<ComposeWindowCubit>().closeMissingMinimizedDrafts({
          for (final draft in drafts) draft.id,
        });
      },
      child: BlocBuilder<ComposeWindowCubit, ComposeWindowState>(
        builder: (context, state) {
          if (state.windows.isEmpty) return const SizedBox.shrink();
          final mediaQuery = MediaQuery.of(context);
          final mediaSize = mediaQuery.size;
          final viewPadding = mediaQuery.viewPadding;
          final viewInsets = mediaQuery.viewInsets;
          return LayoutBuilder(
            builder: (context, constraints) {
              final boundedSize = constraints.biggest;
              final viewportSize = Size(
                boundedSize.width.isFinite
                    ? boundedSize.width
                    : mediaSize.width,
                boundedSize.height.isFinite
                    ? boundedSize.height
                    : mediaSize.height,
              );
              return Stack(
                children: [
                  for (var index = 0; index < state.windows.length; index++)
                    _ComposeWindowShell(
                      key: ValueKey(state.windows[index].id),
                      entry: state.windows[index],
                      reopening: state.reopeningWindowIds.contains(
                        state.windows[index].id,
                      ),
                      index: index,
                      viewportSize: viewportSize,
                      viewPadding: viewPadding,
                      viewInsets: viewInsets,
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ComposeWindowHeader extends StatelessWidget {
  const _ComposeWindowHeader({
    required this.height,
    required this.id,
    required this.seed,
    required this.minimized,
    required this.expanded,
    required this.onMinimize,
    required this.minimizeFocusNode,
    required this.minimizeBusy,
    required this.onToggleExpanded,
    required this.onClose,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final int id;
  final double height;
  final ComposeDraftSeed seed;
  final bool minimized;
  final bool expanded;
  final VoidCallback? onMinimize;
  final FocusNode minimizeFocusNode;
  final bool minimizeBusy;
  final VoidCallback? onToggleExpanded;
  final VoidCallback? onClose;
  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final horizontalPadding = spacing.m;
    final gapSm = spacing.s;
    final gapMd = spacing.s;
    final subject = seed.subject.trim();
    final recipients = seed.jids
        .where((jid) => jid.trim().isNotEmpty)
        .take(3)
        .join(', ');
    final detailLabel = subject.isNotEmpty
        ? subject
        : (recipients.isNotEmpty ? recipients : l10n.draftNewMessage);
    final minimizeIcon = minimized ? LucideIcons.chevronUp : Icons.minimize;
    final expandIcon = expanded ? LucideIcons.minimize2 : LucideIcons.maximize2;

    return GestureDetector(
      onPanStart: onDragStart,
      onPanUpdate: onDragUpdate,
      onPanEnd: onDragEnd,
      behavior: HitTestBehavior.translucent,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        decoration: BoxDecoration(
          color: colors.muted.withValues(alpha: context.motion.tapHoverAlpha),
          border: Border(
            bottom: BorderSide(
              color: colors.border,
              width: context.borderSide.width,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.pencilLine,
              size: sizing.iconButtonIconSize,
              color: colors.foreground,
            ),
            SizedBox(width: gapMd),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detailLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.muted.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            _ComposeHeaderButton(
              tooltip: minimized ? l10n.draftRestore : l10n.draftMinimize,
              icon: minimizeIcon,
              onPressed: onMinimize,
              focusNode: minimizeFocusNode,
              busy: minimizeBusy,
            ),
            if (!minimized) ...[
              SizedBox(width: gapSm),
              _ComposeHeaderButton(
                tooltip: expanded ? l10n.draftExitFullscreen : l10n.draftExpand,
                icon: expandIcon,
                onPressed: onToggleExpanded,
              ),
              SizedBox(width: gapSm),
              _ComposeHeaderButton(
                tooltip: l10n.draftCloseComposer,
                icon: LucideIcons.x,
                onPressed: onClose,
                destructive: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComposeHeaderButton extends StatelessWidget {
  const _ComposeHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
    this.focusNode,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool destructive;
  final FocusNode? focusNode;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final foreground = destructive ? colors.destructive : colors.foreground;
    final sizing = context.sizing;
    return AxiTooltip(
      builder: (_) => Text(tooltip),
      child: AxiIconButton(
        iconData: icon,
        semanticLabel: tooltip,
        onPressed: onPressed,
        focusNode: focusNode,
        busy: busy,
        color: foreground,
        backgroundColor: colors.card,
        borderColor: colors.border,
        borderWidth: context.borderSide.width,
        buttonSize: sizing.iconButtonSize,
        tapTargetSize: sizing.iconButtonTapTarget,
        iconSize: sizing.iconButtonIconSize,
        cornerRadius: context.radii.squircle,
      ),
    );
  }
}

class _ComposeWindowBody extends StatelessWidget {
  const _ComposeWindowBody({
    required this.id,
    super.key,
    required this.seed,
    required this.reopening,
    required this.onReopened,
    required this.availableHeight,
    required this.draftFormKey,
  });

  final int id;
  final ComposeDraftSeed seed;
  final bool reopening;
  final ValueChanged<ResolvedDraft?> onReopened;
  final double availableHeight;
  final GlobalKey<DraftFormState> draftFormKey;

  @override
  Widget build(BuildContext context) {
    final onReturnToSource = ComposeSourceScope.forWindow(context, id);
    return SizedBox(
      height: availableHeight,
      child: Column(
        children: [
          Expanded(
            child: ComposeDraftContent(
              seed: seed,
              reopening: reopening,
              onReopened: onReopened,
              draftFormKey: draftFormKey,
              onClosed: () =>
                  context.read<ComposeWindowCubit>().closeWindow(id),
              onDiscarded: () =>
                  context.read<ComposeWindowCubit>().closeWindow(id),
              onDraftSaved: (draft) async {
                final resolvedDraft = await context
                    .read<DraftCubit>()
                    .resolveDraft(draft);
                if (context.mounted) {
                  context.read<ComposeWindowCubit>().recordDraft(
                    id,
                    resolvedDraft,
                  );
                }
              },
            ),
          ),
          if (onReturnToSource != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ComposeSourceReturnButton(
                onReturn: () async {
                  final draftFormState = draftFormKey.currentState;
                  if (draftFormState == null ||
                      !await draftFormState.handleCloseRequest()) {
                    return false;
                  }
                  return onReturnToSource();
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ComposeWindowShell extends StatefulWidget {
  const _ComposeWindowShell({
    super.key,
    required this.entry,
    required this.reopening,
    required this.index,
    required this.viewportSize,
    required this.viewPadding,
    required this.viewInsets,
  });

  final ComposeWindowEntry entry;
  final bool reopening;
  final int index;
  final Size viewportSize;
  final EdgeInsets viewPadding;
  final EdgeInsets viewInsets;

  @override
  State<_ComposeWindowShell> createState() => _ComposeWindowShellState();
}

class _ComposeWindowShellState extends State<_ComposeWindowShell> {
  final FocusNode _minimizeFocusNode = FocusNode(
    debugLabel: 'Compose minimize or restore',
  );
  final FocusNode _bodyFocusNode = FocusNode(debugLabel: 'Compose window body');
  late GlobalKey<DraftFormState> _draftFormKey;
  late ValueChanged<ResolvedDraft?> _finishReopen;
  Offset? _dragStartPosition;
  Offset? _pointerStart;
  bool _isDragging = false;
  bool _minimizing = false;

  @override
  void initState() {
    super.initState();
    _draftFormKey = GlobalKey<DraftFormState>();
  }

  @override
  void dispose() {
    _minimizeFocusNode.dispose();
    _bodyFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final windowId = widget.entry.id;
    final finishReopen = context.read<ComposeWindowCubit>().finishReopenDraft;
    _finishReopen = (resolvedDraft) => finishReopen(
      windowId,
      seed: resolvedDraft == null
          ? null
          : ComposeDraftSeed.fromResolvedDraft(
              resolvedDraft,
              causalToken: resolvedDraft.draft.causalToken,
            ),
    );
  }

  @override
  void didUpdateWidget(covariant _ComposeWindowShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.session != widget.entry.session) {
      _draftFormKey = GlobalKey<DraftFormState>();
    }
  }

  Future<void> _requestClose() async {
    final draftFormState = _draftFormKey.currentState;
    if (draftFormState == null) {
      if (!mounted) {
        return;
      }
      context.read<ComposeWindowCubit>().closeWindow(widget.entry.id);
      return;
    }
    await draftFormState.handleCloseRequest();
  }

  Future<void> _requestMinimize() async {
    if (_minimizing) {
      return;
    }
    if (widget.entry.isMinimized) {
      await _restoreMinimizedDraft();
      return;
    }
    final draftFormState = _draftFormKey.currentState;
    if (draftFormState == null) {
      return;
    }
    if (_bodyFocusNode.hasFocus && _minimizeFocusNode.canRequestFocus) {
      _minimizeFocusNode.requestFocus();
    }
    setState(() => _minimizing = true);
    try {
      final draftId = await draftFormState.persistForMinimize();
      if (draftId != null && mounted) {
        context.read<ComposeWindowCubit>().minimize(widget.entry.id);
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

  Future<void> _restoreMinimizedDraft() async {
    final draftId = widget.entry.seed.id;
    if (draftId == null) {
      _showMinimizeFailure();
      return;
    }
    setState(() => _minimizing = true);
    try {
      final result = await prepareResolvedDraftForEditing(context, draftId);
      if (!mounted || !widget.entry.isMinimized) return;
      if (result is! DraftReadyForEditing) {
        if (result == DraftNotOpened.deleted) {
          context.read<ComposeWindowCubit>().closeWindow(widget.entry.id);
        }
        if (result != DraftNotOpened.cancelled) _showRestoreFailure();
        return;
      }
      final composeDraft = result.draft;
      context.read<ComposeWindowCubit>().restoreDraft(
        windowId: widget.entry.id,
        seed: ComposeDraftSeed.fromResolvedDraft(
          composeDraft,
          causalToken: composeDraft.draft.causalToken,
        ),
      );
    } on XmppException {
      _showRestoreFailure();
    } finally {
      if (mounted) {
        setState(() => _minimizing = false);
      }
    }
  }

  void _showRestoreFailure() {
    if (!mounted) return;
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.chatDraftUnavailable));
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
    final entry = widget.entry;
    final mediaSize = widget.viewportSize;
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final isMinimized = entry.isMinimized;
    final isExpanded = entry.isExpanded;
    final animationDuration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;

    final windowPadding = sizing.composeWindowPadding;
    var headerTextHeight = context.spacing.xxs + context.borderSide.width;
    for (final style in [context.textTheme.small, context.textTheme.muted]) {
      final painter = TextPainter(
        text: TextSpan(text: context.l10n.composeTitle, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      headerTextHeight += painter.height;
      painter.dispose();
    }
    final headerHeight = math.max(sizing.buttonHeightLg, headerTextHeight);
    final baseWidth = sizing.composeWindowWidth;
    final expandedWidth = sizing.composeWindowExpandedWidth;
    final minWidth = sizing.composeWindowMinWidth;
    final stackOffset = sizing.composeWindowStackOffset;
    final baseHeight = sizing.composeWindowHeight;
    final expandedHeight = sizing.composeWindowExpandedHeight;
    final minHeight = sizing.composeWindowMinHeight;
    final systemInsets = _systemInsets(
      viewPadding: widget.viewPadding,
      viewInsets: widget.viewInsets,
    );

    final double availableWidth = math.max(
      mediaSize.width -
          (windowPadding * 2) -
          systemInsets.left -
          systemInsets.right,
      0,
    );
    final double targetWidth = math.max(
      math.min(isExpanded ? expandedWidth : baseWidth, availableWidth),
      math.min(availableWidth, minWidth),
    );

    final double availableHeight = math.max(
      mediaSize.height -
          (windowPadding * 2) -
          systemInsets.top -
          systemInsets.bottom,
      0,
    );
    final double normalHeight = math.max(
      math.min(isExpanded ? expandedHeight : baseHeight, availableHeight),
      math.min(availableHeight, minHeight),
    );
    final double targetHeight = isMinimized ? headerHeight : normalHeight;
    final double collapseOffset = isMinimized ? normalHeight - targetHeight : 0;
    final double bodyHeight = math.max(targetHeight - headerHeight, 0);

    final resolvedOffset = _resolveOffset(
      entry: entry,
      viewportSize: mediaSize,
      viewPadding: widget.viewPadding,
      viewInsets: widget.viewInsets,
      targetWidth: targetWidth,
      targetHeight: normalHeight,
      index: widget.index,
      windowPadding: windowPadding,
      stackOffset: stackOffset,
    );

    return AnimatedPositioned(
      duration: _isDragging ? Duration.zero : animationDuration,
      curve: Curves.easeOutCubic,
      left: resolvedOffset.dx,
      top: resolvedOffset.dy + collapseOffset,
      width: targetWidth,
      height: targetHeight,
      child: InBoundsFadeScale(
        child: AxiModalSurface(
          padding: EdgeInsets.zero,
          backgroundColor: colors.card,
          borderColor: context.borderSide.color,
          cornerRadius: context.radii.container,
          shadows: calendarMediumShadow,
          child: Column(
            children: [
              _ComposeWindowHeader(
                height: headerHeight,
                id: entry.id,
                seed: entry.seed,
                minimized: isMinimized,
                expanded: isExpanded,
                minimizeFocusNode: _minimizeFocusNode,
                minimizeBusy: _minimizing || widget.reopening,
                onMinimize: _minimizing || widget.reopening
                    ? null
                    : () => unawaited(_requestMinimize()),
                onToggleExpanded: isMinimized || _minimizing || widget.reopening
                    ? null
                    : () => context.read<ComposeWindowCubit>().toggleExpanded(
                        entry.id,
                      ),
                onClose: widget.reopening
                    ? null
                    : () => unawaited(_requestClose()),
                onDragStart: (details) =>
                    _handleDragStart(details, resolvedOffset),
                onDragUpdate: (details) => _handleDragUpdate(
                  details,
                  targetWidth,
                  normalHeight,
                  windowPadding,
                ),
                onDragEnd: _handleDragEnd,
              ),
              Expanded(
                child: ExcludeFocus(
                  excluding: isMinimized,
                  child: Focus(
                    focusNode: _bodyFocusNode,
                    canRequestFocus: false,
                    skipTraversal: true,
                    child: Offstage(
                      offstage: isMinimized,
                      child: AnimatedOpacity(
                        opacity: isMinimized ? 0 : 1,
                        duration: animationDuration,
                        curve: Curves.easeInOut,
                        child: _ComposeWindowBody(
                          key: ValueKey(entry.session),
                          id: entry.id,
                          seed: entry.seed,
                          reopening: widget.reopening,
                          onReopened: _finishReopen,
                          availableHeight: bodyHeight,
                          draftFormKey: _draftFormKey,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Offset _resolveOffset({
    required ComposeWindowEntry entry,
    required Size viewportSize,
    required EdgeInsets viewPadding,
    required EdgeInsets viewInsets,
    required double targetWidth,
    required double targetHeight,
    required int index,
    required double windowPadding,
    required double stackOffset,
  }) {
    final spacing = context.spacing;
    final systemInsets = _systemInsets(
      viewPadding: viewPadding,
      viewInsets: viewInsets,
    );
    final horizontalInset = windowPadding + spacing.l;
    final defaultOffset = Offset(
      math.max(
        windowPadding + systemInsets.left,
        viewportSize.width -
            targetWidth -
            horizontalInset -
            systemInsets.right -
            (index * stackOffset),
      ),
      math.max(
        windowPadding + systemInsets.top,
        viewportSize.height -
            targetHeight -
            windowPadding -
            systemInsets.bottom -
            (index * stackOffset),
      ),
    );
    final clampedOffset = _clampOffset(
      offset: entry.offset ?? defaultOffset,
      viewportSize: viewportSize,
      viewPadding: viewPadding,
      viewInsets: viewInsets,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      windowPadding: windowPadding,
    );
    return clampedOffset;
  }

  void _handleDragStart(DragStartDetails details, Offset currentOffset) {
    setState(() {
      _isDragging = true;
      _dragStartPosition = currentOffset;
      _pointerStart = details.globalPosition;
    });
  }

  void _handleDragUpdate(
    DragUpdateDetails details,
    double targetWidth,
    double targetHeight,
    double windowPadding,
  ) {
    final dragStart = _dragStartPosition;
    final pointerStart = _pointerStart;
    if (dragStart == null || pointerStart == null) return;
    final viewportSize = widget.viewportSize;
    final delta = details.globalPosition - pointerStart;
    final candidate = dragStart + delta;
    final clamped = _clampOffset(
      offset: candidate,
      viewportSize: viewportSize,
      viewPadding: widget.viewPadding,
      viewInsets: widget.viewInsets,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      windowPadding: windowPadding,
    );
    context.read<ComposeWindowCubit>().updateOffset(widget.entry.id, clamped);
  }

  void _handleDragEnd(DragEndDetails _) {
    setState(() {
      _isDragging = false;
      _dragStartPosition = null;
      _pointerStart = null;
    });
  }

  Offset _clampOffset({
    required Offset offset,
    required Size viewportSize,
    required EdgeInsets viewPadding,
    required EdgeInsets viewInsets,
    required double targetWidth,
    required double targetHeight,
    required double windowPadding,
  }) {
    final systemInsets = _systemInsets(
      viewPadding: viewPadding,
      viewInsets: viewInsets,
    );
    final maxX = math.max(
      windowPadding + systemInsets.left,
      viewportSize.width - targetWidth - windowPadding - systemInsets.right,
    );
    final maxY = math.max(
      windowPadding + systemInsets.top,
      viewportSize.height - targetHeight - windowPadding - systemInsets.bottom,
    );
    final dx = offset.dx.clamp(windowPadding + systemInsets.left, maxX);
    final dy = offset.dy.clamp(windowPadding + systemInsets.top, maxY);
    return Offset(dx, dy);
  }

  EdgeInsets _systemInsets({
    required EdgeInsets viewPadding,
    required EdgeInsets viewInsets,
  }) {
    return EdgeInsets.fromLTRB(
      math.max(viewPadding.left, viewInsets.left),
      math.max(viewPadding.top, viewInsets.top),
      math.max(viewPadding.right, viewInsets.right),
      math.max(viewPadding.bottom, viewInsets.bottom),
    );
  }
}
