// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/view/compose_draft_content.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_form.dart';
import 'package:axichat/src/draft/view/draft_modified_time.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ComposeWindowOverlay extends StatefulWidget {
  const ComposeWindowOverlay({super.key});

  static final hostKey = GlobalKey<ComposeWindowOverlayState>();

  @override
  State<ComposeWindowOverlay> createState() => ComposeWindowOverlayState();
}

class ComposeWindowOverlayState extends State<ComposeWindowOverlay>
    with TickerProviderStateMixin {
  final _selectedTabKey = GlobalKey();
  TabController? _tabs;
  final _forms = <int, GlobalKey<DraftFormState>>{};
  final _titles = <int, String>{};
  final _minimizeFocusNode = FocusNode(
    debugLabel: 'Compose minimize or restore',
  );
  Offset? _offset;
  Offset? _dragStartPosition;
  Offset? _pointerStart;
  bool _expanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWindows(context.read<ComposeWindowCubit>().state);
  }

  void _syncWindows(ComposeWindowState state) {
    final ids = state.windows.map((entry) => entry.id).toSet();
    _forms.removeWhere((id, _) => !ids.contains(id));
    _titles.removeWhere((id, _) => !ids.contains(id));
    for (final id in ids) {
      _forms.putIfAbsent(id, GlobalKey<DraftFormState>.new);
    }
    final duration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    final index = state.windows.indexWhere((tab) => tab.id == state.activeId);
    if (ids.length < 2) {
      _tabs?.dispose();
      _tabs = null;
    } else if (_tabs?.length != ids.length ||
        _tabs?.animationDuration != duration) {
      _tabs?.dispose();
      _tabs = TabController(
        length: state.windows.length,
        initialIndex: index,
        animationDuration: duration,
        vsync: this,
      );
    } else {
      _tabs!.index = index;
    }
    if (ids.isEmpty) {
      _offset = null;
      _expanded = false;
    }
  }

  bool _revealResizedTab(ScrollMetricsNotification notification) {
    final tab = _selectedTabKey.currentContext;
    if (tab != null && notification.depth == 0) {
      unawaited(Scrollable.ensureVisible(tab, alignment: 0.5));
    }
    return false;
  }

  @override
  void dispose() {
    _tabs?.dispose();
    _minimizeFocusNode.dispose();
    super.dispose();
  }

  Future<bool> _requestClose(int id) async {
    final form = _forms[id]?.currentState;
    if (form == null) return false;
    return form.handleCloseRequest();
  }

  Future<bool> closeAll() async {
    final locate = context.read;
    final tabs = locate<ComposeWindowCubit>().state.windows;
    for (final tab in tabs.reversed) {
      if (!mounted) return false;
      locate<ComposeWindowCubit>().select(tab.id);
      if (!await _requestClose(tab.id)) return false;
    }
    return mounted && locate<ComposeWindowCubit>().state.windows.isEmpty;
  }

  String _title(ComposeWindowEntry tab) {
    final title =
        _titles[tab.id] ?? draftWindowTitle(tab.seed.subject, tab.seed.jids);
    return title.isEmpty
        ? '${context.l10n.draftNewMessage} ${tab.id + 1}'
        : title;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<ComposeWindowCubit, ComposeWindowState>(
    listener: (_, state) => _syncWindows(state),
    builder: (context, state) {
      if (state.windows.isEmpty) return const SizedBox.shrink();
      final entry = state.active;
      final viewPadding = MediaQuery.viewPaddingOf(context);
      final viewInsets = MediaQuery.viewInsetsOf(context);
      final systemInsets = EdgeInsets.fromLTRB(
        math.max(viewPadding.left, viewInsets.left),
        math.max(viewPadding.top, viewInsets.top),
        math.max(viewPadding.right, viewInsets.right),
        math.max(viewPadding.bottom, viewInsets.bottom),
      );
      return LayoutBuilder(
        builder: (context, constraints) {
          final mediaSize = constraints.constrain(MediaQuery.sizeOf(context));
          final colors = context.colorScheme;
          final sizing = context.sizing;
          final isMinimized = state.minimized;
          final isExpanded = _expanded;
          final windowPadding = sizing.composeWindowPadding;
          var headerTextHeight = context.spacing.xxs + context.borderSide.width;
          for (final style in [
            context.textTheme.metadata,
            context.textTheme.muted,
          ]) {
            final painter = TextPainter(
              text: TextSpan(text: context.l10n.composeTitle, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            headerTextHeight += painter.height;
            painter.dispose();
          }
          final headerHeight = math.max(
            sizing.buttonHeightLg,
            headerTextHeight,
          );
          final baseWidth = sizing.composeWindowWidth;
          final expandedWidth = sizing.composeWindowExpandedWidth;
          final minWidth = sizing.composeWindowMinWidth;
          final baseHeight = sizing.composeWindowHeight;
          final expandedHeight = sizing.composeWindowExpandedHeight;
          final minHeight = sizing.composeWindowMinHeight;
          final dragInsets =
              isMinimized &&
                  EnvScope.of(context).navPlacement == NavPlacement.bottom
              ? systemInsets.copyWith(
                  bottom: math.max(
                    systemInsets.bottom,
                    viewPadding.bottom +
                        sizing.contentTabHeight +
                        context.spacing.s,
                  ),
                )
              : systemInsets;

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
          final bodyHeight = math.max(normalHeight - headerHeight, 0.0);
          final resolvedOffset = _resolveOffset(
            viewportSize: mediaSize,
            systemInsets: dragInsets,
            targetWidth: targetWidth,
            targetHeight: targetHeight,
            windowPadding: windowPadding,
          );
          return Stack(
            children: [
              Positioned(
                left: resolvedOffset.dx,
                top: resolvedOffset.dy,
                width: targetWidth,
                height: targetHeight,
                child: AxiModalSurface(
                  padding: EdgeInsets.zero,
                  backgroundColor: colors.card,
                  borderColor: context.borderSide.color,
                  cornerRadius: context.radii.container,
                  child: Stack(
                    children: [
                      _ComposeWindowHeader(
                        height: headerHeight,
                        title: _title(entry),
                        modifiedAt: entry.modifiedAt,
                        minimized: isMinimized,
                        expanded: isExpanded,
                        minimizeFocusNode: _minimizeFocusNode,
                        onMinimize: () {
                          if (isMinimized) {
                            context.read<ComposeWindowCubit>().select(entry.id);
                          } else {
                            _offset = resolvedOffset;
                            _minimizeFocusNode.requestFocus();
                            context.read<ComposeWindowCubit>().minimize(
                              entry.id,
                            );
                          }
                        },
                        onToggleExpanded: () =>
                            setState(() => _expanded = !_expanded),
                        onClose: () => unawaited(_requestClose(entry.id)),
                        onDragStart: (details) =>
                            _handleDragStart(details, resolvedOffset),
                        onDragUpdate: (details) => _handleDragUpdate(
                          details,
                          targetWidth,
                          targetHeight,
                          windowPadding,
                          mediaSize,
                          dragInsets,
                        ),
                        onDragEnd: _handleDragEnd,
                      ),
                      Positioned(
                        top: headerHeight,
                        left: 0,
                        right: 0,
                        height: bodyHeight,
                        child: AxiPaneSlot(
                          visible: !isMinimized,
                          active: true,
                          child: Column(
                            children: [
                              if (state.windows.length > 1)
                                NotificationListener<ScrollMetricsNotification>(
                                  onNotification: _revealResizedTab,
                                  child: AxiContentTabBar(
                                    controller: _tabs,
                                    onTap: (index) => context
                                        .read<ComposeWindowCubit>()
                                        .select(state.windows[index].id),
                                    selectedTabKey: _selectedTabKey,
                                    selectedIndex: state.windows.indexOf(entry),
                                    alignment: TabAlignment.center,
                                    maxLabelWidth:
                                        sizing.navigationRailExpandedWidth,
                                    labels: [
                                      for (final tab in state.windows)
                                        _title(tab),
                                    ],
                                    badgeCounts: const [],
                                  ),
                                ),
                              Expanded(
                                key: const ValueKey('compose-editors'),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    for (final tab in state.windows)
                                      AxiPaneSlot(
                                        key: ValueKey(tab.id),
                                        visible: tab.id == entry.id,
                                        active: !isMinimized,
                                        child: FocusScope(
                                          autofocus:
                                              !isMinimized &&
                                              tab.id == entry.id,
                                          child: _ComposeWindowBody(
                                            id: tab.id,
                                            active:
                                                !isMinimized &&
                                                tab.id == entry.id,
                                            seed: tab.seed,
                                            draftFormKey: _forms[tab.id]!,
                                            onTitleChanged: (title) {
                                              if (mounted &&
                                                  _forms.containsKey(tab.id) &&
                                                  _titles[tab.id] != title) {
                                                setState(
                                                  () => _titles[tab.id] = title,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );

  Offset _resolveOffset({
    required Size viewportSize,
    required EdgeInsets systemInsets,
    required double targetWidth,
    required double targetHeight,
    required double windowPadding,
  }) {
    final spacing = context.spacing;
    final horizontalInset = windowPadding + spacing.l;
    final defaultOffset = Offset(
      math.max(
        windowPadding + systemInsets.left,
        viewportSize.width - targetWidth - horizontalInset - systemInsets.right,
      ),
      math.max(
        windowPadding + systemInsets.top,
        viewportSize.height -
            targetHeight -
            windowPadding -
            systemInsets.bottom,
      ),
    );
    return _clampOffset(
      offset: _offset ?? defaultOffset,
      viewportSize: viewportSize,
      systemInsets: systemInsets,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      windowPadding: windowPadding,
    );
  }

  void _handleDragStart(DragStartDetails details, Offset currentOffset) {
    _dragStartPosition = currentOffset;
    _pointerStart = details.globalPosition;
  }

  void _handleDragUpdate(
    DragUpdateDetails details,
    double targetWidth,
    double targetHeight,
    double windowPadding,
    Size viewportSize,
    EdgeInsets systemInsets,
  ) {
    final dragStart = _dragStartPosition;
    final pointerStart = _pointerStart;
    if (dragStart == null || pointerStart == null) return;
    final delta = details.globalPosition - pointerStart;
    final candidate = dragStart + delta;
    final clamped = _clampOffset(
      offset: candidate,
      viewportSize: viewportSize,
      systemInsets: systemInsets,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      windowPadding: windowPadding,
    );
    setState(() => _offset = clamped);
  }

  void _handleDragEnd(DragEndDetails _) {
    _dragStartPosition = null;
    _pointerStart = null;
  }

  Offset _clampOffset({
    required Offset offset,
    required Size viewportSize,
    required EdgeInsets systemInsets,
    required double targetWidth,
    required double targetHeight,
    required double windowPadding,
  }) {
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
}

class _ComposeWindowHeader extends StatelessWidget {
  const _ComposeWindowHeader({
    required this.height,
    required this.title,
    required this.modifiedAt,
    required this.minimized,
    required this.expanded,
    required this.onMinimize,
    required this.minimizeFocusNode,
    required this.onToggleExpanded,
    required this.onClose,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final double height;
  final String title;
  final DateTime? modifiedAt;
  final bool minimized;
  final bool expanded;
  final VoidCallback? onMinimize;
  final FocusNode minimizeFocusNode;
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
    final detailLabel = title.isEmpty ? l10n.draftNewMessage : title;
    final minimizeIcon = minimized ? LucideIcons.chevronUp : Icons.minimize;
    final expandIcon = expanded ? LucideIcons.minimize2 : LucideIcons.maximize2;

    return Container(
      height: height,
      padding: EdgeInsetsDirectional.only(end: horizontalPadding),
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
          Expanded(
            child: TapRegion(
              groupId: AxiPopoverRegion.editorDragGroup,
              child: GestureDetector(
                onPanStart: onDragStart,
                onPanUpdate: onDragUpdate,
                onPanEnd: onDragEnd,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    SizedBox(width: horizontalPadding),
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
                          if (modifiedAt case final timestamp?)
                            DraftModifiedTime(
                              timestamp: timestamp,
                              compactOnOverflow: true,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _ComposeHeaderButton(
            tooltip: minimized ? l10n.draftRestore : l10n.draftMinimize,
            icon: minimizeIcon,
            onPressed: onMinimize,
            focusNode: minimizeFocusNode,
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
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool destructive;
  final FocusNode? focusNode;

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
    required this.seed,
    required this.active,
    required this.draftFormKey,
    required this.onTitleChanged,
  });

  final bool active;
  final int id;
  final ComposeDraftSeed seed;
  final GlobalKey<DraftFormState> draftFormKey;
  final ValueChanged<String> onTitleChanged;

  @override
  Widget build(BuildContext context) {
    final onReturnToSource = ComposeSourceScope.forWindow(context, id);
    return Column(
      children: [
        Expanded(
          child: ComposeDraftContent(
            seed: seed,
            activeTab: active,
            draftFormKey: draftFormKey,
            onWindowTitleChanged: onTitleChanged,
            onClosed: () => context.read<ComposeWindowCubit>().closeWindow(id),
            onDiscarded: () =>
                context.read<ComposeWindowCubit>().closeWindow(id),
            onDraftSaved: (draft) => context
                .read<ComposeWindowCubit>()
                .recordDraft(id, draft.id, modifiedAt: draft.draftUpdatedAt),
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
    );
  }
}
