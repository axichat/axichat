// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/tasks/task_deadline_badge.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/grid/calendar_task_tile_render.dart';
import 'package:axichat/src/calendar/view/grid/calendar_task_title_hover_reporter.dart';

typedef TaskContextMenuBuilder =
    List<Widget> Function(BuildContext context, TaskContextMenuRequest request);

class TaskContextMenuRequest {
  const TaskContextMenuRequest({
    required this.task,
    required this.localPosition,
    required this.normalizedPosition,
    required this.splitTime,
  });

  final CalendarTask task;
  final Offset localPosition;
  final Offset normalizedPosition;
  final DateTime? splitTime;
}

class ResizableTaskWidget extends StatefulWidget {
  final CalendarTask task;
  final ValueChanged<CalendarTask>? onResizePreview;
  final ValueChanged<CalendarTask>? onResizeEnd;
  final double hourHeight;
  final double stepHeight;
  final int minutesPerStep;
  final double Function()? viewportScrollOffsetProvider;
  final double width;
  final double height;
  final bool isDayView;
  final bool isPopoverOpen;
  final TaskInteractionController interactionController;
  final void Function(CalendarTask task, Rect globalBounds)? onTap;
  final bool enableInteractions;
  final bool enableMutations;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelection;
  final AxiPopoverController? contextMenuController;
  final ValueKey<String>? contextMenuGroupId;
  final TaskContextMenuBuilder? contextMenuBuilder;
  final ValueChanged<bool>? onContextMenuVisibilityChanged;
  final ValueChanged<Offset>? onResizePointerMove;
  final bool contextMenuLongPressEnabled;
  final double resizeHandleExtent;
  final Duration touchHoldDelay;
  final Color? accentColorOverride;
  final Widget? overlay;
  final FocusNode? focusNode;
  final String? semanticLabel;
  final VoidCallback? onKeyboardActivate;

  const ResizableTaskWidget({
    super.key,
    required this.interactionController,
    required this.task,
    this.onResizePreview,
    this.onResizeEnd,
    required this.hourHeight,
    required this.stepHeight,
    required this.minutesPerStep,
    this.viewportScrollOffsetProvider,
    required this.width,
    required this.height,
    required this.isDayView,
    this.isPopoverOpen = false,
    this.onTap,
    this.enableInteractions = true,
    this.enableMutations = true,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onToggleSelection,
    this.contextMenuController,
    this.contextMenuGroupId,
    this.contextMenuBuilder,
    this.onContextMenuVisibilityChanged,
    this.onResizePointerMove,
    this.contextMenuLongPressEnabled = true,
    this.resizeHandleExtent = 8.0,
    this.touchHoldDelay = kLongPressTimeout,
    this.accentColorOverride,
    this.overlay,
    this.focusNode,
    this.semanticLabel,
    this.onKeyboardActivate,
  });

  @override
  State<ResizableTaskWidget> createState() => _ResizableTaskWidgetState();
}

class _ResizableTaskWidgetState extends State<ResizableTaskWidget> {
  bool _focused = false;
  Offset _contextMenuLocalPosition = Offset.zero;
  Offset _contextMenuNormalizedPosition = const Offset(0.5, 0.5);
  DateTime? _contextMenuSplitTime;

  static const double _accentWidth = 4.0;
  static const double _accentPadding = 6.0;

  Color get _taskColor => widget.task.priorityColor;

  void _updateContextMenuState({
    required Offset localPosition,
    required Offset normalizedPosition,
  }) {
    final DateTime? nextSplit = widget.task.splitTimeForFraction(
      fraction: normalizedPosition.dy,
      minutesPerStep: widget.minutesPerStep,
    );
    if (_contextMenuLocalPosition == localPosition &&
        _contextMenuNormalizedPosition == normalizedPosition &&
        _contextMenuSplitTime == nextSplit) {
      return;
    }

    setState(() {
      _contextMenuLocalPosition = localPosition;
      _contextMenuNormalizedPosition = normalizedPosition;
      _contextMenuSplitTime = nextSplit;
    });
  }

  void _captureContextMenuOffsets(
    Offset localPosition,
    Offset normalizedPosition,
  ) {
    if (widget.contextMenuBuilder == null ||
        widget.contextMenuGroupId == null) {
      return;
    }
    _updateContextMenuState(
      localPosition: localPosition,
      normalizedPosition: normalizedPosition,
    );
  }

  @override
  Widget build(BuildContext context) {
    final TaskInteractionController controller = widget.interactionController;
    final Listenable interactionChanges = Listenable.merge(<Listenable>[
      controller.draggingTaskIdNotifier,
      controller.hoveredTaskId,
      controller.resizeInteraction,
    ]);
    final Duration firstInteractionPulseDuration =
        _firstInteractionPulseDuration(
          reduceOrnamentalMotion: context.reduceOrnamentalMotion,
        );
    return ValueListenableBuilder<String?>(
      valueListenable: controller.hoveredTaskId,
      builder: (context, hoveredTaskId, _) {
        return AnimatedBuilder(
          animation: interactionChanges,
          builder: (context, _) {
            final CalendarTask task = widget.task;
            final bool isDragging = controller.isDraggingTask(task);
            final bool isHovering = hoveredTaskId == task.id;
            final bool highlightOnFirstInteraction = controller
                .shouldHighlightTaskForFirstInteraction(task);
            final TaskResizeInteraction? resizeSession =
                controller.activeResizeInteraction;
            final bool isResizing =
                resizeSession != null && resizeSession.taskId == task.id;

            Widget buildContent() {
              final Color accentColor =
                  widget.accentColorOverride ?? _taskColor;
              final taskBody = _ResizableTaskBody(
                task: task,
                isHovering: isHovering,
                isDragging: isDragging,
                isResizing: isResizing,
                enableInteractions: widget.enableInteractions,
                isPopoverOpen: widget.isPopoverOpen,
                isSelectionMode: widget.isSelectionMode,
                isSelected: widget.isSelected,
                highlightOnFirstInteraction: highlightOnFirstInteraction,
                accentColor: accentColor,
                accentWidth: _accentWidth,
                accentPadding: _accentPadding,
                timeLabel: _formatTimeRange(context),
                overlay: widget.overlay,
              );
              final bool showFirstInteractionPulse =
                  highlightOnFirstInteraction &&
                  widget.enableInteractions &&
                  firstInteractionPulseDuration > Duration.zero;
              final Widget pulsingTaskBody = _TaskFirstInteractionPulse(
                enabled: showFirstInteractionPulse,
                duration: firstInteractionPulseDuration,
                accentColor: accentColor,
                child: taskBody,
              );

              final shape = RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(context.radii.squircle),
                side: _focused
                    ? context.borderSide.copyWith(
                        color: context.colorScheme.ring,
                      )
                    : BorderSide.none,
              );
              final Widget shapedBody = Material(
                color: Colors.transparent,
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: pulsingTaskBody,
              );
              final Widget animatedBody = AxiTapBounce(
                enabled: widget.enableInteractions,
                child: shapedBody,
              );
              final Widget sizedBody = SizedBox(
                width: widget.width,
                height: widget.height,
                child: animatedBody,
              );

              final Widget contextualized = _TaskContextMenuWrapper(
                task: widget.task,
                builder: widget.contextMenuBuilder,
                controller: widget.contextMenuController,
                groupId: widget.contextMenuGroupId,
                longPressEnabled: widget.contextMenuLongPressEnabled,
                localPosition: _contextMenuLocalPosition,
                normalizedPosition: _contextMenuNormalizedPosition,
                splitTime: _contextMenuSplitTime,
                onVisibilityChanged: widget.onContextMenuVisibilityChanged,
                child: widget.focusNode == null
                    ? sizedBody
                    : AxiButtonInteraction(
                        focusNode: widget.focusNode,
                        skipTraversal: true,
                        enabled: widget.enableInteractions,
                        busy: false,
                        selected: widget.isSelected,
                        semanticLabel: widget.semanticLabel,
                        onFocusChange: (focused) =>
                            setState(() => _focused = focused),
                        onPressed: () {
                          final onKeyboardActivate = widget.onKeyboardActivate;
                          if (onKeyboardActivate != null) {
                            onKeyboardActivate();
                            return;
                          }
                          if (widget.isSelectionMode) {
                            widget.onToggleSelection?.call();
                            return;
                          }
                          final renderBox = context.findRenderObject();
                          if (renderBox is! RenderBox || !renderBox.hasSize) {
                            return;
                          }
                          widget.onTap?.call(
                            task,
                            renderBox.localToGlobal(Offset.zero) &
                                renderBox.size,
                          );
                        },
                        onLongPress:
                            widget.contextMenuBuilder == null ||
                                widget.contextMenuController == null
                            ? null
                            : () {
                                _updateContextMenuState(
                                  localPosition: Offset(
                                    widget.width / 2,
                                    widget.height / 2,
                                  ),
                                  normalizedPosition: const Offset(0.5, 0.5),
                                );
                                widget.contextMenuController!.show();
                              },
                        child: sizedBody,
                      ),
              );

              return CalendarTaskTitleHoverReporter(
                title: task.title,
                enabled:
                    widget.enableInteractions &&
                    !isDragging &&
                    !isResizing &&
                    !widget.isPopoverOpen,
                child: CalendarTaskTileRenderRegion(
                  task: task,
                  interactionController: controller,
                  minutesPerStep: widget.minutesPerStep,
                  viewportScrollOffsetProvider:
                      widget.viewportScrollOffsetProvider,
                  stepHeight: widget.stepHeight,
                  enableInteractions: widget.enableInteractions && !isDragging,
                  enableMutations: widget.enableMutations,
                  isSelectionMode: widget.isSelectionMode,
                  isSelected: widget.isSelected,
                  isPopoverOpen: widget.isPopoverOpen,
                  onResizePreview: widget.onResizePreview,
                  onResizeEnd: widget.onResizeEnd,
                  onResizePointerMove: widget.onResizePointerMove,
                  onTap: widget.onTap,
                  onToggleSelection: widget.onToggleSelection,
                  onContextMenuPosition: _captureContextMenuOffsets,
                  handleExtent: widget.resizeHandleExtent,
                  touchHoldDelay: widget.touchHoldDelay,
                  child: contextualized,
                ),
              );
            }

            return buildContent();
          },
        );
      },
    );
  }

  String _formatTimeRange(BuildContext context) {
    if (widget.task.scheduledTime == null) return '';

    final startTime = widget.task.scheduledTime!;
    final duration = widget.task.duration ?? const Duration(hours: 1);
    final endTime = startTime.endForGridLabel(duration);

    return context.l10n.commonRangeLabel(
      TimeFormatter.formatTime(startTime),
      TimeFormatter.formatTime(endTime),
    );
  }

  Offset get debugContextMenuLocalPosition => _contextMenuLocalPosition;

  Offset get debugContextMenuNormalizedPosition =>
      _contextMenuNormalizedPosition;

  Duration _firstInteractionPulseDuration({
    required bool reduceOrnamentalMotion,
  }) {
    if (reduceOrnamentalMotion) {
      return Duration.zero;
    }
    return Duration(microseconds: baseAnimationDuration.inMicroseconds * 6);
  }
}

class _TaskContextMenuWrapper extends StatelessWidget {
  const _TaskContextMenuWrapper({
    required this.child,
    required this.task,
    required this.builder,
    required this.controller,
    required this.groupId,
    required this.longPressEnabled,
    required this.localPosition,
    required this.normalizedPosition,
    required this.splitTime,
    required this.onVisibilityChanged,
  });

  final Widget child;
  final CalendarTask task;
  final TaskContextMenuBuilder? builder;
  final AxiPopoverController? controller;
  final ValueKey<String>? groupId;
  final bool longPressEnabled;
  final Offset localPosition;
  final Offset normalizedPosition;
  final DateTime? splitTime;
  final ValueChanged<bool>? onVisibilityChanged;

  @override
  Widget build(BuildContext context) {
    final TaskContextMenuBuilder? resolvedBuilder = builder;
    final ValueKey<String>? resolvedGroupId = groupId;
    if (resolvedBuilder == null || resolvedGroupId == null) {
      return child;
    }

    final items = resolvedBuilder(
      context,
      TaskContextMenuRequest(
        task: task,
        localPosition: localPosition,
        normalizedPosition: normalizedPosition,
        splitTime: splitTime,
      ),
    );

    return AxiContextMenuRegion(
      controller: controller,
      groupId: resolvedGroupId,
      longPressEnabled: longPressEnabled,
      onMenuVisibilityChanged: onVisibilityChanged,
      items: items,
      child: child,
    );
  }
}

class _ResizableTaskBody extends StatelessWidget {
  const _ResizableTaskBody({
    required this.task,
    required this.isHovering,
    required this.isDragging,
    required this.isResizing,
    required this.enableInteractions,
    required this.isPopoverOpen,
    required this.isSelectionMode,
    required this.isSelected,
    required this.highlightOnFirstInteraction,
    required this.accentColor,
    required this.accentWidth,
    required this.accentPadding,
    required this.timeLabel,
    required this.overlay,
  });

  final CalendarTask task;
  final bool isHovering;
  final bool isDragging;
  final bool isResizing;
  final bool enableInteractions;
  final bool isPopoverOpen;
  final bool isSelectionMode;
  final bool isSelected;
  final bool highlightOnFirstInteraction;
  final Color accentColor;
  final double accentWidth;
  final double accentPadding;
  final String timeLabel;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final showHoverEffects =
        enableInteractions &&
        (isPopoverOpen || isHovering || isResizing || isDragging);
    final highlightSelection = isSelectionMode && isSelected;
    final highlightFirstInteraction =
        enableInteractions && !isSelectionMode && highlightOnFirstInteraction;
    final isCompleted = task.isCompleted;
    final baseBlendAlpha = isCompleted ? 0.06 : 0.12;
    final activeBlendAlpha = isCompleted ? 0.1 : 0.18;
    final firstInteractionBlendAlpha = isCompleted ? 0.14 : 0.22;
    final selectionBlendAlpha = highlightSelection
        ? (isCompleted ? 0.18 : 0.26)
        : (highlightFirstInteraction
              ? firstInteractionBlendAlpha
              : (showHoverEffects ? activeBlendAlpha : baseBlendAlpha));
    final backgroundColor = Color.alphaBlend(
      accentColor.withValues(alpha: selectionBlendAlpha),
      calendarContainerColor,
    );
    final borderColor = highlightSelection
        ? accentColor
        : highlightFirstInteraction
        ? accentColor.withValues(alpha: 0.72)
        : showHoverEffects
        ? accentColor.withValues(alpha: 0.45)
        : Color.lerp(calendarBorderColor, accentColor, 0.18)!;
    final boxShadows = highlightSelection
        ? calendarMediumShadow
        : highlightFirstInteraction
        ? calendarLightShadow
        : showHoverEffects
        ? calendarLightShadow
        : const <BoxShadow>[];
    final titleColor = isCompleted ? calendarSubtitleColor : calendarTitleColor;
    final Color secondaryColor = calendarSubtitleColor;
    final stripeColor = highlightSelection
        ? accentColor
        : accentColor.withValues(alpha: isCompleted ? 0.5 : 0.9);
    final BorderSide borderSide = BorderSide(
      color: borderColor,
      width: highlightSelection
          ? 2.4
          : highlightFirstInteraction
          ? 2
          : isResizing
          ? 1.8
          : 1,
    );
    final ShapeBorder shape = SquircleBorder(
      cornerRadius: context.radii.squircle,
      side: borderSide,
    );
    final decoration = ShapeDecoration(
      color: backgroundColor,
      shape: shape,
      shadows: boxShadows,
    );
    return Container(
      margin: EdgeInsets.all(spacing.xxs),
      decoration: decoration,
      child: Stack(
        children: [
          _TaskAccentStripe(color: stripeColor, accentWidth: accentWidth),
          ClipRect(
            child: Padding(
              padding: EdgeInsets.only(
                left: spacing.xs + accentWidth + accentPadding,
                right: spacing.xs,
              ),
              child: _TaskTileContent(
                gap: spacing.xs,
                verticalPadding: spacing.xs,
                compactVerticalPadding: spacing.xxs,
                textDirection: Directionality.of(context),
                content: {
                  _TaskContentSlot.title: _TaskTileText.resolve(
                    context: context,
                    key: ValueKey('calendar-grid-title-${task.id}'),
                    text: task.title,
                    style: context.textTheme.label.strong.copyWith(
                      color: titleColor,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (timeLabel.isNotEmpty)
                    _TaskContentSlot.time: Text(
                      timeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.label.copyWith(
                        color: secondaryColor,
                      ),
                    ),
                  if (task.deadline case final deadline?)
                    _TaskContentSlot.deadline: TaskDeadlineBadge(
                      deadline: deadline,
                    ),
                  if (task.location case final location?
                      when location.isNotEmpty)
                    _TaskContentSlot.location: _TaskLocationLabel(
                      location: location,
                    ),
                  if (task.description case final description?
                      when description.isNotEmpty)
                    _TaskContentSlot.description: _TaskTileText.resolve(
                      context: context,
                      key: ValueKey('calendar-grid-description-${task.id}'),
                      text: description,
                      style: context.textTheme.labelSm.copyWith(
                        color: secondaryColor,
                      ),
                    ),
                  _TaskContentSlot.overlay: ?overlay,
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _TaskContentSlot { title, time, description, deadline, location, overlay }

class _TaskTileContent
    extends SlottedMultiChildRenderObjectWidget<_TaskContentSlot, RenderBox> {
  const _TaskTileContent({
    required this.content,
    required this.gap,
    required this.verticalPadding,
    required this.compactVerticalPadding,
    required this.textDirection,
  });

  final Map<_TaskContentSlot, Widget> content;
  final double gap;
  final double verticalPadding;
  final double compactVerticalPadding;
  final TextDirection textDirection;

  @override
  Iterable<_TaskContentSlot> get slots => _TaskContentSlot.values;

  @override
  Widget? childForSlot(_TaskContentSlot slot) => content[slot];

  @override
  _RenderTaskTileContent createRenderObject(BuildContext context) =>
      _RenderTaskTileContent(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTaskTileContent renderObject,
  ) {
    renderObject.configuration = this;
  }
}

class _TaskContentParentData extends BoxParentData {
  bool visible = false;
}

class _RenderTaskTileContent extends RenderBox
    with SlottedContainerRenderObjectMixin<_TaskContentSlot, RenderBox> {
  _RenderTaskTileContent(this._configuration);

  _TaskTileContent _configuration;

  set configuration(_TaskTileContent value) {
    if (_configuration.gap != value.gap ||
        _configuration.verticalPadding != value.verticalPadding ||
        _configuration.compactVerticalPadding != value.compactVerticalPadding ||
        _configuration.textDirection != value.textDirection) {
      markNeedsLayout();
    }
    _configuration = value;
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TaskContentParentData) {
      child.parentData = _TaskContentParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth && constraints.hasBoundedHeight);
    size = constraints.biggest;
    final gap = _configuration.gap;
    for (final child in children) {
      (child.parentData! as _TaskContentParentData)
        ..visible = false
        ..offset = Offset.zero;
    }

    double contentWidth = size.width;
    final overlay = childForSlot(_TaskContentSlot.overlay);
    if (overlay != null) {
      overlay.layout(
        BoxConstraints(maxWidth: size.width),
        parentUsesSize: true,
      );
      contentWidth = math.max(0, size.width - overlay.size.width - gap);
    }

    final title = childForSlot(_TaskContentSlot.title)! as _RenderTaskTileText;
    final titleHeight = title.getMinIntrinsicHeight(contentWidth);
    final verticalPadding =
        titleHeight + _configuration.verticalPadding * 2 <= size.height
        ? _configuration.verticalPadding
        : _configuration.compactVerticalPadding;
    final contentHeight = math.max(0.0, size.height - verticalPadding * 2);
    if (overlay != null) _place(overlay, verticalPadding, end: true);
    final description =
        childForSlot(_TaskContentSlot.description) as _RenderTaskTileText?;
    final selected = <_TaskContentSlot>{};
    double reservedHeight = 0;
    double headerHeight = titleHeight;
    double headerWidth = contentWidth;
    RenderBox? inlineTime;

    for (final slot in [
      _TaskContentSlot.time,
      _TaskContentSlot.deadline,
      _TaskContentSlot.location,
    ]) {
      final child = childForSlot(slot);
      if (child == null) continue;
      child.layout(
        BoxConstraints(maxWidth: contentWidth),
        parentUsesSize: true,
      );
      if (contentWidth <= 0 || titleHeight > contentHeight) continue;
      if (headerHeight + reservedHeight + gap + child.size.height <=
          contentHeight) {
        selected.add(slot);
        reservedHeight += gap + child.size.height;
      } else if (slot == _TaskContentSlot.time) {
        final timeWidth = child.getMaxIntrinsicWidth(contentHeight);
        if (timeWidth + gap + titleHeight <= contentWidth &&
            math.max(titleHeight, child.size.height) <= contentHeight) {
          child.layout(
            BoxConstraints(maxWidth: timeWidth),
            parentUsesSize: true,
          );
          inlineTime = child;
          headerWidth = contentWidth - timeWidth - gap;
          headerHeight = math.max(titleHeight, child.size.height);
        }
      }
    }

    if (description != null && contentWidth > 0) {
      final descriptionHeight = description.getMinIntrinsicHeight(contentWidth);
      if (headerHeight + reservedHeight + gap + descriptionHeight <=
          contentHeight) {
        selected.add(_TaskContentSlot.description);
        reservedHeight += gap + descriptionHeight;
      }
    }

    title.layout(
      BoxConstraints(
        maxWidth: headerWidth,
        maxHeight: math.max(0, contentHeight - reservedHeight),
      ),
      parentUsesSize: true,
    );
    _place(title, verticalPadding, width: contentWidth);
    headerHeight = math.max(title.size.height, inlineTime?.size.height ?? 0);
    if (inlineTime != null) {
      _place(inlineTime, verticalPadding, width: contentWidth, end: true);
    }

    if (description != null) {
      final descriptionHeight = selected.contains(_TaskContentSlot.description)
          ? math.max(
              0.0,
              contentHeight -
                  headerHeight -
                  reservedHeight +
                  description.getMinIntrinsicHeight(contentWidth),
            )
          : 0.0;
      description.layout(
        BoxConstraints(maxWidth: contentWidth, maxHeight: descriptionHeight),
        parentUsesSize: true,
      );
    }

    double y = verticalPadding + headerHeight;
    for (final slot in [
      _TaskContentSlot.time,
      _TaskContentSlot.description,
      _TaskContentSlot.deadline,
      _TaskContentSlot.location,
    ]) {
      if (!selected.contains(slot)) continue;
      final child = childForSlot(slot)!;
      y += gap;
      _place(child, y, width: contentWidth);
      y += child.size.height;
    }
    markNeedsSemanticsUpdate();
  }

  void _place(RenderBox child, double y, {double? width, bool end = false}) {
    final rightAligned =
        (_configuration.textDirection == TextDirection.rtl) != end;
    final contentLeft =
        width != null && _configuration.textDirection == TextDirection.rtl
        ? size.width - width
        : 0.0;
    (child.parentData! as _TaskContentParentData)
      ..visible = !child.size.isEmpty
      ..offset = Offset(
        contentLeft +
            (rightAligned ? (width ?? size.width) - child.size.width : 0),
        y,
      );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      final data = child.parentData! as _TaskContentParentData;
      if (data.visible) context.paintChild(child, offset + data.offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children.toList().reversed) {
      final data = child.parentData! as _TaskContentParentData;
      if (data.visible &&
          result.addWithPaintOffset(
            offset: data.offset,
            position: position,
            hitTest: (result, position) =>
                child.hitTest(result, position: position),
          )) {
        return true;
      }
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (final child in children) {
      if ((child.parentData! as _TaskContentParentData).visible) visitor(child);
    }
  }
}

class _TaskTileText extends LeafRenderObjectWidget {
  const _TaskTileText._({
    super.key,
    required this.text,
    required this.style,
    required this.textDirection,
    required this.textScaler,
    required this.locale,
    required this.textHeightBehavior,
    required this.textAlign,
  });

  factory _TaskTileText.resolve({
    Key? key,
    required BuildContext context,
    required String text,
    required TextStyle style,
  }) {
    final defaultTextStyle = DefaultTextStyle.of(context);
    final inheritedStyle = style.inherit
        ? defaultTextStyle.style.merge(style)
        : style;
    return _TaskTileText._(
      key: key,
      text: text,
      style: inheritedStyle.copyWith(
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
        height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
        letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
        wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      textHeightBehavior:
          defaultTextStyle.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
      textAlign: defaultTextStyle.textAlign ?? TextAlign.start,
    );
  }

  final String text;
  final TextStyle style;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final Locale? locale;
  final TextHeightBehavior? textHeightBehavior;
  final TextAlign textAlign;

  @override
  _RenderTaskTileText createRenderObject(BuildContext context) =>
      _RenderTaskTileText(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTaskTileText renderObject,
  ) {
    renderObject.configuration = this;
  }
}

class _RenderTaskTileText extends RenderBox {
  _RenderTaskTileText(this._configuration);

  _TaskTileText _configuration;
  late final TextPainter _painter = _createPainter();
  bool _hasHorizontalOverflow = false;

  set configuration(_TaskTileText value) {
    if (_configuration.text != value.text ||
        _configuration.style != value.style ||
        _configuration.textDirection != value.textDirection ||
        _configuration.textScaler != value.textScaler ||
        _configuration.locale != value.locale ||
        _configuration.textHeightBehavior != value.textHeightBehavior ||
        _configuration.textAlign != value.textAlign) {
      _configuration = value;
      _painter
        ..text = TextSpan(text: value.text, style: value.style)
        ..textDirection = value.textDirection
        ..textScaler = value.textScaler
        ..locale = value.locale
        ..textHeightBehavior = value.textHeightBehavior
        ..textAlign = value.textAlign;
      markNeedsLayout();
      markNeedsSemanticsUpdate();
    }
  }

  TextPainter _createPainter() => TextPainter(
    text: TextSpan(text: _configuration.text, style: _configuration.style),
    textDirection: _configuration.textDirection,
    textScaler: _configuration.textScaler,
    locale: _configuration.locale,
    textHeightBehavior: _configuration.textHeightBehavior,
    textAlign: _configuration.textAlign,
    textWidthBasis: TextWidthBasis.longestLine,
    ellipsis: '…',
  );

  Size _fit(TextPainter painter, BoxConstraints constraints) {
    if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) {
      return Size.zero;
    }
    painter
      ..maxLines = null
      ..ellipsis = null
      ..layout(maxWidth: constraints.maxWidth);
    if (painter.height <= constraints.maxHeight) return painter.size;
    int lower = 0;
    int upper = painter.computeLineMetrics().length;
    painter.ellipsis = '…';
    while (lower < upper) {
      final lines = (lower + upper + 1) ~/ 2;
      painter
        ..maxLines = lines
        ..layout(maxWidth: constraints.maxWidth);
      if (painter.height <= constraints.maxHeight) {
        lower = lines;
      } else {
        upper = lines - 1;
      }
    }
    if (lower == 0) return Size.zero;
    painter
      ..maxLines = lower
      ..layout(maxWidth: constraints.maxWidth);
    return painter.size;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final painter = _createPainter()
      ..maxLines = 1
      ..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final painter = _createPainter();
    final size = constraints.constrain(_fit(painter, constraints));
    painter.dispose();
    return size;
  }

  @override
  void performLayout() {
    size = constraints.constrain(_fit(_painter, constraints));
    _hasHorizontalOverflow =
        !size.isEmpty &&
        _painter.computeLineMetrics().any(
          (line) => line.left < 0 || line.left + line.width > size.width,
        );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    final canvas = context.canvas;
    if (_hasHorizontalOverflow) {
      final clipBounds = canvas.getLocalClipBounds();
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            offset.dx,
            clipBounds.top,
            offset.dx + size.width,
            clipBounds.bottom,
          ),
          doAntiAlias: false,
        );
    }
    _painter.paint(canvas, offset);
    if (_hasHorizontalOverflow) canvas.restore();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..label = _configuration.text
      ..textDirection = _configuration.textDirection;
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }
}

class _TaskFirstInteractionPulse extends StatefulWidget {
  const _TaskFirstInteractionPulse({
    required this.enabled,
    required this.duration,
    required this.accentColor,
    required this.child,
  });

  final bool enabled;
  final Duration duration;
  final Color accentColor;
  final Widget child;

  @override
  State<_TaskFirstInteractionPulse> createState() =>
      _TaskFirstInteractionPulseState();
}

class _TaskFirstInteractionPulseState extends State<_TaskFirstInteractionPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final Animation<double> _animation = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant _TaskFirstInteractionPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool pulseEnabled = widget.enabled && widget.duration > Duration.zero;
    if (!pulseEnabled) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final double progress = _animation.value;
        final double alpha =
            lerpDouble(
              context.motion.tapHoverAlpha,
              context.motion.tapFocusAlpha,
              progress,
            ) ??
            context.motion.tapHoverAlpha;
        final double baseBorderWidth = context.borders.width;
        final double borderWidth =
            baseBorderWidth + (baseBorderWidth * progress);
        return Stack(
          fit: StackFit.passthrough,
          children: [
            child!,
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: EdgeInsets.all(context.spacing.xxs),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: SquircleBorder(
                        cornerRadius: context.radii.squircle,
                        side: BorderSide(
                          color: widget.accentColor.withValues(alpha: alpha),
                          width: borderWidth,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _syncPulse() {
    final bool pulseEnabled = widget.enabled && widget.duration > Duration.zero;
    if (!pulseEnabled) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      if (_controller.value != 0) {
        _controller.value = 0;
      }
      return;
    }
    if (_controller.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (_controller.isAnimating) {
      return;
    }
    _controller.repeat(reverse: true);
  }
}

class _TaskAccentStripe extends StatelessWidget {
  const _TaskAccentStripe({required this.color, required this.accentWidth});

  final Color color;
  final double accentWidth;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: SquircleBorder(cornerRadius: context.radii.squircle),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(width: accentWidth, color: color),
        ),
      ),
    );
  }
}

class _TaskLocationLabel extends StatelessWidget {
  const _TaskLocationLabel({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '📍', style: context.textTheme.label),
          TextSpan(text: location),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.textTheme.label.copyWith(color: calendarSubtitleColor),
    );
  }
}
