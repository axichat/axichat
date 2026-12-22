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
import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/chat/view/composer/pending_attachment_list.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum DraftComposerPresentation {
  embedded,
  standalone,
  standaloneMobile;

  bool get compact => this != embedded;

  bool get fillsViewport => this == standaloneMobile;
}

class DraftComposerView extends StatelessWidget {
  const DraftComposerView({
    super.key,
    required this.enabled,
    required this.recipients,
    required this.availableChats,
    required this.rosterItems,
    required this.databaseSuggestionAddresses,
    required this.selfIdentity,
    required this.latestStatuses,
    required this.collapsedRecipientsByDefault,
    required this.suggestionAddresses,
    required this.suggestionDomains,
    required this.recipientAddError,
    required this.onRecipientAdded,
    required this.onRecipientRemoved,
    required this.subjectController,
    required this.subjectFocusNode,
    required this.bodyController,
    required this.bodyFocusNode,
    required this.onSubjectSubmitted,
    required this.loadingAttachments,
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
    this.onValidate,
    this.validationMessage,
    this.pendingRecipient = false,
    this.failureType,
    required this.sendErrorMessage,
    required this.showAutosaveHint,
    required this.canDiscard,
    required this.canSave,
    required this.onDiscardPressed,
    required this.onSavePressed,
    this.selfJid,
    this.deliveryModes = const {},
    this.deliveryMode,
    this.onDeliveryModeChanged,
    this.movingRecipients = false,
    this.onMoveAll,
    this.onRecipientMoved,
    this.recipientBarKey,
    this.onRecipientInputChanged,
    this.recipientInputController,
    this.recipientInputFocusNode,
    this.xmppRecipientInputController,
    this.xmppRecipientInputFocusNode,
    this.bodyUndoController,
    this.forwardedPreview,
    this.loadingAttachmentCount = 0,
    this.autosaveEnabled = false,
    this.autosaveSaving = false,
    this.autosaveError,
    this.saveError,
    this.autosaveUpdating = false,
    this.onAutosaveChanged,
    this.saving = false,
    this.canDuplicate = false,
    this.onDuplicatePressed,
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
  final FutureOr<bool> Function(String address, MessageTransport transport)
  onRecipientAdded;
  final Set<RecipientDeliveryMode> deliveryModes;
  final RecipientDeliveryMode? deliveryMode;
  final ValueChanged<RecipientDeliveryMode>? onDeliveryModeChanged;
  final bool movingRecipients;
  final Future<bool> Function(MessageTransport)? onMoveAll;
  final Future<bool> Function(ComposerRecipient, MessageTransport)?
  onRecipientMoved;
  final ValueChanged<String> onRecipientRemoved;
  final Key? recipientBarKey;
  final VoidCallback? onRecipientInputChanged;
  final TextEditingController? recipientInputController;
  final FocusNode? recipientInputFocusNode;
  final TextEditingController? xmppRecipientInputController;
  final FocusNode? xmppRecipientInputFocusNode;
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
  final VoidCallback? onValidate;
  final String? validationMessage;
  final bool pendingRecipient;
  final DraftSendFailureType? failureType;
  final String? sendErrorMessage;
  final bool showAutosaveHint;
  final bool autosaveEnabled;
  final bool autosaveSaving;
  final String? autosaveError;
  final String? saveError;
  final bool autosaveUpdating;
  final ValueChanged<bool>? onAutosaveChanged;
  final bool canDiscard;
  final bool canSave;
  final bool saving;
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
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final horizontalPadding = EdgeInsets.symmetric(
      horizontal: presentation.compact ? spacing.s : spacing.m,
    );
    final sectionSpacing = presentation.compact ? spacing.s : spacing.m;
    final fieldPadding = EdgeInsets.symmetric(
      horizontal: recipientHeaderTextInset(context),
      vertical: spacing.s,
    );
    final onAutosaveChanged = this.onAutosaveChanged;

    final panel = presentation == DraftComposerPresentation.standalone;
    final sendButton = _DraftSendButton(
      readyToSend: readyToSend,
      sending: sending,
      disabledReason: disabledSendReason,
      onPressed: readyToSend ? onSendPressed : onValidate,
    );
    final errorPadding = horizontalPadding + fieldPadding.copyWith(bottom: 0);
    final pendingInGroup =
        pendingRecipient && deliveryMode == RecipientDeliveryMode.mixed;
    final feedback = FormField<void>(
      key: pendingInGroup && recipientInputController != null
          ? GlobalObjectKey(recipientInputController!)
          : ValueKey(validationMessage),
      validator: (_) => validationMessage,
      builder: (field) {
        final error = field.errorText ?? sendErrorMessage;
        if (error == null) return const SizedBox.shrink();
        return Semantics(
          liveRegion: true,
          child: Padding(
            padding: pendingInGroup
                ? EdgeInsetsDirectional.only(start: fieldPadding.left)
                : errorPadding,
            child: AxiErrorText(error),
          ),
        );
      },
    );
    Widget? recipientError,
        subjectError,
        attachmentError,
        bodyError,
        forwardError;
    switch (failureType) {
      case DraftSendFailureType.emailSubjectTooLong:
        subjectError = feedback;
      case DraftSendFailureType.attachmentUploadFailed:
        attachmentError = feedback;
      case DraftSendFailureType.noContent ||
          DraftSendFailureType.xmppContentTooLong:
        bodyError = feedback;
      case DraftSendFailureType.forwardDownloadRequired:
        forwardError = feedback;
      default:
        recipientError = feedback;
    }
    final prefix = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        RecipientChipsBar(
          key: recipientBarKey,
          onInputChanged: onRecipientInputChanged,
          pendingInputFeedback: pendingInGroup ? recipientError : null,
          presentation: RecipientChipsBarPresentation.form,
          inputController: recipientInputController,
          inputFocusNode: recipientInputFocusNode,
          recipients: recipients,
          availableChats: availableChats,
          rosterItems: rosterItems,
          databaseSuggestionAddresses: databaseSuggestionAddresses,
          selfJid: selfJid,
          selfIdentity: selfIdentity,
          recipientAddError: recipientAddError,
          deliveryModes: deliveryModes,
          deliveryMode: deliveryMode,
          onDeliveryModeChanged: onDeliveryModeChanged,
          onMoveAll: onMoveAll,
          onRecipientMoved: onRecipientMoved,
          xmppInputController: xmppRecipientInputController,
          xmppInputFocusNode: xmppRecipientInputFocusNode,
          onAddressWithTransportAdded: onRecipientAdded,
          onRecipientRemoved: onRecipientRemoved,
          latestStatuses: latestStatuses,
          collapsedByDefault: collapsedRecipientsByDefault,
          suggestionAddresses: suggestionAddresses,
          suggestionDomains: suggestionDomains,
          horizontalPadding: presentation.compact ? spacing.s : spacing.m,
          showEmailDeliveryInfo: true,
          emailDeliveryInfoTapRegionGroup: tapRegionGroup,
          tapRegionGroup: presentation.compact ? tapRegionGroup : null,
          editingEnabled: enabled && !movingRecipients,
        ),
        if (!pendingInGroup) ?recipientError,
        if (banner case final Widget banner) banner,
        SizedBox(height: spacing.m),
        Padding(
          key: ObjectKey(subjectController),
          padding: horizontalPadding,
          child: Row(
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: context.sizing.iconButtonSize,
                  ),
                  child: Semantics(
                    label: l10n.draftSubjectSemantics,
                    textField: true,
                    child: LayoutBuilder(
                      builder: (_, constraints) => AxiInput(
                        controller: subjectController,
                        focusNode: subjectFocusNode,
                        style: textTheme.fieldInput,
                        crossAxisAlignment: .center,
                        readOnly: !enabled,
                        retainInputConnectionOnReadOnly: true,
                        maxLines: 1,
                        padding: .symmetric(horizontal: fieldPadding.left),
                        textInputAction: .next,
                        onSubmitted: enabled
                            ? (_) => onSubjectSubmitted()
                            : null,
                        leading: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth / 2,
                          ),
                          child: Text(
                            '${l10n.chatSubjectHint}:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.fieldLabelSecondary,
                          ),
                        ),
                        trailing: subjectTrailing,
                        groupId: tapRegionGroup,
                      ),
                    ),
                  ),
                ),
              ),
              if (!panel) ...[SizedBox(width: spacing.s), sendButton],
            ],
          ),
        ),
        ?subjectError,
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
        ?attachmentError,
        SizedBox(height: sectionSpacing),
      ],
    );
    final body = Padding(
      padding: horizontalPadding,
      child: Semantics(
        label: l10n.draftMessageSemantics,
        textField: true,
        child: LayoutBuilder(
          builder: (_, bounds) => AxiTextFormField(
            variant: AxiInputVariant.ghost,
            constraints: panel
                ? BoxConstraints.tightFor(
                    height: math.max(0, bounds.maxHeight - spacing.s * 2),
                  )
                : null,
            controller: bodyController,
            focusNode: bodyFocusNode,
            undoController: bodyUndoController,
            readOnly: !enabled,
            retainInputConnectionOnReadOnly: true,
            expands: panel,
            minLines: panel ? null : 2,
            maxLines: null,
            padding: fieldPadding,
            scrollPhysics: presentation.fillsViewport
                ? const NeverScrollableScrollPhysics()
                : null,
            textInputAction: .newline,
            placeholder: Text(l10n.draftMessageHint),
            groupId: tapRegionGroup,
          ),
        ),
      ),
    );
    final bodyTools = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?bodyError,
        if (bodyUndoController case final controller?)
          Padding(
            padding: horizontalPadding,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _DraftBodyUndoButtons(
                controller: controller,
                enabled: enabled,
              ),
            ),
          ),
      ],
    );
    final forwarded = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        if (forwardedPreview case final Widget preview) ...[
          SizedBox(height: sectionSpacing),
          Padding(padding: horizontalPadding, child: preview),
        ],
        ?forwardError,
      ],
    );
    final suffix = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        SizedBox(height: sectionSpacing),
        ShadSeparator.horizontal(
          color: context.borderSide.color,
          thickness: context.borderSide.width,
          margin: EdgeInsets.zero,
        ),
        SizedBox(height: spacing.m),
        Padding(
          padding: horizontalPadding,
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              AxiSeparatedActions(
                leading: [
                  if (onAutosaveChanged != null)
                    AxiSwitch(
                      value: autosaveEnabled,
                      enabled: enabled && !autosaveSaving && !autosaveUpdating,
                      label: Semantics(
                        liveRegion: true,
                        child: IndexedStack(
                          alignment: AlignmentDirectional.centerStart,
                          index: autosaveSaving
                              ? 1
                              : showAutosaveHint
                              ? 2
                              : 0,
                          children: [
                            if (autosaveError case final message?)
                              DraftSaveErrorStatus(message: message)
                            else
                              Text(
                                l10n.draftAutosave,
                                style: textTheme.metadata,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            for (final label in [
                              l10n.draftAutosaving,
                              l10n.draftAutosaved,
                            ])
                              Text(
                                label,
                                style: textTheme.metadata,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      onChanged: onAutosaveChanged,
                    ),
                ],
                trailing: [
                  AxiMore(
                    preserveTextInputFocus: true,
                    anchor: ShadAnchorAuto(
                      targetAnchor: AlignmentDirectional.topStart,
                      followerAnchor: AlignmentDirectional.topEnd,
                      offset: Offset(0, -spacing.xs),
                    ),
                    actions: [
                      if (recipients.canSaveDraft)
                        AxiMenuAction(
                          key: 'duplicate-draft',
                          label: l10n.draftDuplicate,
                          icon: LucideIcons.copy,
                          enabled: canDuplicate,
                          onPressed: canDuplicate ? onDuplicatePressed : null,
                        ),
                      AxiMenuAction(
                        key: 'discard-draft',
                        label: l10n.draftDiscard,
                        icon: LucideIcons.trash2,
                        destructive: true,
                        enabled: canDiscard,
                        onPressed: canDiscard ? onDiscardPressed : null,
                      ),
                    ],
                  ),
                  if (recipients.canSaveDraft)
                    AxiButton.outline(
                      size: AxiButtonSize.toolbar,
                      loading: saving,
                      tooltip: saveError,
                      leading: saveError == null
                          ? null
                          : Icon(
                              LucideIcons.triangleAlert,
                              size: context.sizing.menuItemIconSize,
                              color: context.colorScheme.destructive,
                            ),
                      onPressed: canSave ? onSavePressed : null,
                      child: Text(l10n.commonSave),
                    ),
                  if (panel) sendButton,
                ],
              ),
              SizedBox(height: spacing.s),
            ],
          ),
        ),
      ],
    );
    final Widget editor = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [prefix, body, bodyTools, forwarded],
    );
    final Widget composer;
    if (panel) {
      composer = Column(
        children: [
          Expanded(
            child: CustomScrollView(
              primary: false,
              slivers: [
                SliverToBoxAdapter(child: prefix),
                SliverLayoutBuilder(
                  builder: (context, constraints) => SliverToBoxAdapter(
                    child: SizedBox(
                      height: math.max(
                        context.sizing.inputHeight * 2,
                        constraints.viewportMainAxisExtent -
                            constraints.precedingScrollExtent -
                            context.sizing.iconButtonTapTarget,
                      ),
                      child: body,
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: bodyTools),
                SliverToBoxAdapter(child: forwarded),
              ],
            ),
          ),
          suffix,
        ],
      );
    } else if (presentation.fillsViewport) {
      composer = SizedBox(
        height: minimumContentHeight,
        child: AxiPinnedScrollView(
          fillViewport: true,
          bodyViewportOverlay: const Stack(
            fit: StackFit.expand,
            children: [_DraftOperationViewport(), AxiSnackBarViewport()],
          ),
          header: const SizedBox.shrink(),
          body: editor,
          footer: suffix,
        ),
      );
    } else {
      composer = Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [editor, suffix],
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

class DraftSaveErrorStatus extends StatelessWidget {
  const DraftSaveErrorStatus({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: message,
      child: AxiTooltip(
        builder: (_) => Text(message),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.triangleAlert,
              size: context.sizing.menuItemIconSize,
              color: context.colorScheme.destructive,
            ),
            SizedBox(width: context.spacing.xs),
            Flexible(
              child: Text(
                context.l10n.draftAutosave,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.metadata.copyWith(
                  color: context.colorScheme.destructive,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DraftOperationViewport extends StatelessWidget {
  const _DraftOperationViewport();

  @override
  Widget build(BuildContext context) {
    final surfaces = AxiSurfaceScope.maybeControllerOf(context);
    if (surfaces == null) {
      return const MessageOperationOverlayAnchor.page(child: SizedBox.expand());
    }
    return ValueListenableBuilder<bool>(
      valueListenable: surfaces.canPopNotifier,
      builder: (_, unobstructed, _) => Align(
        alignment: Alignment.bottomLeft,
        child: MessageOperationOverlayAnchor.page(
          child: unobstructed
              ? const SizedBox.expand()
              : const SizedBox.shrink(),
        ),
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
    final mobile = context.isMobilePlatform;
    final variant = mobile
        ? AxiIconButtonVariant.primary
        : AxiIconButtonVariant.ghost;
    return ValueListenableBuilder<UndoHistoryValue>(
      valueListenable: controller,
      builder: (context, value, _) => Row(
        mainAxisSize: .min,
        children: [
          AxiIconButton.raw(
            variant: variant,
            iconData: Icons.undo_rounded,
            semanticLabel: context.l10n.draftUndo,
            tooltip: context.l10n.commonShortcutTooltip(
              context.l10n.draftUndo,
              context.l10n.calendarShortcutUndo,
            ),
            borderColor: mobile ? context.borderSide.color : null,
            color: enabled && value.canUndo
                ? context.colorScheme.primary
                : context.colorScheme.mutedForeground,
            onPressed: enabled && value.canUndo ? controller.undo : null,
          ),
          SizedBox(width: context.spacing.xs),
          AxiIconButton.raw(
            variant: variant,
            iconData: Icons.redo_rounded,
            semanticLabel: context.l10n.draftRedo,
            tooltip: context.l10n.commonShortcutTooltip(
              context.l10n.draftRedo,
              context.l10n.calendarShortcutRedo,
            ),
            borderColor: mobile ? context.borderSide.color : null,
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

class _DraftTaskDropRegion extends StatefulWidget {
  const _DraftTaskDropRegion({required this.child, this.onTaskDropped});

  final Widget child;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;

  @override
  State<_DraftTaskDropRegion> createState() => _DraftTaskDropRegionState();
}

class _DraftTaskDropRegionState extends State<_DraftTaskDropRegion> {
  CalendarDragPayload? _hoverPayload;
  Offset? _localPosition;
  final Object _composeTaskDragHoverToken = Object();
  CalendarTaskOffGridDragController? _offGridDragController;

  RenderBox? get _box => context.findRenderObject() as RenderBox?;

  void _setComposeTaskDragHover(bool isHovering) {
    final offGridDragController = _offGridDragController;
    if (offGridDragController == null) {
      return;
    }
    offGridDragController.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _composeTaskDragHoverToken,
      isActive: isHovering,
    );
  }

  void _updateHover(DragTargetDetails<CalendarDragPayload> details) {
    if (widget.onTaskDropped == null) {
      _handleLeave(details.data);
      return;
    }
    final offGridDragController = context
        .read<CalendarTaskOffGridDragController>();
    if (_offGridDragController != offGridDragController) {
      _setComposeTaskDragHover(false);
      _offGridDragController = offGridDragController;
    }
    final box = _box;
    final local = box != null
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
    widget.onTaskDropped?.call(details.data);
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
    final active = AxiRouteVisibility.isInteractiveOf(context);
    return DragTarget<CalendarDragPayload>(
      onWillAcceptWithDetails: (details) {
        if (!active || widget.onTaskDropped == null) {
          return false;
        }
        _updateHover(details);
        return true;
      },
      onMove: active ? _updateHover : null,
      onAcceptWithDetails: active
          ? _handleDrop
          : (details) => _handleLeave(details.data),
      onLeave: _handleLeave,
      builder: (_, candidates, _) {
        final hovering =
            widget.onTaskDropped != null &&
            (candidates.isNotEmpty || _hoverPayload != null);
        final payload = widget.onTaskDropped == null ? null : _hoverPayload;
        final anchor = _localPosition;
        final box = _box;
        final regionSize = box?.size;
        final Widget highlight = AnimatedContainer(
          duration: animationDuration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            color: hovering
                ? colors.primary.withValues(alpha: hoverAlpha)
                : null,
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.all(
              color: hovering ? colors.primary : Colors.transparent,
              width: borderWidth,
            ),
            borderRadius: borderRadius,
          ),
          child: widget.child,
        );
        return Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            highlight,
            if (payload != null && anchor != null && regionSize != null)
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
    final defaultGhostWidth = sizing.menuMaxWidth;
    final defaultGhostHeight = sizing.listButtonHeight + spacing.s;
    final minGhostWidth = sizing.menuMaxWidth - spacing.l;
    final maxGhostWidth = sizing.dialogMaxWidth;
    final minGhostHeight = sizing.listButtonHeight + spacing.xs;
    final maxGhostHeight = sizing.listButtonHeight * 4;
    final width = payload.sourceBounds?.width ?? defaultGhostWidth;
    final height = payload.sourceBounds?.height ?? defaultGhostHeight;
    return Size(
      width.clamp(minGhostWidth, maxGhostWidth),
      height.clamp(minGhostHeight, maxGhostHeight),
    );
  }

  Offset _ghostOffset(BuildContext context, Size ghostSize) {
    const pointerClampPadding = 0.125;
    const centerFraction = 0.5;
    final pointerFraction = (payload.pointerNormalizedX ?? centerFraction)
        .clamp(0.0, 1.0)
        .toDouble();
    final pointerOffsetY = (payload.pointerOffsetY ?? (ghostSize.height / 2))
        .clamp(0.0, ghostSize.height)
        .toDouble();
    var left = anchor.dx - (ghostSize.width * pointerFraction);
    var top = anchor.dy - pointerOffsetY;
    final minLeft = -ghostSize.width * pointerClampPadding;
    final maxLeft =
        regionSize.width - (ghostSize.width * (1 - pointerClampPadding));
    final minTop = -ghostSize.height * pointerClampPadding;
    final maxTop = regionSize.height - (ghostSize.height * pointerClampPadding);
    left = left.clamp(minLeft, maxLeft);
    top = top.clamp(minTop, maxTop);
    return Offset(left, top);
  }

  @override
  Widget build(BuildContext context) {
    final ghostSize = _ghostSize(context);
    final offset = _ghostOffset(context, ghostSize);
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
    final task = payload.snapshot.inDisplayTimeZone(context.displayTimeZone);
    final start = task.scheduledTime;
    final deadline = task.deadline;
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
    final task = payload.snapshot;
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final l10n = context.l10n;
    final title = task.title.trim().isEmpty
        ? l10n.draftTaskUntitled
        : task.title.trim();
    final description = task.description?.trim().isNotEmpty == true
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
        padding: .all(spacing.m),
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
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.small.copyWith(color: colors.foreground),
            ),
            SizedBox(height: spacing.s),
            Row(
              mainAxisSize: .min,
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
    required this.onPressed,
    this.disabledReason,
  });

  final bool readyToSend;
  final bool sending;
  final String? disabledReason;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final disabledColor = colors.mutedForeground;
    final iconColor = readyToSend && !sending ? colors.primary : disabledColor;
    final tooltip = sending
        ? l10n.draftSendingEllipsis
        : disabledReason ?? l10n.commonSend;
    return AxiIconButton(
      tooltip: tooltip,
      semanticLabel: tooltip,
      disabledReason: sending ? null : disabledReason,
      iconData: LucideIcons.send,
      onPressed: sending ? null : onPressed,
      loading: sending,
      color: iconColor,
      borderColor: context.borderSide.color,
      borderWidth: context.borderSide.width,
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
    final addAttachment = enabled && !loading && !addingAttachment
        ? onAddAttachment
        : null;

    List<AxiMenuAction> defaultMenuActions(PendingAttachment pending) {
      return <AxiMenuAction>[
        if (pending.status == PendingAttachmentStatus.failed)
          AxiMenuAction(
            key: (pending.id, 'retry'),
            label: l10n.chatAttachmentRetry,
            description: pending.errorMessage?.label(l10n),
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
      crossAxisAlignment: .start,
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: recipientHeaderTextInset(context),
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        l10n.draftAttachmentsLabel,
                        style: context.textTheme.fieldLabelSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: context.spacing.xs),
                    Text(
                      '${l10n.commonBulletSymbol}$attachmentCount',
                      style: context.textTheme.metadata,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: context.spacing.xs),
            AxiIconButton.raw(
              variant: AxiIconButtonVariant.toolbar(context),
              tooltip: l10n.draftAddAttachment,
              semanticLabel: l10n.draftAddAttachment,
              iconData: LucideIcons.paperclip,
              backgroundColor: context.isMobilePlatform
                  ? context.colorScheme.card
                  : null,
              color: addAttachment != null
                  ? context.colorScheme.foreground
                  : context.colorScheme.mutedForeground,
              loading: addingAttachment,
              onPressed: addAttachment,
            ),
          ],
        ),
        if (body != null) ...[SizedBox(height: context.spacing.s), body],
      ],
    );
  }
}
