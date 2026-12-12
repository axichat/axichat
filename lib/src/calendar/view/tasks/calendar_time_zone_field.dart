// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_time_zone_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class CalendarTimeZoneField extends StatelessWidget {
  const CalendarTimeZoneField({
    super.key,
    required this.controller,
    required this.wallTime,
    required this.enabled,
    required this.validator,
  });

  final TextEditingController controller;
  final DateTime wallTime;
  final bool enabled;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => FormField<String>(
          initialValue: value.text,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (_) => validator(controller.text),
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.meetingTimeZoneLabel,
                style: context.textTheme.fieldLabelSecondary,
              ),
              SizedBox(height: context.spacing.labelGap),
              AxiButton.outline(
                widthBehavior: AxiButtonWidth.expand,
                leading: Icon(
                  Icons.public,
                  size: context.sizing.menuItemIconSize,
                ),
                trailing: Icon(
                  Icons.expand_more,
                  size: context.sizing.menuItemIconSize,
                ),
                onPressed: enabled
                    ? () async {
                        final selected = await _showCalendarTimeZonePicker(
                          context: context,
                          wallTime: wallTime,
                          selected: controller.text,
                          defaultLabel: context.l10n.meetingFloatingTimeLabel,
                        );
                        if (selected == null || !context.mounted) return;
                        controller.text = selected;
                        field.didChange(selected);
                      }
                    : null,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value.text.isEmpty
                        ? context.l10n.meetingFloatingTimeLabel
                        : value.text.replaceAll('_', ' '),
                  ),
                ),
              ),
              if (field.errorText case final error?) ...[
                SizedBox(height: context.spacing.xs),
                AxiErrorText(error),
              ],
            ],
          ),
        ),
      );
}

Future<String?> resolveCalendarDeviceTimeZone(
  BuildContext context, {
  required DateTime wallTime,
}) async {
  String? id;
  try {
    id = (await FlutterTimezone.getLocalTimezone().timeout(
      const Duration(seconds: 3),
    )).identifier;
  } on TimeoutException {
    id = null;
  } on PlatformException {
    id = null;
  } on MissingPluginException {
    id = null;
  } on ArgumentError {
    id = null;
  }
  if (id != null && CalendarDisplayTimeZone.named(id) != null) return id;
  if (!context.mounted) return null;
  return _showCalendarTimeZonePicker(
    context: context,
    wallTime: wallTime,
    selected: '',
  );
}

Future<String?> _showCalendarTimeZonePicker({
  required BuildContext context,
  required DateTime wallTime,
  required String selected,
  String? defaultLabel,
}) => showAdaptiveBottomSheet<String>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => ShadTheme(
    data: ShadTheme.of(context),
    child: BlocProvider(
      create: (_) => CalendarTimeZoneCubit(wallTime: wallTime)..loadCities(),
      child: _CalendarTimeZonePicker(
        selected: selected,
        defaultLabel: defaultLabel,
      ),
    ),
  ),
);

Future<void> showCalendarTimeZonePreference(
  BuildContext context, {
  required DateTime date,
}) async {
  final locate = context.read;
  final selected = await _showCalendarTimeZonePicker(
    context: context,
    wallTime: DateTime(date.year, date.month, date.day, 12),
    selected: locate<SettingsCubit>().state.calendarTimeZoneId ?? '',
    defaultLabel: context.l10n.calendarUseDeviceTimeZone,
  );
  if (selected == null || !context.mounted) return;
  await locate<SettingsCubit>().setCalendarTimeZone(
    selected.isEmpty ? null : selected,
  );
}

class _CalendarTimeZonePicker extends StatefulWidget {
  const _CalendarTimeZonePicker({
    required this.selected,
    required this.defaultLabel,
  });
  final String selected;
  final String? defaultLabel;

  @override
  State<_CalendarTimeZonePicker> createState() =>
      _CalendarTimeZonePickerState();
}

class _CalendarTimeZonePickerState extends State<_CalendarTimeZonePicker> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AxiSheetScaffold(
    header: AxiSheetHeader(
      title: Text(context.l10n.meetingTimeZoneLabel),
      onClose: () => Navigator.of(context).pop(),
    ),
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: context.spacing.m),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _query,
          builder: (context, _, _) => SearchInputField(
            controller: _query,
            semanticsLabel: context.l10n.meetingTimeZoneSearchHint,
            placeholder: Text(context.l10n.meetingTimeZoneSearchHint),
            onChanged: (value) =>
                context.read<CalendarTimeZoneCubit>().search(value),
            onClear: () {
              _query.clear();
              context.read<CalendarTimeZoneCubit>().search('');
            },
          ),
        ),
        SizedBox(height: context.spacing.m),
        if (widget.defaultLabel case final label?) ...[
          AxiListButton(
            selected: widget.selected.isEmpty,
            onPressed: () => Navigator.of(context).pop(''),
            leading: Icon(
              Icons.schedule,
              size: context.sizing.menuItemIconSize,
            ),
            child: Text(label),
          ),
          SizedBox(height: context.spacing.s),
        ],
        Flexible(
          child: BlocBuilder<CalendarTimeZoneCubit, CalendarTimeZoneState>(
            builder: (context, state) =>
                state.loadingCities && state.choices.isEmpty
                ? const AxiProgressIndicator()
                : state.choices.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(context.spacing.l),
                    child: Text(
                      context.l10n.calendarTaskSearchEmptyNoResults,
                      style: context.textTheme.supporting,
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: state.choices.length,
                    itemBuilder: (context, index) {
                      final choice = state.choices[index];
                      return AxiListButton(
                        selected: widget.selected == choice.id,
                        onPressed: () => Navigator.of(context).pop(choice.id),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              choice.country == null
                                  ? choice.city
                                  : '${choice.city}, ${choice.country}',
                              style: context.textTheme.fieldInput,
                            ),
                            SizedBox(height: context.spacing.xs),
                            Text(
                              '${choice.id} · ${choice.utcOffset}',
                              style: context.textTheme.supporting,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    ),
  );
}
