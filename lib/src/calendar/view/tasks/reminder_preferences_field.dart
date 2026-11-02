// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_alarms_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class CalendarItemReminderField<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const CalendarItemReminderField({
    super.key,
    required this.kind,
    required this.itemId,
    required this.start,
    required this.deadline,
  });

  final ReminderKind kind;
  final String itemId;
  final DateTime? start;
  final DateTime? deadline;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        B,
        CalendarState,
        ({
          ReminderPreferences preferences,
          List<CalendarAlarm> alarms,
          bool saving,
          ({ReminderPreferences preferences, List<CalendarAlarm>? alarms})?
          failed,
        })?
      >(
        key: ValueKey((kind, itemId)),
        selector: (state) => state.reminderPresentationFor(kind, itemId),
        builder: (context, presentation) {
          if (presentation == null) return const SizedBox.shrink();
          final preferences =
              presentation.failed?.preferences ?? presentation.preferences;
          final alarms = presentation.failed?.alarms ?? presentation.alarms;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ReminderPreferencesField(
                value: preferences,
                enabled: !presentation.saving,
                referenceStart: start,
                startAvailable: start != null,
                deadlineAvailable: deadline != null,
                anchor: start == null && deadline != null
                    ? ReminderAnchor.deadline
                    : ReminderAnchor.start,
                showBothAnchors: start != null && deadline != null,
                advancedAlarms: alarms,
                previousAdvancedAlarms: presentation.alarms,
                showAdvancedAlarms: true,
                onPermissionRequested: () => context.read<B>().add(
                  const CalendarEvent.reminderPermissionsRequested(),
                ),
                onChanged: (value, alarms) => context.read<B>().add(
                  CalendarItemRemindersChanged(
                    kind: kind,
                    itemId: itemId,
                    preferences: value,
                    alarms: alarms,
                  ),
                ),
              ),
              if (presentation.failed != null) ...[
                SizedBox(height: context.spacing.s),
                Text(
                  context.l10n.meetingReminderSaveFailed,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.destructive,
                  ),
                ),
                AxiButton.ghost(
                  onPressed: presentation.saving
                      ? null
                      : () => context.read<B>().add(
                          CalendarItemRemindersChanged(
                            kind: kind,
                            itemId: itemId,
                            preferences: preferences,
                            alarms: alarms,
                          ),
                        ),
                  child: Text(context.l10n.commonRetry),
                ),
              ],
            ],
          );
        },
      );
}

class ReminderPreferencesField extends StatefulWidget {
  const ReminderPreferencesField({
    super.key,
    required this.value,
    required this.onChanged,
    this.onPermissionRequested,
    this.title,
    this.headerSize = TaskSectionLabelSize.medium,
    this.showHeader = true,
    this.anchor = ReminderAnchor.start,
    this.mixed = false,
    this.showBothAnchors = false,
    this.startOptions = calendarReminderStartOptions,
    this.deadlineOptions = calendarReminderDeadlineOptions,
    this.advancedAlarms,
    this.previousAdvancedAlarms,
    this.referenceStart,
    this.showAdvancedAlarms = false,
    this.enabled = true,
    this.startAvailable = true,
    this.deadlineAvailable = true,
    this.mixedAnchors = const {},
    this.onOffsetsChanged,
  });

  final ReminderPreferences value;
  final void Function(ReminderPreferences, List<CalendarAlarm>) onChanged;
  final VoidCallback? onPermissionRequested;
  final String? title;
  final TaskSectionLabelSize headerSize;
  final bool showHeader;
  final ReminderAnchor anchor;
  final bool mixed;
  final bool showBothAnchors;
  final List<Duration> startOptions;
  final List<Duration> deadlineOptions;
  final List<CalendarAlarm>? advancedAlarms;
  final List<CalendarAlarm>? previousAdvancedAlarms;
  final DateTime? referenceStart;
  final bool showAdvancedAlarms;
  final bool enabled;
  final bool startAvailable;
  final bool deadlineAvailable;
  final Set<ReminderAnchor> mixedAnchors;
  final void Function(ReminderAnchor, List<Duration>)? onOffsetsChanged;

  @override
  State<ReminderPreferencesField> createState() =>
      _ReminderPreferencesFieldState();
}

class _ReminderPreferencesFieldState extends State<ReminderPreferencesField> {
  late bool _advancedExpanded;
  List<CalendarAlarm>? _advancedDraft;

  @override
  void initState() {
    super.initState();
    _advancedExpanded = _shouldStartExpanded(widget);
  }

  @override
  void didUpdateWidget(covariant ReminderPreferencesField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_advancedExpanded &&
        !_shouldStartExpanded(oldWidget) &&
        _shouldStartExpanded(widget)) {
      setState(() => _advancedExpanded = true);
    }
  }

  bool _shouldStartExpanded(ReminderPreferencesField widget) {
    if (!widget.showAdvancedAlarms) {
      return false;
    }
    return widget.advancedAlarms?.isNotEmpty == true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bool enabled = widget.enabled;
    final ReminderPreferences resolvedValue = widget.value.normalized();
    void onChanged(ReminderPreferences preferences, ReminderAnchor anchor) {
      if (enabled) {
        if (widget.onOffsetsChanged case final onOffsetsChanged?) {
          onOffsetsChanged(
            anchor,
            anchor.isDeadline
                ? preferences.deadlineOffsets
                : preferences.startOffsets,
          );
        } else {
          widget.onChanged(preferences, widget.advancedAlarms ?? const []);
        }
      }
    }

    final bool usesDeadline = widget.anchor.isDeadline;
    final List<Duration> options = usesDeadline
        ? widget.deadlineOptions
        : widget.startOptions;
    final List<Duration> selected = usesDeadline
        ? resolvedValue.deadlineOffsets
        : resolvedValue.startOffsets;
    final String zeroLabel = usesDeadline
        ? l10n.calendarReminderAtDeadlineLabel
        : l10n.calendarReminderAtStartLabel;
    final List<CalendarAlarm>? advancedAlarms = widget.advancedAlarms;
    final bool allowAdvanced =
        widget.showAdvancedAlarms && advancedAlarms != null;
    final List<CalendarAlarm> resolvedAdvancedAlarms =
        advancedAlarms ?? const <CalendarAlarm>[];
    final bool hasAdvancedData =
        allowAdvanced && resolvedAdvancedAlarms.isNotEmpty;

    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeader) ...[
          TaskSectionHeader(
            title: widget.title ?? l10n.calendarRemindersSection,
            size: widget.headerSize,
          ),
          SizedBox(height: context.spacing.s),
        ],
        if (!widget.showBothAnchors &&
            !(widget.anchor.isDeadline
                ? resolvedValue.startOffsets.isNotEmpty
                : resolvedValue.deadlineOffsets.isNotEmpty))
          _ReminderSection(
            options: options,
            selected: selected,
            onPermissionRequested: widget.onPermissionRequested,
            onOptionToggled: (Duration offset) {
              onChanged(
                _toggled(resolvedValue, offset, anchor: widget.anchor),
                widget.anchor,
              );
            },
            mixed: widget.mixed || widget.mixedAnchors.contains(widget.anchor),
            inactiveLabel:
                (usesDeadline
                    ? widget.deadlineAvailable
                    : widget.startAvailable)
                ? null
                : usesDeadline
                ? l10n.calendarReminderInactiveDeadline
                : l10n.calendarReminderInactiveStart,
            zeroLabel: zeroLabel,
            chipPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
          )
        else ...[
          _ReminderSection(
            label: l10n.commonStart,
            options: widget.startOptions,
            selected: resolvedValue.startOffsets,
            onPermissionRequested: widget.onPermissionRequested,
            onOptionToggled: (Duration offset) {
              onChanged(
                _toggled(resolvedValue, offset, anchor: ReminderAnchor.start),
                ReminderAnchor.start,
              );
            },
            mixed:
                widget.mixed ||
                widget.mixedAnchors.contains(ReminderAnchor.start),
            inactiveLabel: widget.startAvailable
                ? null
                : l10n.calendarReminderInactiveStart,
            zeroLabel: l10n.calendarReminderAtStartLabel,
            chipPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
          ),
          SizedBox(height: context.spacing.m),
          _ReminderSection(
            label: l10n.calendarDeadlineLabel,
            options: widget.deadlineOptions,
            selected: resolvedValue.deadlineOffsets,
            onPermissionRequested: widget.onPermissionRequested,
            onOptionToggled: (Duration offset) {
              onChanged(
                _toggled(
                  resolvedValue,
                  offset,
                  anchor: ReminderAnchor.deadline,
                ),
                ReminderAnchor.deadline,
              );
            },
            mixed:
                widget.mixed ||
                widget.mixedAnchors.contains(ReminderAnchor.deadline),
            inactiveLabel: widget.deadlineAvailable
                ? null
                : l10n.calendarReminderInactiveDeadline,
            zeroLabel: l10n.calendarReminderAtDeadlineLabel,
            chipPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
          ),
        ],
        if (allowAdvanced) ...[
          SizedBox(height: context.spacing.m),
          TaskSectionExpander(
            maintainState: true,
            title: l10n.calendarReminderAdvancedAlarms,
            isExpanded: _advancedExpanded,
            onToggle: () => setState(() {
              _advancedExpanded = !_advancedExpanded;
            }),
            badge: hasAdvancedData
                ? const _ReminderAdvancedActiveBadge()
                : null,
            collapsedHint: hasAdvancedData
                ? Text(
                    l10n.calendarReminderAdvancedAlarmsApplied,
                    style: context.textTheme.muted,
                  )
                : null,
            enabled: enabled,
            child: _AdvancedReminderEditor(
              alarms: _advancedDraft ?? resolvedAdvancedAlarms,
              previousAlarms:
                  widget.previousAdvancedAlarms ?? resolvedAdvancedAlarms,
              hasDraft: _advancedDraft != null,
              onChanged: (alarms) => setState(() => _advancedDraft = alarms),
              onCancelled: () => setState(() => _advancedDraft = null),
              referenceStart: widget.referenceStart,
              onApplied: (value) {
                final normalized = widget.value.normalizedWithAlarms(value);
                setState(() => _advancedDraft = null);
                if (value.isNotEmpty) {
                  widget.onPermissionRequested?.call();
                }
                widget.onChanged(
                  normalized.reminders,
                  normalized.advancedAlarms,
                );
              },
            ),
          ),
        ],
      ],
    );
    return ExcludeFocus(
      excluding: !enabled,
      child: IgnorePointer(ignoring: !enabled, child: content),
    );
  }

  ReminderPreferences _toggled(
    ReminderPreferences prefs,
    Duration offset, {
    required ReminderAnchor anchor,
  }) {
    final List<Duration> nextStart = List<Duration>.from(prefs.startOffsets);
    final List<Duration> nextDeadline = List<Duration>.from(
      prefs.deadlineOffsets,
    );
    final List<Duration> targetOffsets = anchor.isDeadline
        ? nextDeadline
        : nextStart;

    if (targetOffsets.contains(offset)) {
      targetOffsets.remove(offset);
    } else {
      targetOffsets.add(offset);
    }

    return prefs
        .copyWith(
          enabled: true,
          startOffsets: nextStart,
          deadlineOffsets: nextDeadline,
        )
        .normalized(forceEnabled: true);
  }
}

class _AdvancedReminderEditor extends StatefulWidget {
  const _AdvancedReminderEditor({
    required this.alarms,
    required this.previousAlarms,
    required this.onApplied,
    required this.hasDraft,
    required this.onChanged,
    required this.onCancelled,
    this.referenceStart,
  });
  final List<CalendarAlarm> alarms;
  final List<CalendarAlarm> previousAlarms;
  final DateTime? referenceStart;
  final ValueChanged<List<CalendarAlarm>> onApplied;
  final bool hasDraft;
  final ValueChanged<List<CalendarAlarm>> onChanged;
  final VoidCallback onCancelled;

  @override
  State<_AdvancedReminderEditor> createState() =>
      _AdvancedReminderEditorState();
}

class _AdvancedReminderEditorState extends State<_AdvancedReminderEditor> {
  GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FormField<List<CalendarAlarm>>(
            validator: (_) =>
                CalendarAlarm.hasValidAlarms(
                  widget.alarms,
                  previous: widget.previousAlarms,
                )
                ? null
                : context.l10n.calendarErrorInputInvalid,
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CalendarAlarmsField(
                  alarms: widget.alarms,
                  previousAlarms: widget.previousAlarms,
                  referenceStart: widget.referenceStart,
                  showReminderNote: false,
                  showHeader: false,
                  onChanged: widget.onChanged,
                ),
                if (field.errorText case final error?)
                  Text(
                    error,
                    style: context.textTheme.muted.copyWith(
                      color: context.colorScheme.destructive,
                    ),
                  ),
              ],
            ),
          ),
          if (widget.hasDraft) ...[
            SizedBox(height: context.spacing.s),
            Wrap(
              spacing: context.spacing.s,
              runSpacing: context.spacing.s,
              children: [
                AxiButton.outline(
                  onPressed: () {
                    setState(() => _formKey = GlobalKey<FormState>());
                    widget.onCancelled();
                  },
                  child: Text(context.l10n.commonCancel),
                ),
                AxiButton.primary(
                  onPressed: () {
                    if (_formKey.currentState!.validate()) {
                      widget.onApplied(widget.alarms);
                    }
                  },
                  child: Text(context.l10n.calendarApplyChanges),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ReminderAdvancedActiveBadge extends StatelessWidget {
  const _ReminderAdvancedActiveBadge();

  @override
  Widget build(BuildContext context) {
    final ShadColorScheme colors = context.colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.xxs,
        vertical: context.spacing.xxs,
      ),
      decoration: BoxDecoration(
        color: colors.subtleBadgeBackground,
        borderRadius: BorderRadius.circular(context.radii.badge),
      ),
      child: Text(
        context.l10n.calendarReminderAdvancedAlarmsActive,
        style: context.textTheme.label.strong.copyWith(
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

class _ReminderSection extends StatelessWidget {
  const _ReminderSection({
    this.label,
    required this.options,
    required this.selected,
    this.onPermissionRequested,
    this.inactiveLabel,
    required this.onOptionToggled,
    required this.zeroLabel,
    this.mixed = false,
    this.chipPadding,
  });

  final String? label;
  final List<Duration> options;
  final List<Duration> selected;
  final VoidCallback? onPermissionRequested;
  final ValueChanged<Duration> onOptionToggled;
  final bool mixed;
  final String zeroLabel;
  final String? inactiveLabel;
  final EdgeInsets? chipPadding;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ShadColorScheme colors = context.colorScheme;
    final TextStyle labelStyle = context.textTheme.labelSm.strong;
    final spacing = context.spacing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.s,
          runSpacing: spacing.xs,
          children: [
            if (label != null) Text(label!.toUpperCase(), style: labelStyle),
            if (mixed)
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.s,
                  vertical: spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.subtleBadgeBackground,
                  borderRadius: BorderRadius.circular(context.radii.container),
                ),
                child: Text(
                  l10n.calendarReminderMixedLabel,
                  style: context.textTheme.label.strong.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: spacing.xs),
        if (inactiveLabel != null) ...[
          Text(inactiveLabel!, style: context.textTheme.muted),
          SizedBox(height: spacing.xs),
        ],
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          children: <Duration>{...options, ...selected}
              .map((Duration option) {
                final bool optionSelected = selected.contains(option);
                return _ReminderChip(
                  label: _labelFor(l10n, option),
                  selected: optionSelected,
                  onTap: () {
                    if (!optionSelected) {
                      onPermissionRequested?.call();
                    }
                    onOptionToggled(option);
                  },
                );
              })
              .toList(growable: false),
        ),
      ],
    );
  }

  String _labelFor(AppLocalizations l10n, Duration offset) {
    if (offset == Duration.zero) {
      return zeroLabel;
    }
    if (offset.inMicroseconds % Duration.microsecondsPerDay == 0) {
      return l10n.commonDurationDays(offset.inDays);
    }
    if (offset.inMicroseconds % Duration.microsecondsPerHour == 0) {
      return l10n.commonDurationHoursShort(offset.inHours);
    }
    if (offset.inMicroseconds % Duration.microsecondsPerMinute == 0) {
      return l10n.commonDurationMinutesShort(offset.inMinutes);
    }
    return offset.toString();
  }
}

class _ReminderChip extends StatelessWidget {
  const _ReminderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AxiButton(
      variant: selected ? AxiButtonVariant.primary : AxiButtonVariant.outline,
      selected: selected,
      onPressed: onTap,
      child: Text(label),
    );
  }
}
