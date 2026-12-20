// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

const String _icsDiagnosticsUidLabel = 'UID';
const String _icsDiagnosticsDtStampLabel = 'DTSTAMP';
const String _icsDiagnosticsCreatedLabel = 'CREATED';
const String _icsDiagnosticsLastModifiedLabel = 'LAST-MODIFIED';
const String _icsDiagnosticsSequenceLabel = 'SEQUENCE';
const String _icsDiagnosticsParameterSeparator = ', ';
const String _icsDiagnosticsParameterValueSeparator = '=';
const String _icsDiagnosticsCountSeparator = ' | ';
const double _icsDiagnosticsLabelLetterSpacing = 0.2;

bool hasIcsDiagnosticsData(CalendarIcsMeta? meta) {
  if (meta == null) {
    return false;
  }
  if (_hasMetadataValues(meta)) {
    return true;
  }
  if (meta.rawProperties.isNotEmpty || meta.rawComponents.isNotEmpty) {
    return true;
  }
  return false;
}

bool _hasMetadataValues(CalendarIcsMeta meta) {
  final uid = meta.uid?.trim();
  if (uid != null && uid.isNotEmpty) {
    return true;
  }
  if (meta.dtStamp != null ||
      meta.created != null ||
      meta.lastModified != null ||
      meta.sequence != null) {
    return true;
  }
  return false;
}

class CalendarIcsDiagnosticsSection extends StatelessWidget {
  const CalendarIcsDiagnosticsSection({
    super.key,
    required this.icsMeta,
    this.title,
  });

  final CalendarIcsMeta? icsMeta;
  final String? title;

  @override
  Widget build(BuildContext context) {
    if (!hasIcsDiagnosticsData(icsMeta)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final meta = icsMeta!;
    final metadataEntries = _collectMetadataEntries(meta);
    final rawProperties = meta.rawProperties;
    final rawComponents = meta.rawComponents;

    return Column(
      crossAxisAlignment: .start,
      children: [
        TaskSectionHeader(title: title ?? l10n.calendarIcsDiagnosticsTitle),
        if (metadataEntries.isNotEmpty) ...[
          SizedBox(height: context.spacing.s),
          _DiagnosticsGroup(
            label: l10n.calendarIcsDiagnosticsMetadataTitle,
            child: _IcsMetadataList(entries: metadataEntries),
          ),
        ],
        if (rawProperties.isNotEmpty) ...[
          SizedBox(height: context.spacing.m),
          _DiagnosticsGroup(
            label: l10n.calendarIcsDiagnosticsRawPropertiesTitle,
            child: _RawPropertiesList(properties: rawProperties),
          ),
        ],
        if (rawComponents.isNotEmpty) ...[
          SizedBox(height: context.spacing.m),
          _DiagnosticsGroup(
            label: l10n.calendarIcsDiagnosticsRawComponentsTitle,
            child: _RawComponentsList(components: rawComponents),
          ),
        ],
      ],
    );
  }
}

class _DiagnosticsGroup extends StatelessWidget {
  const _DiagnosticsGroup({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .start,
      children: [
        _DiagnosticsGroupLabel(label: label),
        SizedBox(height: context.spacing.xxs),
        child,
      ],
    );
  }
}

class _DiagnosticsGroupLabel extends StatelessWidget {
  const _DiagnosticsGroupLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final labelStyle = context.textTheme.label.strong.copyWith(
      color: calendarSubtitleColor,
      letterSpacing: _icsDiagnosticsLabelLetterSpacing,
    );
    return Text(label.toUpperCase(), style: labelStyle);
  }
}

class _IcsMetaEntry {
  const _IcsMetaEntry({required this.label, required this.value});

  final String label;
  final String value;
}

List<_IcsMetaEntry> _collectMetadataEntries(CalendarIcsMeta meta) {
  final entries = <_IcsMetaEntry>[];
  final uid = meta.uid?.trim();
  if (uid != null && uid.isNotEmpty) {
    entries.add(_IcsMetaEntry(label: _icsDiagnosticsUidLabel, value: uid));
  }
  final dtStamp = meta.dtStamp;
  if (dtStamp != null) {
    entries.add(
      _IcsMetaEntry(
        label: _icsDiagnosticsDtStampLabel,
        value: _formatDateTime(dtStamp),
      ),
    );
  }
  final created = meta.created;
  if (created != null) {
    entries.add(
      _IcsMetaEntry(
        label: _icsDiagnosticsCreatedLabel,
        value: _formatDateTime(created),
      ),
    );
  }
  final lastModified = meta.lastModified;
  if (lastModified != null) {
    entries.add(
      _IcsMetaEntry(
        label: _icsDiagnosticsLastModifiedLabel,
        value: _formatDateTime(lastModified),
      ),
    );
  }
  final sequence = meta.sequence;
  if (sequence != null) {
    entries.add(
      _IcsMetaEntry(
        label: _icsDiagnosticsSequenceLabel,
        value: sequence.toString(),
      ),
    );
  }
  return entries;
}

String _formatDateTime(DateTime value) {
  return value.toIso8601String();
}

class _IcsMetadataList extends StatelessWidget {
  const _IcsMetadataList({required this.entries});

  final List<_IcsMetaEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .start,
      children: entries
          .map(
            (entry) => Padding(
              padding: .only(bottom: context.spacing.xs),
              child: _IcsMetaRow(entry: entry),
            ),
          )
          .toList(),
    );
  }
}

class _IcsMetaRow extends StatelessWidget {
  const _IcsMetaRow({required this.entry});

  final _IcsMetaEntry entry;

  @override
  Widget build(BuildContext context) {
    final labelStyle = context.textTheme.label.strong.copyWith(
      color: calendarSubtitleColor,
      letterSpacing: _icsDiagnosticsLabelLetterSpacing,
    );
    final valueStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );

    return Column(
      crossAxisAlignment: .start,
      children: [
        Text(entry.label.toUpperCase(), style: labelStyle),
        SizedBox(height: context.spacing.xxs),
        Text(entry.value, style: valueStyle),
      ],
    );
  }
}

class _RawPropertiesList extends StatelessWidget {
  const _RawPropertiesList({required this.properties});

  final List<CalendarRawProperty> properties;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .start,
      children: properties
          .map(
            (property) => Padding(
              padding: .only(bottom: context.spacing.s),
              child: _RawPropertyTile(property: property),
            ),
          )
          .toList(),
    );
  }
}

class _RawPropertyTile extends StatelessWidget {
  const _RawPropertyTile({required this.property, this.isCompact = false});

  final CalendarRawProperty property;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = _resolvePropertyName(l10n, property.name);
    final value = _resolvePropertyValue(l10n, property.value);
    final parameters = property.parameters;
    final titleStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    final valueStyle = context.textTheme.muted.copyWith(
      color: calendarSubtitleColor,
    );
    final contentPadding = isCompact
        ? EdgeInsets.symmetric(
            horizontal: context.spacing.xs,
            vertical: context.spacing.xxs,
          )
        : EdgeInsets.symmetric(
            horizontal: context.spacing.s,
            vertical: context.spacing.xs,
          );

    final Widget content = Padding(
      padding: contentPadding,
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(name, style: titleStyle),
          SizedBox(height: context.spacing.xxs),
          Text(value, style: valueStyle),
          if (parameters.isNotEmpty) ...[
            SizedBox(height: context.spacing.xxs),
            _DiagnosticsGroupLabel(
              label: l10n.calendarIcsDiagnosticsParametersLabel,
            ),
            SizedBox(height: context.spacing.xxs),
            Wrap(
              spacing: context.spacing.xxs,
              runSpacing: context.spacing.xxs,
              children: parameters
                  .map(
                    (parameter) => _ParameterChip(
                      label: parameter.labelForDiagnostics(l10n),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );

    if (isCompact) {
      return content;
    }

    return Container(
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: BorderRadius.circular(calendarBorderRadius),
        border: Border.all(color: calendarBorderColor),
      ),
      child: content,
    );
  }
}

class _ParameterChip extends StatelessWidget {
  const _ParameterChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final labelStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    return Container(
      padding: .symmetric(
        horizontal: context.spacing.xs,
        vertical: context.spacing.xxs,
      ),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: context.radius,
        border: Border.all(color: calendarBorderColor),
      ),
      child: Text(label, style: labelStyle),
    );
  }
}

class _RawComponentsList extends StatelessWidget {
  const _RawComponentsList({required this.components, this.depth = 0});

  final List<CalendarRawComponent> components;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .start,
      children: components
          .map(
            (component) => Padding(
              padding: .only(bottom: context.spacing.s),
              child: _RawComponentTile(component: component, depth: depth),
            ),
          )
          .toList(),
    );
  }
}

class _RawComponentTile extends StatelessWidget {
  const _RawComponentTile({required this.component, required this.depth});

  final CalendarRawComponent component;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = _resolveComponentName(l10n, component.name);
    final properties = component.properties;
    final children = component.components;
    final padding = EdgeInsets.only(left: context.spacing.xs * depth);

    return Padding(
      padding: padding,
      child: Container(
        padding: .symmetric(
          horizontal: context.spacing.s,
          vertical: context.spacing.xs,
        ),
        decoration: BoxDecoration(
          color: calendarContainerColor,
          borderRadius: BorderRadius.circular(calendarBorderRadius),
          border: Border.all(color: calendarBorderColor),
        ),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            _RawComponentHeader(
              name: name,
              propertyCount: properties.length,
              childCount: children.length,
            ),
            if (properties.isNotEmpty) ...[
              SizedBox(height: context.spacing.xxs),
              _DiagnosticsGroupLabel(
                label: l10n.calendarIcsDiagnosticsComponentPropertiesLabel,
              ),
              SizedBox(height: context.spacing.xxs),
              ...properties.map(
                (property) => Padding(
                  padding: .only(bottom: context.spacing.xxs),
                  child: _RawPropertyTile(property: property, isCompact: true),
                ),
              ),
            ],
            if (children.isNotEmpty) ...[
              SizedBox(height: context.spacing.xxs),
              _DiagnosticsGroupLabel(
                label: l10n.calendarIcsDiagnosticsComponentChildrenLabel,
              ),
              SizedBox(height: context.spacing.xxs),
              _RawComponentsList(components: children, depth: depth + 1),
            ],
          ],
        ),
      ),
    );
  }
}

class _RawComponentHeader extends StatelessWidget {
  const _RawComponentHeader({
    required this.name,
    required this.propertyCount,
    required this.childCount,
  });

  final String name;
  final int propertyCount;
  final int childCount;

  @override
  Widget build(BuildContext context) {
    final titleStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    final subtitleStyle = context.textTheme.muted.copyWith(
      color: calendarSubtitleColor,
    );
    final counts = _formatComponentCounts(
      l10n: context.l10n,
      propertyCount: propertyCount,
      childCount: childCount,
    );

    return Column(
      crossAxisAlignment: .start,
      children: [
        Text(name.toUpperCase(), style: titleStyle),
        if (counts != null) ...[
          SizedBox(height: context.spacing.xxs),
          Text(counts, style: subtitleStyle),
        ],
      ],
    );
  }
}

String? _formatComponentCounts({
  required AppLocalizations l10n,
  required int propertyCount,
  required int childCount,
}) {
  final parts = <String>[];
  if (propertyCount > 0) {
    parts.add(l10n.calendarIcsDiagnosticsPropertyCount(propertyCount));
  }
  if (childCount > 0) {
    parts.add(l10n.calendarIcsDiagnosticsSubcomponentCount(childCount));
  }
  if (parts.isEmpty) {
    return null;
  }
  return parts.join(_icsDiagnosticsCountSeparator);
}

String _resolvePropertyName(AppLocalizations l10n, String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty
      ? l10n.calendarIcsDiagnosticsPropertyFallbackLabel
      : trimmed;
}

String _resolveComponentName(AppLocalizations l10n, String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty
      ? l10n.calendarIcsDiagnosticsComponentFallbackLabel
      : trimmed;
}

String _resolvePropertyValue(AppLocalizations l10n, String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? l10n.calendarIcsDiagnosticsNotSetLabel : trimmed;
}

extension CalendarPropertyParameterLabel on CalendarPropertyParameter {
  String labelForDiagnostics(AppLocalizations l10n) {
    final trimmedName = name.trim();
    final label = trimmedName.isEmpty
        ? l10n.calendarIcsDiagnosticsParameterFallbackLabel
        : trimmedName;
    final cleanedValues = values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (cleanedValues.isEmpty) {
      return label;
    }
    final joined = cleanedValues.join(_icsDiagnosticsParameterSeparator);
    return '$label$_icsDiagnosticsParameterValueSeparator$joined';
  }
}
