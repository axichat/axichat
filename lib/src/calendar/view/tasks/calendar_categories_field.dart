// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_metadata_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarCategoriesField extends StatefulWidget {
  const CalendarCategoriesField({
    super.key,
    required this.controller,
    this.title,
    this.headerSize = TaskSectionLabelSize.medium,
    this.hintText,
    this.enabled = true,
  });

  final CalendarMetadataDraftController controller;
  final String? title;
  final TaskSectionLabelSize headerSize;
  final String? hintText;
  final bool enabled;

  @override
  State<CalendarCategoriesField> createState() =>
      _CalendarCategoriesFieldState();
}

class _CalendarCategoriesFieldState extends State<CalendarCategoriesField> {
  final FocusNode _focusNode = FocusNode();
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.controller.categories.isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _finishCategoryEntry() {
    if (!widget.enabled) return;
    widget.controller.finishCategoryEntry();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => TaskSectionExpander(
        title: widget.title ?? l10n.calendarCategoriesSectionTitle,
        headerSize: widget.headerSize,
        isExpanded: _expanded,
        onToggle: () => setState(() => _expanded = !_expanded),
        badge: widget.controller.categoryEntries.isEmpty
            ? null
            : ChipsBarCountBadge(
                count: widget.controller.categoryEntries.length,
                expanded: _expanded,
                colors: context.colorScheme,
              ),
        enabled: widget.enabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: context.spacing.s,
              runSpacing: context.spacing.s,
              children: [
                for (final entry in widget.controller.categoryEntries)
                  AxiButton.secondary(
                    key: ObjectKey(entry),
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.s,
                    ),
                    selected: entry == widget.controller.categoryEditor,
                    tooltip: l10n.chatActionEdit,
                    onPressed: widget.enabled
                        ? () {
                            widget.controller.editCategory(entry);
                            _focusNode.requestFocus();
                          }
                        : null,
                    trailing: AxiIconButton.ghost(
                      iconData: Icons.close,
                      semanticLabel: l10n.commonRemove,
                      tooltip: l10n.commonRemove,
                      onPressed: widget.enabled
                          ? () => widget.controller.removeCategory(entry)
                          : null,
                    ),
                    child: Text(
                      entry.text,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.small,
                    ),
                  ),
              ],
            ),
            SizedBox(height: context.spacing.s),
            TaskTextField(
              controller: widget.controller.categoryEditor,
              focusNode: _focusNode,
              labelText: context.designMode.isRefined
                  ? null
                  : l10n.calendarCategoriesSectionTitle,
              hintText: widget.hintText ?? l10n.calendarCategoriesHint,
              contentPadding: EdgeInsets.symmetric(
                horizontal: context.spacing.m,
                vertical: context.spacing.s,
              ),
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _finishCategoryEntry(),
              trailingAction: AxiIconButton.ghost(
                iconData: Icons.add,
                semanticLabel: l10n.commonAdd,
                tooltip: l10n.commonAdd,
                onPressed: widget.enabled ? _finishCategoryEntry : null,
              ),
              enabled: widget.enabled,
            ),
          ],
        ),
      ),
    );
  }
}
