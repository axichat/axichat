// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarCategoriesField extends StatefulWidget {
  const CalendarCategoriesField({
    super.key,
    required this.categories,
    required this.onChanged,
    this.title,
    this.headerSize = TaskSectionLabelSize.medium,
    this.hintText,
    this.enabled = true,
  });

  final List<String> categories;
  final ValueChanged<List<String>> onChanged;
  final String? title;
  final TaskSectionLabelSize headerSize;
  final String? hintText;
  final bool enabled;

  @override
  State<CalendarCategoriesField> createState() =>
      _CalendarCategoriesFieldState();
}

class _CalendarCategoriesFieldState extends State<CalendarCategoriesField> {
  static final RegExp _splitter = RegExp(r'[,\n]');
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late bool _expanded;
  String? _editingCategory;

  @override
  void initState() {
    super.initState();
    _expanded = widget.categories.isNotEmpty;
  }

  @override
  void didUpdateWidget(covariant CalendarCategoriesField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categories.isEmpty && widget.categories.isNotEmpty) {
      _expanded = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submitInput() {
    if (!widget.enabled) return;
    final additions = _controller.text
        .split(_splitter)
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (additions.isEmpty) return;
    final next = List<String>.from(widget.categories);
    final editing = _editingCategory;
    var index = next.length;
    if (editing != null) {
      index = next.indexOf(editing);
      if (index < 0) return;
      next.removeAt(index);
    }
    final seen = next.map((value) => value.toLowerCase()).toSet();
    next.insertAll(
      index,
      additions.where((value) => seen.add(value.toLowerCase())),
    );
    widget.onChanged(next);
    setState(() => _editingCategory = null);
    _controller.clear();
  }

  void _editCategory(String category) {
    setState(() => _editingCategory = category);
    _controller.text = category;
    _focusNode.requestFocus();
  }

  void _cancelEdit() {
    setState(() => _editingCategory = null);
    _controller.clear();
  }

  void _removeCategory(String category) {
    final next = List<String>.from(widget.categories)..remove(category);
    widget.onChanged(next);
    if (_editingCategory == category) _cancelEdit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskSectionExpander(
      title: widget.title ?? l10n.calendarCategoriesSectionTitle,
      headerSize: widget.headerSize,
      isExpanded: _expanded,
      onToggle: () => setState(() => _expanded = !_expanded),
      badge: widget.categories.isEmpty
          ? null
          : ChipsBarCountBadge(
              count: widget.categories.length,
              expanded: _expanded,
              colors: context.colorScheme,
            ),
      enabled: widget.enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final category in widget.categories)
            Row(
              children: [
                Expanded(child: Text(category, style: context.textTheme.small)),
                AxiIconButton.ghost(
                  iconData: Icons.edit_outlined,
                  semanticLabel: l10n.chatActionEdit,
                  tooltip: l10n.chatActionEdit,
                  onPressed: widget.enabled
                      ? () => _editCategory(category)
                      : null,
                ),
                SizedBox(width: context.spacing.xs),
                AxiIconButton.ghost(
                  iconData: Icons.close,
                  semanticLabel: l10n.commonRemove,
                  tooltip: l10n.commonRemove,
                  onPressed: widget.enabled
                      ? () => _removeCategory(category)
                      : null,
                ),
              ],
            ),
          TaskTextField(
            controller: _controller,
            focusNode: _focusNode,
            labelText: l10n.calendarCategoriesSectionTitle,
            hintText: widget.hintText ?? l10n.calendarCategoriesHint,
            helperText: l10n.calendarCategoriesFormatHint,
            contentPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => _submitInput(),
            enabled: widget.enabled,
          ),
          SizedBox(height: context.spacing.s),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) => AxiButton.outline(
                  onPressed: widget.enabled && value.text.trim().isNotEmpty
                      ? _submitInput
                      : null,
                  leading: Icon(
                    _editingCategory == null ? Icons.add : Icons.check,
                    size: context.sizing.menuItemIconSize,
                  ),
                  child: Text(
                    _editingCategory == null ? l10n.commonAdd : l10n.commonSave,
                  ),
                ),
              ),
              if (_editingCategory != null)
                AxiButton.ghost(
                  onPressed: widget.enabled ? _cancelEdit : null,
                  child: Text(l10n.commonCancel),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
