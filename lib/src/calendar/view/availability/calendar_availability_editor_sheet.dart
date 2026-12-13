// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

const int _availabilityEditorDescriptionMinLines = 3;
const int _availabilityEditorDescriptionMaxLines = 4;

const Uuid _availabilityEditorIdGenerator = Uuid();

Future<CalendarAvailability?> showCalendarAvailabilityEditorSheet({
  required BuildContext context,
  required CalendarModel model,
  CalendarAvailability? availability,
}) {
  final BuildContext modalContext = context.calendarModalContext;
  return showAdaptiveBottomSheet<CalendarAvailability>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    builder: (sheetContext) => CalendarAvailabilityEditorSheet(
      model: model,
      availability: availability,
    ),
  );
}

class CalendarAvailabilityEditorSheet extends StatefulWidget {
  const CalendarAvailabilityEditorSheet({
    super.key,
    required this.model,
    this.availability,
  });

  final CalendarModel model;
  final CalendarAvailability? availability;

  @override
  State<CalendarAvailabilityEditorSheet> createState() =>
      _CalendarAvailabilityEditorSheetState();
}

class _CalendarAvailabilityEditorSheetState
    extends State<CalendarAvailabilityEditorSheet> {
  late CalendarAvailability? _baseAvailability;
  late String _availabilityId;
  late final List<_AvailabilityWindowDraft> _windowDrafts = [
    if (_baseAvailability case final availability?)
      for (final window in _availabilityWindowsFor(availability))
        _AvailabilityWindowDraft.fromWindow(window, _inputClock),
  ];
  late final DisplayTimeZone _zone = context.displayTimeZone;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _baseAvailability =
        widget.availability ??
        _resolvePrimaryAvailability(widget.model.availability);
    _availabilityId =
        _baseAvailability?.id ?? _availabilityEditorIdGenerator.v4();
  }

  DateTime _inputClock(CalendarDateTime date) {
    if (date.isAllDay || date.isFloating) return date.value;
    final instant = const CalendarIcsCodec().resolveSchedulingDateTime(
      date,
      widget.model.collection,
    );
    return instant == null ? date.value : _zone.inputClock(instant);
  }

  @override
  void dispose() {
    for (final draft in _windowDrafts) {
      draft.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final header = AxiSheetHeader(
      title: Text(l10n.calendarAvailabilityWindowsTitle),
      subtitle: Text(l10n.calendarAvailabilityWindowsSubtitle),
      onClose: () => Navigator.of(context).maybePop(),
    );
    final body = AxiSheetScaffold.scroll(
      header: header,
      children: [
        TaskSectionHeader(
          title: l10n.calendarAvailabilityWindowsLabel,
          trailing: _AvailabilityEditorAddButton(
            onPressed: _isSaving ? null : _handleAddWindow,
          ),
        ),
        SizedBox(height: spacing.s),
        if (_windowDrafts.isEmpty)
          Text(
            l10n.calendarAvailabilityNoWindows,
            style: context.textTheme.small.copyWith(
              color: context.colorScheme.mutedForeground,
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final _AvailabilityWindowDraft draft in _windowDrafts)
                Padding(
                  padding: EdgeInsets.only(bottom: spacing.m),
                  child: _AvailabilityWindowCard(
                    key: ValueKey<String>(draft.id),
                    enabled: !_isSaving,
                    draft: draft,
                    onStartChanged: (value) =>
                        _handleWindowStartChanged(draft, value),
                    onEndChanged: (value) =>
                        _handleWindowEndChanged(draft, value),
                    onRemove: () => _handleWindowRemoved(draft),
                  ),
                ),
            ],
          ),
        SizedBox(height: spacing.m),
        _AvailabilityEditorActionRow(
          isBusy: _isSaving,
          onPressed: _handleSavePressed,
        ),
      ],
    );
    return CalendarDateInputClock(timeZone: _zone, child: body);
  }

  void _handleAddWindow() {
    setState(() {
      _windowDrafts.add(
        _AvailabilityWindowDraft.create(_zone.inputClock(DateTime.now())),
      );
    });
  }

  void _handleWindowRemoved(_AvailabilityWindowDraft draft) {
    setState(() {
      _windowDrafts.remove(draft);
      draft.dispose();
    });
  }

  void _handleWindowStartChanged(
    _AvailabilityWindowDraft draft,
    DateTime? value,
  ) {
    setState(() {
      draft.start = value;
      final DateTime? end = draft.end;
      if (value != null && end != null && !end.isAfter(value)) {
        draft.end = value.add(calendarDefaultTaskDuration);
      }
    });
  }

  void _handleWindowEndChanged(
    _AvailabilityWindowDraft draft,
    DateTime? value,
  ) {
    setState(() {
      draft.end = value;
    });
  }

  Future<void> _handleSavePressed() async {
    if (_isSaving) {
      return;
    }
    if (_windowDrafts.isEmpty) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarAvailabilityEmptyWindowsError,
      );
      return;
    }
    final List<_AvailabilityWindowDraft> drafts = List.from(_windowDrafts);
    final bool hasInvalid = drafts.any(
      (draft) =>
          draft.start == null ||
          draft.end == null ||
          !draft.end!.isAfter(draft.start!),
    );
    if (hasInvalid) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarAvailabilityInvalidRangeError,
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSaving = true;
    });
    try {
      final CalendarAvailability availability = _buildAvailabilityFromDrafts(
        drafts,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(availability);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  CalendarAvailability _buildAvailabilityFromDrafts(
    List<_AvailabilityWindowDraft> drafts,
  ) {
    final tzid = _zone.id;
    CalendarDateTime endpoint(DateTime value, CalendarDateTime? original) {
      if (original != null) {
        if (value == _inputClock(original)) return original;
        if (original.isFloating || original.isAllDay) {
          return original.copyWith(value: value);
        }
      }
      return CalendarDateTime(value: value, tzid: tzid);
    }

    final List<CalendarAvailabilityWindow> windows = drafts
        .map(
          (draft) => CalendarAvailabilityWindow(
            start: endpoint(draft.start!, draft.original?.start),
            end: endpoint(draft.end!, draft.original?.end),
            summary: draft.summary,
            description: draft.description,
          ),
        )
        .toList(growable: false);
    DateTime rangeStart = drafts.first.start!;
    DateTime rangeEnd = drafts.first.end!;
    for (final draft in drafts.skip(1)) {
      final DateTime start = draft.start!;
      final DateTime end = draft.end!;
      if (start.isBefore(rangeStart)) {
        rangeStart = start;
      }
      if (end.isAfter(rangeEnd)) {
        rangeEnd = end;
      }
    }
    final CalendarIcsMeta nextMeta = _updatedAvailabilityMeta(
      _baseAvailability?.icsMeta,
    );
    return CalendarAvailability(
      id: _availabilityId,
      start: endpoint(rangeStart, _baseAvailability?.start),
      end: endpoint(rangeEnd, _baseAvailability?.end),
      summary: _baseAvailability?.summary,
      description: _baseAvailability?.description,
      windows: windows,
      icsMeta: nextMeta,
    );
  }

  CalendarIcsMeta _updatedAvailabilityMeta(CalendarIcsMeta? meta) {
    final now = DateTime.now();
    final CalendarIcsMeta base =
        meta ??
        CalendarIcsMeta(
          uid: _availabilityId,
          created: now,
          componentType: CalendarIcsComponentType.availability,
        );
    return base.copyWith(
      uid: base.uid ?? _availabilityId,
      created: base.created ?? now,
      dtStamp: now,
      lastModified: now,
      componentType:
          base.componentType ?? CalendarIcsComponentType.availability,
    );
  }
}

class _AvailabilityWindowCard extends StatelessWidget {
  const _AvailabilityWindowCard({
    super.key,
    required this.enabled,
    required this.draft,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onRemove,
  });

  final bool enabled;
  final _AvailabilityWindowDraft draft;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: spacing.m, vertical: spacing.m),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: BorderRadius.circular(context.radii.container),
        border: Border.all(
          color: calendarBorderColor,
          width: context.borderSide.width,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskSectionHeader(
            title: l10n.calendarAvailabilityWindowLabel,
            trailing: _AvailabilityWindowRemoveButton(
              onPressed: enabled ? onRemove : null,
            ),
          ),
          SizedBox(height: spacing.s),
          ScheduleRangeFields(
            start: draft.start,
            end: draft.end,
            onStartChanged: onStartChanged,
            onEndChanged: onEndChanged,
            enabled: enabled,
          ),
          SizedBox(height: spacing.m),
          TaskTextField(
            controller: draft.summaryController,
            labelText: l10n.calendarAvailabilitySummaryLabel,
            hintText: l10n.calendarAvailabilitySummaryHint,
            enabled: enabled,
          ),
          SizedBox(height: spacing.s),
          TaskTextField(
            controller: draft.descriptionController,
            labelText: l10n.calendarAvailabilityNotesLabel,
            hintText: l10n.calendarAvailabilityNotesHint,
            minLines: _availabilityEditorDescriptionMinLines,
            maxLines: _availabilityEditorDescriptionMaxLines,
            enabled: enabled,
          ),
        ],
      ),
    );
  }
}

class _AvailabilityWindowRemoveButton extends StatelessWidget {
  const _AvailabilityWindowRemoveButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiIconButton(
      iconData: Icons.delete_outline,
      semanticLabel: MaterialLocalizations.of(context).deleteButtonTooltip,
      tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
      onPressed: onPressed,
      color: calendarDangerColor,
      backgroundColor: calendarContainerColor,
      borderColor: calendarBorderColor,
      iconSize: context.sizing.menuItemIconSize,
      buttonSize: context.sizing.inputSuffixButtonSize,
      tapTargetSize: context.sizing.iconButtonTapTarget,
      cornerRadius: context.radii.container,
    );
  }
}

class _AvailabilityEditorAddButton extends StatelessWidget {
  const _AvailabilityEditorAddButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton.ghost(
      onPressed: onPressed,
      leading: Icon(LucideIcons.plus, size: context.sizing.menuItemIconSize),
      child: Text(context.l10n.calendarAvailabilityAddWindow),
    );
  }
}

class _AvailabilityEditorActionRow extends StatelessWidget {
  const _AvailabilityEditorActionRow({
    required this.isBusy,
    required this.onPressed,
  });

  final bool isBusy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton.primary(
      widthBehavior: AxiButtonWidth.expand,
      onPressed: isBusy ? null : onPressed,
      loading: isBusy,
      leading: Icon(LucideIcons.check, size: context.sizing.menuItemIconSize),
      child: Text(context.l10n.calendarAvailabilitySaveWindows),
    );
  }
}

class _AvailabilityWindowDraft {
  _AvailabilityWindowDraft({
    this.original,
    required this.id,
    required this.start,
    required this.end,
    required this.summaryController,
    required this.descriptionController,
  });

  factory _AvailabilityWindowDraft.create(DateTime now) {
    final normalized = now.copyWith(second: 0, millisecond: 0, microsecond: 0);
    return _AvailabilityWindowDraft(
      id: _availabilityEditorIdGenerator.v4(),
      start: normalized,
      end: normalized.add(calendarDefaultTaskDuration),
      summaryController: TextEditingController(),
      descriptionController: TextEditingController(),
    );
  }

  factory _AvailabilityWindowDraft.fromWindow(
    CalendarAvailabilityWindow window,
    DateTime Function(CalendarDateTime) input,
  ) {
    return _AvailabilityWindowDraft(
      id: _availabilityEditorIdGenerator.v4(),
      original: window,
      start: input(window.start),
      end: input(window.end),
      summaryController: TextEditingController(text: window.summary ?? ''),
      descriptionController: TextEditingController(
        text: window.description ?? '',
      ),
    );
  }

  final CalendarAvailabilityWindow? original;
  final String id;
  DateTime? start;
  DateTime? end;
  final TextEditingController summaryController;
  final TextEditingController descriptionController;

  String? get summary {
    final String value = summaryController.text.trim();
    return value.isEmpty ? null : value;
  }

  String? get description {
    final String value = descriptionController.text.trim();
    return value.isEmpty ? null : value;
  }

  void dispose() {
    summaryController.dispose();
    descriptionController.dispose();
  }
}

CalendarAvailability? _resolvePrimaryAvailability(
  Map<String, CalendarAvailability> availability,
) {
  if (availability.isEmpty) {
    return null;
  }
  final List<String> ids = availability.keys.toList()..sort();
  return availability[ids.first];
}

List<CalendarAvailabilityWindow> _availabilityWindowsFor(
  CalendarAvailability availability,
) {
  if (availability.windows.isNotEmpty) {
    return availability.windows;
  }
  return <CalendarAvailabilityWindow>[
    CalendarAvailabilityWindow(
      start: availability.start,
      end: availability.end,
      summary: availability.summary,
      description: availability.description,
    ),
  ];
}
