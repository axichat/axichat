// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarLinkGeoFields extends StatefulWidget {
  const CalendarLinkGeoFields({
    super.key,
    required this.url,
    required this.geo,
    required this.onUrlChanged,
    required this.onGeoChanged,
    this.title,
    this.headerSize = TaskSectionLabelSize.medium,
    this.inputVariant = AxiInputVariant.ghost,
    this.enabled = true,
  });

  final String? url;
  final CalendarGeo? geo;
  final ValueChanged<String?> onUrlChanged;
  final ValueChanged<CalendarGeo?> onGeoChanged;
  final String? title;
  final TaskSectionLabelSize headerSize;
  final AxiInputVariant inputVariant;
  final bool enabled;

  @override
  State<CalendarLinkGeoFields> createState() => _CalendarLinkGeoFieldsState();
}

class _CalendarLinkGeoFieldsState extends State<CalendarLinkGeoFields> {
  late final TextEditingController _urlController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;
  late bool _expanded;
  bool _editingUrl = false;
  bool _editingGeo = false;
  bool _geoInvalid = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.url ?? '');
    _latitudeController = TextEditingController(
      text: _formatCoordinate(widget.geo?.latitude),
    );
    _longitudeController = TextEditingController(
      text: _formatCoordinate(widget.geo?.longitude),
    );
    _expanded = _shouldStartExpanded(widget);
  }

  @override
  void didUpdateWidget(covariant CalendarLinkGeoFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _syncController(_urlController, widget.url ?? '');
    }
    if (oldWidget.geo != widget.geo) {
      _syncController(
        _latitudeController,
        _formatCoordinate(widget.geo?.latitude),
      );
      _syncController(
        _longitudeController,
        _formatCoordinate(widget.geo?.longitude),
      );
    }
    if (!_shouldStartExpanded(oldWidget) && _shouldStartExpanded(widget)) {
      _expanded = true;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  void _syncController(TextEditingController controller, String value) {
    if (controller.text == value) {
      return;
    }
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  String _formatCoordinate(double? value) {
    if (value == null) {
      return '';
    }
    return value.toString();
  }

  void _saveUrl() {
    final value = _urlController.text.trim();
    if (value.isEmpty) return;
    widget.onUrlChanged(value);
    setState(() => _editingUrl = false);
  }

  void _saveGeo() {
    final latitude = double.tryParse(_latitudeController.text.trim());
    final longitude = double.tryParse(_longitudeController.text.trim());
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      setState(() => _geoInvalid = true);
      return;
    }
    widget.onGeoChanged(CalendarGeo(latitude: latitude, longitude: longitude));
    setState(() {
      _editingGeo = false;
      _geoInvalid = false;
    });
  }

  void _cancelUrl() {
    _syncController(_urlController, widget.url ?? '');
    setState(() => _editingUrl = false);
  }

  void _cancelGeo() {
    _syncController(
      _latitudeController,
      _formatCoordinate(widget.geo?.latitude),
    );
    _syncController(
      _longitudeController,
      _formatCoordinate(widget.geo?.longitude),
    );
    setState(() {
      _editingGeo = false;
      _geoInvalid = false;
    });
  }

  bool _shouldStartExpanded(CalendarLinkGeoFields widget) {
    final String? url = widget.url?.trim();
    return (url != null && url.isNotEmpty) || widget.geo != null;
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
    return TaskSectionExpander(
      title: widget.title ?? l10n.calendarLinkGeoSectionTitle,
      headerSize: widget.headerSize,
      isExpanded: _expanded,
      onToggle: () => setState(() => _expanded = !_expanded),
      enabled: widget.enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TaskTextField(
            controller: _urlController,
            labelText: l10n.calendarLinkHint,
            helperText: l10n.calendarLinkFormatHint,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.none,
            keyboardType: TextInputType.url,
            enabled: widget.enabled,
            readOnly: widget.url != null && !_editingUrl,
            variant: widget.inputVariant,
            contentPadding: padding,
            onSubmitted: widget.url == null || _editingUrl
                ? (_) => _saveUrl()
                : null,
          ),
          SizedBox(height: context.spacing.s),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              if (widget.url == null || _editingUrl)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _urlController,
                  builder: (context, value, _) => AxiButton.outline(
                    onPressed: widget.enabled && value.text.trim().isNotEmpty
                        ? _saveUrl
                        : null,
                    child: Text(
                      widget.url == null ? l10n.commonAdd : l10n.commonSave,
                    ),
                  ),
                )
              else
                AxiButton.outline(
                  onPressed: widget.enabled
                      ? () => setState(() => _editingUrl = true)
                      : null,
                  child: Text(l10n.chatActionEdit),
                ),
              if (_editingUrl)
                AxiButton.ghost(
                  onPressed: widget.enabled ? _cancelUrl : null,
                  child: Text(l10n.commonCancel),
                ),
              if (widget.url != null)
                AxiButton.ghost(
                  onPressed: widget.enabled
                      ? () {
                          widget.onUrlChanged(null);
                          _urlController.clear();
                          setState(() => _editingUrl = false);
                        }
                      : null,
                  child: Text(l10n.commonRemove),
                ),
            ],
          ),
          SizedBox(height: context.spacing.m),
          TaskTextField(
            controller: _latitudeController,
            labelText: l10n.calendarLatitudeHint,
            helperText: l10n.calendarLatitudeFormatHint,
            textInputAction: TextInputAction.next,
            keyboardType: geoKeyboard,
            enabled: widget.enabled,
            readOnly: widget.geo != null && !_editingGeo,
            variant: widget.inputVariant,
            contentPadding: padding,
          ),
          SizedBox(height: context.spacing.s),
          TaskTextField(
            controller: _longitudeController,
            labelText: l10n.calendarLongitudeHint,
            helperText: l10n.calendarLongitudeFormatHint,
            textInputAction: TextInputAction.done,
            keyboardType: geoKeyboard,
            enabled: widget.enabled,
            readOnly: widget.geo != null && !_editingGeo,
            variant: widget.inputVariant,
            contentPadding: padding,
            onSubmitted: widget.geo == null || _editingGeo
                ? (_) => _saveGeo()
                : null,
          ),
          if (_geoInvalid) ...[
            SizedBox(height: context.spacing.xs),
            AxiErrorText(l10n.calendarCoordinatesInvalid),
          ],
          SizedBox(height: context.spacing.s),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              if (widget.geo == null || _editingGeo)
                AxiButton.outline(
                  onPressed: widget.enabled ? _saveGeo : null,
                  child: Text(
                    widget.geo == null ? l10n.commonAdd : l10n.commonSave,
                  ),
                )
              else
                AxiButton.outline(
                  onPressed: widget.enabled
                      ? () => setState(() => _editingGeo = true)
                      : null,
                  child: Text(l10n.chatActionEdit),
                ),
              if (_editingGeo)
                AxiButton.ghost(
                  onPressed: widget.enabled ? _cancelGeo : null,
                  child: Text(l10n.commonCancel),
                ),
              if (widget.geo != null)
                AxiButton.ghost(
                  onPressed: widget.enabled
                      ? () {
                          widget.onGeoChanged(null);
                          _latitudeController.clear();
                          _longitudeController.clear();
                          setState(() {
                            _editingGeo = false;
                            _geoInvalid = false;
                          });
                        }
                      : null,
                  child: Text(l10n.commonRemove),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
