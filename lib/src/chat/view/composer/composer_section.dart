// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

class _ComposerModeTransition extends StatelessWidget {
  const _ComposerModeTransition({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      reverseDuration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            ...previousChildren,
            if (currentChild case final Widget current) current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        final curved = context.reduceOrnamentalMotion
            ? const AlwaysStoppedAnimation<double>(1)
            : CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
        final scale = Tween<double>(begin: 0.97, end: 1).animate(curved);
        return FadeTransition(
          opacity: curved,
          child: SizeTransition(
            sizeFactor: curved,
            alignment: AlignmentDirectional.bottomStart,
            child: ScaleTransition(
              scale: scale,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _InlineExpandedDraftComposerSection extends StatefulWidget {
  const _InlineExpandedDraftComposerSection({
    super.key,
    required this.enabled,
    required this.controller,
    required this.recipients,
    required this.availableChats,
    required this.latestStatuses,
    required this.pendingAttachments,
    required this.selfJid,
    this.sendingFromAddress,
    this.onSelectAccount,
    required this.selfIdentity,
    required this.tapRegionGroup,
    required this.hasDraftContent,
    required this.hasTrackedDraft,
    required this.sendBlocker,
    required this.sendEnabled,
    required this.sending,
    required this.actionsEnabled,
    required this.addingAttachment,
    required this.onTextChanged,
    required this.onSubjectChanged,
    required this.onMinimize,
    required this.onRecipientAdded,
    this.deliveryModes = const {},
    this.deliveryMode,
    this.onDeliveryModeChanged,
    this.onRecipientMoved,
    required this.onRecipientRemoved,
    required this.onAddAttachment,
    this.onAttachmentsDropped,
    required this.onAttachmentRetry,
    required this.onAttachmentRemove,
    required this.onPendingAttachmentPressed,
    required this.pendingAttachmentMenuActionsBuilder,
    required this.onSend,
    required this.onSave,
    required this.onDiscard,
    required this.onTaskDropped,
  });

  final bool enabled;
  final _InlineComposerController controller;
  final List<ComposerRecipient> recipients;
  final List<chat_models.Chat> availableChats;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final List<PendingAttachment> pendingAttachments;
  final String? selfJid;
  final String? sendingFromAddress;
  final ValueChanged<ConversationAccountPicker>? onSelectAccount;
  final SelfAvatar selfIdentity;
  final Object tapRegionGroup;
  final bool hasDraftContent;
  final bool hasTrackedDraft;
  final String? sendBlocker;
  final bool sendEnabled;
  final bool sending;
  final bool actionsEnabled;
  final bool addingAttachment;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<String> onSubjectChanged;
  final VoidCallback onMinimize;
  final FutureOr<bool> Function(String address, MessageTransport transport)
  onRecipientAdded;
  final Set<RecipientDeliveryMode> deliveryModes;
  final RecipientDeliveryMode? deliveryMode;
  final ValueChanged<RecipientDeliveryMode>? onDeliveryModeChanged;
  final Future<bool> Function(ComposerRecipient, MessageTransport)?
  onRecipientMoved;
  final ValueChanged<String> onRecipientRemoved;
  final Future<void> Function()? onAddAttachment;
  final AxiDroppedAttachmentsCallback? onAttachmentsDropped;
  final ValueChanged<PendingAttachment> onAttachmentRetry;
  final ValueChanged<String> onAttachmentRemove;
  final ValueChanged<PendingAttachment> onPendingAttachmentPressed;
  final List<AxiMenuAction> Function(PendingAttachment pending)?
  pendingAttachmentMenuActionsBuilder;
  final ValueChanged<bool> onSend;
  final Future<void> Function() onSave;
  final Future<void> Function() onDiscard;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;

  @override
  State<_InlineExpandedDraftComposerSection> createState() =>
      _InlineExpandedDraftComposerSectionState();
}

class _InlineExpandedDraftComposerSectionState
    extends State<_InlineExpandedDraftComposerSection>
    implements _InlineComposerBinding {
  late final TextEditingController _subjectController;
  late final FocusNode _subjectFocusNode;
  late final TextEditingController _bodyController;
  late final FocusNode _bodyFocusNode;
  String _lastBodyText = '';

  @override
  void initState() {
    super.initState();
    _subjectController = TextEditingController()
      ..addListener(_handleSubjectChanged);
    _subjectFocusNode = FocusNode();
    _bodyController = TextEditingController()..addListener(_handleTextChanged);
    _bodyFocusNode = FocusNode();
    widget.controller._attach(this);
  }

  @override
  void didUpdateWidget(
    covariant _InlineExpandedDraftComposerSection oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller._detach(this);
      widget.controller._attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller._detach(this);
    _subjectController.removeListener(_handleSubjectChanged);
    _subjectController.dispose();
    _subjectFocusNode.dispose();
    _bodyController.removeListener(_handleTextChanged);
    _bodyController.dispose();
    _bodyFocusNode.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final text = _bodyController.text;
    if (text == _lastBodyText) return;
    _lastBodyText = text;
    widget.onTextChanged(text);
  }

  void _handleSubjectChanged() {
    widget.onSubjectChanged(_subjectController.text);
  }

  @override
  String get text => _bodyController.text;

  @override
  TextSelection get textSelection => _bodyController.selection;

  @override
  String get subject => _subjectController.text;

  @override
  bool get enabled => widget.enabled;

  @override
  bool get hasTextFocus => _bodyFocusNode.hasFocus;

  @override
  bool get hasInputFocus =>
      _bodyFocusNode.hasFocus || _subjectFocusNode.hasFocus;

  @override
  void setTextValue(TextEditingValue value, {bool notify = true}) {
    if (notify) {
      _bodyController.value = value;
      return;
    }
    _withoutTextChangeCallback(() {
      _lastBodyText = value.text;
      _bodyController.value = value;
    });
  }

  @override
  void setSubjectText(String text, {bool notify = true}) {
    void update() {
      _subjectController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
        composing: TextRange.empty,
      );
    }

    if (notify) {
      update();
      return;
    }
    _withoutSubjectChangeCallback(update);
  }

  void _withoutTextChangeCallback(VoidCallback update) {
    _bodyController.removeListener(_handleTextChanged);
    try {
      update();
    } finally {
      _bodyController.addListener(_handleTextChanged);
    }
  }

  void _withoutSubjectChangeCallback(VoidCallback update) {
    _subjectController.removeListener(_handleSubjectChanged);
    try {
      update();
    } finally {
      _subjectController.addListener(_handleSubjectChanged);
    }
  }

  @override
  void requestTextFocus() {
    _bodyFocusNode.requestFocus();
  }

  @override
  void requestSubjectFocus() {
    _subjectFocusNode.requestFocus();
  }

  @override
  void unfocus() {
    _bodyFocusNode.unfocus();
    _subjectFocusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final locate = context.read;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final hasPreparingAttachments = widget.pendingAttachments.any(
      (pending) => pending.isPreparing,
    );
    final hasQueuedAttachments = widget.pendingAttachments.any(
      (pending) =>
          pending.status == PendingAttachmentStatus.queued &&
          !pending.isPreparing,
    );
    final canUseActions =
        widget.enabled && widget.actionsEnabled && !widget.sending;
    final readyToSend =
        canUseActions &&
        widget.sendEnabled &&
        widget.sendBlocker == null &&
        !hasPreparingAttachments &&
        (widget.hasDraftContent ||
            hasQueuedAttachments ||
            _subjectController.text.trim().isNotEmpty);
    final canSave =
        canUseActions &&
        widget.recipients.canSaveDraft &&
        !hasPreparingAttachments &&
        widget.hasDraftContent;
    final canDiscard =
        canUseActions && (widget.hasDraftContent || widget.hasTrackedDraft);
    final myJid = widget.selfJid;
    final suggestionAddresses = <String>{
      if (myJid != null && myJid.isNotEmpty) myJid,
    };
    final suggestionDomains = <String>{
      EndpointConfig.defaultDomain,
      if (myJid != null && myJid.isNotEmpty) mox.JID.fromString(myJid).domain,
    };
    final subjectTrailing = AxiIconButton.secondary(
      iconData: Icons.minimize,
      tooltip: context.l10n.draftMinimize,
      semanticLabel: context.l10n.draftMinimize,
      iconSize: context.sizing.inputSuffixIconSize,
      buttonSize: context.sizing.inputSuffixButtonSize,
      tapTargetSize: context.sizing.inputSuffixButtonSize,
      cornerRadius: context.radii.squircleSm,
      onPressed: widget.enabled ? widget.onMinimize : null,
    );
    return SafeArea(
      top: false,
      left: false,
      right: false,
      bottom: !keyboardVisible,
      child: ColoredBox(
        color: colors.background,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(top: context.borderSide)),
          child: BlocSelector<ChatsCubit, ChatsState, List<String>>(
            bloc: locate<ChatsCubit>(),
            selector: (state) => state.recipientAddressSuggestions,
            builder: (context, recipientAddressSuggestions) {
              final rosterItems =
                  context.watch<RosterCubit>().state.items ??
                  (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
                      as List<RosterItem>?) ??
                  const <RosterItem>[];
              return Form(
                child: DraftComposerView(
                  banner: widget.sendingFromAddress != null
                      ? Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ConversationAccountButton(
                            address: widget.sendingFromAddress!,
                            onSelectAccount: widget.enabled
                                ? widget.onSelectAccount
                                : null,
                          ),
                        )
                      : null,
                  recipientInputController:
                      widget.controller.recipientInputController,
                  recipientInputFocusNode:
                      widget.controller.recipientInputFocusNode,
                  enabled: widget.enabled,
                  showValidationMessages: false,
                  recipients: widget.recipients,
                  availableChats: widget.availableChats,
                  rosterItems: rosterItems,
                  databaseSuggestionAddresses: recipientAddressSuggestions,
                  selfJid: locate<ChatsCubit>().selfJid,
                  selfIdentity: widget.selfIdentity,
                  latestStatuses: widget.latestStatuses,
                  collapsedRecipientsByDefault: false,
                  suggestionAddresses: suggestionAddresses,
                  suggestionDomains: suggestionDomains,
                  recipientAddError: (target) =>
                      exceedsComposeRecipientLimit(
                        recipients: widget.recipients,
                        target: target,
                      )
                      ? context.l10n.fanOutErrorTooManyRecipients(
                          composeRecipientLimit,
                        )
                      : null,
                  onRecipientAdded: widget.onRecipientAdded,
                  deliveryModes: widget.deliveryModes,
                  deliveryMode: widget.deliveryMode,
                  onDeliveryModeChanged: widget.onDeliveryModeChanged,
                  onRecipientMoved: widget.onRecipientMoved,
                  xmppRecipientInputController:
                      widget.controller.xmppRecipientInputController,
                  xmppRecipientInputFocusNode:
                      widget.controller.xmppRecipientInputFocusNode,
                  onRecipientRemoved: widget.onRecipientRemoved,
                  subjectController: _subjectController,
                  subjectFocusNode: _subjectFocusNode,
                  bodyController: _bodyController,
                  bodyFocusNode: _bodyFocusNode,
                  onSubjectSubmitted: _bodyFocusNode.requestFocus,
                  subjectTrailing: subjectTrailing,
                  loadingAttachments: false,
                  attachments: widget.pendingAttachments,
                  addingAttachment: widget.addingAttachment,
                  onAddAttachment: widget.onAddAttachment,
                  onAttachmentsDropped: widget.onAttachmentsDropped,
                  onAttachmentRetry: widget.onAttachmentRetry,
                  onAttachmentRemove: widget.onAttachmentRemove,
                  onAttachmentPressed: widget.onPendingAttachmentPressed,
                  onAttachmentPreview: (pending) async {
                    widget.onPendingAttachmentPressed(pending);
                  },
                  pendingAttachmentMenuActionsBuilder:
                      widget.pendingAttachmentMenuActionsBuilder,
                  readyToSend: readyToSend && !widget.sending,
                  sending: widget.sending,
                  disabledSendReason: widget.sendBlocker,
                  onSendPressed: readyToSend && !widget.sending
                      ? () => widget.onSend(hasInputFocus)
                      : null,
                  showSendBlockerMessage: false,
                  sendBlockerMessage: widget.sendBlocker,
                  sendErrorMessage: null,
                  showSendingStatus: false,
                  showAutosaveHint: false,
                  canDiscard: canDiscard,
                  canSave: canSave,
                  onDiscardPressed: canDiscard
                      ? () => unawaited(widget.onDiscard())
                      : null,
                  onSavePressed: canSave
                      ? () => unawaited(widget.onSave())
                      : null,
                  onTaskDropped: widget.onTaskDropped,
                  tapRegionGroup: widget.tapRegionGroup,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _InlineComposerController {
  _InlineComposerController({
    required this.recipientInputController,
    required this.recipientInputFocusNode,
    required this.xmppRecipientInputController,
    required this.xmppRecipientInputFocusNode,
  });

  final TextEditingController recipientInputController;
  final FocusNode recipientInputFocusNode;
  final TextEditingController xmppRecipientInputController;
  final FocusNode xmppRecipientInputFocusNode;
  _InlineComposerBinding? _binding;
  TextEditingValue _textValue = const TextEditingValue(
    text: '',
    selection: TextSelection.collapsed(offset: 0),
    composing: TextRange.empty,
  );
  String _subject = '';
  var _requestTextFocusOnAttach = false;
  var _requestSubjectFocusOnAttach = false;
  var _unfocusOnAttach = false;

  String get text => _binding?.text ?? _textValue.text;

  TextSelection get textSelection =>
      _binding?.textSelection ?? _textValue.selection;

  String get subject => _binding?.subject ?? _subject;

  bool get hasEditableField => _binding?.enabled == true;

  bool get hasTextFocus => _binding?.hasTextFocus ?? false;

  bool get hasInputFocus => _binding?.hasInputFocus ?? false;

  void setTextValue(TextEditingValue value, {bool notify = true}) {
    _textValue = value;
    _binding?.setTextValue(value, notify: notify);
  }

  void setSubjectText(String text) {
    _subject = text;
    _binding?.setSubjectText(text);
  }

  void clear() {
    setSubjectText('');
    setTextValue(
      const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
        composing: TextRange.empty,
      ),
    );
  }

  void requestTextFocus() {
    _requestTextFocusOnAttach = true;
    _requestSubjectFocusOnAttach = false;
    _unfocusOnAttach = false;
    _binding?.requestTextFocus();
  }

  void requestSubjectFocus() {
    _requestSubjectFocusOnAttach = true;
    _requestTextFocusOnAttach = false;
    _unfocusOnAttach = false;
    _binding?.requestSubjectFocus();
  }

  void unfocus() {
    _unfocusOnAttach = true;
    _requestTextFocusOnAttach = false;
    _requestSubjectFocusOnAttach = false;
    _binding?.unfocus();
  }

  void _attach(_InlineComposerBinding binding) {
    final currentBinding = _binding;
    if (currentBinding != null && !identical(currentBinding, binding)) {
      _captureBindingState(currentBinding);
    }
    _binding = binding;
    binding.setSubjectText(_subject, notify: false);
    binding.setTextValue(_textValue, notify: false);
    if (_unfocusOnAttach) {
      binding.unfocus();
      _unfocusOnAttach = false;
      return;
    }
    if (_requestSubjectFocusOnAttach) {
      binding.requestSubjectFocus();
      _requestSubjectFocusOnAttach = false;
      return;
    }
    if (_requestTextFocusOnAttach) {
      binding.requestTextFocus();
      _requestTextFocusOnAttach = false;
    }
  }

  void _detach(_InlineComposerBinding binding) {
    if (identical(_binding, binding)) {
      _captureBindingState(binding);
      _binding = null;
    }
  }

  void _captureBindingState(_InlineComposerBinding binding) {
    _subject = binding.subject;
    _textValue = TextEditingValue(
      text: binding.text,
      selection: binding.textSelection,
      composing: TextRange.empty,
    );
  }
}

abstract class _InlineComposerBinding {
  String get text;
  TextSelection get textSelection;
  String get subject;
  bool get enabled;
  bool get hasTextFocus;
  bool get hasInputFocus;
  void setTextValue(TextEditingValue value, {bool notify = true});
  void setSubjectText(String text, {bool notify = true});
  void requestTextFocus();
  void requestSubjectFocus();
  void unfocus();
}

class _ChatComposerSection extends StatefulWidget {
  const _ChatComposerSection({
    super.key,
    this.enabled = true,
    required this.isEmailComposer,
    required this.showRecipientBar,
    required this.hintText,
    required this.controller,
    required this.recipients,
    required this.availableChats,
    required this.latestStatuses,
    required this.pendingAttachments,
    required this.composerHasText,
    required this.composerMinLines,
    required this.composerMaxLines,
    required this.sendEnabled,
    required this.sending,
    required this.selfJid,
    this.sendingFromAddress,
    this.onSelectAccount,
    required this.selfIdentity,
    required this.tapRegionGroup,
    required this.onTextChanged,
    required this.onSubjectChanged,
    required this.onSubjectSubmitted,
    required this.showExpandDraftAction,
    required this.expandDraftEnabled,
    required this.onExpandDraftPressed,
    required this.onRecipientAdded,
    this.deliveryModes = const {},
    this.deliveryMode,
    this.onDeliveryModeChanged,
    this.onRecipientMoved,
    required this.onRecipientRemoved,
    this.onAttachmentsDropped,
    required this.onAttachmentRetry,
    required this.onAttachmentRemove,
    required this.onPendingAttachmentPressed,
    required this.pendingAttachmentMenuActionsBuilder,
    required this.buildComposerAccessories,
    required this.sendOnEnter,
    required this.onSend,
    this.composerError,
    this.onComposerErrorCleared,
    this.showAttachmentWarning = false,
    this.onTaskDropped,
  });

  final bool enabled;
  final bool isEmailComposer;
  final bool showRecipientBar;
  final String hintText;
  final _InlineComposerController controller;
  final List<ComposerRecipient> recipients;
  final List<chat_models.Chat> availableChats;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final List<PendingAttachment> pendingAttachments;
  final bool composerHasText;
  final int composerMinLines;
  final int composerMaxLines;
  final bool sendEnabled;
  final bool sending;
  final String? selfJid;
  final String? sendingFromAddress;
  final ValueChanged<ConversationAccountPicker>? onSelectAccount;
  final SelfAvatar selfIdentity;
  final Object tapRegionGroup;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<String> onSubjectChanged;
  final VoidCallback onSubjectSubmitted;
  final bool showExpandDraftAction;
  final bool expandDraftEnabled;
  final VoidCallback onExpandDraftPressed;
  final FutureOr<bool> Function(String address, MessageTransport transport)
  onRecipientAdded;
  final Set<RecipientDeliveryMode> deliveryModes;
  final RecipientDeliveryMode? deliveryMode;
  final ValueChanged<RecipientDeliveryMode>? onDeliveryModeChanged;
  final Future<bool> Function(ComposerRecipient, MessageTransport)?
  onRecipientMoved;
  final ValueChanged<String> onRecipientRemoved;
  final AxiDroppedAttachmentsCallback? onAttachmentsDropped;
  final ValueChanged<PendingAttachment> onAttachmentRetry;
  final ValueChanged<String> onAttachmentRemove;
  final ValueChanged<PendingAttachment> onPendingAttachmentPressed;
  final List<AxiMenuAction> Function(PendingAttachment pending)?
  pendingAttachmentMenuActionsBuilder;
  final List<ChatComposerAccessory> Function({
    required bool canSend,
    required bool sending,
    required TextEditingController textController,
    required FocusNode attachmentButtonFocusNode,
  })
  buildComposerAccessories;
  final bool sendOnEnter;
  final ValueChanged<bool> onSend;
  final String? composerError;
  final VoidCallback? onComposerErrorCleared;
  final bool showAttachmentWarning;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;

  @override
  State<_ChatComposerSection> createState() => _ChatComposerSectionState();
}

class _ChatComposerSectionState extends State<_ChatComposerSection>
    implements _InlineComposerBinding {
  bool _subjectExpanded = false;
  late final TextEditingController _subjectController;
  late final FocusNode _subjectFocusNode;
  late final TextEditingController _textController;
  late final FocusNode _textFocusNode;
  late final FocusNode _attachmentButtonFocusNode;
  String _lastBodyText = '';

  @override
  void initState() {
    super.initState();
    _subjectController = TextEditingController();
    _subjectFocusNode = FocusNode();
    _textController = TextEditingController()..addListener(_handleTextChanged);
    _textFocusNode = FocusNode()..onKeyEvent = _handleComposerKeyEvent;
    _attachmentButtonFocusNode = FocusNode();
    _subjectController.addListener(_handleSubjectChanged);
    widget.controller._attach(this);
  }

  @override
  void didUpdateWidget(covariant _ChatComposerSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller._detach(this);
      widget.controller._attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller._detach(this);
    _subjectController.removeListener(_handleSubjectChanged);
    _subjectController.dispose();
    _subjectFocusNode.dispose();
    _textController.removeListener(_handleTextChanged);
    _textController.dispose();
    _textFocusNode.dispose();
    _attachmentButtonFocusNode.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final text = _textController.text;
    if (text == _lastBodyText) return;
    _lastBodyText = text;
    widget.onTextChanged(text);
  }

  void _handleSubjectChanged() {
    widget.onSubjectChanged(_subjectController.text);
  }

  KeyEventResult _handleComposerKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.sendOnEnter &&
        event is KeyRepeatEvent &&
        const SingleActivator(
          LogicalKeyboardKey.enter,
        ).accepts(event, HardwareKeyboard.instance)) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  String get text => _textController.text;

  @override
  TextSelection get textSelection => _textController.selection;

  @override
  String get subject => _subjectController.text;

  @override
  bool get enabled => widget.enabled;

  @override
  bool get hasTextFocus => _textFocusNode.hasFocus;

  @override
  bool get hasInputFocus =>
      _textFocusNode.hasFocus || _subjectFocusNode.hasFocus;

  @override
  void setTextValue(TextEditingValue value, {bool notify = true}) {
    if (notify) {
      _textController.value = value;
      return;
    }
    _withoutTextChangeCallback(() {
      _lastBodyText = value.text;
      _textController.value = value;
    });
  }

  @override
  void setSubjectText(String text, {bool notify = true}) {
    void update() {
      _subjectController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
        composing: TextRange.empty,
      );
    }

    if (notify) {
      update();
      return;
    }
    _withoutSubjectChangeCallback(update);
  }

  void _withoutTextChangeCallback(VoidCallback update) {
    _textController.removeListener(_handleTextChanged);
    try {
      update();
    } finally {
      _textController.addListener(_handleTextChanged);
    }
  }

  void _withoutSubjectChangeCallback(VoidCallback update) {
    _subjectController.removeListener(_handleSubjectChanged);
    try {
      update();
    } finally {
      _subjectController.addListener(_handleSubjectChanged);
    }
  }

  @override
  void requestTextFocus() {
    _textFocusNode.requestFocus();
  }

  @override
  void requestSubjectFocus() {
    _subjectFocusNode.requestFocus();
  }

  @override
  void unfocus() {
    _textFocusNode.unfocus();
    _subjectFocusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final myJid = widget.selfJid;
    final sendingFromAddress = widget.sendingFromAddress?.trim();
    final suggestionAddresses = <String>{
      if (myJid != null && myJid.isNotEmpty) myJid,
    };
    final suggestionDomains = <String>{
      EndpointConfig.defaultDomain,
      if (myJid != null && myJid.isNotEmpty) mox.JID.fromString(myJid).domain,
    };
    final width = MediaQuery.sizeOf(context).width;
    final composerHorizontalInset = spacing.l;
    final desktopComposerHorizontalInset = spacing.l;
    final horizontalPadding = width >= smallScreen
        ? desktopComposerHorizontalInset
        : composerHorizontalInset;
    final cutoutBalanceInset = context.sizing.iconButtonTapTarget / 2;
    final leftPadding = math.max(0.0, horizontalPadding - cutoutBalanceInset);
    final rightPadding = math.max(0.0, horizontalPadding - cutoutBalanceInset);
    final pendingAttachments = widget.pendingAttachments;
    final hasQueuedAttachments = pendingAttachments.any(
      (attachment) =>
          attachment.status == PendingAttachmentStatus.queued &&
          !attachment.isPreparing,
    );
    final hasPreparingAttachments = pendingAttachments.any(
      (attachment) => attachment.isPreparing,
    );
    final attachmentDropEnabled =
        widget.enabled && !widget.sending && !hasPreparingAttachments;
    final sendEnabled =
        widget.enabled &&
        widget.sendEnabled &&
        !widget.sending &&
        !hasPreparingAttachments &&
        widget.recipients.isNotEmpty &&
        (widget.composerHasText ||
            hasQueuedAttachments ||
            _subjectController.text.trim().isNotEmpty);
    final accessories = widget.buildComposerAccessories(
      canSend: sendEnabled,
      sending: widget.sending,
      textController: _textController,
      attachmentButtonFocusNode: _attachmentButtonFocusNode,
    );
    final showAttachmentTray = pendingAttachments.isNotEmpty;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    Widget? attachmentTray;
    if (showAttachmentTray) {
      attachmentTray = PendingAttachmentList(
        enabled: widget.enabled,
        attachments: pendingAttachments,
        onRetry: widget.onAttachmentRetry,
        onRemove: widget.onAttachmentRemove,
        onPressed: widget.onPendingAttachmentPressed,
        contextMenuActionsBuilder: widget.pendingAttachmentMenuActionsBuilder,
      );
    }
    final composer = ListenableBuilder(
      listenable: Listenable.merge([_subjectController, _subjectFocusNode]),
      builder: (context, _) => SafeArea(
        top: false,
        left: false,
        right: false,
        bottom: !keyboardVisible,
        child: SizedBox(
          width: double.infinity,
          child: ColoredBox(
            color: colors.background,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                leftPadding,
                context.designMode.isRefined ? spacing.xs : spacing.m,
                rightPadding,
                spacing.s,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!context.designMode.isRefined &&
                      sendingFromAddress != null &&
                      sendingFromAddress.isNotEmpty) ...[
                    Padding(
                      padding: context.designMode.isRefined
                          ? EdgeInsets.symmetric(horizontal: spacing.s)
                          : EdgeInsets.zero,
                      child: widget.onSelectAccount != null
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: ConversationAccountButton(
                                address: sendingFromAddress,
                                onSelectAccount: widget.enabled
                                    ? widget.onSelectAccount
                                    : null,
                              ),
                            )
                          : context.designMode.isRefined
                          ? AccountAddressLabel(address: sendingFromAddress)
                          : AxiTooltip(
                              builder: (context) => Text(
                                context.l10n.chatComposerFromHint(
                                  sendingFromAddress,
                                ),
                              ),
                              child: Text(
                                context.l10n.chatComposerFromHint(
                                  sendingFromAddress,
                                ),
                                style: context.textTheme.muted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                    ),
                    SizedBox(height: spacing.xs),
                  ],
                  if (attachmentTray != null) ...[
                    attachmentTray,
                    SizedBox(height: spacing.m),
                  ],
                  if (context.designMode.isRefined) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: spacing.s),
                      child: Row(
                        children: [
                          for (final accessory in accessories)
                            if (accessory.edge == CutoutEdge.left)
                              accessory.child,
                          Expanded(
                            child: AxiAdaptiveRow(
                              spacing: spacing.s,
                              wrapWhenNeeded: false,
                              leading:
                                  !widget.isEmailComposer &&
                                      _subjectController.text.trim().isEmpty
                                  ? AxiButton.ghost(
                                      size: AxiButtonSize.toolbar,
                                      semanticLabel: _subjectExpanded
                                          ? context.l10n.chatHideSubject
                                          : context.l10n.chatAddSubject,
                                      tooltip: _subjectExpanded
                                          ? context.l10n.chatHideSubject
                                          : context.l10n.chatAddSubject,
                                      onPressed: widget.enabled
                                          ? () {
                                              setState(
                                                () => _subjectExpanded =
                                                    !_subjectExpanded,
                                              );
                                              if (_subjectExpanded) {
                                                _subjectFocusNode
                                                    .requestFocus();
                                              } else {
                                                _textFocusNode.requestFocus();
                                              }
                                            }
                                          : null,
                                      child: Text(
                                        _subjectExpanded
                                            ? context.l10n.chatHideSubject
                                            : context.l10n.chatAddSubject,
                                        style:
                                            context.textTheme.secondaryControl,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                              trailing:
                                  sendingFromAddress != null &&
                                      sendingFromAddress.isNotEmpty
                                  ? widget.onSelectAccount != null
                                        ? ConversationAccountButton(
                                            address: sendingFromAddress,
                                            singleLine: true,
                                            onSelectAccount: widget.enabled
                                                ? widget.onSelectAccount
                                                : null,
                                          )
                                        : AccountAddressLabel(
                                            address: sendingFromAddress,
                                            textAlign: TextAlign.end,
                                          )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: spacing.xs),
                  ],
                  _ComposerTaskDropRegion(
                    onTaskDropped: attachmentDropEnabled
                        ? widget.onTaskDropped
                        : null,
                    child: ChatCutoutComposer(
                      controller: _textController,
                      focusNode: _textFocusNode,
                      hintText: widget.hintText,
                      minLines: widget.composerMinLines,
                      maxLines: widget.composerMaxLines,
                      semanticsLabel: context.l10n.chatComposerSemantics,
                      onSend: () => widget.onSend(hasInputFocus),
                      groupId: widget.tapRegionGroup,
                      header:
                          !context.designMode.isRefined ||
                              widget.isEmailComposer ||
                              _subjectExpanded ||
                              _subjectFocusNode.hasFocus ||
                              _subjectController.text.trim().isNotEmpty
                          ? _SubjectTextField(
                              enabled: widget.enabled,
                              controller: _subjectController,
                              focusNode: _subjectFocusNode,
                              onSubmitted: widget.onSubjectSubmitted,
                              showExpandDraftAction:
                                  widget.showExpandDraftAction,
                              expandDraftEnabled: widget.expandDraftEnabled,
                              onExpandDraftPressed: widget.onExpandDraftPressed,
                              groupId: widget.tapRegionGroup,
                            )
                          : null,
                      actions: [
                        for (final accessory in accessories)
                          if (!context.designMode.isRefined ||
                              accessory.edge != CutoutEdge.left)
                            accessory,
                      ],
                      sendEnabled: sendEnabled,
                      sendOnEnter: widget.sendOnEnter,
                      enabled: widget.enabled,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final locate = context.read;
    final children = <Widget>[
      if (widget.showRecipientBar)
        BlocSelector<ChatsCubit, ChatsState, List<String>>(
          bloc: locate<ChatsCubit>(),
          selector: (state) => state.recipientAddressSuggestions,
          builder: (context, recipientAddressSuggestions) {
            final rosterItems =
                context.watch<RosterCubit>().state.items ??
                (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
                    as List<RosterItem>?) ??
                const <RosterItem>[];
            return RecipientChipsBar(
              presentation: RecipientChipsBarPresentation.inlineComposer,
              editingEnabled: widget.enabled,
              inputController: widget.controller.recipientInputController,
              inputFocusNode: widget.controller.recipientInputFocusNode,
              recipients: widget.recipients,
              availableChats: widget.availableChats,
              rosterItems: rosterItems,
              databaseSuggestionAddresses: recipientAddressSuggestions,
              selfJid: locate<ChatsCubit>().selfJid,
              selfIdentity: widget.selfIdentity,
              latestStatuses: widget.latestStatuses,
              collapsedByDefault: true,
              suggestionAddresses: suggestionAddresses,
              suggestionDomains: suggestionDomains,
              recipientAddError: (target) =>
                  exceedsComposeRecipientLimit(
                    recipients: widget.recipients,
                    target: target,
                  )
                  ? context.l10n.fanOutErrorTooManyRecipients(
                      composeRecipientLimit,
                    )
                  : null,
              onAddressWithTransportAdded: widget.onRecipientAdded,
              deliveryModes: widget.deliveryModes,
              deliveryMode: widget.deliveryMode,
              onDeliveryModeChanged: widget.onDeliveryModeChanged,
              onRecipientMoved: widget.onRecipientMoved,
              xmppInputController:
                  widget.controller.xmppRecipientInputController,
              xmppInputFocusNode: widget.controller.xmppRecipientInputFocusNode,
              onRecipientRemoved: widget.onRecipientRemoved,
              emailDeliveryInfoTapRegionGroup: widget.tapRegionGroup,
              showEmailDeliveryInfo: true,
            );
          },
        ),
      Opacity(
        opacity: widget.enabled ? 1 : ShadTheme.of(context).disabledOpacity,
        child: composer,
      ),
    ];
    final content = AxiAttachmentDropTarget(
      enabled: attachmentDropEnabled,
      onDropped: widget.onAttachmentsDropped,
      child: TapRegion(
        groupId: widget.tapRegionGroup,
        child: Container(
          decoration: BoxDecoration(border: Border(top: context.borderSide)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    );
    return FocusRegion(
      role: FocusRegionRole.editor,
      label: context.l10n.focusRegionComposer,
      child: IgnorePointer(ignoring: !widget.enabled, child: content),
    );
  }
}

class _ComposerTaskDropRegion extends StatelessWidget {
  const _ComposerTaskDropRegion({required this.child, this.onTaskDropped});

  final Widget child;
  final ValueChanged<CalendarDragPayload>? onTaskDropped;

  @override
  Widget build(BuildContext context) {
    final onTaskDropped = this.onTaskDropped;
    final colors = context.colorScheme;
    final borderSide = context.borderSide;
    return DragTarget<CalendarDragPayload>(
      onWillAcceptWithDetails: (_) => onTaskDropped != null,
      onAcceptWithDetails: (details) => onTaskDropped?.call(details.data),
      builder: (context, candidate, rejected) {
        final hovering = onTaskDropped != null && candidate.isNotEmpty;
        return AnimatedContainer(
          duration: context.reduceOrnamentalMotion
              ? Duration.zero
              : baseAnimationDuration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            border: Border.all(
              color: hovering ? colors.primary : Colors.transparent,
              width: borderSide.width,
            ),
            borderRadius: context.radius,
          ),
          child: child,
        );
      },
    );
  }
}

class _SubjectTextField extends StatelessWidget {
  const _SubjectTextField({
    required this.enabled,
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    required this.showExpandDraftAction,
    required this.expandDraftEnabled,
    required this.onExpandDraftPressed,
    required this.groupId,
  });

  final bool enabled;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;
  final bool showExpandDraftAction;
  final bool expandDraftEnabled;
  final VoidCallback onExpandDraftPressed;
  final Object groupId;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final subjectStyle = context.designMode.isRefined
        ? context.textTheme.fieldInput
        : context.textTheme.small.copyWith(color: colors.foreground);
    final subjectStrutStyle = StrutStyle.fromTextStyle(
      subjectStyle,
      forceStrutHeight: true,
      height: subjectStyle.height,
      leading: 0,
    );
    const inputDecoration = ShadDecoration(
      color: Colors.transparent,
      border: ShadBorder.none,
      secondaryBorder: ShadBorder.none,
      secondaryFocusedBorder: ShadBorder.none,
      focusedBorder: ShadBorder.none,
      errorBorder: ShadBorder.none,
      secondaryErrorBorder: ShadBorder.none,
      disableSecondaryBorder: true,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: sizing.composerSubjectMinHeight),
      child: Semantics(
        label: l10n.chatSubjectSemantics,
        textField: true,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
                child: Text(
                  '${l10n.chatSubjectHint}:',
                  style: context.textTheme.small.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              SizedBox(width: spacing.xs),
              Expanded(
                child: AxiInput(
                  groupId: groupId,
                  controller: controller,
                  focusNode: focusNode,
                  readOnly: !enabled,
                  retainInputConnectionOnReadOnly: true,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: enabled ? (_) => onSubmitted() : null,
                  onEditingComplete: enabled ? onSubmitted : null,
                  onPressedOutside: (_) {},
                  keyboardType: TextInputType.text,
                  variant: AxiInputVariant.plain,
                  style: subjectStyle,
                  strutStyle: subjectStrutStyle,
                  cursorHeight: subjectStyle.fontSize,
                  decoration: inputDecoration,
                  padding: EdgeInsets.zero,
                  inputPadding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minHeight: 0),
                ),
              ),
              if (showExpandDraftAction) ...[
                SizedBox(width: spacing.xs),
                AxiIconButton.secondary(
                  iconData: LucideIcons.maximize2,
                  tooltip: l10n.draftExpand,
                  semanticLabel: l10n.draftExpand,
                  iconSize: sizing.inputSuffixIconSize,
                  buttonSize: sizing.inputSuffixButtonSize,
                  tapTargetSize: sizing.inputSuffixButtonSize,
                  cornerRadius: context.radii.squircleSm,
                  onPressed: enabled && expandDraftEnabled
                      ? onExpandDraftPressed
                      : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyComposerBanner extends StatelessWidget {
  const _ReadOnlyComposerBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final titleIndent = context.sizing.menuItemIconSize + spacing.s;
    final textTheme = context.textTheme;
    return _ComposerAttachedBannerSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ComposerBannerLeading(
                child: Icon(
                  LucideIcons.archive,
                  size: context.sizing.menuItemIconSize,
                  color: colors.mutedForeground,
                ),
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  l10n.chatReadOnly,
                  style: textTheme.p.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xxs),
          Padding(
            padding: EdgeInsets.only(left: titleIndent),
            child: Text(
              l10n.chatUnarchivePrompt,
              style: textTheme.p.copyWith(color: colors.mutedForeground),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockedContactComposerBanner extends StatelessWidget {
  const _BlockedContactComposerBanner();

  @override
  Widget build(BuildContext context) {
    return _ComposerAttachedBannerSurface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ComposerBannerLeading(
            child: Icon(
              LucideIcons.userX,
              size: context.sizing.menuItemIconSize,
              color: context.colorScheme.destructive,
            ),
          ),
          SizedBox(width: context.spacing.s),
          Expanded(
            child: Text(
              context.l10n.blocklistBlockedStatus,
              style: context.textTheme.p.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomBootstrapComposerBanner extends StatelessWidget {
  const _RoomBootstrapComposerBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final titleIndent = context.sizing.menuItemIconSize + spacing.s;
    final textTheme = context.textTheme;
    return _ComposerAttachedBannerSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ComposerBannerLeading(
                child: AxiProgressIndicator(
                  color: colors.foreground,
                  semanticsLabel: l10n.xmppOperationMucJoinStart,
                ),
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  l10n.xmppOperationMucJoinStart,
                  style: textTheme.p.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xxs),
          Padding(
            padding: EdgeInsets.only(left: titleIndent),
            child: Text(
              l10n.chatMembersLoadingEllipsis,
              style: textTheme.p.copyWith(color: colors.mutedForeground),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomJoinFailureComposerBanner extends StatelessWidget {
  const _RoomJoinFailureComposerBanner({super.key, this.detail});

  final String? detail;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final normalizedDetail = detail?.trim();
    final titleIndent = context.sizing.menuItemIconSize + spacing.s;
    final textTheme = context.textTheme;
    return _ComposerAttachedBannerSurface(
      backgroundColor: Color.alphaBlend(
        colors.destructive.withValues(alpha: context.motion.tapHoverAlpha),
        colors.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ComposerBannerLeading(
                child: Icon(
                  LucideIcons.triangleAlert,
                  size: context.sizing.menuItemIconSize,
                  color: colors.destructive,
                ),
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  l10n.chatInviteJoinFailed,
                  style: textTheme.p.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.destructive,
                  ),
                ),
              ),
            ],
          ),
          if (normalizedDetail?.isNotEmpty == true) ...[
            SizedBox(height: spacing.xxs),
            Padding(
              padding: EdgeInsets.only(left: titleIndent),
              child: Text(
                normalizedDetail!,
                style: textTheme.p.copyWith(color: colors.mutedForeground),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PinnedMessageComposerBanner extends StatelessWidget {
  const _PinnedMessageComposerBanner({
    super.key,
    required this.onView,
    required this.onHide,
  });

  final VoidCallback onView;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    return _ComposerAttachedBannerSurface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ComposerBannerLeading(
            child: Icon(
              LucideIcons.pin,
              size: context.sizing.menuItemIconSize,
              color: colors.primary,
            ),
          ),
          SizedBox(width: spacing.s),
          Expanded(
            child: Text(
              l10n.chatPinnedNoticeBanner,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.p.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _ComposerBannerTrailing(
            child: AxiButton.ghost(
              size: AxiButtonSize.sm,
              onPressed: onView,
              child: Text(
                l10n.chatAttachmentView,
                style: textTheme.p.copyWith(color: colors.foreground),
              ),
            ),
          ),
          _ComposerBannerTrailing(
            child: AxiIconButton.ghost(
              iconData: LucideIcons.x,
              semanticLabel: l10n.commonHide,
              tooltip: l10n.commonHide,
              onPressed: onHide,
              color: colors.mutedForeground,
              backgroundColor: Colors.transparent,
              iconSize: context.sizing.inputSuffixIconSize,
              buttonSize: context.sizing.compactControlSize,
              tapTargetSize: context.sizing.compactControlTapTarget,
            ),
          ),
        ],
      ),
    );
  }
}

class _RelatedChatUnreadNotice extends StatelessWidget {
  const _RelatedChatUnreadNotice({
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _ComposerAttachedBannerSurface(
      child: AxiListButton(
        leading: Icon(LucideIcons.link, size: context.sizing.menuItemIconSize),
        trailing: Icon(
          LucideIcons.chevronRight,
          size: context.sizing.menuItemIconSize,
        ),
        onPressed: onPressed,
        child: Text(context.l10n.chatLinkedUnread(count)),
      ),
    );
  }
}

class _LinkedEmailComposerBanner extends StatelessWidget {
  const _LinkedEmailComposerBanner({
    required this.linkedAccountJid,
    required this.account,
    required this.principalAccountJid,
    required this.onContinueAsPrincipal,
    required this.onSettings,
    required this.onManageSendingAccess,
    required this.availability,
    required this.continuing,
  });

  final String linkedAccountJid;
  final ExternalEmailAccountSummary? account;
  final String principalAccountJid;
  final VoidCallback? onContinueAsPrincipal;
  final EmailSendingAvailability availability;
  final bool continuing;
  final VoidCallback? onSettings;
  final VoidCallback onManageSendingAccess;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final upgradeUri = const Capability().externalUpgradeUriFor(
      principalAccountJid,
    );
    return Semantics(
      liveRegion: true,
      child: _ComposerAttachedBannerSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.l10n.chatExternalMailboxReadOnlyTitle(linkedAccountJid),
              style: context.textTheme.h4,
            ),
            SizedBox(height: spacing.xxs),
            Text(switch (availability) {
              EmailSendingAvailability.eligibilityUnknown =>
                context.l10n.conversationAccountAccessUnknown,
              EmailSendingAvailability.subscriptionRequired =>
                context.l10n.chatExternalMailboxReadOnlyDescription,
              EmailSendingAvailability.authenticationRequired =>
                account?.connectionMessage(context.l10n) ??
                    context.l10n.chatExternalMailboxAuthenticationRequired,
              EmailSendingAvailability.unavailable ||
              EmailSendingAvailability.available =>
                context.l10n.chatExternalMailboxUnavailable,
            }, style: context.textTheme.muted),
            SizedBox(height: spacing.s),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: spacing.s,
              runSpacing: spacing.s,
              children: [
                if (availability ==
                        EmailSendingAvailability.subscriptionRequired &&
                    upgradeUri != null)
                  AxiLink(
                    text: context.l10n.chatExternalMailboxUpgrade,
                    link: upgradeUri.toString(),
                    inline: true,
                    confirmBeforeOpen: false,
                  )
                else if (availability ==
                        EmailSendingAvailability.eligibilityUnknown ||
                    availability ==
                        EmailSendingAvailability.subscriptionRequired)
                  AxiButton.outline(
                    onPressed: onManageSendingAccess,
                    child: Text(
                      availability ==
                              EmailSendingAvailability.eligibilityUnknown
                          ? context.l10n.checkSendingAccess
                          : context.l10n.manageSendingAccess,
                    ),
                  )
                else if (availability != EmailSendingAvailability.available)
                  AxiButton.outline(
                    onPressed: onSettings,
                    child: Text(context.l10n.settingsButtonLabel),
                  ),
                AxiButton.primary(
                  onPressed: onContinueAsPrincipal,
                  loading: continuing,
                  child: Text(
                    context.l10n.chatLinkedContinueAs(principalAccountJid),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerAttachedBannerSurface extends StatelessWidget {
  const _ComposerAttachedBannerSurface({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.padding,
  });

  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final borderSide = context.borderSide;
    return Semantics(
      container: true,
      liveRegion: true,
      child: SizedBox(
        width: double.infinity,
        child: SafeArea(
          top: false,
          left: false,
          right: false,
          bottom: false,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: backgroundColor ?? colors.card,
              border: Border(
                top: borderSide.copyWith(color: borderColor ?? colors.border),
              ),
            ),
            child: Padding(
              padding:
                  padding ??
                  (context.designMode.isRefined
                      ? EdgeInsets.symmetric(
                          horizontal: spacing.m,
                          vertical: spacing.s,
                        )
                      : EdgeInsets.all(spacing.m)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerBannerLeading extends StatelessWidget {
  const _ComposerBannerLeading({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: context.sizing.menuItemIconSize,
      child: Center(child: child),
    );
  }
}

class _ComposerBannerTrailing extends StatelessWidget {
  const _ComposerBannerTrailing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

class _EmojiPickerAccessory extends StatelessWidget {
  const _EmojiPickerAccessory({
    required this.enabled,
    required this.controller,
    required this.textController,
  });

  final AxiPopoverController controller;
  final bool enabled;
  final TextEditingController textController;

  @override
  Widget build(BuildContext context) {
    return AxiPopover(
      controller: controller,
      avoidKeyboard: true,
      child: _ChatComposerIconButton(
        icon: LucideIcons.smile,
        ghost: context.designMode.isRefined,
        tooltip: context.l10n.chatEmojiPicker,
        onPressed: enabled ? controller.toggle : null,
      ),
      popover: (context) => AxiEmojiPicker(
        textEditingController: textController,
        emojiSizeMax: context.read<Policy>().getMaxEmojiSize(),
      ),
    );
  }
}

class _AttachmentAccessoryButton extends StatelessWidget {
  const _AttachmentAccessoryButton({
    required this.enabled,
    required this.busy,
    required this.focusNode,
    required this.onPressed,
  });

  final bool enabled;
  final bool busy;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ChatComposerIconButton(
      icon: LucideIcons.paperclip,
      ghost: context.designMode.isRefined,
      focusNode: focusNode,
      busy: busy,
      tooltip: l10n.chatAttachmentTooltip,
      onPressed: enabled ? onPressed : null,
    );
  }
}

class _SendMessageAccessory extends StatelessWidget {
  const _SendMessageAccessory({
    required this.enabled,
    required this.loading,
    required this.onPressed,
    required this.contextMenuActions,
  });

  final bool enabled;
  final bool loading;
  final VoidCallback onPressed;
  final List<AxiMenuAction> contextMenuActions;

  @override
  Widget build(BuildContext context) {
    return AxiActionContextMenuRegion(
      actions: loading ? const <AxiMenuAction>[] : contextMenuActions,
      child: _ChatComposerIconButton(
        icon: LucideIcons.send,
        tooltip: context.l10n.chatSendMessageTooltip,
        activeColor: context.colorScheme.primary,
        loading: loading,
        onPressed: enabled && !loading ? onPressed : null,
      ),
    );
  }
}

class _ChatComposerIconButton extends StatelessWidget {
  const _ChatComposerIconButton({
    required this.icon,
    required this.tooltip,
    this.activeColor,
    this.ghost = false,
    this.loading = false,
    this.busy = false,
    this.focusNode,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color? activeColor;
  final bool ghost;
  final bool loading;
  final bool busy;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final iconColor = onPressed != null
        ? (activeColor ?? colors.mutedForeground)
        : colors.mutedForeground;
    final sizing = context.sizing;
    return AxiIconButton(
      iconData: icon,
      tooltip: tooltip,
      semanticLabel: tooltip,
      loading: loading,
      busy: busy,
      focusNode: focusNode,
      onPressed: onPressed,
      color: iconColor,
      backgroundColor: ghost ? Colors.transparent : colors.card,
      borderColor: ghost ? Colors.transparent : colors.border,
      borderWidth: context.borderSide.width,
      cornerRadius: context.radii.squircle,
      iconSize: sizing.iconButtonIconSize,
      buttonSize: sizing.iconButtonSize,
      tapTargetSize: sizing.iconButtonTapTarget,
    );
  }
}

enum _ComposerNoticeType { error, warning, info }

class _ComposerNotice extends StatelessWidget {
  const _ComposerNotice({
    super.key,
    required this.type,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final _ComposerNoticeType type;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final actionLabel = this.actionLabel;
    final onAction = this.onAction;
    final (Color background, Color foreground, IconData icon) = switch (type) {
      _ComposerNoticeType.error => (
        colors.destructive,
        colors.destructiveForeground,
        Icons.error_outline,
      ),
      _ComposerNoticeType.warning => (
        colors.warning,
        colors.foreground,
        Icons.warning_amber_rounded,
      ),
      _ComposerNoticeType.info => (
        colors.card,
        colors.foreground,
        Icons.refresh,
      ),
    };

    return _ComposerAttachedBannerSurface(
      backgroundColor: background,
      borderColor: colors.border,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ComposerBannerLeading(
            child: Icon(
              icon,
              size: context.sizing.menuItemIconSize,
              color: foreground,
            ),
          ),
          SizedBox(width: context.spacing.s),
          Expanded(
            child: Text(
              message,
              style: context.designMode.isRefined
                  ? textTheme.secondaryControl.copyWith(color: foreground)
                  : textTheme.p.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                    ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            _ComposerBannerTrailing(
              child: AxiButton(
                variant: AxiButtonVariant.ghost,
                size: AxiButtonSize.sm,
                onPressed: onAction,
                child: Text(
                  actionLabel,
                  style: textTheme.p.copyWith(color: foreground),
                ),
              ),
            ),
          if (onDismiss != null)
            _ComposerBannerTrailing(
              child: AxiIconButton.ghost(
                iconData: LucideIcons.x,
                semanticLabel: context.l10n.commonClose,
                tooltip: context.l10n.commonClose,
                onPressed: onDismiss,
                color: foreground,
                backgroundColor: Colors.transparent,
                iconSize: context.sizing.inputSuffixIconSize,
                buttonSize: context.sizing.compactControlSize,
                tapTargetSize: context.sizing.compactControlTapTarget,
              ),
            ),
        ],
      ),
    );
  }
}

class _ComposerNotices extends StatelessWidget {
  const _ComposerNotices({
    required this.composerError,
    required this.onComposerErrorCleared,
    required this.encryptionError,
    required this.onEncryptionReview,
    required this.showPinnedMessageBanner,
    required this.onPinnedMessageBannerViewed,
    required this.onPinnedMessageBannerHidden,
    required this.showAttachmentWarning,
  });

  final String? composerError;
  final VoidCallback? onComposerErrorCleared;
  final String? encryptionError;
  final VoidCallback? onEncryptionReview;
  final bool showPinnedMessageBanner;
  final VoidCallback onPinnedMessageBannerViewed;
  final VoidCallback onPinnedMessageBannerHidden;
  final bool showAttachmentWarning;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final notices = <Widget>[];
    final composerError = this.composerError;
    if (composerError != null && composerError.isNotEmpty) {
      notices.add(
        _ComposerNotice(
          type: _ComposerNoticeType.error,
          message: composerError,
          onDismiss: onComposerErrorCleared,
        ),
      );
    }
    if (encryptionError case final error?) {
      notices.add(
        _ComposerNotice(type: _ComposerNoticeType.error, message: error),
      );
    }
    if (onEncryptionReview != null) {
      notices.add(
        _ComposerNotice(
          type: _ComposerNoticeType.warning,
          message: l10n.verificationReviewNotice,
          actionLabel: l10n.commonOpen,
          onAction: onEncryptionReview,
        ),
      );
    }
    if (showPinnedMessageBanner) {
      notices.add(
        _PinnedMessageComposerBanner(
          key: const ValueKey<String>('composer-pinned-message-notice'),
          onView: onPinnedMessageBannerViewed,
          onHide: onPinnedMessageBannerHidden,
        ),
      );
    }
    if (showAttachmentWarning) {
      notices.add(
        _ComposerNotice(
          type: _ComposerNoticeType.warning,
          message: l10n.chatComposerAttachmentWarning,
        ),
      );
    }
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: notices,
    );
  }
}

class AxichatInvitePrompt extends StatelessWidget {
  const AxichatInvitePrompt({
    super.key,
    required this.onPrepare,
    required this.onDismiss,
  });

  final VoidCallback? onPrepare;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    if (context.designMode.isRefined) {
      return _ComposerAttachedBannerSurface(
        padding: EdgeInsets.symmetric(horizontal: spacing.m),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AxiButton.ghost(
                  size: AxiButtonSize.toolbar,
                  onPressed: onPrepare,
                  tooltip: l10n.chatAxichatInviteAdd,
                  child: Text(
                    l10n.chatAxichatInviteAddCompact,
                    style: context.textTheme.secondaryControl,
                  ),
                ),
              ),
            ),
            SizedBox(width: spacing.s),
            AxiIconButton.ghost(
              iconData: LucideIcons.x,
              semanticLabel: l10n.chatAxichatInviteDismiss,
              tooltip: l10n.chatAxichatInviteDismiss,
              color: context.colorScheme.mutedForeground,
              onPressed: onDismiss,
            ),
          ],
        ),
      );
    }
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.m,
          vertical: spacing.xs,
        ),
        child: AxiModalSurface(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.m,
            vertical: spacing.xs,
          ),
          child: AxiAdaptiveRow(
            leading: Text(
              l10n.chatAxichatInvitePrompt,
              style: context.textTheme.p,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AxiButton.outline(
                    size: AxiButtonSize.toolbar,
                    onPressed: onPrepare,
                    child: Text(l10n.chatAxichatInviteAdd),
                  ),
                ),
                SizedBox(width: spacing.s),
                AxiIconButton.ghost(
                  iconData: LucideIcons.x,
                  semanticLabel: l10n.chatAxichatInviteDismiss,
                  tooltip: l10n.chatAxichatInviteDismiss,
                  onPressed: onDismiss,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DebugComposerNotices extends StatelessWidget {
  const _DebugComposerNotices();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ComposerNotice(
          type: _ComposerNoticeType.error,
          message: 'Debug failed-send banner',
          onDismiss: () {},
        ),
        _ComposerNotice(
          type: _ComposerNoticeType.warning,
          message: 'Debug attachment warning banner',
        ),
        _ComposerNotice(
          type: _ComposerNoticeType.info,
          message: 'Debug retry/sync banner',
          actionLabel: 'Retry',
          onAction: () {},
        ),
      ],
    );
  }
}

class _DebugComposerOverlayBanner extends StatelessWidget {
  const _DebugComposerOverlayBanner();

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ReadOnlyComposerBanner(),
        SizedBox(height: spacing.s),
        _MessageSelectionToolbar(
          count: 2,
          onClear: () {},
          onCopy: () {},
          onShare: () {},
          shareStatus: RequestStatus.none,
          onForward: () {},
          onAddToCalendar: () {},
        ),
      ],
    );
  }
}

class _ComposerBannerVisibility extends StatefulWidget {
  const _ComposerBannerVisibility({
    required this.child,
    required this.visible,
    required this.minimumVisibleDuration,
    required this.slideOffset,
  });

  final Widget? child;
  final bool visible;
  final Duration minimumVisibleDuration;
  final Offset slideOffset;

  @override
  State<_ComposerBannerVisibility> createState() =>
      _ComposerBannerVisibilityState();
}

class _ComposerBannerVisibilityState extends State<_ComposerBannerVisibility> {
  Widget? displayedChild;
  DateTime? shownAt;
  Timer? hideTimer;
  Object switchKey = Object();

  @override
  void initState() {
    super.initState();
    displayedChild = widget.visible ? widget.child : null;
    shownAt = displayedChild == null ? null : DateTime.timestamp();
  }

  @override
  void didUpdateWidget(covariant _ComposerBannerVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncVisibility();
  }

  void _syncVisibility() {
    final nextChild = widget.child;
    if (widget.visible && nextChild != null) {
      hideTimer?.cancel();
      final previousChild = displayedChild;
      final needsNewKey =
          previousChild == null ||
          previousChild.runtimeType != nextChild.runtimeType ||
          previousChild.key != nextChild.key;
      setState(() {
        displayedChild = nextChild;
        if (previousChild == null || needsNewKey) {
          shownAt = DateTime.timestamp();
        }
        if (needsNewKey) {
          switchKey = Object();
        }
      });
      return;
    }
    if (displayedChild == null) {
      return;
    }
    final elapsed = shownAt == null
        ? widget.minimumVisibleDuration
        : DateTime.timestamp().difference(shownAt!);
    final remaining = widget.minimumVisibleDuration - elapsed;
    if (remaining > Duration.zero) {
      hideTimer?.cancel();
      hideTimer = Timer(remaining, _beginHide);
      return;
    }
    _beginHide();
  }

  void _beginHide() {
    hideTimer?.cancel();
    hideTimer = null;
    if (widget.visible || displayedChild == null) {
      return;
    }
    setState(() {
      displayedChild = null;
      shownAt = null;
      switchKey = Object();
    });
  }

  @override
  void dispose() {
    hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentChild = displayedChild == null
        ? const SizedBox.shrink(key: ValueKey<String>('composer-banner-empty'))
        : KeyedSubtree(
            key: ValueKey<Object>(switchKey),
            child: displayedChild!,
          );
    return AxiAnimatedSize(
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.hardEdge,
      child: AnimatedSwitcher(
        duration: context.reduceOrnamentalMotion
            ? Duration.zero
            : baseAnimationDuration,
        reverseDuration: context.reduceOrnamentalMotion
            ? Duration.zero
            : baseAnimationDuration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              ...previousChildren,
              if (currentChild case final Widget current) current,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          final curved = context.reduceOrnamentalMotion
              ? const AlwaysStoppedAnimation<double>(1)
              : CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                );
          return ClipRect(
            child: SlideTransition(
              position: Tween<Offset>(
                begin: widget.slideOffset,
                end: Offset.zero,
              ).animate(curved),
              child: SizeTransition(
                sizeFactor: curved,
                alignment: AlignmentDirectional.bottomStart,
                child: child,
              ),
            ),
          );
        },
        child: currentChild,
      ),
    );
  }
}

class _DebugComposerBannerCycle extends StatefulWidget {
  const _DebugComposerBannerCycle({required this.interval});

  final Duration interval;

  @override
  State<_DebugComposerBannerCycle> createState() =>
      _DebugComposerBannerCycleState();
}

class _DebugComposerBannerCycleState extends State<_DebugComposerBannerCycle> {
  Timer? cycleTimer;
  int currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant _DebugComposerBannerCycle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.interval != widget.interval) {
      _restartTimer();
    }
  }

  void _restartTimer() {
    cycleTimer?.cancel();
    if (widget.interval <= Duration.zero) {
      return;
    }
    cycleTimer = Timer.periodic(widget.interval, (_) {
      if (!mounted) return;
      setState(() {
        currentIndex++;
      });
    });
  }

  @override
  void dispose() {
    cycleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final debugMessage = Message(
      stanzaID: 'debug-composer-banner-quote',
      senderJid: 'debug@axi.im',
      chatId: 'debug@axi.im',
      timestamp: DateTime.fromMillisecondsSinceEpoch(0),
      body: 'Debug quote preview content.',
    );
    final banners = <Widget>[
      ComposerQuoteBanner(
        key: const ValueKey<String>('debug-quote-banner'),
        senderLabel: 'Debug Sender',
        previewText:
            previewTextForMessage(debugMessage) ??
            context.l10n.chatQuotedNoContent,
        isSelf: false,
        onClear: () {},
      ),
      _ComposerNotice(
        key: const ValueKey<String>('debug-error-banner'),
        type: _ComposerNoticeType.error,
        message: 'Debug failed-send banner',
        onDismiss: () {},
      ),
      _ComposerNotice(
        key: const ValueKey<String>('debug-warning-banner'),
        type: _ComposerNoticeType.warning,
        message: 'Debug attachment warning banner',
      ),
      _ComposerNotice(
        key: const ValueKey<String>('debug-info-banner'),
        type: _ComposerNoticeType.info,
        message: 'Debug retry/sync banner',
        actionLabel: 'Retry',
        onAction: () {},
      ),
      const _ReadOnlyComposerBanner(key: ValueKey<String>('debug-read-only')),
      const _RoomBootstrapComposerBanner(
        key: ValueKey<String>('debug-room-bootstrap'),
      ),
      _RoomJoinFailureComposerBanner(
        key: const ValueKey<String>('debug-room-failure'),
        detail: 'Membership is required to enter this room',
      ),
      _ComposerAttachedBannerSurface(
        key: const ValueKey<String>('debug-email-sync-banner'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _ComposerBannerLeading(
              child: Icon(
                LucideIcons.mailWarning,
                size: context.sizing.menuItemIconSize,
                color: colors.destructive,
              ),
            ),
            SizedBox(width: context.spacing.s),
            Expanded(
              child: Text(
                l10n.messageErrorServiceUnavailable,
                style: textTheme.p.copyWith(
                  color: colors.destructive,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
    final banner = banners[currentIndex % banners.length];
    return AnimatedSwitcher(
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      reverseDuration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            if (currentChild case final Widget current) current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        final curved = context.reduceOrnamentalMotion
            ? const AlwaysStoppedAnimation<double>(1)
            : CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.0, 0.08),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
      child: banner,
    );
  }
}

class _ComposerBottomOverlay extends StatelessWidget {
  const _ComposerBottomOverlay({
    required this.sourceBanner,
    this.notices,
    this.banner,
  });

  final Widget? sourceBanner;
  final Widget? notices;
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ComposerBannerVisibility(
          visible: sourceBanner != null,
          minimumVisibleDuration: Duration.zero,
          slideOffset: motion.composerBannerSlideOffset,
          child: sourceBanner,
        ),
        _ComposerBannerVisibility(
          visible: notices != null,
          minimumVisibleDuration: motion.composerBannerMinVisibilityDuration,
          slideOffset: motion.composerBannerSlideOffset,
          child: notices,
        ),
        _ComposerBannerVisibility(
          visible: banner != null,
          minimumVisibleDuration: motion.composerBannerMinVisibilityDuration,
          slideOffset: motion.composerBannerSlideOffset,
          child: banner,
        ),
      ],
    );
  }
}

String _composerSourcePreview(Message message, AppLocalizations l10n) =>
    previewTextForMessage(
      message,
      attachmentPreviewFallback: _quotedAttachmentPreviewFallbackText(
        message,
        l10n,
      ),
    ) ??
    l10n.chatQuotedNoContent;

String? _quotedAttachmentPreviewFallbackText(
  Message message,
  AppLocalizations l10n,
) {
  final metadataId = message.fileMetadataID?.trim();
  if (metadataId == null || metadataId.isEmpty) {
    return null;
  }
  return l10n.chatAttachmentFallbackLabel;
}
