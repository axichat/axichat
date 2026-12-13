// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_metadata_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarLinkGeoFields extends StatefulWidget {
  const CalendarLinkGeoFields({
    super.key,
    required this.controller,
    this.title,
    this.headerSize = TaskSectionLabelSize.medium,
    this.inputVariant = AxiInputVariant.outlined,
    this.enabled = true,
  });

  final CalendarMetadataDraftController controller;
  final String? title;
  final TaskSectionLabelSize headerSize;
  final AxiInputVariant inputVariant;
  final bool enabled;

  @override
  State<CalendarLinkGeoFields> createState() => _CalendarLinkGeoFieldsState();
}

class _CalendarLinkGeoFieldsState extends State<CalendarLinkGeoFields> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded =
        widget.controller.urlInput.text.isNotEmpty ||
        widget.controller.latitudeInput.text.isNotEmpty ||
        widget.controller.longitudeInput.text.isNotEmpty;
    widget.controller.addListener(_handleDraftChanged);
  }

  @override
  void didUpdateWidget(covariant CalendarLinkGeoFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleDraftChanged);
      widget.controller.addListener(_handleDraftChanged);
    }
  }

  void _handleDraftChanged() {
    if (widget.controller.showCoordinateError && !_expanded) {
      setState(() => _expanded = true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleDraftChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final padding = EdgeInsets.symmetric(
      horizontal: context.spacing.m,
      vertical: context.spacing.s,
    );
    const geoKeyboard = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => TaskSectionExpander(
        title: widget.title ?? l10n.calendarLinkGeoSectionTitle,
        headerSize: widget.headerSize,
        isExpanded: _expanded,
        onToggle: () => setState(() => _expanded = !_expanded),
        enabled: widget.enabled,
        child: _CalendarLinkGeoFocus(
          expanded: _expanded,
          focusNode: widget.enabled && widget.controller.showCoordinateError
              ? widget.controller.coordinateErrorFocus
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TaskTextField(
                controller: widget.controller.urlInput,
                labelText: l10n.calendarLinkHint,
                helperText: l10n.calendarLinkFormatHint,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.none,
                keyboardType: TextInputType.url,
                enabled: widget.enabled,
                variant: widget.inputVariant,
                contentPadding: padding,
                trailingAction: AxiIconButton.ghost(
                  iconData: Icons.close,
                  semanticLabel: l10n.commonRemove,
                  tooltip: l10n.commonRemove,
                  onPressed:
                      widget.enabled &&
                          widget.controller.urlInput.text.isNotEmpty
                      ? widget.controller.urlInput.clear
                      : null,
                ),
              ),
              SizedBox(height: context.spacing.m),
              TaskTextField(
                controller: widget.controller.latitudeInput,
                focusNode: widget.controller.latitudeFocus,
                labelText: l10n.calendarLatitudeHint,
                helperText: l10n.calendarLatitudeFormatHint,
                textInputAction: TextInputAction.next,
                keyboardType: geoKeyboard,
                enabled: widget.enabled,
                variant: widget.inputVariant,
                contentPadding: padding,
              ),
              SizedBox(height: context.spacing.s),
              TaskTextField(
                controller: widget.controller.longitudeInput,
                focusNode: widget.controller.longitudeFocus,
                labelText: l10n.calendarLongitudeHint,
                helperText: l10n.calendarLongitudeFormatHint,
                textInputAction: TextInputAction.done,
                keyboardType: geoKeyboard,
                enabled: widget.enabled,
                variant: widget.inputVariant,
                contentPadding: padding,
              ),
              if (widget.controller.showCoordinateError) ...[
                SizedBox(height: context.spacing.xs),
                AxiErrorText(l10n.calendarCoordinatesInvalid),
              ],
              if (widget.controller.latitudeInput.text.isNotEmpty ||
                  widget.controller.longitudeInput.text.isNotEmpty) ...[
                SizedBox(height: context.spacing.s),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AxiButton.ghost(
                    onPressed: widget.enabled
                        ? widget.controller.clearCoordinates
                        : null,
                    child: Text(l10n.commonClear),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarLinkGeoFocus extends StatefulWidget {
  const _CalendarLinkGeoFocus({
    required this.expanded,
    required this.focusNode,
    required this.child,
  });

  final bool expanded;
  final FocusNode? focusNode;
  final Widget child;

  @override
  State<_CalendarLinkGeoFocus> createState() => _CalendarLinkGeoFocusState();
}

class _CalendarLinkGeoFocusState extends State<_CalendarLinkGeoFocus> {
  @override
  void didUpdateWidget(covariant _CalendarLinkGeoFocus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.expanded && widget.expanded) {
      widget.focusNode?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
