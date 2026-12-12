// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/grid/calendar_date_grid_viewport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';

typedef CalendarDateTimeChanged = void Function(DateTime? value);

class CalendarDateInputClock extends InheritedWidget {
  const CalendarDateInputClock({
    super.key,
    required this.timeZone,
    required super.child,
  });

  final CalendarDisplayTimeZone timeZone;

  static CalendarDisplayTimeZone of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CalendarDateInputClock>()
          ?.timeZone ??
      const CalendarDisplayTimeZone.device();

  @override
  bool updateShouldNotify(CalendarDateInputClock oldWidget) =>
      timeZone != oldWidget.timeZone;
}

const double _deadlinePickerOverlayWidth = 360.0;
const double _deadlinePickerDropdownMinWidth = 360.0;

class CalendarDateTimeField extends StatefulWidget {
  const CalendarDateTimeField({
    super.key,
    required this.value,
    required this.onChanged,
    this.validator,
    this.placeholder = '',
    this.showStatusColors = true,
    this.showTimeSelectors = true,
    this.timeSelectionEnabled = true,
    this.overlayWidth = _deadlinePickerOverlayWidth,
    this.minDate,
    this.maxDate,
    this.enabled = true,
    this.focusNode,
    this.allowClear = true,
  });

  final DateTime? value;
  final CalendarDateTimeChanged onChanged;
  final FormFieldValidator<DateTime>? validator;
  final String placeholder;
  final bool showStatusColors;
  final bool showTimeSelectors;
  final bool timeSelectionEnabled;
  final double overlayWidth;
  final DateTime? minDate;
  final DateTime? maxDate;
  final bool enabled;
  final FocusNode? focusNode;
  final bool allowClear;

  @override
  State<CalendarDateTimeField> createState() => _CalendarDateTimeFieldState();
}

class _CalendarDateTimeFieldState extends State<CalendarDateTimeField>
    with AxiSurfaceRegistration<CalendarDateTimeField> {
  static const _hourValues = [
    0,
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
    12,
    13,
    14,
    15,
    16,
    17,
    18,
    19,
    20,
    21,
    22,
    23,
  ];
  static const _minuteValues = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55];
  static const double _timePickerDesiredHeight = 660.0;
  static const double _datePickerExpandedHeight = 428.0;

  final GlobalKey _dropdownKey = GlobalKey();

  final OverlayPortalController _portalController = OverlayPortalController();
  final FocusScopeNode _overlayFocusScope = FocusScopeNode(
    debugLabel: 'Calendar date picker',
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  final AxiSurfaceController _overlaySurfaces = AxiSurfaceController();
  FocusNode? _overlayOpener;
  bool _isOpen = false;
  bool _focused = false;
  bool _isBottomSheetOpen = false;
  Object? _tapRegionGroupId;

  DateTime? _currentValue;
  DateTime? _initialValue;
  late DateTime _visibleMonth;
  DateTime? _minDate;
  DateTime? _maxDate;

  @override
  bool get isAxiSurfaceOpen => _isOpen;

  @override
  VoidCallback? get onAxiSurfaceDismiss => _dismissOverlaySurface;

  void _dismissOverlaySurface() {
    if (!_overlaySurfaces.dismissTopSurface()) {
      _hideOverlay();
    }
  }

  DateTime? _normalizeMinDate(DateTime? value) {
    if (value == null) return null;
    return DateTime(value.year, value.month, value.day);
  }

  DateTime? _normalizeMaxDate(DateTime? value) {
    if (value == null) return null;
    return DateTime(value.year, value.month, value.day, 23, 59, 59, 999, 999);
  }

  DateTime _monthStart(DateTime date) => DateTime(date.year, date.month);

  DateTime _monthEnd(DateTime date) => DateTime(date.year, date.month + 1, 0);

  void _ensureVisibleMonthInRange() {
    final minMonth = _minDate != null ? _monthStart(_minDate!) : null;
    final maxMonth = _maxDate != null ? _monthStart(_maxDate!) : null;
    var visible = _monthStart(_visibleMonth);
    if (minMonth != null && visible.isBefore(minMonth)) {
      visible = minMonth;
    }
    if (maxMonth != null && visible.isAfter(maxMonth)) {
      visible = maxMonth;
    }
    _visibleMonth = visible;
  }

  bool _canNavigateToMonth(DateTime month) {
    final monthStart = _monthStart(month);
    final monthEnd = _monthEnd(month);
    if (_minDate != null && monthEnd.isBefore(_minDate!)) {
      return false;
    }
    if (_maxDate != null && monthStart.isAfter(_maxDate!)) {
      return false;
    }
    return true;
  }

  void _updateVisibleMonth(DateTime month) {
    setState(() {
      _visibleMonth = _monthStart(month);
    });
    _markOverlayNeedsBuild();
  }

  @override
  void initState() {
    super.initState();
    _overlaySurfaces.attachFocusScope(_overlayFocusScope);
    final base = widget.value ?? DateTime.now();
    _currentValue = widget.value;
    _visibleMonth = _monthStart(base);
    _minDate = _normalizeMinDate(widget.minDate);
    _maxDate = _normalizeMaxDate(widget.maxDate);
    _ensureVisibleMonthInRange();
  }

  @override
  void didUpdateWidget(covariant CalendarDateTimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      final base = widget.value ?? DateTime.now();
      _currentValue = widget.value;
      _visibleMonth = _monthStart(base);
    }
    if (widget.minDate != oldWidget.minDate) {
      _minDate = _normalizeMinDate(widget.minDate);
    }
    if (widget.maxDate != oldWidget.maxDate) {
      _maxDate = _normalizeMaxDate(widget.maxDate);
    }
    _ensureVisibleMonthInRange();
    if (!widget.enabled && _isOpen) {
      _hideOverlay();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cacheTapRegionGroup();
    syncAxiSurfaceRegistration(notify: false);
  }

  void _cacheTapRegionGroup() {
    final renderTapRegion = context
        .findAncestorRenderObjectOfType<RenderTapRegion>();
    final groupId = renderTapRegion?.groupId;
    if (!identical(_tapRegionGroupId, groupId)) {
      _tapRegionGroupId = groupId;
    }
  }

  @override
  void dispose() {
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    _isOpen = false;
    _overlaySurfaces
      ..detachFocusScope(_overlayFocusScope)
      ..dispose();
    _overlayFocusScope.dispose();
    super.dispose();
  }

  void _markOverlayNeedsBuild() {
    if (!_isOpen) return;
    setState(() {});
  }

  void _toggleOverlay(BuildContext context) {
    if (!widget.enabled) {
      return;
    }
    if (_shouldUseSheetMenus(context)) {
      if (_isOpen) {
        _hideOverlay();
      }
      if (_isBottomSheetOpen) {
        return;
      }
      _showBottomSheet(context);
      return;
    }
    if (_isOpen) {
      _hideOverlay();
    } else {
      _showOverlay(context);
    }
  }

  DateTime _pickerDisplayValue() {
    final DateTime base = widget.value ?? _clockNow;
    DateTime date = DateTime(base.year, base.month, base.day);
    if (_minDate != null && date.isBefore(_minDate!)) {
      date = DateTime(_minDate!.year, _minDate!.month, _minDate!.day);
    }
    if (_maxDate != null && date.isAfter(_maxDate!)) {
      date = DateTime(_maxDate!.year, _maxDate!.month, _maxDate!.day);
    }
    if (!widget.showTimeSelectors) {
      return date;
    }
    return _clockAt(date, base.hour, base.minute);
  }

  DateTime get _clockNow =>
      CalendarDateInputClock.of(context).display(DateTime.now());

  DateTime _clockAt(DateTime date, int hour, int minute) {
    final factory = CalendarDateInputClock.of(context).followsDevice
        ? DateTime.new
        : DateTime.utc;
    return factory(date.year, date.month, date.day, hour, minute);
  }

  bool _acceptsDateTime(DateTime value) {
    final error = widget.validator?.call(value);
    if (error == null) return true;
    FeedbackSystem.showError(context, error);
    return false;
  }

  void _showOverlay(BuildContext context) {
    if (_isOpen) return;
    _overlayOpener = FocusManager.instance.primaryFocus;
    _initialValue = _currentValue;
    setState(() {
      _isOpen = true;
    });
    _portalController.show();
    syncAxiSurfaceRegistration();
  }

  bool get _hasMouseInput =>
      RendererBinding.instance.mouseTracker.mouseIsConnected;

  bool _shouldUseSheetMenus(BuildContext context) {
    return ResponsiveHelper.isCompact(context) || !_hasMouseInput;
  }

  Future<void> _showBottomSheet(BuildContext context) async {
    if (!mounted) {
      return;
    }
    _initialValue = widget.value;
    final DateTime displayValue = widget.value ?? _pickerDisplayValue();
    bool committed = false;
    setState(() {
      _currentValue = displayValue;
      _visibleMonth = _monthStart(displayValue);
      _ensureVisibleMonthInRange();
      _isBottomSheetOpen = true;
    });

    try {
      final BuildContext modalContext = context.calendarModalContext;
      await showAdaptiveBottomSheet<void>(
        context: modalContext,
        isScrollControlled: true,
        useRootNavigator: true,
        surfacePadding: EdgeInsets.zero,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              void closeSheet() => closeSheetWithKeyboardDismiss(
                context,
                () => Navigator.of(sheetContext).maybePop(),
              );

              void updateVisibleMonth(DateTime month) {
                setSheetState(() {
                  _visibleMonth = _monthStart(month);
                  _ensureVisibleMonthInRange();
                });
              }

              void handleDaySelected(DateTime date) {
                if (!_isDateWithinBounds(date)) return;
                final baseTime = _currentValue ?? _clockNow;
                final newValue = widget.showTimeSelectors
                    ? _clockAt(date, baseTime.hour, baseTime.minute)
                    : DateTime(date.year, date.month, date.day);
                if (!_acceptsDateTime(newValue)) return;
                setSheetState(() {
                  _currentValue = newValue;
                  _visibleMonth = _monthStart(date);
                });
              }

              void handleHourSelected(int hour) {
                if (!widget.enabled ||
                    !widget.showTimeSelectors ||
                    !widget.timeSelectionEnabled) {
                  return;
                }
                final value = _currentValue ?? _clockNow;
                final updated = _clockAt(value, hour, value.minute);
                if (!_acceptsDateTime(updated)) return;
                setSheetState(() => _currentValue = updated);
              }

              void handleMinuteSelected(int minute) {
                if (!widget.enabled ||
                    !widget.showTimeSelectors ||
                    !widget.timeSelectionEnabled) {
                  return;
                }
                final value = _currentValue ?? _clockNow;
                final updated = _clockAt(value, value.hour, minute);
                if (!_acceptsDateTime(updated)) return;
                setSheetState(() => _currentValue = updated);
              }

              void handleCancel() {
                final DateTime? target = _initialValue;
                setSheetState(() {
                  _currentValue = target;
                  _visibleMonth = _monthStart(target ?? DateTime.now());
                  _ensureVisibleMonthInRange();
                });
                committed = true;
                closeSheet();
              }

              void handleClear() {
                setSheetState(() => _currentValue = null);
                committed = true;
                widget.onChanged(null);
                closeSheet();
              }

              void handleDone() {
                final DateTime target = _currentValue ?? _pickerDisplayValue();
                if (!_acceptsDateTime(target)) return;
                setSheetState(() {
                  _currentValue = target;
                  _visibleMonth = _monthStart(target);
                  _ensureVisibleMonthInRange();
                });
                committed = true;
                if (!_sameMoment(widget.value, target)) {
                  widget.onChanged(target);
                }
                closeSheet();
              }

              final previousMonth = DateTime(
                _visibleMonth.year,
                _visibleMonth.month - 1,
                1,
              );
              final nextMonth = DateTime(
                _visibleMonth.year,
                _visibleMonth.month + 1,
                1,
              );
              final VoidCallback? handlePrevious =
                  _canNavigateToMonth(previousMonth)
                  ? () => updateVisibleMonth(previousMonth)
                  : null;
              final VoidCallback? handleNext = _canNavigateToMonth(nextMonth)
                  ? () => updateVisibleMonth(nextMonth)
                  : null;

              final sheetHeader = CalendarDatePickerHeader(
                label: _monthLabel(_visibleMonth),
                onPrevious: handlePrevious,
                onNext: handleNext,
                onClose: handleCancel,
              );
              final calendarGrid = CalendarDatePickerGrid(
                visibleMonth: _visibleMonth,
                selectedDate: _currentValue,
                initialDate: displayValue,
                minDate: _minDate,
                maxDate: _maxDate,
                isDateWithinBounds: _isDateWithinBounds,
                onDaySelected: handleDaySelected,
                onVisibleMonthChanged: updateVisibleMonth,
              );
              final DateTime selectedTime = _currentValue ?? DateTime.now();
              final timeSelectors = _DeadlineTimeSelectors(
                showTimeSelectors: widget.showTimeSelectors,
                enabled: widget.enabled && widget.timeSelectionEnabled,
                selectedHour: selectedTime.hour,
                selectedMinute: selectedTime.minute,
                hourValues: _hourValues,
                minuteValues: _minuteChoices(selectedTime.minute),
                onHourSelected: handleHourSelected,
                onMinuteSelected: handleMinuteSelected,
                framed: false,
              );
              final actions = _DeadlinePickerActions(
                showTimeSelectors: widget.showTimeSelectors,
                hasValue: _currentValue != null,
                onClear: widget.allowClear ? handleClear : null,
                onCancel: handleCancel,
                onDone: handleDone,
              );

              return AxiSheetScaffold.sections(
                header: sheetHeader,
                footer: actions,
                sections: [
                  AxiSheetSection.edge(child: calendarGrid),
                  if (widget.showTimeSelectors)
                    AxiSheetSection(child: timeSelectors),
                ],
              );
            },
          );
        },
      );
    } finally {
      if (!mounted) {
        _isBottomSheetOpen = false;
        _initialValue = null;
      } else {
        setState(() {
          if (!committed) {
            _currentValue = widget.value;
            _visibleMonth = _monthStart(widget.value ?? DateTime.now());
            _ensureVisibleMonthInRange();
          }
          _isBottomSheetOpen = false;
          _initialValue = null;
        });
      }
    }
  }

  void _hideOverlay() {
    if (!_isOpen) return;
    final opener = _overlayOpener;
    _overlayOpener = null;
    if (_overlayFocusScope.hasFocus &&
        opener?.context?.mounted == true &&
        opener!.canRequestFocus) {
      opener.requestFocus();
    }
    _portalController.hide();
    setState(() {
      _isOpen = false;
      _initialValue = null;
    });
    syncAxiSurfaceRegistration();
  }

  _OverlayGeometry _computeGeometry({
    required BuildContext context,
    required Rect anchorRect,
    required Size overlaySize,
  }) {
    final spacing = context.spacing;
    final double margin = spacing.m;
    final dropdownWidth = widget.overlayWidth;
    final double gap = widget.showTimeSelectors ? spacing.s : spacing.xs;
    final desiredHeight = widget.showTimeSelectors
        ? _timePickerDesiredHeight
        : _datePickerExpandedHeight;

    final availableBelow = overlaySize.height - anchorRect.bottom - margin;
    final availableAbove = anchorRect.top - margin;

    final normalizedBelow = math.max(0.0, availableBelow);
    final normalizedAbove = math.max(0.0, availableAbove);

    bool placeBelow;
    if (normalizedBelow <= 0 && normalizedAbove <= 0) {
      placeBelow = true;
    } else if (normalizedBelow <= 0) {
      placeBelow = false;
    } else if (normalizedAbove <= 0) {
      placeBelow = true;
    } else {
      placeBelow = normalizedBelow >= normalizedAbove;
    }
    final availableSpace = placeBelow ? normalizedBelow : normalizedAbove;
    final maxHeight = availableSpace > 0
        ? math.min(desiredHeight, availableSpace)
        : desiredHeight;
    final double maxLeft = math.max(
      margin,
      overlaySize.width - dropdownWidth - margin,
    );
    final double left = anchorRect.left.clamp(margin, maxLeft);

    return _OverlayGeometry(
      left: left,
      top: placeBelow ? anchorRect.bottom + gap : null,
      bottom: placeBelow ? null : overlaySize.height - anchorRect.top + gap,
      maxHeight: maxHeight,
    );
  }

  bool _isDateWithinBounds(DateTime date) {
    final candidate = DateTime(date.year, date.month, date.day);
    if (_minDate != null && candidate.isBefore(_minDate!)) {
      return false;
    }
    if (_maxDate != null && candidate.isAfter(_maxDate!)) {
      return false;
    }
    return true;
  }

  void _onDaySelected(DateTime date) {
    if (!_isDateWithinBounds(date)) return;
    final baseTime = _currentValue ?? _clockNow;
    final newValue = widget.showTimeSelectors
        ? _clockAt(date, baseTime.hour, baseTime.minute)
        : DateTime(date.year, date.month, date.day);
    if (!_acceptsDateTime(newValue)) return;
    setState(() {
      _currentValue = newValue;
      _visibleMonth = _monthStart(date);
    });
    widget.onChanged(newValue);
    _markOverlayNeedsBuild();
  }

  void _onHourSelected(int hour) {
    if (!widget.enabled ||
        !widget.showTimeSelectors ||
        !widget.timeSelectionEnabled) {
      return;
    }
    final value = _currentValue ?? _clockNow;
    final updated = _clockAt(value, hour, value.minute);
    if (!_acceptsDateTime(updated)) return;
    setState(() => _currentValue = updated);
    widget.onChanged(updated);
    _markOverlayNeedsBuild();
  }

  void _onMinuteSelected(int minute) {
    if (!widget.enabled ||
        !widget.showTimeSelectors ||
        !widget.timeSelectionEnabled) {
      return;
    }
    final value = _currentValue ?? _clockNow;
    final updated = _clockAt(value, value.hour, minute);
    if (!_acceptsDateTime(updated)) return;
    setState(() => _currentValue = updated);
    widget.onChanged(updated);
    _markOverlayNeedsBuild();
  }

  void _clearDeadline() {
    if (!widget.allowClear) return;
    setState(() => _currentValue = null);
    widget.onChanged(null);
    _markOverlayNeedsBuild();
    _hideOverlay();
  }

  void _handleCancel() {
    final DateTime? target = _initialValue;
    setState(() => _currentValue = target);
    if (!_sameMoment(widget.value, target)) {
      widget.onChanged(target);
    }
    _markOverlayNeedsBuild();
    _hideOverlay();
  }

  bool _sameMoment(DateTime? a, DateTime? b) {
    if (a == null || b == null) {
      return a == b;
    }
    return a.isAtSameMomentAs(b);
  }

  Color _borderColor(DateTime? value) {
    if (!widget.showStatusColors || value == null) {
      return calendarBorderColor;
    }
    final now = DateTime.now();
    if (value.isBefore(now)) {
      return calendarDangerColor;
    }
    if (value.isBefore(now.add(const Duration(days: 1)))) {
      return calendarWarningColor;
    }
    return calendarPrimaryColor;
  }

  Color _backgroundColor(DateTime? value) {
    const double statusTintMix = 0.05;
    final base = calendarContainerColor;
    if (!widget.showStatusColors || value == null) {
      return base;
    }
    final border = _borderColor(value);
    return Color.lerp(base, border, statusTintMix) ?? base;
  }

  Color _iconColor(DateTime? value) {
    if (!widget.showStatusColors) {
      return calendarSubtitleColor;
    }
    if (value == null) {
      return calendarTimeLabelColor;
    }
    if (value.isBefore(DateTime.now())) {
      return calendarDangerColor;
    }
    if (value.isBefore(DateTime.now().add(const Duration(days: 1)))) {
      return calendarWarningColor;
    }
    return calendarPrimaryColor;
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled;
    final String placeholder = widget.placeholder.isEmpty
        ? (context.designMode.isRefined
              ? context.l10n.calendarSetDeadline
              : context.l10n.calendarDeadlinePlaceholder)
        : widget.placeholder;
    final borderColor = _borderColor(widget.value);
    final backgroundColor = _backgroundColor(widget.value);
    final iconColor = _iconColor(widget.value);
    final DateTime? value = widget.value;
    final String? displayDate = value != null
        ? (widget.showTimeSelectors && widget.timeSelectionEnabled
              ? TimeFormatter.formatFriendlyDateTime(context.l10n, value)
              : TimeFormatter.formatFriendlyDate(value))
        : null;
    final String? statusLabel = value != null ? _deadlineLabel(value) : null;
    final bool showStatusLabel =
        value != null &&
        widget.showStatusColors &&
        (widget.showTimeSelectors || statusLabel != displayDate);

    final BorderSide baseBorder = context.borderSide;
    final RoundedSuperellipseBorder decoratedShape = RoundedSuperellipseBorder(
      borderRadius: context.radius,
      side: BorderSide(
        color: _focused ? context.colorScheme.ring : borderColor,
        width: baseBorder.width,
      ),
    );
    final double iconSize = context.sizing.iconButtonIconSize;
    final spacing = context.spacing;
    final trigger = AxiButtonInteraction(
      focusNode: widget.focusNode,
      enabled: enabled,
      busy: false,
      semanticLabel: displayDate == null
          ? placeholder
          : '$placeholder, $displayDate',
      onPressed: () => _toggleOverlay(context),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) Scrollable.ensureVisible(context);
      },
      child: AxiTapBounce(
        enabled: enabled,
        child: Material(
          type: MaterialType.transparency,
          shape: decoratedShape,
          clipBehavior: Clip.antiAlias,
          child: ShadGestureDetector(
            cursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.forbidden,
            excludeFromSemantics: true,
            onTap: enabled
                ? () => _toggleOverlay(context)
                : () => context.showDisabledActionFeedback(),
            child: AnimatedContainer(
              duration: calendarSlotHoverAnimationDuration,
              padding: EdgeInsets.symmetric(
                horizontal: spacing.m,
                vertical: spacing.s,
              ),
              decoration: ShapeDecoration(
                color: backgroundColor,
                shape: decoratedShape,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: iconSize,
                    color: iconColor,
                  ),
                  SizedBox(width: spacing.m),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _DeadlineFieldContent(
                        placeholder: placeholder,
                        valueText: displayDate,
                        statusLabel: statusLabel,
                        showStatusLabel: showStatusLabel,
                        iconColor: iconColor,
                      ),
                    ),
                  ),
                  SizedBox(width: spacing.s),
                  Icon(
                    _isOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: iconSize,
                    color: calendarTimeLabelColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final Widget child = OverlayPortal.overlayChildLayoutBuilder(
      controller: _portalController,
      overlayChildBuilder: (overlayContext, info) {
        if (!_isOpen) return const SizedBox.shrink();
        final Rect anchorRect = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final geometry = _computeGeometry(
          context: overlayContext,
          anchorRect: anchorRect,
          overlaySize: info.overlaySize,
        );
        final previousMonth = DateTime(
          _visibleMonth.year,
          _visibleMonth.month - 1,
          1,
        );
        final nextMonth = DateTime(
          _visibleMonth.year,
          _visibleMonth.month + 1,
          1,
        );
        final VoidCallback? handlePrevious = _canNavigateToMonth(previousMonth)
            ? () => _updateVisibleMonth(previousMonth)
            : null;
        final VoidCallback? handleNext = _canNavigateToMonth(nextMonth)
            ? () => _updateVisibleMonth(nextMonth)
            : null;
        final header = CalendarDatePickerHeader(
          label: _monthLabel(_visibleMonth),
          onPrevious: handlePrevious,
          onNext: handleNext,
          onClose: _handleCancel,
        );
        final calendarGrid = CalendarDatePickerGrid(
          visibleMonth: _visibleMonth,
          selectedDate: _currentValue,
          initialDate: _pickerDisplayValue(),
          minDate: _minDate,
          maxDate: _maxDate,
          isDateWithinBounds: _isDateWithinBounds,
          onDaySelected: _onDaySelected,
          onVisibleMonthChanged: _updateVisibleMonth,
        );
        final DateTime selectedTime = _currentValue ?? DateTime.now();
        final timeSelectors = _DeadlineTimeSelectors(
          showTimeSelectors: widget.showTimeSelectors,
          enabled: widget.enabled && widget.timeSelectionEnabled,
          selectedHour: selectedTime.hour,
          selectedMinute: selectedTime.minute,
          hourValues: _hourValues,
          minuteValues: _minuteChoices(selectedTime.minute),
          onHourSelected: _onHourSelected,
          onMinuteSelected: _onMinuteSelected,
        );
        final actions = _DeadlinePickerActions(
          showTimeSelectors: widget.showTimeSelectors,
          hasValue: _currentValue != null,
          onCancel: _handleCancel,
          onClear: widget.allowClear && _currentValue != null
              ? _clearDeadline
              : null,
          onDone: _hideOverlay,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _hideOverlay,
              ),
            ),
            Positioned(
              left: geometry.left,
              top: geometry.top,
              bottom: geometry.bottom,
              width: widget.overlayWidth,
              child: AxiSurfaceScope(
                controller: _overlaySurfaces,
                child: Actions(
                  actions: <Type, Action<Intent>>{
                    DismissIntent: CallbackAction<DismissIntent>(
                      onInvoke: (_) {
                        _dismissOverlaySurface();
                        return null;
                      },
                    ),
                  },
                  child: FocusScope(
                    node: _overlayFocusScope,
                    onKeyEvent: (_, event) {
                      if (event is! KeyDownEvent ||
                          event.logicalKey != LogicalKeyboardKey.escape) {
                        return KeyEventResult.ignored;
                      }
                      _dismissOverlaySurface();
                      return KeyEventResult.handled;
                    },
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      label: placeholder,
                      explicitChildNodes: true,
                      child: InBoundsFadeScale(
                        child: _DeadlineAnchoredDropdown(
                          overlayWidth: widget.overlayWidth,
                          maxHeight: geometry.maxHeight,
                          tapRegionGroupId: _tapRegionGroupId,
                          dropdownKey: _dropdownKey,
                          showTimeSelectors: widget.showTimeSelectors,
                          monthHeader: header,
                          calendarGrid: calendarGrid,
                          timeSelectors: timeSelectors,
                          actions: actions,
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
    if (AxiSurfaceScope.maybeControllerOf(context) != null) {
      return child;
    }
    final canPop = !_isOpen;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || canPop) {
          return;
        }
        _hideOverlay();
      },
      child: child,
    );
  }

  String _deadlineLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final deadlineDate = DateTime(date.year, date.month, date.day);

    if (deadlineDate == today) {
      return context.l10n.calendarDeadlineDueToday;
    }
    if (deadlineDate == today.add(const Duration(days: 1))) {
      return context.l10n.calendarDeadlineDueTomorrow;
    }
    return TimeFormatter.formatFriendlyDate(deadlineDate);
  }

  String _monthLabel(DateTime date) {
    return DateFormat.yMMMM().format(date);
  }

  List<int> _minuteChoices(int selectedMinute) =>
      _minuteValues.contains(selectedMinute)
      ? _minuteValues
      : ([..._minuteValues, selectedMinute]..sort());
}

List<String> _weekdayLabels(BuildContext context) {
  final localizations = MaterialLocalizations.of(context);
  final List<String> weekdays = localizations.narrowWeekdays;
  const int startIndex = DateTime.monday;
  return List<String>.generate(
    weekdays.length,
    (index) => weekdays[(index + startIndex) % weekdays.length],
    growable: false,
  );
}

class _OverlayGeometry {
  const _OverlayGeometry({
    required this.left,
    required this.top,
    required this.bottom,
    required this.maxHeight,
  });

  final double left;
  final double? top;
  final double? bottom;
  final double maxHeight;
}

class _DeadlineAnchoredDropdown extends StatelessWidget {
  const _DeadlineAnchoredDropdown({
    required this.overlayWidth,
    required this.maxHeight,
    required this.tapRegionGroupId,
    required this.dropdownKey,
    required this.showTimeSelectors,
    required this.monthHeader,
    required this.calendarGrid,
    required this.timeSelectors,
    required this.actions,
  });

  final double overlayWidth;
  final double maxHeight;
  final Object? tapRegionGroupId;
  final GlobalKey dropdownKey;
  final bool showTimeSelectors;
  final Widget monthHeader;
  final Widget calendarGrid;
  final Widget timeSelectors;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    Widget anchored = Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: overlayWidth,
        child: _DeadlineDropdownSurface(
          maxHeight: maxHeight,
          dropdownKey: dropdownKey,
          minWidth: _deadlinePickerDropdownMinWidth,
          showTimeSelectors: showTimeSelectors,
          monthHeader: monthHeader,
          calendarGrid: calendarGrid,
          timeSelectors: timeSelectors,
          actions: actions,
        ),
      ),
    );

    final groupId = tapRegionGroupId;
    if (groupId != null) {
      anchored = TapRegion(groupId: groupId, child: anchored);
    }

    return anchored;
  }
}

class _DeadlineDropdownSurface extends StatelessWidget {
  const _DeadlineDropdownSurface({
    required this.maxHeight,
    required this.dropdownKey,
    required this.minWidth,
    required this.showTimeSelectors,
    required this.monthHeader,
    required this.calendarGrid,
    required this.timeSelectors,
    required this.actions,
  });

  final double maxHeight;
  final GlobalKey dropdownKey;
  final double minWidth;
  final bool showTimeSelectors;
  final Widget monthHeader;
  final Widget calendarGrid;
  final Widget timeSelectors;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: dropdownKey,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxHeight,
          minWidth: math.max(
            minWidth,
            (context.sizing.buttonHeightRegular * 7) + context.spacing.xl,
          ),
        ),
        child: Material(
          borderRadius: BorderRadius.circular(context.radii.container),
          color: calendarContainerColor,
          elevation: calendarZoomControlsElevation,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.radii.container),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final desiredHeight = showTimeSelectors
                    ? _CalendarDateTimeFieldState._timePickerDesiredHeight
                    : _CalendarDateTimeFieldState._datePickerExpandedHeight;
                final needsScroll = constraints.maxHeight < desiredHeight;

                if (showTimeSelectors) {
                  if (!needsScroll) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        monthHeader,
                        calendarGrid,
                        timeSelectors,
                        actions,
                      ],
                    );
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      monthHeader,
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.zero,
                          physics: const ClampingScrollPhysics(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [calendarGrid, timeSelectors],
                          ),
                        ),
                      ),
                      actions,
                    ],
                  );
                }

                if (!needsScroll) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [monthHeader, calendarGrid, actions],
                  );
                }

                return Column(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    monthHeader,
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.zero,
                        physics: const ClampingScrollPhysics(),
                        child: calendarGrid,
                      ),
                    ),
                    actions,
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

class _DeadlineFieldContent extends StatelessWidget {
  const _DeadlineFieldContent({
    required this.placeholder,
    required this.valueText,
    required this.statusLabel,
    required this.showStatusLabel,
    required this.iconColor,
  });

  final String placeholder;
  final String? valueText;
  final String? statusLabel;
  final bool showStatusLabel;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final String? value = valueText;
    if (value != null) {
      if (!showStatusLabel) {
        return Text(
          value,
          style: context.textTheme.small.copyWith(color: calendarTitleColor),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            statusLabel ?? value,
            style: context.textTheme.label.strong.copyWith(
              color: iconColor,
              letterSpacing: 0.2,
            ),
          ),
          SizedBox(height: context.spacing.xxs),
          Text(
            value,
            style: context.textTheme.small.copyWith(color: calendarTitleColor),
          ),
        ],
      );
    }

    return Text(
      placeholder,
      style: context.textTheme.small.copyWith(color: calendarTimeLabelColor),
    );
  }
}

class CalendarDatePickerHeader extends StatelessWidget {
  const CalendarDatePickerHeader({
    super.key,
    required this.label,
    required this.onClose,
    this.onPrevious,
    this.onNext,
  });

  final String label;
  final VoidCallback onClose;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return AxiModalHeader(
      title: Text(label),
      onClose: onClose,
      includeBottomDivider: false,
      actions: [
        _DeadlineNavigationButton(
          semanticLabel: context.l10n.calendarPreviousUnit(
            context.l10n.calendarViewMonth,
          ),
          icon: Icons.chevron_left,
          onPressed: onPrevious,
        ),
        _DeadlineNavigationButton(
          semanticLabel: context.l10n.calendarNextUnit(
            context.l10n.calendarViewMonth,
          ),
          icon: Icons.chevron_right,
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _DeadlineNavigationButton extends StatelessWidget {
  const _DeadlineNavigationButton({
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final double buttonSize = context.sizing.buttonHeightRegular;

    return AxiIconButton.raw(
      variant: context.designMode.isRefined
          ? AxiIconButtonVariant.ghost
          : AxiIconButtonVariant.outline,
      semanticLabel: semanticLabel,
      tooltip: semanticLabel,
      iconData: icon,
      onPressed: onPressed,
      iconSize: context.sizing.iconButtonIconSize,
      buttonSize: buttonSize,
      tapTargetSize: context.sizing.iconButtonTapTarget,
      color: context.colorScheme.mutedForeground,
    );
  }
}

class CalendarDatePickerGrid extends StatefulWidget {
  const CalendarDatePickerGrid({
    super.key,
    required this.visibleMonth,
    required this.selectedDate,
    required this.initialDate,
    required this.minDate,
    required this.maxDate,
    required this.isDateWithinBounds,
    required this.onDaySelected,
    required this.onVisibleMonthChanged,
    this.highlightedWeekStart,
  });

  final DateTime? highlightedWeekStart;
  final DateTime visibleMonth;
  final DateTime? selectedDate;
  final DateTime initialDate;
  final DateTime? minDate;
  final DateTime? maxDate;
  final bool Function(DateTime date) isDateWithinBounds;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<DateTime> onVisibleMonthChanged;

  @override
  State<CalendarDatePickerGrid> createState() => _CalendarDatePickerGridState();
}

class _CalendarDatePickerGridState extends State<CalendarDatePickerGrid> {
  final Map<DateTime, FocusNode> _dateNodes = <DateTime, FocusNode>{};
  late DateTime _activeDate;

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  DateTime _clampDate(DateTime value) {
    final date = _dateOnly(value);
    final minDate = widget.minDate;
    if (minDate != null && date.isBefore(_dateOnly(minDate))) {
      return _dateOnly(minDate);
    }
    final maxDate = widget.maxDate;
    if (maxDate != null && date.isAfter(_dateOnly(maxDate))) {
      return _dateOnly(maxDate);
    }
    return date;
  }

  FocusNode _nodeFor(DateTime date) => _dateNodes.putIfAbsent(
    date,
    () => FocusNode(debugLabel: 'Calendar picker date $date'),
  );

  @override
  void initState() {
    super.initState();
    _activeDate = _clampDate(widget.initialDate);
    _nodeFor(_activeDate).requestFocus();
  }

  @override
  void didUpdateWidget(covariant CalendarDatePickerGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visibleMonth != oldWidget.visibleMonth &&
        (_activeDate.year != widget.visibleMonth.year ||
            _activeDate.month != widget.visibleMonth.month)) {
      final lastDay = DateTime(
        widget.visibleMonth.year,
        widget.visibleMonth.month + 1,
        0,
      ).day;
      _activeDate = _clampDate(
        DateTime(
          widget.visibleMonth.year,
          widget.visibleMonth.month,
          math.min(_activeDate.day, lastDay),
        ),
      );
    }
    final departedDates = _dateNodes.keys
        .where(
          (date) =>
              date.year != widget.visibleMonth.year ||
              date.month != widget.visibleMonth.month,
        )
        .toList(growable: false);
    for (final date in departedDates) {
      _dateNodes.remove(date)!.dispose();
    }
  }

  @override
  void dispose() {
    for (final node in _dateNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _focusDate(DateTime date) {
    final target = _clampDate(date);
    if (!widget.isDateWithinBounds(target)) return;
    setState(() => _activeDate = target);
    _nodeFor(target).requestFocus();
    if (target.year != widget.visibleMonth.year ||
        target.month != widget.visibleMonth.month) {
      widget.onVisibleMonthChanged(DateTime(target.year, target.month));
    }
  }

  KeyEventResult _handleDateKey(DateTime date, KeyEvent event) {
    if (!_nodeFor(date).hasPrimaryFocus ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final weekdayOffset = date.weekday - DateTime.monday;
    final horizontalStep = Directionality.of(context) == TextDirection.rtl
        ? -1
        : 1;
    DateTime? target;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        target = DateTime(date.year, date.month, date.day - horizontalStep);
      case LogicalKeyboardKey.arrowRight:
        target = DateTime(date.year, date.month, date.day + horizontalStep);
      case LogicalKeyboardKey.arrowUp:
        target = DateTime(date.year, date.month, date.day - 7);
      case LogicalKeyboardKey.arrowDown:
        target = DateTime(date.year, date.month, date.day + 7);
      case LogicalKeyboardKey.home:
        target = DateTime(date.year, date.month, date.day - weekdayOffset);
      case LogicalKeyboardKey.end:
        target = DateTime(date.year, date.month, date.day + 6 - weekdayOffset);
      case LogicalKeyboardKey.pageUp:
      case LogicalKeyboardKey.pageDown:
        final step = event.logicalKey == LogicalKeyboardKey.pageDown ? 1 : -1;
        final month = DateTime(
          date.year,
          date.month +
              step * (HardwareKeyboard.instance.isShiftPressed ? 12 : 1),
        );
        target = DateTime(
          month.year,
          month.month,
          math.min(date.day, DateTime(month.year, month.month + 1, 0).day),
        );
      default:
        return KeyEventResult.ignored;
    }
    _focusDate(target);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final year = widget.visibleMonth.year;
    final month = widget.visibleMonth.month;
    final firstOfMonth = DateTime(year, month, 1);
    final firstWeekday = firstOfMonth.weekday - DateTime.monday;
    final today = DateTime.now();
    final spacing = context.spacing;
    final EdgeInsets datePadding = context.designMode.isRefined
        ? EdgeInsets.zero
        : AxiButtonSize.sm.padding(spacing);

    final days = List<DateTime>.generate(
      DateTime.daysPerWeek * 6,
      (index) => DateTime(year, month, 1 - firstWeekday + index),
      growable: false,
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing.s),
      child: CalendarDateGridViewport(
        dateStyle: context.designMode.isRefined
            ? context.textTheme.body
            : context.textTheme.label,
        horizontalDatePadding: datePadding.horizontal,
        verticalDatePadding: datePadding.vertical,
        columnGap: spacing.xs,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double maxWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : (context.sizing.buttonHeightRegular * 7) + (spacing.xs * 6);
            final double computedCellSize = ((maxWidth - (spacing.xs * 6)) / 7)
                .clamp(0.0, double.infinity);
            final double cellSize = computedCellSize;
            final weekdayLabels = _weekdayLabels(context);
            final List<Widget> weekdayRow = <Widget>[];
            for (var i = 0; i < weekdayLabels.length; i++) {
              weekdayRow.add(
                SizedBox(
                  width: cellSize,
                  child: Center(
                    child: Text(
                      weekdayLabels[i],
                      style: context.designMode.isRefined
                          ? context.textTheme.metadata
                          : context.textTheme.labelSm.strong.copyWith(
                              color: calendarTimeLabelColor,
                            ),
                    ),
                  ),
                ),
              );
              if (i != weekdayLabels.length - 1) {
                weekdayRow.add(SizedBox(width: spacing.xs));
              }
            }
            return Center(
              child: SizedBox(
                width:
                    (cellSize * DateTime.daysPerWeek) +
                    (spacing.xs * (DateTime.daysPerWeek - 1)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: weekdayRow),
                    SizedBox(height: spacing.xs),
                    Divider(
                      height: context.borderSide.width,
                      thickness: context.borderSide.width,
                      color: context.borderSide.color,
                    ),
                    SizedBox(height: spacing.s),
                    GridView.builder(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: DateTime.daysPerWeek,
                        mainAxisSpacing: spacing.xs,
                        crossAxisSpacing: spacing.xs,
                      ),
                      itemCount: days.length,
                      itemBuilder: (context, index) {
                        final date = days[index];
                        final selectedDate = widget.selectedDate;
                        final isSelected =
                            selectedDate != null &&
                            _isSameDay(date, selectedDate);
                        final isDisabled = !widget.isDateWithinBounds(date);
                        final weekStart = widget.highlightedWeekStart;
                        return Focus(
                          key: ValueKey(date),
                          canRequestFocus: false,
                          skipTraversal: true,
                          onKeyEvent: (_, event) => _handleDateKey(date, event),
                          onFocusChange: (focused) {
                            if (!focused) return;
                            final dateContext = _nodeFor(date).context;
                            if (dateContext != null) {
                              unawaited(Scrollable.ensureVisible(dateContext));
                            }
                          },
                          child: ExcludeFocusTraversal(
                            excluding: date != _activeDate,
                            child: AxiButton(
                              focusNode: _nodeFor(date),
                              semanticLabel: MaterialLocalizations.of(
                                context,
                              ).formatFullDate(date),
                              variant: isSelected
                                  ? AxiButtonVariant.primary
                                  : _isSameDay(date, today)
                                  ? AxiButtonVariant.outline
                                  : weekStart != null &&
                                        !date.isBefore(weekStart) &&
                                        date.isBefore(
                                          DateUtils.addDaysToDate(weekStart, 7),
                                        )
                                  ? AxiButtonVariant.secondary
                                  : context.designMode.isRefined
                                  ? AxiButtonVariant.ghost
                                  : AxiButtonVariant.outline,
                              size: AxiButtonSize.regular,
                              padding: datePadding,
                              widthBehavior: AxiButtonWidth.expand,
                              selected: isSelected,
                              onPressed: isDisabled
                                  ? null
                                  : () {
                                      setState(() => _activeDate = date);
                                      widget.onDaySelected(date);
                                    },
                              child: Text(
                                '${date.day}',
                                style: context.designMode.isRefined
                                    ? context.textTheme.body.copyWith(
                                        color: isSelected
                                            ? context
                                                  .colorScheme
                                                  .primaryForeground
                                            : isDisabled || date.month != month
                                            ? context
                                                  .colorScheme
                                                  .mutedForeground
                                            : context.colorScheme.foreground,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class _DeadlineTimeSelectors extends StatelessWidget {
  const _DeadlineTimeSelectors({
    required this.showTimeSelectors,
    required this.enabled,
    required this.selectedHour,
    required this.selectedMinute,
    required this.hourValues,
    required this.minuteValues,
    required this.onHourSelected,
    required this.onMinuteSelected,
    this.framed = true,
  });

  final bool showTimeSelectors;
  final bool enabled;
  final int selectedHour;
  final int selectedMinute;
  final List<int> hourValues;
  final List<int> minuteValues;
  final ValueChanged<int> onHourSelected;
  final ValueChanged<int> onMinuteSelected;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    if (!showTimeSelectors) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: framed
          ? EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            )
          : EdgeInsets.zero,
      decoration: framed
          ? BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: calendarBorderColor,
                  width: context.borderSide.width,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!context.designMode.isRefined)
            Text(
              context.l10n.commonTimeLabel,
              style: context.textTheme.labelSm.strong.copyWith(
                color: calendarSubtitleColor,
                letterSpacing: 0.3,
              ),
            ),
          if (!context.designMode.isRefined)
            SizedBox(height: context.spacing.s),
          Row(
            children: [
              Expanded(
                child: _DeadlineTimeDropdown(
                  label: context.l10n.calendarHour,
                  enabled: enabled,
                  values: hourValues,
                  selectedValue: selectedHour,
                  onSelected: onHourSelected,
                  formatter: (value) => value.toString().padLeft(2, '0'),
                ),
              ),
              SizedBox(width: context.spacing.s),
              Expanded(
                child: _DeadlineTimeDropdown(
                  label: context.l10n.calendarMinute,
                  enabled: enabled,
                  values: minuteValues,
                  selectedValue: selectedMinute,
                  onSelected: onMinuteSelected,
                  formatter: (value) => value.toString().padLeft(2, '0'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeadlineTimeDropdown extends StatelessWidget {
  const _DeadlineTimeDropdown({
    required this.label,
    required this.enabled,
    required this.values,
    required this.selectedValue,
    required this.onSelected,
    required this.formatter,
  });

  final String label;
  final bool enabled;
  final List<int> values;
  final int selectedValue;
  final ValueChanged<int> onSelected;
  final String Function(int value) formatter;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final TextStyle labelStyle = context.designMode.isRefined
        ? context.textTheme.fieldLabelSecondary
        : context.textTheme.labelSm.strong.copyWith(
            color: calendarSubtitleColor,
            letterSpacing: 0.3,
          );
    final ShadDecoration dropdownDecoration = ShadDecoration(
      color: calendarContainerColor,
      border: ShadBorder.all(
        color: calendarBorderColor,
        radius: BorderRadius.circular(calendarBorderRadius),
        width: context.borderSide.width,
      ),
    );
    final EdgeInsets dropdownPadding = EdgeInsets.symmetric(
      horizontal: spacing.m,
      vertical: spacing.s,
    );
    final Icon dropdownIcon = Icon(
      Icons.keyboard_arrow_down_rounded,
      size: context.sizing.menuItemIconSize,
      color: calendarSubtitleColor,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: labelStyle),
        SizedBox(height: spacing.s),
        LayoutBuilder(
          builder: (context, constraints) => AxiDropdown<int>(
            value: selectedValue,
            enabled: enabled,
            semanticLabel: label,
            buttonSize: context.designMode.isRefined
                ? AxiButtonSize.regular
                : AxiButtonSize.sm,
            minWidth: context.designMode.isRefined
                ? constraints.maxWidth
                : null,
            widthBehavior: context.designMode.isRefined
                ? AxiButtonWidth.expand
                : AxiButtonWidth.fit,
            onChanged: (selected) {
              onSelected(selected);
            },
            options: values
                .map(
                  (value) => AxiDropdownOption<int>(
                    value: value,
                    label: formatter(value),
                    child: Text(formatter(value)),
                  ),
                )
                .toList(growable: false),
            selectedBuilder: (context, value) => Text(formatter(value)),
            decoration: context.designMode.isRefined
                ? null
                : dropdownDecoration,
            padding: context.designMode.isRefined ? null : dropdownPadding,
            trailing: dropdownIcon,
          ),
        ),
      ],
    );
  }
}

class _DeadlinePickerActions extends StatelessWidget {
  const _DeadlinePickerActions({
    required this.showTimeSelectors,
    required this.hasValue,
    required this.onCancel,
    this.onClear,
    required this.onDone,
  });

  final bool showTimeSelectors;
  final bool hasValue;
  final VoidCallback onCancel;
  final VoidCallback? onClear;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final double verticalPadding = showTimeSelectors ? spacing.m : spacing.s;
    final double horizontalPadding = spacing.s;
    final Widget content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: calendarBorderColor,
            width: context.borderSide.width,
          ),
        ),
      ),
      child: OverflowBar(
        alignment: hasValue && onClear != null
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: spacing.s,
        overflowSpacing: spacing.s,
        children: [
          if (hasValue && onClear != null)
            AxiButton(
              variant: context.designMode.isRefined
                  ? AxiButtonVariant.ghost
                  : AxiButtonVariant.outline,
              onPressed: onClear,
              child: Text(context.l10n.commonClear),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: spacing.s,
            runSpacing: spacing.s,
            children: [
              AxiModalDismissRegion(
                child: AxiButton(
                  variant: context.designMode.isRefined
                      ? AxiButtonVariant.ghost
                      : AxiButtonVariant.outline,
                  onPressed: onCancel,
                  child: Text(context.l10n.commonCancel),
                ),
              ),
              AxiButton.primary(
                onPressed: onDone,
                child: Text(context.l10n.commonDone),
              ),
            ],
          ),
        ],
      ),
    );
    return content;
  }
}
