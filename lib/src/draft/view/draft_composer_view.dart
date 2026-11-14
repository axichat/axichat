// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_off_grid_drag_controller.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/chat/view/composer/pending_attachment_list.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum DraftComposerPresentation {
  embedded,
  standalone,
  standaloneMobile;

  bool get compact => this != embedded;

  bool get fillsViewport => this == standaloneMobile;

  int get bodyMinLines => fillsViewport ? 1 : 7;
}

class DraftComposerView extends StatelessWidget {
  const DraftComposerView({
    super.key,
    required this.enabled,
    required this.showValidationMessages,
    required this.recipients,
    required this.availableChats,
    required this.rosterItems,
    required this.databaseSuggestionAddresses,
    required this.selfJid,
    required this.selfIdentity,
    required this.latestStatuses,
    required this.collapsedRecipientsByDefault,
    required this.suggestionAddresses,
    required this.suggestionDomains,
    required this.recipientAddError,
    required this.onRecipientAdded,
    required this.onRecipientRemoved,
    this.recipientInputController,
    this.recipientInputFocusNode,
    this.recipientInputError,
    required this.subjectController,
    required this.subjectFocusNode,
    required this.bodyController,
    required this.bodyFocusNode,
    this.bodyUndoController,
    required this.onSubjectSubmitted,
    this.forwardedPreview,
    required this.loadingAttachments,
    this.loadingAttachmentCount = 0,
    required this.attachments,
    required this.addingAttachment,
    required this.onAddAttachment,
    required this.onAttachmentRetry,
    required this.onAttachmentRemove,
    required this.onAttachmentPressed,
    required this.onAttachmentPreview,
    required this.readyToSend,
    required this.sending,
    required this.onSendPressed,
    this.sendContextMenuActions = const <AxiMenuAction>[],
    required this.showSendBlockerMessage,
    required this.sendBlockerMessage,
    required this.sendErrorMessage,
    required this.showSendingStatus,
    required this.showAutosaveHint,
    this.autosaveEnabled = false,
    this.autosaveSaving = false,
    this.autosaveUpdating = false,
    this.onAutosaveChanged,
    required this.canDiscard,
    required this.canSave,
    this.canDuplicate = false,
    required this.onDiscardPressed,
    required this.onSavePressed,
    this.onDuplicatePressed,
    this.visibilityLabel,
    this.tapRegionGroup,
    this.banner,
    this.subjectTrailing,
    this.pendingAttachmentMenuActionsBuilder,
    this.disabledSendReason,
    this.onTaskDropped,
    this.onAttachmentsDropped,
    this.presentation = DraftComposerPresentation.embedded,
    this.minimumContentHeight,
  }) : assert(
         presentation != DraftComposerPresentation.standaloneMobile ||
             minimumContentHeight != null,
         'Standalone mobile composers require a minimum content height.',
       );

  final bool enabled;
  final bool showValidationMessages;
  final List<ComposerRecipient> recipients;
  final List<Chat> availableChats;
  final List<RosterItem> rosterItems;
  final List<String> databaseSuggestionAddresses;
  final String? selfJid;
  final SelfAvatar selfIdentity;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final bool collapsedRecipientsByDefault;
  final Set<String> suggestionAddresses;
  final Set<String> suggestionDomains;
  final String? Function(Contact target) recipientAddError;
  final FutureOr<bool> Function(Contact target) onRecipientAdded;
  final ValueChanged<String> onRecipientRemoved;
  final TextEditingController? recipientInputController;
  final FocusNode? recipientInputFocusNode;
  final String? recipientInputError;
  final String? visibilityLabel;
  final Object? tapRegionGroup;
  final TextEditingController subjectController;
  final FocusNode subjectFocusNode;
  final TextEditingController bodyController;
  final FocusNode bodyFocusNode;
  final UndoHistoryController? bodyUndoController;
  final VoidCallback onSubjectSubmitted;
  final Widget? forwardedPreview;
  final Widget? banner;
  final Widget? subjectTrailing;
  final bool loadingAttachments;
  final int loadingAttachmentCount;
  final bool addingAttachment;
  final List<PendingAttachment> attachments;
  final Future<void> Function()? onAddAttachment;
  final ValueChanged<PendingAttachment> onAttachmentRetry;
  final ValueChanged<String> onAttachmentRemove;
  final ValueChanged<PendingAttachment> onAttachmentPressed;
  final Future<void> Function(PendingAttachment) onAttachmentPreview;
  final List<AxiMenuAction> Function(PendingAttachment pending)?
  pendingAttachmentMenuActionsBuilder;
  final bool readyToSend;
  final bool sending;
  final String? disabledSendReason;
  final VoidCallback? onSendPressed;
  final List<AxiMenuAction> sendContextMenuActions;
  final bool showSendBlockerMessage;
  final String? sendBlockerMessage;
  final String? sendErrorMessage;
  final bool showSendingStatus;
  final bool showAutosaveHint;
  final bool autosaveEnabled;
  final bool autosaveSaving;
  final bool autosaveUpdating;
  final ValueChanged<bool>? onAutosaveChanged;
  final bool canDiscard;
  final bool canSave;
  final bool canDuplicate;
  final VoidCallback? onDiscardPressed;
  final VoidCallback? onSavePressed;
  final VoidCallback? onDuplicatePressed;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;
  final AxiDroppedAttachmentsCallback? onAttachmentsDropped;
  final DraftComposerPresentation presentation;
  final double? minimumContentHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final horizontalPadding = EdgeInsets.symmetric(
      horizontal: presentation.compact ? spacing.s : spacing.m,
    );
    final sectionSpacing = presentation.compact ? spacing.s : spacing.m;
    final smallGap = presentation.compact ? spacing.xs : spacing.s;
    final fieldPadding = presentation.compact
        ? EdgeInsets.symmetric(
            horizontal: context.designMode.isRefined ? spacing.m : spacing.s,
            vertical: spacing.s,
          )
        : null;
    final onAutosaveChanged = this.onAutosaveChanged;

    final prefix = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormField<void>(
          validator: (_) => recipients.includedRecipients.isNotEmpty
              ? null
              : l10n.draftNoRecipients,
          builder: (field) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RecipientChipsBar(
                  presentation: RecipientChipsBarPresentation.form,
                  inputController: recipientInputController,
                  inputFocusNode: recipientInputFocusNode,
                  inputError: recipientInputError,
                  recipients: recipients,
                  availableChats: availableChats,
                  rosterItems: rosterItems,
                  databaseSuggestionAddresses: databaseSuggestionAddresses,
                  selfJid: selfJid,
                  selfIdentity: selfIdentity,
                  recipientAddError: recipientAddError,
                  onRecipientAdded: (target) async {
                    final added = await onRecipientAdded(target);
                    if (!added) {
                      return false;
                    }
                    if (field.mounted) {
                      field.didChange(null);
                    }
                    return true;
                  },
                  onRecipientRemoved: (key) {
                    onRecipientRemoved(key);
                    if (field.mounted) {
                      field.didChange(null);
                    }
                  },
                  latestStatuses: latestStatuses,
                  collapsedByDefault: collapsedRecipientsByDefault,
                  suggestionAddresses: suggestionAddresses,
                  suggestionDomains: suggestionDomains,
                  horizontalPadding: presentation.compact
                      ? spacing.s
                      : spacing.m,
                  visibilityLabel: visibilityLabel,
                  tapRegionGroup: tapRegionGroup,
                  editingEnabled: enabled,
                ),
                if (showValidationMessages && field.hasError)
                  Padding(
                    padding: EdgeInsets.only(top: spacing.s),
                    child: Text(
                      field.errorText ?? '',
                      style: textTheme.small.copyWith(
                        color: colors.destructive,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (banner case final Widget banner) ...[
          SizedBox(height: sectionSpacing),
          Padding(padding: horizontalPadding, child: banner),
        ],
        SizedBox(height: sectionSpacing),
        Padding(
          padding: horizontalPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Semantics(
                      label: l10n.draftSubjectSemantics,
                      textField: true,
                      child: LayoutBuilder(
                        builder: (context, constraints) => AxiTextFormField(
                          controller: subjectController,
                          focusNode: subjectFocusNode,
                          readOnly: !enabled,
                          retainInputConnectionOnReadOnly: true,
                          maxLines: 1,
                          padding: context.designMode.isRefined
                              ? null
                              : fieldPadding,
                          textInputAction: TextInputAction.next,
                          onSubmitted: enabled
                              ? (_) => onSubjectSubmitted()
                              : null,
                          leading: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth / 2,
                            ),
                            child: Text(
                              '${l10n.chatSubjectHint}: ',
                              style: textTheme.small.copyWith(
                                color: colors.mutedForeground,
                              ),
                            ),
                          ),
                          trailing: subjectTrailing,
                          groupId: tapRegionGroup,
                        ),
                      ),
                    ),
                  ),
                  if (context.designMode.isRefined &&
                      recipients.canSaveDraft) ...[
                    SizedBox(width: spacing.s),
                    AxiMore(
                      ghost: true,
                      actions: [
                        AxiMenuAction(
                          key: 'duplicate-draft',
                          label: l10n.draftDuplicate,
                          icon: LucideIcons.copy,
                          enabled: canDuplicate,
                          onPressed: canDuplicate ? onDuplicatePressed : null,
                        ),
                      ],
                    ),
                  ],
                  if (!context.designMode.isRefined) ...[
                    SizedBox(width: sectionSpacing),
                    _DraftSendButton(
                      readyToSend: readyToSend,
                      sending: sending,
                      disabledReason: disabledSendReason,
                      onPressed: sending ? null : onSendPressed,
                      contextMenuActions: sending
                          ? const <AxiMenuAction>[]
                          : sendContextMenuActions,
                    ),
                  ],
                ],
              ),
              if (showSendBlockerMessage && sendBlockerMessage != null)
                Padding(
                  padding: EdgeInsets.only(top: spacing.s),
                  child: Text(
                    sendBlockerMessage!,
                    style: textTheme.small.copyWith(color: colors.destructive),
                  ),
                ),
              if (sendErrorMessage case final String message)
                Padding(
                  padding: EdgeInsets.only(top: spacing.s),
                  child: Text(
                    message,
                    style: textTheme.small.copyWith(color: colors.destructive),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: sectionSpacing),
        Padding(
          padding: horizontalPadding,
          child: _DraftAttachmentsSection(
            enabled: enabled,
            loading: loadingAttachments,
            loadingCount: loadingAttachmentCount,
            attachments: attachments,
            addingAttachment: addingAttachment,
            onAddAttachment: onAddAttachment,
            onRetry: onAttachmentRetry,
            onRemove: onAttachmentRemove,
            onAttachmentPressed: onAttachmentPressed,
            onPreview: onAttachmentPreview,
            contextMenuActionsBuilder: pendingAttachmentMenuActionsBuilder,
          ),
        ),
        SizedBox(height: sectionSpacing),
      ],
    );
    final body = Padding(
      padding: horizontalPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inputConstraints = presentation.fillsViewport
              ? BoxConstraints(
                  minHeight: constraints.deflate(fieldPadding!).minHeight,
                )
              : null;
          return Semantics(
            label: l10n.draftMessageSemantics,
            textField: true,
            child: AxiTextFormField(
              controller: bodyController,
              focusNode: bodyFocusNode,
              undoController: bodyUndoController,
              readOnly: !enabled,
              retainInputConnectionOnReadOnly: true,
              minLines: presentation.bodyMinLines,
              maxLines: null,
              padding: fieldPadding,
              constraints: inputConstraints,
              scrollPhysics: presentation.fillsViewport
                  ? const NeverScrollableScrollPhysics()
                  : null,
              textInputAction: TextInputAction.newline,
              placeholder: Text(l10n.draftMessageHint),
              groupId: tapRegionGroup,
            ),
          );
        },
      ),
    );
    final bodyTools = switch (bodyUndoController) {
      final controller? => Padding(
        padding: horizontalPadding,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _DraftBodyUndoButtons(
            controller: controller,
            enabled: enabled,
          ),
        ),
      ),
      null => const SizedBox.shrink(),
    };
    final forwarded = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (forwardedPreview case final Widget preview) ...[
          SizedBox(height: sectionSpacing),
          Padding(padding: horizontalPadding, child: preview),
        ],
      ],
    );
    final suffix = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: sectionSpacing),
        if (context.designMode.isRefined) ...[
          ShadSeparator.horizontal(
            color: context.borderSide.color,
            thickness: context.borderSide.width,
            margin: EdgeInsets.zero,
          ),
          SizedBox(height: spacing.m),
        ],
        Padding(
          padding: horizontalPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showSendingStatus)
                Padding(
                  padding: EdgeInsets.only(bottom: spacing.s),
                  child: Row(
                    children: [
                      AxiProgressIndicator(color: colors.primary),
                      SizedBox(width: smallGap),
                      Expanded(
                        child: Text(
                          l10n.draftSendingStatus,
                          style: textTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              if (onAutosaveChanged != null)
                Padding(
                  padding: EdgeInsets.only(bottom: spacing.s),
                  child: _DraftAutosaveControl(
                    enabled: enabled,
                    autosaveEnabled: autosaveEnabled,
                    autosaveSaving: autosaveSaving,
                    autosaveSaved: showAutosaveHint,
                    autosaveUpdating: autosaveUpdating,
                    onChanged: onAutosaveChanged,
                  ),
                ),
              AxiSeparatedActions(
                leading: [
                  AxiButton(
                    variant: context.designMode.isRefined
                        ? AxiButtonVariant.destructiveGhost
                        : AxiButtonVariant.destructive,
                    padding: context.designMode.isRefined
                        ? EdgeInsets.all(spacing.s)
                        : null,
                    onPressed: canDiscard ? onDiscardPressed : null,
                    child: Text(l10n.draftDiscard),
                  ),
                ],
                trailing: [
                  if (recipients.canSaveDraft && !context.designMode.isRefined)
                    AxiButton.outline(
                      onPressed: canDuplicate ? onDuplicatePressed : null,
                      child: Text(l10n.draftDuplicate),
                    ),
                  if (recipients.canSaveDraft)
                    AxiButton.outline(
                      onPressed: canSave ? onSavePressed : null,
                      child: Text(l10n.draftSave),
                    ),
                  if (context.designMode.isRefined)
                    _DraftSendButton(
                      readyToSend: readyToSend,
                      sending: sending,
                      disabledReason: disabledSendReason,
                      onPressed: sending ? null : onSendPressed,
                      contextMenuActions: sending
                          ? const <AxiMenuAction>[]
                          : sendContextMenuActions,
                    ),
                ],
              ),
              SizedBox(height: sectionSpacing),
            ],
          ),
        ),
      ],
    );
    final Widget composer;
    if (presentation.fillsViewport) {
      composer = _DraftComposerFillLayout(
        minimumHeight: minimumContentHeight!,
        prefix: prefix,
        body: body,
        bodyTools: bodyTools,
        forwarded: forwarded,
        suffix: suffix,
      );
    } else {
      composer = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [prefix, body, bodyTools, forwarded, suffix],
      );
    }
    final attachmentDropEnabled =
        enabled &&
        !sending &&
        !addingAttachment &&
        !loadingAttachments &&
        !attachments.any((attachment) => attachment.isPreparing);
    final content = _DraftTaskDropRegion(
      onTaskDropped: attachmentDropEnabled ? onTaskDropped : null,
      child: composer,
    );
    return AxiAttachmentDropTarget(
      enabled: attachmentDropEnabled,
      onDropped: onAttachmentsDropped,
      child: FocusRegion(
        role: FocusRegionRole.editor,
        label: context.l10n.focusRegionComposer,
        child: content,
      ),
    );
  }
}

class _DraftBodyUndoButtons extends StatelessWidget {
  const _DraftBodyUndoButtons({
    required this.controller,
    required this.enabled,
  });

  final UndoHistoryController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UndoHistoryValue>(
      valueListenable: controller,
      builder: (context, value, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AxiIconButton(
            iconData: Icons.undo_rounded,
            semanticLabel: context.l10n.draftUndo,
            tooltip: context.l10n.commonShortcutTooltip(
              context.l10n.draftUndo,
              context.l10n.calendarShortcutUndo,
            ),
            backgroundColor: context.colorScheme.card,
            borderColor: context.borderSide.color,
            color: enabled && value.canUndo
                ? context.colorScheme.primary
                : context.colorScheme.mutedForeground,
            onPressed: enabled && value.canUndo ? controller.undo : null,
          ),
          SizedBox(width: context.spacing.xs),
          AxiIconButton(
            iconData: Icons.redo_rounded,
            semanticLabel: context.l10n.draftRedo,
            tooltip: context.l10n.commonShortcutTooltip(
              context.l10n.draftRedo,
              context.l10n.calendarShortcutRedo,
            ),
            backgroundColor: context.colorScheme.card,
            borderColor: context.borderSide.color,
            color: enabled && value.canRedo
                ? context.colorScheme.primary
                : context.colorScheme.mutedForeground,
            onPressed: enabled && value.canRedo ? controller.redo : null,
          ),
        ],
      ),
    );
  }
}

class _DraftComposerFillLayout extends MultiChildRenderObjectWidget {
  _DraftComposerFillLayout({
    required double minimumHeight,
    required Widget prefix,
    required Widget body,
    required Widget bodyTools,
    required Widget forwarded,
    required Widget suffix,
  }) : minimumHeight = minimumHeight,
       assert(minimumHeight >= 0),
       super(children: <Widget>[prefix, body, bodyTools, forwarded, suffix]);

  final double minimumHeight;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDraftComposerFillLayout(minimumHeight: minimumHeight);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderDraftComposerFillLayout renderObject,
  ) {
    renderObject.minimumHeight = minimumHeight;
  }
}

class _DraftComposerFillParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderDraftComposerFillLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _DraftComposerFillParentData>,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          _DraftComposerFillParentData
        > {
  _RenderDraftComposerFillLayout({required double minimumHeight})
    : _minimumHeight = minimumHeight;

  double _minimumHeight;

  double get minimumHeight => _minimumHeight;

  set minimumHeight(double value) {
    if (_minimumHeight == value) {
      return;
    }
    _minimumHeight = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _DraftComposerFillParentData) {
      child.parentData = _DraftComposerFillParentData();
    }
  }

  BoxConstraints _constraintsForChild(
    BoxConstraints constraints, {
    double minHeight = 0,
  }) {
    return BoxConstraints(
      minWidth: constraints.minWidth,
      maxWidth: constraints.maxWidth,
      minHeight: minHeight,
      maxHeight: double.infinity,
    );
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final prefix = firstChild;
    final suffix = lastChild;
    if (prefix == null || suffix == null || identical(prefix, suffix)) {
      return constraints.constrain(Size.zero);
    }
    final body = childAfter(prefix);
    final bodyTools = body == null ? null : childAfter(body);
    final forwarded = bodyTools == null ? null : childAfter(bodyTools);
    if (body == null ||
        bodyTools == null ||
        forwarded == null ||
        childAfter(forwarded) != suffix) {
      return constraints.constrain(Size.zero);
    }
    final childConstraints = _constraintsForChild(constraints);
    final prefixSize = prefix.getDryLayout(childConstraints);
    final bodyToolsSize = bodyTools.getDryLayout(childConstraints);
    final forwardedSize = forwarded.getDryLayout(childConstraints);
    final suffixSize = suffix.getDryLayout(childConstraints);
    final targetHeight = math.max(minimumHeight, constraints.minHeight);
    final bodyMinimumHeight = math.max(
      0.0,
      targetHeight -
          prefixSize.height -
          bodyToolsSize.height -
          suffixSize.height,
    );
    final bodySize = body.getDryLayout(
      _constraintsForChild(constraints, minHeight: bodyMinimumHeight),
    );
    return constraints.constrain(
      Size(
        [
          prefixSize,
          bodySize,
          bodyToolsSize,
          forwardedSize,
          suffixSize,
        ].map((size) => size.width).reduce(math.max),
        prefixSize.height +
            bodySize.height +
            bodyToolsSize.height +
            forwardedSize.height +
            suffixSize.height,
      ),
    );
  }

  @override
  void performLayout() {
    final prefix = firstChild;
    final suffix = lastChild;
    assert(prefix != null && suffix != null && !identical(prefix, suffix));
    final body = prefix == null ? null : childAfter(prefix);
    final bodyTools = body == null ? null : childAfter(body);
    final forwarded = bodyTools == null ? null : childAfter(bodyTools);
    assert(
      body != null &&
          suffix != null &&
          !identical(body, suffix) &&
          forwarded != null &&
          childAfter(forwarded) == suffix,
    );
    if (prefix == null ||
        body == null ||
        bodyTools == null ||
        forwarded == null ||
        suffix == null) {
      size = constraints.constrain(Size.zero);
      return;
    }
    final childConstraints = _constraintsForChild(constraints);
    prefix.layout(childConstraints, parentUsesSize: true);
    bodyTools.layout(childConstraints, parentUsesSize: true);
    forwarded.layout(childConstraints, parentUsesSize: true);
    suffix.layout(childConstraints, parentUsesSize: true);
    final targetHeight = math.max(minimumHeight, constraints.minHeight);
    final bodyMinimumHeight = math.max(
      0.0,
      targetHeight -
          prefix.size.height -
          bodyTools.size.height -
          suffix.size.height,
    );
    body.layout(
      _constraintsForChild(constraints, minHeight: bodyMinimumHeight),
      parentUsesSize: true,
    );
    size = constraints.constrain(
      Size(
        [
          prefix,
          body,
          bodyTools,
          forwarded,
          suffix,
        ].map((child) => child.size.width).reduce(math.max),
        prefix.size.height +
            body.size.height +
            bodyTools.size.height +
            forwarded.size.height +
            suffix.size.height,
      ),
    );
    final prefixParentData = prefix.parentData! as _DraftComposerFillParentData;
    final bodyParentData = body.parentData! as _DraftComposerFillParentData;
    final suffixParentData = suffix.parentData! as _DraftComposerFillParentData;
    final bodyToolsParentData =
        bodyTools.parentData! as _DraftComposerFillParentData;
    final forwardedParentData =
        forwarded.parentData! as _DraftComposerFillParentData;
    prefixParentData.offset = Offset.zero;
    bodyParentData.offset = Offset(0, prefix.size.height);
    bodyToolsParentData.offset = Offset(
      0,
      prefix.size.height + body.size.height,
    );
    forwardedParentData.offset = Offset(
      0,
      bodyToolsParentData.offset.dy + bodyTools.size.height,
    );
    suffixParentData.offset = Offset(
      0,
      forwardedParentData.offset.dy + forwarded.size.height,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

class _DraftAutosaveControl extends StatelessWidget {
  const _DraftAutosaveControl({
    required this.enabled,
    required this.autosaveEnabled,
    required this.autosaveSaving,
    required this.autosaveSaved,
    required this.autosaveUpdating,
    required this.onChanged,
  });

  final bool enabled;
  final bool autosaveEnabled;
  final bool autosaveSaving;
  final bool autosaveSaved;
  final bool autosaveUpdating;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(l10n.draftAutosave, style: context.textTheme.muted),
        ),
        if (autosaveSaving || autosaveSaved) ...[
          SizedBox(width: spacing.xs),
          if (autosaveSaving)
            AxiProgressIndicator(
              color: colors.primary,
              semanticsLabel: l10n.draftAutosave,
            )
          else
            Semantics(
              label: l10n.draftAutosaved,
              child: Icon(
                LucideIcons.check,
                color: colors.green,
                size: context.sizing.progressIndicatorSize,
              ),
            ),
        ],
        SizedBox(width: spacing.s),
        AxiSwitch(
          value: autosaveEnabled,
          onChanged: enabled && !autosaveSaving && !autosaveUpdating
              ? onChanged
              : null,
        ),
      ],
    );
  }
}

class _DraftTaskDropRegion extends StatelessWidget {
  const _DraftTaskDropRegion({required this.child, this.onTaskDropped});

  final Widget child;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;

  @override
  Widget build(BuildContext context) {
    final onTaskDropped = this.onTaskDropped;
    if (onTaskDropped == null) {
      return child;
    }
    return _ActiveDraftTaskDropRegion(
      onTaskDropped: onTaskDropped,
      child: child,
    );
  }
}

class _ActiveDraftTaskDropRegion extends StatefulWidget {
  const _ActiveDraftTaskDropRegion({
    required this.child,
    required this.onTaskDropped,
  });

  final Widget child;
  final ValueChanged<CalendarDragPayload> onTaskDropped;

  @override
  State<_ActiveDraftTaskDropRegion> createState() =>
      _ActiveDraftTaskDropRegionState();
}

class _ActiveDraftTaskDropRegionState
    extends State<_ActiveDraftTaskDropRegion> {
  CalendarDragPayload? _hoverPayload;
  Offset? _localPosition;
  final Object _composeTaskDragHoverToken = Object();
  CalendarTaskOffGridDragController? _offGridDragController;

  RenderBox? get _box => context.findRenderObject() as RenderBox?;

  void _setComposeTaskDragHover(bool isHovering) {
    final CalendarTaskOffGridDragController? offGridDragController =
        _offGridDragController;
    if (offGridDragController == null) {
      return;
    }
    offGridDragController.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _composeTaskDragHoverToken,
      isActive: isHovering,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final CalendarTaskOffGridDragController offGridDragController = context
        .read<CalendarTaskOffGridDragController>();
    if (_offGridDragController == offGridDragController) {
      return;
    }
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _composeTaskDragHoverToken,
      isActive: false,
    );
    _offGridDragController = offGridDragController;
    if (_hoverPayload != null) {
      _offGridDragController?.setRegionActive(
        region: CalendarTaskOffGridDragRegion.composeWindow,
        token: _composeTaskDragHoverToken,
        isActive: true,
      );
    }
  }

  void _updateHover(DragTargetDetails<CalendarDragPayload> details) {
    final RenderBox? box = _box;
    final Offset local = box != null
        ? box.globalToLocal(details.offset)
        : details.offset;
    _setComposeTaskDragHover(true);
    setState(() {
      _hoverPayload = details.data;
      _localPosition = local;
    });
  }

  void _handleLeave(CalendarDragPayload? payload) {
    if (_hoverPayload == null) {
      return;
    }
    _setComposeTaskDragHover(false);
    setState(() {
      _hoverPayload = null;
      _localPosition = null;
    });
  }

  void _handleDrop(DragTargetDetails<CalendarDragPayload> details) {
    widget.onTaskDropped(details.data);
    _handleLeave(details.data);
  }

  @override
  void dispose() {
    _setComposeTaskDragHover(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final borderRadius = context.radius;
    final borderWidth = context.borderSide.width;
    final hoverAlpha = context.motion.tapHoverAlpha;
    final animationDuration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    return DragTarget<CalendarDragPayload>(
      hitTestBehavior: HitTestBehavior.translucent,
      onWillAcceptWithDetails: (details) {
        _updateHover(details);
        return true;
      },
      onMove: _updateHover,
      onAcceptWithDetails: _handleDrop,
      onLeave: _handleLeave,
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty || _hoverPayload != null;
        final payload = _hoverPayload;
        final Offset? anchor = _localPosition;
        final RenderBox? box = _box;
        final Size? regionSize = box?.size;
        final Widget highlight = AnimatedContainer(
          duration: animationDuration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            border: Border.all(
              color: hovering ? colors.primary : Colors.transparent,
              width: borderWidth,
            ),
            borderRadius: borderRadius,
            color: hovering
                ? colors.primary.withValues(alpha: hoverAlpha)
                : null,
          ),
          child: widget.child,
        );
        if (payload == null || anchor == null || regionSize == null) {
          return highlight;
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            highlight,
            _TaskDragGhostOverlay(
              payload: payload,
              anchor: anchor,
              regionSize: regionSize,
            ),
          ],
        );
      },
    );
  }
}

class _TaskDragGhostOverlay extends StatelessWidget {
  const _TaskDragGhostOverlay({
    required this.payload,
    required this.anchor,
    required this.regionSize,
  });

  final CalendarDragPayload payload;
  final Offset anchor;
  final Size regionSize;

  Size _ghostSize(BuildContext context) {
    final sizing = context.sizing;
    final spacing = context.spacing;
    final double defaultGhostWidth = sizing.menuMaxWidth;
    final double defaultGhostHeight = sizing.listButtonHeight + spacing.s;
    final double minGhostWidth = sizing.menuMaxWidth - spacing.l;
    final double maxGhostWidth = sizing.dialogMaxWidth;
    final double minGhostHeight = sizing.listButtonHeight + spacing.xs;
    final double maxGhostHeight = sizing.listButtonHeight * 4;
    final double width = payload.sourceBounds?.width ?? defaultGhostWidth;
    final double height = payload.sourceBounds?.height ?? defaultGhostHeight;
    return Size(
      width.clamp(minGhostWidth, maxGhostWidth),
      height.clamp(minGhostHeight, maxGhostHeight),
    );
  }

  Offset _ghostOffset(BuildContext context, Size ghostSize) {
    const double pointerClampPadding = 0.125;
    const double centerFraction = 0.5;
    final double pointerFraction =
        (payload.pointerNormalizedX ?? centerFraction)
            .clamp(0.0, 1.0)
            .toDouble();
    final double pointerOffsetY =
        (payload.pointerOffsetY ?? (ghostSize.height / 2))
            .clamp(0.0, ghostSize.height)
            .toDouble();
    double left = anchor.dx - (ghostSize.width * pointerFraction);
    double top = anchor.dy - pointerOffsetY;
    final double minLeft = -ghostSize.width * pointerClampPadding;
    final double maxLeft =
        regionSize.width - (ghostSize.width * (1 - pointerClampPadding));
    final double minTop = -ghostSize.height * pointerClampPadding;
    final double maxTop =
        regionSize.height - (ghostSize.height * pointerClampPadding);
    left = left.clamp(minLeft, maxLeft);
    top = top.clamp(minTop, maxTop);
    return Offset(left, top);
  }

  @override
  Widget build(BuildContext context) {
    final Size ghostSize = _ghostSize(context);
    final Offset offset = _ghostOffset(context, ghostSize);
    return Positioned(
      left: offset.dx,
      top: offset.dy,
      child: IgnorePointer(
        child: _DraftTaskDragGhost(payload: payload, size: ghostSize),
      ),
    );
  }
}

class _DraftTaskDragGhost extends StatelessWidget {
  const _DraftTaskDragGhost({required this.payload, required this.size});

  final CalendarDragPayload payload;
  final Size size;

  String _timingLabel(BuildContext context) {
    final CalendarTask task = payload.snapshot;
    final DateTime? start = task.scheduledTime;
    final DateTime? deadline = task.deadline;
    if (start != null) {
      return TimeFormatter.formatFriendlyDateTime(context.l10n, start);
    }
    if (deadline != null) {
      return context.l10n.draftTaskDue(
        TimeFormatter.formatFriendlyDateTime(context.l10n, deadline),
      );
    }
    return context.l10n.draftTaskNoSchedule;
  }

  @override
  Widget build(BuildContext context) {
    final CalendarTask task = payload.snapshot;
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final l10n = context.l10n;
    final String title = task.title.trim().isEmpty
        ? l10n.draftTaskUntitled
        : task.title.trim();
    final String? description = task.description?.trim().isNotEmpty == true
        ? task.description!.trim()
        : null;
    final borderRadius = context.radius;
    final shadowColor = colors.foreground.withValues(
      alpha: context.motion.tapSplashAlpha,
    );
    return Material(
      color: Colors.transparent,
      elevation: 0,
      borderRadius: borderRadius,
      child: Container(
        width: size.width,
        constraints: BoxConstraints(minHeight: size.height),
        padding: EdgeInsets.all(spacing.m),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: borderRadius,
          border: Border.all(
            color: colors.primary,
            width: context.borderSide.width,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: context.sizing.modalShadowBlur,
              offset: Offset(0, context.sizing.modalShadowOffsetY),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.small.copyWith(color: colors.foreground),
            ),
            SizedBox(height: spacing.s),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.calendarClock,
                  size: context.sizing.menuItemIconSize,
                  color: colors.primary,
                ),
                SizedBox(width: spacing.s),
                Flexible(
                  child: Text(
                    _timingLabel(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.muted.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
              ],
            ),
            if (description != null) ...[
              SizedBox(height: spacing.s),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.muted.copyWith(color: colors.mutedForeground),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DraftSendButton extends StatelessWidget {
  const _DraftSendButton({
    required this.readyToSend,
    required this.sending,
    this.disabledReason,
    required this.onPressed,
    required this.contextMenuActions,
  });

  final bool readyToSend;
  final bool sending;
  final String? disabledReason;
  final VoidCallback? onPressed;
  final List<AxiMenuAction> contextMenuActions;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final disabledColor = colors.mutedForeground;
    final iconColor = readyToSend && !sending ? colors.primary : disabledColor;
    final tooltip = sending
        ? l10n.draftSendingEllipsis
        : disabledReason ?? l10n.commonSend;
    return AxiActionContextMenuRegion(
      actions: sending ? const <AxiMenuAction>[] : contextMenuActions,
      child: context.designMode.isRefined
          ? AxiButton.primary(
              tooltip: tooltip,
              disabledReason: sending ? null : disabledReason,
              onPressed: readyToSend && !sending ? onPressed : null,
              loading: sending,
              leading: Icon(
                LucideIcons.send,
                size: context.sizing.menuItemIconSize,
              ),
              child: Text(l10n.commonSend),
            )
          : _DraftComposerIconButton(
              tooltip: tooltip,
              disabledReason: sending ? null : disabledReason,
              icon: LucideIcons.send,
              onPressed: readyToSend && !sending ? onPressed : null,
              loading: sending,
              iconColorOverride: iconColor,
            ),
    );
  }
}

class _DraftAttachmentsSection extends StatelessWidget {
  const _DraftAttachmentsSection({
    required this.enabled,
    required this.loading,
    required this.loadingCount,
    required this.attachments,
    required this.addingAttachment,
    required this.onAddAttachment,
    required this.onRetry,
    required this.onRemove,
    required this.onAttachmentPressed,
    required this.onPreview,
    required this.contextMenuActionsBuilder,
  });

  final bool enabled;
  final bool loading;
  final int loadingCount;
  final bool addingAttachment;
  final List<PendingAttachment> attachments;
  final Future<void> Function()? onAddAttachment;
  final ValueChanged<PendingAttachment> onRetry;
  final ValueChanged<String> onRemove;
  final ValueChanged<PendingAttachment> onAttachmentPressed;
  final Future<void> Function(PendingAttachment) onPreview;
  final List<AxiMenuAction> Function(PendingAttachment pending)?
  contextMenuActionsBuilder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final attachmentCount = loading ? loadingCount : attachments.length;

    List<AxiMenuAction> defaultMenuActions(PendingAttachment pending) {
      return <AxiMenuAction>[
        if (pending.status == PendingAttachmentStatus.failed)
          AxiMenuAction(
            key: (pending.id, 'retry'),
            label: l10n.chatAttachmentRetry,
            icon: LucideIcons.refreshCcw,
            onPressed: () => onRetry(pending),
          ),
        AxiMenuAction(
          key: (pending.id, 'preview'),
          label: l10n.draftAttachmentPreview,
          icon: LucideIcons.eye,
          onPressed: () => onPreview(pending),
        ),
        AxiMenuAction(
          key: (pending.id, 'remove'),
          label: l10n.draftRemoveAttachment,
          icon: LucideIcons.trash2,
          destructive: true,
          onPressed: () => onRemove(pending.id),
        ),
      ];
    }

    Widget? body;
    if (loading) {
      body = Semantics(
        container: true,
        label: l10n.accessibilityLoadingLabel,
        role: SemanticsRole.loadingSpinner,
        child: PendingAttachmentSkeletonList(count: attachmentCount),
      );
    } else if (attachments.isNotEmpty) {
      body = PendingAttachmentList(
        enabled: enabled,
        attachments: attachments,
        onRetry: onRetry,
        onRemove: onRemove,
        onPressed: onAttachmentPressed,
        contextMenuActionsBuilder:
            contextMenuActionsBuilder ?? defaultMenuActions,
      );
    } else {
      body = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.draftAttachmentsLabel,
                style: context.textTheme.p,
              ),
            ),
            SizedBox(width: context.spacing.xs),
            Text(
              '${l10n.commonBulletSymbol}$attachmentCount',
              style: context.textTheme.muted,
            ),
            SizedBox(width: context.spacing.xs),
            _DraftComposerIconButton(
              tooltip: l10n.draftAddAttachment,
              icon: LucideIcons.paperclip,
              loading: addingAttachment,
              onPressed: enabled && !loading && !addingAttachment
                  ? onAddAttachment
                  : null,
            ),
          ],
        ),
        if (body != null) ...[SizedBox(height: context.spacing.s), body],
      ],
    );
  }
}

class _DraftComposerIconButton extends StatelessWidget {
  const _DraftComposerIconButton({
    required this.tooltip,
    required this.icon,
    this.onPressed,
    this.disabledReason,
    this.loading = false,
    this.iconColorOverride,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? disabledReason;
  final bool loading;
  final Color? iconColorOverride;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final enabled = onPressed != null;
    final iconColor =
        iconColorOverride ??
        (enabled ? colors.foreground : colors.mutedForeground);
    return AxiIconButton(
      iconData: icon,
      tooltip: tooltip,
      semanticLabel: tooltip,
      onPressed: onPressed,
      disabledReason: disabledReason,
      loading: loading,
      color: iconColor,
      backgroundColor: colors.card,
      borderColor: context.borderSide.color,
      borderWidth: context.borderSide.width,
      cornerRadius: context.radii.squircle,
      buttonSize: sizing.iconButtonSize,
      tapTargetSize: sizing.iconButtonTapTarget,
      iconSize: sizing.iconButtonIconSize,
    );
  }
}
