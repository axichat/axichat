// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_acl.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/shell/sync_controls.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';

DateTime shiftedCalendarDate(CalendarState state, int steps) {
  final DateTime base = state.selectedDate;
  switch (state.viewMode) {
    case CalendarView.day:
      return DateUtils.addDaysToDate(base, steps);
    case CalendarView.week:
      return DateUtils.addDaysToDate(base, DateTime.daysPerWeek * steps);
    case CalendarView.month:
      final DateTime targetMonth = DateTime(base.year, base.month + steps, 1);
      final int maxDay = DateTime(
        targetMonth.year,
        targetMonth.month + 1,
        0,
      ).day;
      final int clampedDay = base.day.clamp(1, maxDay).toInt();
      return DateTime(targetMonth.year, targetMonth.month, clampedDay);
  }
}

String calendarUnitLabel(CalendarView viewMode, AppLocalizations l10n) {
  switch (viewMode) {
    case CalendarView.day:
      return l10n.calendarViewDay.toLowerCase();
    case CalendarView.week:
      return l10n.calendarViewWeek.toLowerCase();
    case CalendarView.month:
      return l10n.calendarViewMonth.toLowerCase();
  }
}

const double _compactDateLabelCollapseWidth = smallScreen;
const double _compactDateLabelMaxWidth = 170;
const double _defaultDateLabelMaxWidth = 320;
const List<CalendarView> _viewOrder = <CalendarView>[
  CalendarView.day,
  CalendarView.week,
  CalendarView.month,
];

@immutable
class CalendarNavigationLayoutState {
  const CalendarNavigationLayoutState({
    required this.showInlineViewControls,
    required this.showOverflowViewActions,
    required this.includeWeekViewAction,
    required this.useHeaderDateControls,
  });

  final bool showInlineViewControls;
  final bool showOverflowViewActions;
  final bool includeWeekViewAction;
  final bool useHeaderDateControls;

  @override
  bool operator ==(Object other) {
    return other is CalendarNavigationLayoutState &&
        other.showInlineViewControls == showInlineViewControls &&
        other.showOverflowViewActions == showOverflowViewActions &&
        other.includeWeekViewAction == includeWeekViewAction &&
        other.useHeaderDateControls == useHeaderDateControls;
  }

  @override
  int get hashCode => Object.hash(
    showInlineViewControls,
    showOverflowViewActions,
    includeWeekViewAction,
    useHeaderDateControls,
  );
}

class CalendarTaskPageAppBar extends StatefulWidget {
  const CalendarTaskPageAppBar({
    super.key,
    required this.state,
    required this.onUndo,
    required this.onRedo,
    required this.onSearchRequested,
    required this.transferMenu,
  });

  final CalendarState state;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback? onSearchRequested;
  final Widget transferMenu;

  @override
  State<CalendarTaskPageAppBar> createState() => _CalendarTaskPageAppBarState();
}

class CalendarTaskPageMobileHeader extends StatelessWidget {
  const CalendarTaskPageMobileHeader({
    super.key,
    required this.state,
    required this.onUndo,
    required this.onRedo,
    required this.onSearchRequested,
    required this.transferMenu,
    this.errorBanner,
  });

  final CalendarState state;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback? onSearchRequested;
  final Widget transferMenu;
  final Widget? errorBanner;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CalendarTaskPageAppBar(
          state: state,
          onUndo: onUndo,
          onRedo: onRedo,
          onSearchRequested: onSearchRequested,
          transferMenu: transferMenu,
        ),
        ?errorBanner,
      ],
    );
  }
}

class _CalendarTaskPageAppBarState extends State<CalendarTaskPageAppBar> {
  bool _updatingCompletedVisibility = false;
  bool _updatingSortMode = false;

  Future<void> _setSortMode(CalendarTaskListSortMode mode) async {
    setState(() => _updatingSortMode = true);
    try {
      await context.read<SettingsCubit>().updateCalendarTaskListSortMode(mode);
    } finally {
      if (mounted) setState(() => _updatingSortMode = false);
    }
  }

  Future<void> _toggleCompletedVisibility() async {
    final settings = context.read<SettingsCubit>().state;
    final hide =
        !(settings.hideCompletedUnscheduled &&
            settings.hideCompletedReminders &&
            settings.hideCompletedCriticalPaths);
    setState(() => _updatingCompletedVisibility = true);
    try {
      final update = context.read<SettingsCubit>().setHideCompletedTaskPage(
        hide,
      );
      if (mounted && context.designMode.isRefined) {
        final updated = context.read<SettingsCubit>().state;
        if (updated.hideCompletedUnscheduled == hide &&
            updated.hideCompletedReminders == hide &&
            updated.hideCompletedCriticalPaths == hide) {
          FeedbackSystem.showExplanation(
            context,
            hide
                ? context.l10n.calendarCompletedTasksHidden
                : context.l10n.calendarCompletedTasksShown,
          );
        }
      }
      await update;
    } finally {
      if (mounted) {
        setState(() => _updatingCompletedVisibility = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>().state;
    final bool allCompletedHidden =
        settings.hideCompletedUnscheduled &&
        settings.hideCompletedReminders &&
        settings.hideCompletedCriticalPaths;
    final l10n = context.l10n;
    final history = _UndoRedoGroup(
      onUndo: widget.onUndo,
      onRedo: widget.onRedo,
      canUndo: widget.state.canUndo,
      canRedo: widget.state.canRedo,
    );
    return AxiAppBar(
      showTitle: false,
      trailing: LayoutBuilder(
        builder: (context, constraints) {
          final requiredWidth =
              context.sizing.iconButtonTapTarget * 6 +
              (context.designMode.isRefined
                  ? context.spacing.xs * 2 + context.spacing.s * 3
                  : context.spacing.xs * 5);
          final showListControls = constraints.maxWidth >= requiredWidth;
          final listControls = <Widget>[
            CalendarTaskSortButton(
              mode: settings.calendarTaskListSortMode,
              iconOnly: true,
              enabled: !_updatingSortMode,
              onChanged: _setSortMode,
            ),
            SizedBox(width: context.spacing.xs),
            AxiIconButton.outline(
              iconData: allCompletedHidden
                  ? Icons.visibility
                  : Icons.visibility_off,
              semanticLabel: allCompletedHidden
                  ? l10n.calendarShowCompleted
                  : l10n.calendarHideCompleted,
              tooltip: allCompletedHidden
                  ? l10n.calendarShowCompleted
                  : l10n.calendarHideCompleted,
              selected: allCompletedHidden,
              onPressed: _updatingCompletedVisibility
                  ? null
                  : _toggleCompletedVisibility,
            ),
          ];
          final overflowMenu = CalendarTaskPageOverflowScope(
            actions: [
              if (!showListControls) ...[
                for (final mode in CalendarTaskListSortMode.values)
                  AxiMenuAction(
                    key: ('task-sort', mode),
                    sectionLabel:
                        context.designMode.isRefined &&
                            mode == CalendarTaskListSortMode.values.first
                        ? l10n.calendarTaskSortTooltip
                        : null,
                    label: mode.label(l10n),
                    icon: Icons.swap_vert,
                    trailing: mode == settings.calendarTaskListSortMode
                        ? const Icon(Icons.check)
                        : null,
                    enabled: !_updatingSortMode,
                    onPressed: () => _setSortMode(mode),
                  ),
                AxiMenuAction(
                  key: 'task-completed-visibility',
                  icon: allCompletedHidden
                      ? Icons.visibility
                      : Icons.visibility_off,
                  label: allCompletedHidden
                      ? l10n.calendarShowCompleted
                      : l10n.calendarHideCompleted,
                  enabled: !_updatingCompletedVisibility,
                  onPressed: _toggleCompletedVisibility,
                ),
              ],
            ],
            child: widget.transferMenu,
          );
          if (context.designMode.isRefined) {
            return Row(
              children: [
                if (showListControls) ...[
                  ...listControls,
                  SizedBox(width: context.spacing.s),
                ],
                const Spacer(),
                _TrailingControls(
                  isCompact: ResponsiveHelper.isCompact(context),
                  hasUndoRedo: true,
                  undoRedoGroup: history,
                  onSearchRequested: widget.onSearchRequested,
                ),
                SizedBox(width: context.spacing.s),
                overflowMenu,
              ],
            );
          }
          return Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                history,
                SizedBox(width: context.spacing.xs),
                AxiIconButton.outline(
                  iconData: Icons.search,
                  semanticLabel: l10n.commonSearch,
                  tooltip: l10n.commonSearch,
                  onPressed: widget.onSearchRequested,
                ),
                if (showListControls) ...[
                  SizedBox(width: context.spacing.xs),
                  ...listControls,
                ],
                SizedBox(width: context.spacing.xs),
                overflowMenu,
              ],
            ),
          );
        },
      ),
    );
  }
}

class CalendarTaskSortButton extends StatefulWidget {
  const CalendarTaskSortButton({
    super.key,
    required this.mode,
    required this.onChanged,
    this.iconOnly = false,
    this.enabled = true,
  });

  final CalendarTaskListSortMode mode;
  final Future<void> Function(CalendarTaskListSortMode mode) onChanged;
  final bool iconOnly;
  final bool enabled;

  @override
  State<CalendarTaskSortButton> createState() => _CalendarTaskSortButtonState();
}

class _CalendarTaskSortButtonState extends State<CalendarTaskSortButton> {
  late final AxiPopoverController _controller = AxiPopoverController();
  bool _updating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _selectMode(CalendarTaskListSortMode mode) async {
    _controller.hide();
    if (mode == widget.mode) {
      return;
    }
    setState(() => _updating = true);
    try {
      await widget.onChanged(mode);
    } finally {
      if (mounted) {
        setState(() => _updating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<AxiMenuAction> actions = CalendarTaskListSortMode.values
        .map(
          (mode) => AxiMenuAction(
            key: mode,
            label: mode.label(l10n),
            icon: mode == widget.mode
                ? Icons.check
                : Icons.radio_button_unchecked,
            enabled: !_updating && widget.enabled,
            onPressed: () => _selectMode(mode),
          ),
        )
        .toList(growable: false);
    return AxiPopover(
      controller: _controller,
      closeOnTapOutside: true,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (context) => AxiMenu(actions: actions),
      child: widget.iconOnly
          ? AxiIconButton.outline(
              iconData: Icons.swap_vert,
              semanticLabel: l10n.calendarTaskSortTooltip,
              tooltip: l10n.calendarTaskSortTooltip,
              selected: widget.mode != CalendarTaskListSortMode.manual,
              onPressed: _updating || !widget.enabled
                  ? null
                  : _controller.toggle,
            )
          : AxiButton.outline(
              size: AxiButtonSize.sm,
              tooltip: l10n.calendarTaskSortTooltip,
              onPressed: _updating || !widget.enabled
                  ? null
                  : _controller.toggle,
              leading: Icon(
                Icons.swap_vert,
                size: context.sizing.menuItemIconSize,
              ),
              trailing: Icon(
                Icons.expand_more,
                size: context.sizing.menuItemIconSize,
              ),
              child: Text(widget.mode.label(l10n)),
            ),
    );
  }
}

class CalendarNavigation extends StatefulWidget {
  const CalendarNavigation({
    super.key,
    required this.state,
    required this.onDateSelected,
    required this.onViewChanged,
    required this.onErrorCleared,
    this.sidebarVisible = true,
    this.leadingActions,
    this.trailingActions,
    this.onUndo,
    this.onRedo,
    this.canUndo = false,
    this.canRedo = false,
    this.onSearchRequested,
    this.chatAcl,
    this.chatTitle,
    this.onLayoutStateChanged,
    this.dateFocusNode,
  });

  final CalendarState state;
  final void Function(DateTime date) onDateSelected;
  final void Function(CalendarView view) onViewChanged;
  final VoidCallback onErrorCleared;
  final bool sidebarVisible;
  final Widget? leadingActions;
  final Widget? trailingActions;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onSearchRequested;
  final CalendarChatAcl? chatAcl;
  final String? chatTitle;
  final ValueChanged<CalendarNavigationLayoutState>? onLayoutStateChanged;
  final FocusNode? dateFocusNode;

  @override
  State<CalendarNavigation> createState() => _CalendarNavigationState();
}

class _CalendarNavigationState extends State<CalendarNavigation> {
  static const double _measurementWidthEpsilon = 1.0;
  final FocusNode _internalDateTriggerFocusNode = FocusNode(
    debugLabel: 'Calendar date navigator',
  );
  FocusNode get _dateTriggerFocusNode =>
      widget.dateFocusNode ?? _internalDateTriggerFocusNode;

  final GlobalKey _navRowKey = GlobalKey(debugLabel: 'calendar-nav-row');
  final GlobalKey _viewToggleKey = GlobalKey(
    debugLabel: 'calendar-view-toggle',
  );
  bool _viewToggleOverflowed = false;
  bool _measurementScheduled = false;
  double? _lastMeasuredViewToggleWidth;
  CalendarNavigationLayoutState? _lastNotifiedLayoutState;

  @override
  void dispose() {
    _internalDateTriggerFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CalendarNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onLayoutStateChanged != widget.onLayoutStateChanged) {
      _lastNotifiedLayoutState = null;
    }
    final bool layoutInputsChanged =
        oldWidget.state.viewMode != widget.state.viewMode ||
        oldWidget.state.selectedDate != widget.state.selectedDate ||
        oldWidget.sidebarVisible != widget.sidebarVisible ||
        (oldWidget.leadingActions == null) != (widget.leadingActions == null) ||
        (oldWidget.trailingActions == null) !=
            (widget.trailingActions == null) ||
        (oldWidget.onSearchRequested == null) !=
            (widget.onSearchRequested == null) ||
        (oldWidget.onUndo != null || oldWidget.onRedo != null) !=
            (widget.onUndo != null || widget.onRedo != null);
    if (!layoutInputsChanged) {
      return;
    }
    _viewToggleOverflowed = false;
    _lastMeasuredViewToggleWidth = null;
  }

  @override
  Widget build(BuildContext context) {
    final spec = ResponsiveHelper.spec(context);
    final double basePadding = widget.sidebarVisible
        ? spec.gridHorizontalPadding
        : 0;
    final spacing = context.spacing;
    final double horizontalPadding = math.max(spacing.m, basePadding);
    final CalendarView viewMode = widget.state.viewMode;
    final bool hasUndoRedo = widget.onUndo != null || widget.onRedo != null;
    final l10n = context.l10n;
    final String unitLabel = calendarUnitLabel(viewMode, l10n);
    final double verticalPadding = spacing.xxs;
    final Widget undoRedoGroup = _UndoRedoGroup(
      onUndo: widget.onUndo,
      onRedo: widget.onRedo,
      canUndo: widget.canUndo,
      canRedo: widget.canRedo,
    );
    final colors = context.colorScheme;
    return FocusRegion(
      role: FocusRegionRole.navigation,
      label: l10n.focusRegionNavigation,
      initialFocusNode: _dateTriggerFocusNode,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double safeMaxWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.of(context).size.width;
          final double availableWidth = (safeMaxWidth - (horizontalPadding * 2))
              .clamp(0.0, double.infinity);
          final bool useCompactViewControls =
              calendarNavigationUsesCompactViewControls(
                context: context,
                maxWidth: safeMaxWidth,
                sidebarVisible: widget.sidebarVisible,
              );
          final bool useHeaderDateControls =
              calendarNavigationUsesHeaderDateControls(
                context: context,
                maxWidth: safeMaxWidth,
                sidebarVisible: widget.sidebarVisible,
                viewMode: viewMode,
              );
          final bool supportsWeekView = calendarNavigationSupportsWeekView(
            context,
          );
          final bool canShowInlineViewControls = !useCompactViewControls;
          final bool shouldProbeInlineViewControls =
              canShowInlineViewControls &&
              _shouldProbeViewToggle(availableWidth);
          final bool showInlineViewControls =
              canShowInlineViewControls &&
              (!_viewToggleOverflowed || shouldProbeInlineViewControls);
          final layoutState = CalendarNavigationLayoutState(
            showInlineViewControls: showInlineViewControls,
            showOverflowViewActions: !showInlineViewControls,
            includeWeekViewAction: supportsWeekView,
            useHeaderDateControls: useHeaderDateControls,
          );
          _notifyLayoutStateChanged(context, layoutState);
          final bool showNavChevrons = !layoutState.useHeaderDateControls;
          final Widget? scopedTrailingActions = widget.trailingActions == null
              ? null
              : CalendarNavigationOverflowScope(
                  showViewActions: layoutState.showOverflowViewActions,
                  includeWeekViewAction: layoutState.includeWeekViewAction,
                  child: widget.trailingActions!,
                );
          final List<Widget> navButtons = [
            if (showNavChevrons)
              _IconNavButton(
                icon: Icons.chevron_left,
                tooltip: l10n.calendarPreviousUnit(unitLabel),
                onPressed: () => _jumpRelative(-1),
              ),
            _NavigationButton(
              label: l10n.calendarToday,
              icon: null,
              highlighted: !_isToday(widget.state.selectedDate),
              tooltip:
                  context.designMode.isRefined &&
                      _isToday(widget.state.selectedDate)
                  ? l10n.calendarAlreadyOnToday
                  : l10n.calendarToday,
              compact: useCompactViewControls,
              showLabelInCompact: true,
              onPressed: _isToday(widget.state.selectedDate)
                  ? null
                  : () => widget.onDateSelected(DateTime.now()),
              unavailableReason:
                  context.designMode.isRefined &&
                      _isToday(widget.state.selectedDate)
                  ? l10n.calendarAlreadyOnToday
                  : null,
            ),
            if (showNavChevrons)
              _IconNavButton(
                icon: Icons.chevron_right,
                tooltip: l10n.calendarNextUnit(unitLabel),
                onPressed: () => _jumpRelative(1),
              ),
          ];
          final bool collapseDateText =
              useCompactViewControls ||
              availableWidth < _compactDateLabelCollapseWidth;
          final double navSpacing = context.designMode.isRefined
              ? spacing.xs
              : useCompactViewControls
              ? spacing.s
              : spacing.m;
          final Widget navRow = _NavigationButtonRow(
            dateFocusNode: _dateTriggerFocusNode,
            navButtons: navButtons,
            rowKey: _navRowKey,
            viewToggleKey: _viewToggleKey,
            spacing: navSpacing,
            state: widget.state,
            onDateSelected: widget.onDateSelected,
            collapseDateText: collapseDateText,
            isCompact: useCompactViewControls,
            onViewChanged: widget.onViewChanged,
            availableWidth: availableWidth,
            showViewToggle: layoutState.showInlineViewControls,
          );
          if (layoutState.showInlineViewControls) {
            _scheduleViewToggleMeasurement(context, availableWidth);
          }
          final Widget trailingRow = _TrailingControls(
            isCompact: useCompactViewControls,
            hasUndoRedo: hasUndoRedo,
            undoRedoGroup: undoRedoGroup,
            onSearchRequested: widget.onSearchRequested,
          );

          final Border border = Border(
            bottom: BorderSide(color: colors.border),
          );
          const List<BoxShadow> navShadows = [];
          final brightness = context.brightness;
          final Color navBackground = brightness == Brightness.dark
              ? colors.card
              : calendarSidebarBackgroundColor;
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: context.sizing.appBarHeight),
            child: ColoredBox(
              color: navBackground,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  verticalPadding,
                  horizontalPadding,
                  verticalPadding,
                ),
                decoration: BoxDecoration(
                  color: navBackground,
                  border: border,
                  boxShadow: navShadows,
                ),
                child: DefaultTextStyle.merge(
                  style: context.textTheme.label.copyWith(
                    color: colors.mutedForeground,
                  ),
                  child: context.designMode.isRefined
                      ? AxiAdaptiveRow(
                          leading: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: navSpacing,
                            runSpacing: context.spacing.xxs,
                            children: [?widget.leadingActions, navRow],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              trailingRow,
                              if (scopedTrailingActions != null) ...[
                                SizedBox(width: context.spacing.s),
                                scopedTrailingActions,
                              ],
                            ],
                          ),
                        )
                      : Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runAlignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: navSpacing,
                          runSpacing: context.spacing.xxs,
                          children: [
                            if (widget.leadingActions != null)
                              widget.leadingActions!,
                            navRow,
                            trailingRow,
                            ?scopedTrailingActions,
                          ],
                        ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _jumpRelative(int steps) {
    widget.onDateSelected(shiftedCalendarDate(widget.state, steps));
  }

  void _notifyLayoutStateChanged(
    BuildContext context,
    CalendarNavigationLayoutState layoutState,
  ) {
    final callback = widget.onLayoutStateChanged;
    if (callback == null) {
      return;
    }
    if (_lastNotifiedLayoutState == layoutState) {
      return;
    }
    _lastNotifiedLayoutState = layoutState;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) {
        return;
      }
      callback(layoutState);
    });
  }

  bool _shouldProbeViewToggle(double availableWidth) {
    final lastWidth = _lastMeasuredViewToggleWidth;
    if (lastWidth == null) {
      return true;
    }
    return availableWidth > lastWidth + _measurementWidthEpsilon;
  }

  void _scheduleViewToggleMeasurement(
    BuildContext context,
    double availableWidth,
  ) {
    if (_measurementScheduled) {
      return;
    }
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) {
        return;
      }
      final rowContext = _navRowKey.currentContext;
      final toggleContext = _viewToggleKey.currentContext;
      if (rowContext == null || toggleContext == null) {
        return;
      }
      final rowBox = rowContext.findRenderObject();
      final toggleBox = toggleContext.findRenderObject();
      if (rowBox is! RenderBox ||
          toggleBox is! RenderBox ||
          !rowBox.hasSize ||
          !toggleBox.hasSize) {
        return;
      }
      final Offset rowTopLeft = rowBox.localToGlobal(Offset.zero);
      final Offset toggleTopLeft = toggleBox.localToGlobal(Offset.zero);
      final double rowRight = rowTopLeft.dx + rowBox.size.width;
      final double toggleRight = toggleTopLeft.dx + toggleBox.size.width;
      _handleViewToggleMeasured(
        availableWidth: availableWidth,
        overflowed: toggleRight > rowRight + _measurementWidthEpsilon,
      );
    });
  }

  void _handleViewToggleMeasured({
    required double availableWidth,
    required bool overflowed,
  }) {
    _lastMeasuredViewToggleWidth = availableWidth;
    if (_viewToggleOverflowed == overflowed) {
      return;
    }
    setState(() {
      _viewToggleOverflowed = overflowed;
    });
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return now.year == date.year &&
        now.month == date.month &&
        now.day == date.day;
  }
}

class CalendarNavigationOverflowScope extends InheritedWidget {
  const CalendarNavigationOverflowScope({
    super.key,
    required this.showViewActions,
    required this.includeWeekViewAction,
    required super.child,
  });

  final bool showViewActions;
  final bool includeWeekViewAction;

  static CalendarNavigationOverflowScope? maybeOf(
    BuildContext context,
  ) => context
      .dependOnInheritedWidgetOfExactType<CalendarNavigationOverflowScope>();

  @override
  bool updateShouldNotify(CalendarNavigationOverflowScope oldWidget) {
    return showViewActions != oldWidget.showViewActions ||
        includeWeekViewAction != oldWidget.includeWeekViewAction;
  }
}

class _NavigationButton extends StatelessWidget {
  const _NavigationButton({
    required this.label,
    required this.onPressed,
    this.highlighted = false,
    this.icon,
    this.compact = false,
    this.tooltip,
    this.showLabelInCompact = false,
    this.unavailableReason,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool highlighted;
  final IconData? icon;
  final bool compact;
  final String? tooltip;
  final bool showLabelInCompact;
  final String? unavailableReason;

  @override
  Widget build(BuildContext context) {
    final bool useCompactIconOnly = compact && !showLabelInCompact;
    if (useCompactIconOnly) {
      return _CompactNavButton(
        icon: icon ?? Icons.help_outline,
        tooltip: tooltip ?? label,
        onPressed: onPressed,
        highlighted: highlighted,
        enabled: onPressed != null,
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: context.sizing.iconButtonTapTarget,
        minHeight: context.sizing.iconButtonTapTarget,
      ),
      child: Center(
        heightFactor: 1,
        widthFactor: 1,
        child: AxiButton(
          size: context.designMode.isRefined
              ? AxiButtonSize.toolbar
              : AxiButtonSize.regular,
          variant: highlighted
              ? AxiButtonVariant.primary
              : AxiButtonVariant.outline,
          semanticLabel: label,
          tooltip: tooltip,
          onPressed:
              onPressed ??
              (unavailableReason == null
                  ? null
                  : () => FeedbackSystem.showExplanation(
                      context,
                      unavailableReason!,
                    )),
          foregroundColor: unavailableReason == null
              ? null
              : context.colorScheme.mutedForeground,
          constrainChild: true,
          leading: icon == null
              ? null
              : Icon(icon, size: context.sizing.menuItemIconSize),
          child: Text(label),
        ),
      ),
    );
  }
}

class _IconNavButton extends StatelessWidget {
  const _IconNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _CompactNavButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
      highlighted: false,
      enabled: onPressed != null,
    );
  }
}

class _IconControlButton extends StatelessWidget {
  const _IconControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.compact,
    this.unavailableReason,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool compact;
  final String? unavailableReason;

  @override
  Widget build(BuildContext context) {
    final shortcut = icon == Icons.undo_rounded
        ? context.l10n.calendarShortcutUndo
        : context.l10n.calendarShortcutRedo;
    final String message = context.l10n.commonShortcutTooltip(
      tooltip,
      shortcut,
    );
    return _CompactNavButton(
      icon: icon,
      tooltip: unavailableReason ?? message,
      onPressed: onPressed,
      highlighted: false,
      enabled: onPressed != null,
      dense: compact,
      tapTargetSize: context.sizing.iconButtonTapTarget,
      onUnavailablePressed: unavailableReason == null
          ? null
          : () => FeedbackSystem.showExplanation(context, unavailableReason!),
    );
  }
}

class _CompactNavButton extends StatelessWidget {
  const _CompactNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.highlighted,
    this.enabled = true,
    this.dense = false,
    this.tapTargetSize,
    this.onUnavailablePressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool highlighted;
  final bool enabled;
  final bool dense;
  final double? tapTargetSize;
  final VoidCallback? onUnavailablePressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final bool active = enabled && onPressed != null;
    final Color foreground = active
        ? highlighted
              ? colors.primaryForeground
              : colors.primary
        : colors.mutedForeground;
    final Color background = highlighted ? colors.primary : colors.card;
    final Color border = highlighted ? colors.primary : colors.border;
    final double buttonSize = dense && !context.designMode.isRefined
        ? context.sizing.menuItemHeight
        : context.sizing.iconButtonSize;
    final double tapTarget = dense
        ? context.sizing.menuItemHeight
        : context.sizing.iconButtonTapTarget;
    final double iconSize = dense
        ? context.sizing.menuItemIconSize
        : context.sizing.iconButtonIconSize;
    if (context.designMode.isRefined && !highlighted) {
      return AxiIconButton.outline(
        iconData: icon,
        onPressed: active ? onPressed : onUnavailablePressed,
        semanticLabel: tooltip,
        tooltip: tooltip,
        color: active ? null : colors.mutedForeground,
        iconSize: iconSize,
        buttonSize: buttonSize,
        tapTargetSize: tapTargetSize ?? tapTarget,
      );
    }
    return AxiIconButton(
      iconData: icon,
      onPressed: active ? onPressed : onUnavailablePressed,
      semanticLabel: tooltip,
      tooltip: tooltip,
      color: foreground,
      backgroundColor: background,
      borderColor: border,
      iconSize: iconSize,
      buttonSize: buttonSize,
      tapTargetSize: tapTargetSize ?? tapTarget,
    );
  }
}

class _CalendarDropdownNavButton extends StatelessWidget {
  const _CalendarDropdownNavButton({
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiIconButton.outline(
      semanticLabel: semanticLabel,
      tooltip: semanticLabel,
      iconData: icon,
      onPressed: onPressed,
      color: calendarSubtitleColor,
    );
  }
}

class CalendarNavigationLeadingActions extends StatelessWidget {
  const CalendarNavigationLeadingActions({
    super.key,
    required this.state,
    required this.backTooltip,
    this.onBackPressed,
    this.showBackButton = true,
  });

  final CalendarState state;
  final String backTooltip;
  final VoidCallback? onBackPressed;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (showBackButton)
          AxiIconButton.ghost(
            iconData: LucideIcons.arrowLeft,
            semanticLabel: backTooltip,
            tooltip: backTooltip,
            onPressed: onBackPressed,
          ),
        if (showBackButton) SizedBox(width: context.spacing.s),
        SyncControls(state: state, compact: true, showTransferMenu: false),
      ],
    );
  }
}

class _UndoRedoGroup extends StatelessWidget {
  const _UndoRedoGroup({
    required this.onUndo,
    required this.onRedo,
    required this.canUndo,
    required this.canRedo,
  });

  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool canUndo;
  final bool canRedo;

  @override
  Widget build(BuildContext context) {
    final bool isCompact = ResponsiveHelper.isCompact(context);
    final controls = <Widget>[];
    if (onUndo != null) {
      controls.add(
        _IconControlButton(
          icon: Icons.undo_rounded,
          tooltip: context.l10n.calendarUndo,
          onPressed: canUndo ? onUndo : null,
          compact: isCompact,
          unavailableReason: context.designMode.isRefined && !canUndo
              ? context.l10n.calendarNothingToUndo
              : null,
        ),
      );
    }
    if (onRedo != null) {
      if (controls.isNotEmpty) {
        controls.add(SizedBox(width: context.spacing.xs));
      }
      controls.add(
        _IconControlButton(
          icon: Icons.redo_rounded,
          tooltip: context.l10n.calendarRedo,
          onPressed: canRedo ? onRedo : null,
          compact: isCompact,
          unavailableReason: context.designMode.isRefined && !canRedo
              ? context.l10n.calendarNothingToRedo
              : null,
        ),
      );
    }
    if (controls.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(mainAxisSize: MainAxisSize.min, children: controls);
  }
}

class _NavigationButtonRow extends StatelessWidget {
  const _NavigationButtonRow({
    required this.dateFocusNode,
    required this.navButtons,
    required this.rowKey,
    required this.viewToggleKey,
    required this.spacing,
    required this.state,
    required this.onDateSelected,
    required this.collapseDateText,
    required this.isCompact,
    required this.onViewChanged,
    required this.availableWidth,
    required this.showViewToggle,
  });

  final List<Widget> navButtons;
  final FocusNode dateFocusNode;
  final GlobalKey rowKey;
  final GlobalKey viewToggleKey;
  final double spacing;
  final CalendarState state;
  final void Function(DateTime) onDateSelected;
  final bool collapseDateText;
  final bool isCompact;
  final ValueChanged<CalendarView> onViewChanged;
  final double availableWidth;
  final bool showViewToggle;

  @override
  Widget build(BuildContext context) {
    final double maxDateLabelWidth = isCompact
        ? _compactDateLabelMaxWidth
        : _defaultDateLabelMaxWidth;
    final Widget dateLabel = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxDateLabelWidth),
      child: _DateLabel(
        focusNode: dateFocusNode,
        state: state,
        onDateSelected: onDateSelected,
        collapseText: collapseDateText,
      ),
    );
    final children = <Widget>[
      ...navButtons,
      dateLabel,
      if (showViewToggle)
        CalendarViewModeToggle(
          key: viewToggleKey,
          selectedView: state.viewMode,
          onChanged: onViewChanged,
          compact: isCompact,
          availableWidth: availableWidth,
        ),
    ];
    return Wrap(
      key: rowKey,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing,
      runSpacing: context.spacing.xxs,
      children: children,
    );
  }
}

class _TrailingControls extends StatelessWidget {
  const _TrailingControls({
    required this.isCompact,
    required this.hasUndoRedo,
    required this.undoRedoGroup,
    this.onSearchRequested,
  });

  final bool isCompact;
  final bool hasUndoRedo;
  final Widget undoRedoGroup;
  final VoidCallback? onSearchRequested;

  @override
  Widget build(BuildContext context) {
    final double gap = context.designMode.isRefined
        ? context.spacing.s
        : isCompact
        ? context.spacing.s
        : context.spacing.m;

    final children = <Widget>[
      if (onSearchRequested != null)
        _SearchButton(onPressed: onSearchRequested!, compact: isCompact),
      if (hasUndoRedo) undoRedoGroup,
    ];

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: _withHorizontalSpacing(children, gap),
    );
  }

  List<Widget> _withHorizontalSpacing(List<Widget> children, double gap) {
    if (children.length < 2) {
      return children;
    }
    return [
      for (int index = 0; index < children.length; index++) ...[
        if (index > 0) SizedBox(width: gap),
        children[index],
      ],
    ];
  }
}

class CalendarSegmentedOption<T> {
  const CalendarSegmentedOption({required this.value, required this.label});

  final T value;
  final Widget label;
}

class CalendarViewModeToggle extends StatelessWidget {
  const CalendarViewModeToggle({
    super.key,
    required this.selectedView,
    required this.onChanged,
    required this.compact,
    required this.availableWidth,
  });

  final CalendarView selectedView;
  final ValueChanged<CalendarView> onChanged;
  final bool compact;
  final double availableWidth;

  static const double _minWidthExpanded = 180;
  static const double _preferredWidthExpanded = 204;
  static const double _minWidthRegular = 120;
  static const double _preferredWidthRegular = 144;
  static const double _widthScaleExpanded = 0.42;
  static const double _widthScaleRegular = 0.38;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final shadTheme = ShadTheme.of(context);
    final CalendarResponsiveSpec spec = ResponsiveHelper.spec(context);
    final bool isExpandedSize = spec.sizeClass == CalendarSizeClass.expanded;
    final EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: compact ? spacing.xs : spacing.s,
    );
    const tabDecoration = ShadDecoration(
      color: Colors.transparent,
      border: ShadBorder.none,
      secondaryBorder: ShadBorder.none,
      secondaryFocusedBorder: ShadBorder.none,
      focusedBorder: ShadBorder.none,
      errorBorder: ShadBorder.none,
      secondaryErrorBorder: ShadBorder.none,
      disableSecondaryBorder: true,
    );
    final double minHeight = context.sizing.buttonHeightRegular;
    final TextStyle tabStyle = context.textTheme.label;
    final double minWidth = isExpandedSize
        ? _minWidthExpanded
        : _minWidthRegular;
    final double preferredWidth = isExpandedSize
        ? _preferredWidthExpanded
        : _preferredWidthRegular;
    final double widthScale = isExpandedSize
        ? _widthScaleExpanded
        : _widthScaleRegular;
    final double controlWidth = math.min(
      preferredWidth,
      math.max(minWidth, availableWidth * widthScale),
    );
    final bool useShortLabels = !isExpandedSize;
    final int tabCount = _viewOrder.length;
    final int safeSelectedIndex = _viewOrder
        .indexOf(selectedView)
        .clamp(0, _viewOrder.length - 1)
        .toInt();
    final horizontalIndicatorInset = spacing.xs;
    final verticalIndicatorInset = spacing.xs;
    final List<ShadTab<CalendarView>> tabs = <ShadTab<CalendarView>>[
      for (int index = 0; index < _viewOrder.length; index++)
        _CalendarTab(
          view: _viewOrder[index],
          label: useShortLabels
              ? _shortLabel(_viewOrder[index], l10n)
              : _viewLabel(_viewOrder[index], l10n),
          padding: padding,
          minHeight: minHeight,
          textStyle: tabStyle,
          decoration: tabDecoration,
          backgroundColor: Colors.transparent,
          selectedBackgroundColor: Colors.transparent,
          foregroundColor: context.colorScheme.mutedForeground,
          selectedForegroundColor: context.colorScheme.foreground,
        ),
    ];

    return SizedBox(
      width: controlWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints.tightFor(height: minHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.colorScheme.card,
            border: Border.all(
              color: context.colorScheme.border,
              width: context.borderSide.width,
            ),
            borderRadius: BorderRadius.circular(context.radii.container),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.radii.container),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabWidth = tabCount == 0
                    ? 0.0
                    : constraints.maxWidth / tabCount;
                final indicatorWidth = math.max(
                  0.0,
                  tabWidth - (horizontalIndicatorInset * 2),
                );
                return Stack(
                  children: [
                    AnimatedPositionedDirectional(
                      duration: baseAnimationDuration,
                      curve: Curves.easeInOutCubic,
                      start:
                          (tabWidth * safeSelectedIndex) +
                          horizontalIndicatorInset,
                      top: verticalIndicatorInset,
                      bottom: verticalIndicatorInset,
                      width: indicatorWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colorScheme.primary.withValues(
                            alpha: context.motion.tapSplashAlpha,
                          ),
                          borderRadius: BorderRadius.circular(
                            context.radii.container,
                          ),
                        ),
                      ),
                    ),
                    ShadTheme(
                      data: shadTheme.copyWith(
                        tabsTheme: shadTheme.tabsTheme.copyWith(
                          tabDecoration: tabDecoration,
                          tabSelectedDecoration: tabDecoration,
                          tabBackgroundColor: Colors.transparent,
                          tabSelectedBackgroundColor: Colors.transparent,
                          tabHoverBackgroundColor: Colors.transparent,
                          tabSelectedHoverBackgroundColor: Colors.transparent,
                          tabShadows: const <BoxShadow>[],
                          tabSelectedShadows: const <BoxShadow>[],
                        ),
                      ),
                      child: ShadTabs<CalendarView>(
                        value: selectedView,
                        onChanged: onChanged,
                        tabs: tabs,
                        padding: EdgeInsets.zero,
                        gap: 0,
                        tabsGap: 0,
                        contentConstraints: const BoxConstraints.tightFor(
                          height: 0,
                        ),
                        decoration: tabDecoration,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarTab extends ShadTab<CalendarView> {
  _CalendarTab({
    required CalendarView view,
    required String label,
    required EdgeInsets padding,
    required double minHeight,
    required TextStyle textStyle,
    required ShadDecoration decoration,
    required Color backgroundColor,
    required Color selectedBackgroundColor,
    required Color foregroundColor,
    required Color selectedForegroundColor,
  }) : super(
         value: view,
         flex: 1,
         height: minHeight,
         padding: padding,
         backgroundColor: backgroundColor,
         selectedBackgroundColor: selectedBackgroundColor,
         hoverBackgroundColor: Colors.transparent,
         selectedHoverBackgroundColor: Colors.transparent,
         pressedBackgroundColor: Colors.transparent,
         shadows: const <BoxShadow>[],
         selectedShadows: const <BoxShadow>[],
         foregroundColor: foregroundColor,
         selectedForegroundColor: selectedForegroundColor,
         decoration: decoration,
         child: Flexible(
           child: Text(
             label,
             style: textStyle,
             maxLines: 1,
             softWrap: false,
             overflow: TextOverflow.ellipsis,
           ),
         ),
         content: const SizedBox.shrink(),
       );
}

class CalendarSegmentedToggle<T> extends StatelessWidget {
  const CalendarSegmentedToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.minHeight,
    required this.controlWidth,
    required this.padding,
    required this.outerDecoration,
    required this.activeBackground,
    required this.hoverBackground,
    required this.dividerColor,
  });

  final List<CalendarSegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double minHeight;
  final double controlWidth;
  final EdgeInsets padding;
  final ShadDecoration outerDecoration;
  final Color activeBackground;
  final Color hoverBackground;
  final Color dividerColor;

  @override
  Widget build(BuildContext context) {
    final double cornerRadius = context.radius.topLeft.x;
    final ShadColorScheme colors = context.colorScheme;
    final ShapeBorder outerShape = SquircleBorder(borderRadius: context.radius);
    return Material(
      color: outerDecoration.color ?? colors.secondary,
      shape: outerShape,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: minHeight,
        width: controlWidth,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int index = 0; index < options.length; index++) ...[
              if (index > 0)
                Container(
                  width: context.borderSide.width,
                  height: double.infinity,
                  color: dividerColor,
                ),
              Expanded(
                child: _SegmentedToggleItem(
                  isFirst: index == 0,
                  isLast: index == options.length - 1,
                  selected: options[index].value == selected,
                  cornerRadius: cornerRadius,
                  padding: padding,
                  minHeight: minHeight,
                  activeBackground: activeBackground,
                  hoverBackground: hoverBackground,
                  onSelected: () => onChanged(options[index].value),
                  activeTextColor: colors.primary,
                  inactiveTextColor: colors.mutedForeground,
                  child: options[index].label,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SegmentedToggleItem extends StatefulWidget {
  const _SegmentedToggleItem({
    required this.isFirst,
    required this.isLast,
    required this.selected,
    required this.cornerRadius,
    required this.padding,
    required this.minHeight,
    required this.activeBackground,
    required this.hoverBackground,
    required this.onSelected,
    required this.child,
    required this.activeTextColor,
    required this.inactiveTextColor,
  });

  final bool isFirst;
  final bool isLast;
  final bool selected;
  final double cornerRadius;
  final EdgeInsets padding;
  final double minHeight;
  final Color activeBackground;
  final Color hoverBackground;
  final VoidCallback onSelected;
  final Widget child;
  final Color activeTextColor;
  final Color inactiveTextColor;

  @override
  State<_SegmentedToggleItem> createState() => _SegmentedToggleItemState();
}

class _SegmentedToggleItemState extends State<_SegmentedToggleItem> {
  bool _hovered = false;
  bool _pressed = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() {
      _hovered = value;
    });
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() {
      _pressed = value;
    });
  }

  Color _resolveBackground({required bool focused}) {
    if (widget.selected) {
      return widget.activeBackground;
    }
    if (_pressed || focused) {
      return widget.activeBackground;
    }
    if (_hovered) {
      return widget.hoverBackground;
    }
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.horizontal(
      left: widget.isFirst ? Radius.circular(widget.cornerRadius) : Radius.zero,
      right: widget.isLast ? Radius.circular(widget.cornerRadius) : Radius.zero,
    );
    final RoundedSuperellipseBorder shape = RoundedSuperellipseBorder(
      borderRadius: radius,
    );
    final bool enabled = !widget.selected;
    final Widget styledChild = IconTheme.merge(
      data: IconThemeData(
        color: widget.selected
            ? widget.activeTextColor
            : widget.inactiveTextColor,
      ),
      child: DefaultTextStyle.merge(
        style: context.textTheme.label.copyWith(
          color: widget.selected
              ? widget.activeTextColor
              : widget.inactiveTextColor,
        ),
        child: widget.child,
      ),
    );
    return AxiTapBounce(
      enabled: enabled,
      child: ShadFocusable(
        canRequestFocus: enabled,
        builder: (context, focused, _) {
          final Color background = _resolveBackground(focused: focused);
          return Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: ShadGestureDetector(
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onHoverChange: enabled ? _setHovered : null,
              onTapDown: enabled ? (_) => _setPressed(true) : null,
              onTapUp: enabled ? (_) => _setPressed(false) : null,
              onTapCancel: enabled ? () => _setPressed(false) : null,
              onTap: enabled ? widget.onSelected : null,
              child: AnimatedContainer(
                duration: calendarSlotHoverAnimationDuration,
                curve: Curves.easeOutCubic,
                padding: widget.padding,
                constraints: BoxConstraints(minHeight: widget.minHeight),
                alignment: Alignment.center,
                decoration: ShapeDecoration(color: background, shape: shape),
                child: styledChild,
              ),
            ),
          );
        },
      ),
    );
  }
}

String _viewLabel(CalendarView view, AppLocalizations l10n) {
  switch (view) {
    case CalendarView.day:
      return l10n.calendarViewDay;
    case CalendarView.week:
      return l10n.calendarViewWeek;
    case CalendarView.month:
      return l10n.calendarViewMonth;
  }
}

String _shortLabel(CalendarView view, AppLocalizations l10n) {
  switch (view) {
    case CalendarView.day:
      return l10n.calendarViewDayShort;
    case CalendarView.week:
      return l10n.calendarViewWeekShort;
    case CalendarView.month:
      return l10n.calendarViewMonthShort;
  }
}

class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onPressed, required this.compact});

  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final double iconSize = context.sizing.menuItemIconSize;
    if (compact) {
      return AxiIconButton.outline(
        semanticLabel: context.l10n.commonSearch,
        tooltip: context.l10n.commonSearch,
        iconData: Icons.search,
        onPressed: onPressed,
      );
    }
    return AxiButton.secondary(
      onPressed: onPressed,
      leading: Icon(Icons.search, size: iconSize, color: colors.primary),
      child: Text(context.l10n.commonSearch),
    );
  }
}

class _DateLabel extends StatefulWidget {
  const _DateLabel({
    required this.focusNode,
    required this.state,
    required this.onDateSelected,
    this.collapseText = false,
  });

  final CalendarState state;
  final FocusNode focusNode;
  final void Function(DateTime date) onDateSelected;
  final bool collapseText;

  @override
  State<_DateLabel> createState() => _DateLabelState();
}

class _DateLabelState extends State<_DateLabel>
    with AxiSurfaceRegistration<_DateLabel> {
  final OverlayPortalController _portalController = OverlayPortalController();
  FocusNode get _triggerFocusNode => widget.focusNode;
  final FocusScopeNode _pickerFocusScope = FocusScopeNode(
    debugLabel: 'Calendar date navigator picker',
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  bool _isBottomSheetOpen = false;
  late DateTime _visibleMonth;
  late DateFormat _dayFormat;
  late DateFormat _monthFormat;
  bool get _isPickerOpen => _portalController.isShowing || _isBottomSheetOpen;

  @override
  bool get isAxiSurfaceOpen => _portalController.isShowing;

  @override
  VoidCallback? get onAxiSurfaceDismiss => _removeOverlay;

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(
      widget.state.selectedDate.year,
      widget.state.selectedDate.month,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toString();
    _dayFormat = DateFormat.yMMMd(locale);
    _monthFormat = DateFormat.yMMMM(locale);
    syncAxiSurfaceRegistration(notify: false);
  }

  @override
  void didUpdateWidget(covariant _DateLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.selectedDate.year != oldWidget.state.selectedDate.year ||
        widget.state.selectedDate.month != oldWidget.state.selectedDate.month) {
      _visibleMonth = DateTime(
        widget.state.selectedDate.year,
        widget.state.selectedDate.month,
      );
    }
  }

  @override
  void dispose() {
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    _pickerFocusScope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (widget.state.viewMode) {
      CalendarView.day => _formatDay(widget.state.selectedDate),
      CalendarView.week => context.l10n.commonRangeLabel(
        _formatDay(widget.state.weekStart),
        _formatDay(widget.state.weekEnd),
      ),
      CalendarView.month => _monthFormat.format(widget.state.selectedDate),
    };
    final bool hideText =
        widget.collapseText || MediaQuery.of(context).size.width < 420;
    final bool isOpen = _isPickerOpen;
    final Color iconColor = isOpen
        ? calendarPrimaryColor
        : calendarSubtitleColor;

    final Widget trigger = hideText
        ? AxiIconButton.outline(
            iconData: Icons.calendar_today_outlined,
            semanticLabel: label,
            tooltip: label,
            focusNode: _triggerFocusNode,
            selected: isOpen,
            onPressed: _toggleOverlay,
            color: iconColor,
          )
        : SizedBox(
            height: context.sizing.buttonHeightRegular,
            child: AxiButton.outline(
              onPressed: _toggleOverlay,
              focusNode: _triggerFocusNode,
              semanticLabel: label,
              constrainChild: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: context.sizing.menuItemIconSize,
                    color: iconColor,
                  ),
                  if (!hideText) ...[
                    SizedBox(width: context.spacing.s),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: context.sizing.menuMaxWidth,
                        ),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  SizedBox(width: context.spacing.s),
                  Icon(
                    isOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: context.sizing.iconButtonIconSize,
                    color: iconColor,
                  ),
                ],
              ),
            ),
          );
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portalController,
      overlayChildBuilder: (overlayContext, info) {
        if (!_portalController.isShowing) {
          return const SizedBox.shrink();
        }
        final Rect anchorRect = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final spec = ResponsiveHelper.spec(overlayContext);
        final double dropdownWidth = spec.quickAddMaxWidth ?? 340.0;
        final double gap = spec.contentPadding.vertical / 2;
        final double overlayPadding = overlayContext.spacing.m;
        final double maxLeft = math.max(
          overlayPadding,
          info.overlaySize.width - dropdownWidth - overlayPadding,
        );
        final double left = (anchorRect.right - dropdownWidth).clamp(
          overlayPadding,
          maxLeft,
        );
        final double belowSpace =
            info.overlaySize.height - anchorRect.bottom - gap - overlayPadding;
        final double aboveSpace = anchorRect.top - gap - overlayPadding;
        final bool placeBelow = belowSpace >= aboveSpace;
        final double maxHeight = math.max(
          0,
          placeBelow ? belowSpace : aboveSpace,
        );
        if (maxHeight <= 0) {
          return const SizedBox.shrink();
        }
        final double? top = placeBelow ? anchorRect.bottom + gap : null;
        final double? bottom = placeBelow
            ? null
            : math.max(
                overlayPadding,
                info.overlaySize.height - anchorRect.top + gap,
              );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeOverlay,
              ),
            ),
            Positioned(
              left: left,
              top: top,
              bottom: bottom,
              width: dropdownWidth,
              child: GestureDetector(
                onTap: () {},
                behavior: HitTestBehavior.opaque,
                child: Material(
                  color: Colors.transparent,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeight),
                    child: FocusScope(
                      node: _pickerFocusScope,
                      onKeyEvent: (_, event) {
                        if (event is! KeyDownEvent ||
                            event.logicalKey != LogicalKeyboardKey.escape) {
                          return KeyEventResult.ignored;
                        }
                        _removeOverlay();
                        return KeyEventResult.handled;
                      },
                      child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        label: label,
                        explicitChildNodes: true,
                        child: InBoundsFadeScale(
                          child: _CalendarDropdown(
                            monthFormat: _monthFormat,
                            month: _visibleMonth,
                            selectedWeekStart: widget.state.weekStart,
                            selectedDate: widget.state.selectedDate,
                            onClose: _removeOverlay,
                            onMonthChanged: (month) {
                              setState(() => _visibleMonth = month);
                            },
                            onDateSelected: (date) {
                              widget.onDateSelected(date);
                              _removeOverlay();
                            },
                          ),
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
      child: trigger,
    );
  }

  void _toggleOverlay() {
    if (_portalController.isShowing) {
      _removeOverlay();
      return;
    }
    if (_isBottomSheetOpen) {
      return;
    }
    _showOverlay();
  }

  void _showOverlay() {
    _visibleMonth = DateTime(
      widget.state.selectedDate.year,
      widget.state.selectedDate.month,
    );
    if (ResponsiveHelper.isCompact(context)) {
      _showBottomSheet();
      return;
    }
    _pickerFocusScope.requestFocus();
    _portalController.show();
    syncAxiSurfaceRegistration();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _showBottomSheet() async {
    if (!mounted) {
      return;
    }
    setState(() => _isBottomSheetOpen = true);
    final BuildContext modalContext = context.calendarModalContext;
    await showAdaptiveBottomSheet<void>(
      context: modalContext,
      isScrollControlled: true,
      useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        var sheetMonth = _visibleMonth;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              bottom: false,
              child: _CalendarDropdown(
                monthFormat: _monthFormat,
                useSurface: false,
                margin: EdgeInsets.zero,
                month: sheetMonth,
                selectedWeekStart: widget.state.weekStart,
                selectedDate: widget.state.selectedDate,
                onClose: () {
                  _handleBottomSheetClosed();
                  closeSheetWithKeyboardDismiss(
                    context,
                    () => Navigator.of(sheetContext).maybePop(),
                  );
                },
                onMonthChanged: (month) {
                  setSheetState(() => sheetMonth = month);
                  if (mounted) {
                    setState(() => _visibleMonth = month);
                  }
                },
                onDateSelected: (date) {
                  widget.onDateSelected(date);
                  _handleBottomSheetClosed();
                  Navigator.of(sheetContext).maybePop();
                },
              ),
            );
          },
        );
      },
    );
    _handleBottomSheetClosed();
  }

  void _handleBottomSheetClosed() {
    if (!mounted) {
      _isBottomSheetOpen = false;
      return;
    }
    if (_isBottomSheetOpen) {
      setState(() => _isBottomSheetOpen = false);
    }
  }

  void _removeOverlay() {
    if (!_portalController.isShowing) {
      return;
    }
    if (_pickerFocusScope.hasFocus && _triggerFocusNode.canRequestFocus) {
      _triggerFocusNode.requestFocus();
    }
    _portalController.hide();
    syncAxiSurfaceRegistration();
    if (mounted) {
      setState(() {});
    }
  }

  String _formatDay(DateTime date) => _dayFormat.format(date);
}

class _CalendarDropdown extends StatelessWidget {
  const _CalendarDropdown({
    required this.monthFormat,
    required this.month,
    required this.selectedWeekStart,
    required this.selectedDate,
    required this.onClose,
    required this.onMonthChanged,
    required this.onDateSelected,
    this.margin,
    this.useSurface = true,
  });

  final DateFormat monthFormat;
  final DateTime month;
  final DateTime selectedWeekStart;
  final DateTime selectedDate;
  final VoidCallback onClose;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDateSelected;
  final EdgeInsetsGeometry? margin;
  final bool useSurface;

  @override
  Widget build(BuildContext context) {
    final spec = ResponsiveHelper.spec(context);
    final spacing = context.spacing;
    final bool fillWidth = ResponsiveHelper.isCompact(context);
    final double dropdownWidth =
        spec.quickAddMaxWidth ?? calendarQuickAddModalMaxWidth;
    final double width = fillWidth ? double.infinity : dropdownWidth;

    final Widget content = Padding(
      padding: spec.contentPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  monthFormat.format(month),
                  style: context.textTheme.h4.copyWith(
                    color: calendarTitleColor,
                  ),
                ),
              ),
              _CalendarDropdownNavButton(
                semanticLabel: context.l10n.calendarPreviousUnit(
                  context.l10n.calendarViewMonth,
                ),
                icon: Icons.chevron_left,
                onPressed: () => onMonthChanged(_addMonths(month, -1)),
              ),
              SizedBox(width: spacing.s),
              _CalendarDropdownNavButton(
                semanticLabel: context.l10n.calendarNextUnit(
                  context.l10n.calendarViewMonth,
                ),
                icon: Icons.chevron_right,
                onPressed: () => onMonthChanged(_addMonths(month, 1)),
              ),
              SizedBox(width: spacing.s),
              ModalCloseButton(
                tooltip: context.l10n.commonClose,
                color: calendarSubtitleColor,
                backgroundColor: Colors.transparent,
                borderColor: Colors.transparent,
                onPressed: onClose,
              ),
            ],
          ),
          SizedBox(height: spacing.m),
          CalendarDatePickerGrid(
            visibleMonth: month,
            selectedDate: selectedDate,
            initialDate: selectedDate,
            minDate: null,
            maxDate: null,
            isDateWithinBounds: (_) => true,
            onDaySelected: onDateSelected,
            onVisibleMonthChanged: onMonthChanged,
            showAdjacentDates: true,
            highlightedWeekStart: selectedWeekStart,
          ),
        ],
      ),
    );

    if (!useSurface) {
      return SizedBox(width: width, child: content);
    }

    return Container(
      width: width,
      margin: margin ?? EdgeInsets.only(top: spacing.s),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: BorderRadius.circular(calendarBorderRadius),
        border: Border.all(color: calendarBorderColor),
        boxShadow: calendarMediumShadow,
      ),
      child: content,
    );
  }

  DateTime _addMonths(DateTime month, int offset) {
    final newMonth = DateTime(month.year, month.month + offset, 1);
    return DateTime(newMonth.year, newMonth.month);
  }
}
