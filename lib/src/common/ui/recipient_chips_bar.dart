// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/avatar/view/app_icon_avatar.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/address_autocomplete.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/app_theme.dart';
import 'package:axichat/src/common/ui/axi_adaptive_row.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_animated_size.dart';
import 'package:axichat/src/common/ui/axi_avatar.dart';
import 'package:axichat/src/common/ui/axi_confirm.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/axi_text_field.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_haptics.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_list_button.dart';
import 'package:axichat/src/common/ui/chips_bar.dart';
import 'package:axichat/src/common/ui/feedback_toast.dart';
import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/squircle_border.dart';
import 'package:axichat/src/common/ui/string_to_color.dart';
import 'package:axichat/src/common/ui/transport_choice_dialog.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum RecipientChipsBarPresentation { inlineComposer, form }

enum RecipientSuggestionScope {
  messaging,
  contacts,
  emailGuests,
  emailRules,
  blocklist;

  bool get excludesRoomAddresses => switch (this) {
    messaging || contacts => true,
    emailGuests || emailRules || blocklist => false,
  };
}

Future<List<ComposerRecipient>?> resolveRecipientMoves(
  BuildContext context, {
  required List<ComposerRecipient> Function() recipients,
  required MessageTransport transport,
  required ComposerRecipient? single,
  Contact? pinnedTarget,
  required ValueChanged<String> onLimitExceeded,
}) async {
  final original = List.of(recipients());
  final moving = [
    for (final (index, recipient) in original.indexed)
      if (single == null
          ? recipient.target.configuredTransport != transport
          : identical(single, recipient))
        index,
  ];
  if (moving.isEmpty) return null;
  for (final index in moving) {
    final recipient = original[index];
    if (!recipient.available ||
        (recipient.pinned &&
            (single != null ||
                pinnedTarget == null ||
                pinnedTarget.chat == null ||
                pinnedTarget.chat!.chatId != recipient.target.chat?.chatId ||
                pinnedTarget.configuredTransport != transport))) {
      context.showDisabledActionFeedback(
        reason: context.l10n.recipientModeConflict,
      );
      return null;
    }
  }
  final updated = List.of(original);
  for (final index in moving) {
    final recipient = original[index];
    final target = recipient.pinned
        ? pinnedTarget
        : recipient.targetForTransport(transport);
    final address = target?.composeAddress;
    if (target == null || address == null) {
      context.showDisabledActionFeedback(reason: context.l10n.jidInputInvalid);
      return null;
    }
    if (updated.any(
      (other) =>
          !identical(other, recipient) && other.matchesComposeAddress(target),
    )) {
      context.showDisabledActionFeedback(
        reason: context.l10n.recipientProtocolConflict,
      );
      return null;
    }
    if (exceedsComposeRecipientLimit(
      recipients: updated,
      target: target,
      replacing: recipient,
    )) {
      onLimitExceeded(
        context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
      );
      return null;
    }
    if (!recipient.pinned &&
        !await canAddRecipientAddress(context, address, transport: transport)) {
      return null;
    }
    if (!context.mounted) return null;
    updated[index] = recipient.withTarget(target);
  }
  final current = recipients();
  if (current.length != original.length ||
      original.indexed.any((pair) => !identical(current[pair.$1], pair.$2))) {
    return null;
  }
  return updated;
}

class RecipientChipsBar extends StatefulWidget {
  const RecipientChipsBar({
    super.key,
    required this.recipients,
    required this.availableChats,
    required this.onRecipientRemoved,
    required this.latestStatuses,
    required this.selfIdentity,
    this.presentation = RecipientChipsBarPresentation.form,
    this.suggestionScope = RecipientSuggestionScope.messaging,
    this.rosterItems = const <RosterItem>[],
    this.databaseSuggestionAddresses = const <String>[],
    this.selfJid,
    this.onRecipientAdded,
    this.onAddressWithTransportAdded,
    this.maxRecipients,
    this.deliveryModes = const {},
    this.deliveryMode,
    this.onDeliveryModeChanged,
    this.onMoveAll,
    this.onRecipientMoved,
    this.xmppInputController,
    this.xmppInputFocusNode,
    this.collapsedByDefault = false,
    this.suggestionAddresses = const <String>{},
    this.suggestionDomains = const <String>{},
    this.horizontalPadding = chipsBarHorizontalPadding,
    this.includeBorders = true,
    this.showEmailDeliveryInfo = false,
    this.emailDeliveryInfoTapRegionGroup,
    this.headerLabel,
    this.tapRegionGroup,
    this.allowAddressTargets = true,
    this.allowNewXmppAddresses = false,
    this.showSuggestionsWhenEmpty = true,
    this.resolveRuleAddress = RecipientRuleConditions.address,
    this.recipientAddError,
    this.readOnly = false,
    this.editingEnabled = true,
    this.autofocus = false,
    this.inputController,
    this.onInputChanged,
    this.inputFocusNode,
    this.inputError,
    this.pendingInputFeedback,
    this.inputHint,
  }) : assert(
         suggestionScope != RecipientSuggestionScope.emailRules ||
             (onRecipientAdded != null &&
                 deliveryMode == RecipientDeliveryMode.email),
       ),
       assert(
         (onRecipientAdded == null) != (onAddressWithTransportAdded == null),
       );

  final RecipientChipsBarPresentation presentation;
  final RecipientSuggestionScope suggestionScope;
  final List<ComposerRecipient> recipients;
  final List<Chat> availableChats;
  final List<RosterItem> rosterItems;
  final List<String> databaseSuggestionAddresses;
  final String? selfJid;
  final FutureOr<bool> Function(String address)? onRecipientAdded;
  final FutureOr<bool> Function(String address, MessageTransport transport)?
  onAddressWithTransportAdded;
  final int? maxRecipients;
  final Set<RecipientDeliveryMode> deliveryModes;
  final RecipientDeliveryMode? deliveryMode;
  final ValueChanged<RecipientDeliveryMode>? onDeliveryModeChanged;
  final Future<bool> Function(MessageTransport)? onMoveAll;
  final Future<bool> Function(ComposerRecipient, MessageTransport)?
  onRecipientMoved;
  final TextEditingController? xmppInputController;
  final FocusNode? xmppInputFocusNode;
  final ValueChanged<String> onRecipientRemoved;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final SelfAvatar selfIdentity;
  final bool collapsedByDefault;
  final Set<String> suggestionAddresses;
  final Set<String> suggestionDomains;
  final double horizontalPadding;
  final bool includeBorders;
  final bool showEmailDeliveryInfo;
  final Object? emailDeliveryInfoTapRegionGroup;
  final String? headerLabel;
  final Object? tapRegionGroup;
  final bool allowAddressTargets;
  final bool allowNewXmppAddresses;
  final bool showSuggestionsWhenEmpty;
  final String? Function(String) resolveRuleAddress;
  final String? Function(Contact target)? recipientAddError;
  final bool readOnly;
  final bool editingEnabled;
  final bool autofocus;
  final TextEditingController? inputController;
  final VoidCallback? onInputChanged;
  final FocusNode? inputFocusNode;
  final String? inputError;
  final Widget? pendingInputFeedback;
  final String? inputHint;

  bool get _usesDeliverySuggestions =>
      onDeliveryModeChanged != null &&
      suggestionScope != RecipientSuggestionScope.contacts;

  @override
  RecipientChipsBarState createState() => RecipientChipsBarState();
}

class _RecipientEntry {
  _RecipientEntry(this.controller, this.focusNode);

  TextEditingController controller;
  FocusNode focusNode;
  late VoidCallback onChanged;
  TextEditingValue lastInput = TextEditingValue.empty;
  int revision = 0;
  List<Contact> suggestions = const [];
  final highlightedIndex = ValueNotifier<int?>(null);

  void updateSuggestions(List<Contact> next) {
    suggestions = next;
    highlightedIndex.value = null;
  }
}

class _RecipientDeliverySection extends StatelessWidget {
  const _RecipientDeliverySection({
    required this.label,
    required this.count,
    required this.labelInset,
    required this.feedback,
    required this.canMove,
    required this.onMove,
    required this.children,
  });

  final String label;
  final int count;
  final double labelInset;
  final Widget? feedback;
  final bool Function(ComposerRecipient) canMove;
  final ValueChanged<ComposerRecipient> onMove;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DragTarget<ComposerRecipient>(
    onWillAcceptWithDetails: (details) => canMove(details.data),
    onAcceptWithDetails: (details) => onMove(details.data),
    builder: (context, candidates, _) => DecoratedBox(
      decoration: ShapeDecoration(
        color: candidates.isEmpty
            ? Colors.transparent
            : context.colorScheme.muted,
        shape: RoundedSuperellipseBorder(borderRadius: context.radius),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: .start,
          spacing: context.spacing.xs,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(start: labelInset),
              child: Text('$label · $count', style: context.textTheme.metadata),
            ),
            Wrap(
              crossAxisAlignment: .center,
              spacing: context.spacing.s,
              runSpacing: context.spacing.s,
              children: children,
            ),
            ?feedback,
          ],
        ),
      ),
    ),
  );
}

class _MovableRecipientChip extends StatelessWidget {
  const _MovableRecipientChip({
    required this.recipient,
    required this.destinations,
    required this.label,
    required this.onMove,
    required this.child,
  });

  final ComposerRecipient recipient;
  final List<MessageTransport> destinations;
  final String label;
  final ValueChanged<MessageTransport> onMove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final maxDrags = destinations.isEmpty ? 0 : 1;
    final feedback = ShadTheme(
      data: ShadTheme.of(context),
      child: Transform.translate(
        offset: Offset(context.spacing.s, -context.sizing.iconButtonTapTarget),
        child: Material(
          color: Colors.transparent,
          child: AxiButton.secondary(child: Text(label)),
        ),
      ),
    );
    return Semantics(
      customSemanticsActions: {
        for (final transport in destinations)
          CustomSemanticsAction(
            label: context.l10n.recipientMoveToTransport(
              transport.protocolLabel(context.l10n),
            ),
          ): () =>
              onMove(transport),
      },
      child:
          defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS
          ? LongPressDraggable(
              data: recipient,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              maxSimultaneousDrags: maxDrags,
              feedback: feedback,
              child: child,
            )
          : Draggable(
              data: recipient,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              maxSimultaneousDrags: maxDrags,
              feedback: feedback,
              child: child,
            ),
    );
  }
}

class RecipientChipsBarState extends State<RecipientChipsBar>
    with SingleTickerProviderStateMixin {
  static final _addressSeparator = RegExp(r'[,;]');
  static final _domainWithSeparator = RegExp(r'@[^@,;]*[,;]');
  static const _maxRecipientSuggestions = 8;
  static const _collapsedVisibleCount = 4;

  late Object _tapRegionGroup;
  final Object _fallbackTapRegionGroup = Object();
  late final _RecipientEntry _primaryEntry;
  late final _RecipientEntry _xmppEntry;
  final FocusNode _headerFocusNode = FocusNode();
  final FocusNode _disclosureFocusNode = FocusNode();
  bool _expanded = false;
  late bool _barCollapsed;
  bool _headerFocused = false;
  late List<ComposerRecipient> _renderedRecipients;
  final Map<String, Timer> _enteringChips = <String, Timer>{};
  final Map<String, Timer> _removingChips = <String, Timer>{};
  Duration _animationDuration = chipsBarAnimationDuration;
  Future<bool>? _pendingRecipientSubmission;
  String? _pendingRemovalKey;
  late final AnimationController _collapseController;
  late final Animation<double> _collapseAnimation;
  String? _ownNormalizedJid;
  List<RosterItem> _lastRosterItems = const <RosterItem>[];
  List<Chat> _lastAvailableChats = const <Chat>[];
  List<ComposerRecipient> _lastRecipients = const <ComposerRecipient>[];
  Map<String, String> _avatarPathsByJid = const <String, String>{};
  List<Chat> _availableAutocompleteChats = const <Chat>[];
  Map<MessageTransport, List<Contact>> _deliverySuggestions = const {};
  late Map<MessageTransport?, Iterable<Contact> Function(String, String)>
  _optionsBuilders;

  bool get _hasRecipientCapacity => switch (widget.maxRecipients) {
    final limit? => widget.recipients.length < limit,
    null => true,
  };

  Future<bool> submitAddress() => _handleAutocompleteSubmit(_primaryEntry);

  RecipientDeliveryMode? get _visibleDeliveryMode {
    final mode = widget.deliveryMode;
    final otherInput = _inputHiddenBy(mode?.transport);
    return widget.deliveryModes.contains(RecipientDeliveryMode.mixed) &&
            otherInput != null &&
            (otherInput.focusNode.hasFocus ||
                otherInput.lastInput.text.trim().isNotEmpty)
        ? RecipientDeliveryMode.mixed
        : mode;
  }

  _RecipientEntry? _inputHiddenBy(MessageTransport? transport) =>
      switch ((widget.suggestionScope, transport)) {
        (RecipientSuggestionScope.contacts, _) || (_, null) => null,
        (_, MessageTransport.email) => _xmppEntry,
        (_, MessageTransport.xmpp) => _primaryEntry,
      };

  @override
  void initState() {
    super.initState();
    _primaryEntry = _createEntry(widget.inputController, widget.inputFocusNode);
    _xmppEntry = _createEntry(
      widget.xmppInputController,
      widget.xmppInputFocusNode,
    );
    _tapRegionGroup = widget.tapRegionGroup ?? _fallbackTapRegionGroup;
    _renderedRecipients = _visibleRecipientsForState();
    _barCollapsed = widget.collapsedByDefault;
    _collapseController = AnimationController(
      vsync: this,
      duration: chipsBarAnimationDuration,
      value: _barCollapsed ? 0 : 1,
    );
    _collapseAnimation = CurvedAnimation(
      parent: _collapseController,
      curve: Curves.easeInOutCubic,
    );
    _refreshRecipientData();
  }

  _RecipientEntry _createEntry(
    TextEditingController? controller,
    FocusNode? focusNode,
  ) {
    final entry = _RecipientEntry(
      controller ?? TextEditingController(),
      focusNode ?? FocusNode(),
    );
    entry.lastInput = entry.controller.value;
    entry.onChanged = () => _handleTextChanged(entry);
    entry.controller.addListener(entry.onChanged);
    entry.focusNode.onKeyEvent = (_, event) => _handleKeyEvent(entry, event);
    return entry;
  }

  void _updateEntry(
    _RecipientEntry entry, {
    required TextEditingController? previousController,
    required TextEditingController? controller,
    required FocusNode? previousFocusNode,
    required FocusNode? focusNode,
  }) {
    if (previousController != controller) {
      entry.revision += 1;
      entry.controller.removeListener(entry.onChanged);
      final value = entry.controller.value;
      if (previousController == null) entry.controller.dispose();
      entry.controller = controller ?? TextEditingController.fromValue(value);
      entry.lastInput = entry.controller.value;
      entry.controller.addListener(entry.onChanged);
    }
    if (previousFocusNode != focusNode) {
      entry.focusNode.onKeyEvent = null;
      if (previousFocusNode == null) entry.focusNode.dispose();
      entry.focusNode = focusNode ?? FocusNode();
      entry.focusNode.onKeyEvent = (_, event) => _handleKeyEvent(entry, event);
    }
  }

  void _disposeEntry(
    _RecipientEntry entry,
    TextEditingController? controller,
    FocusNode? focusNode,
  ) {
    entry.controller.removeListener(entry.onChanged);
    entry.focusNode.onKeyEvent = null;
    if (controller == null) entry.controller.dispose();
    if (focusNode == null) entry.focusNode.dispose();
    entry.highlightedIndex.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animationDuration = context.reduceOrnamentalMotion
        ? Duration.zero
        : chipsBarAnimationDuration;
    _collapseController.duration = _animationDuration;
    if (_animationDuration == Duration.zero) {
      _collapseController.value = _barCollapsed ? 0 : 1;
      for (final timer in _enteringChips.values) {
        timer.cancel();
      }
      for (final timer in _removingChips.values) {
        timer.cancel();
      }
      _enteringChips.clear();
      _removingChips.clear();
      _renderedRecipients = _visibleRecipientsForState();
    }
  }

  @override
  void didUpdateWidget(covariant RecipientChipsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recipients.length <= _collapsedVisibleCount &&
        _disclosureFocusNode.hasPrimaryFocus) {
      _headerFocusNode.requestFocus();
    }
    _updateEntry(
      _primaryEntry,
      previousController: oldWidget.inputController,
      controller: widget.inputController,
      previousFocusNode: oldWidget.inputFocusNode,
      focusNode: widget.inputFocusNode,
    );
    _updateEntry(
      _xmppEntry,
      previousController: oldWidget.xmppInputController,
      controller: widget.xmppInputController,
      previousFocusNode: oldWidget.xmppInputFocusNode,
      focusNode: widget.xmppInputFocusNode,
    );
    if (!identical(oldWidget.tapRegionGroup, widget.tapRegionGroup)) {
      _tapRegionGroup = widget.tapRegionGroup ?? _fallbackTapRegionGroup;
    }
    if (oldWidget.collapsedByDefault != widget.collapsedByDefault) {
      _barCollapsed = widget.collapsedByDefault;
      _animateCollapse(_barCollapsed);
    }
    if (widget.inputError != null &&
        oldWidget.inputError != widget.inputError) {
      _expandForError();
    }
    _syncRenderedRecipients();
    _prunePendingRemoval();
    _refreshRecipientData(oldWidget);
  }

  @override
  void dispose() {
    _disposeEntry(_primaryEntry, widget.inputController, widget.inputFocusNode);
    _disposeEntry(
      _xmppEntry,
      widget.xmppInputController,
      widget.xmppInputFocusNode,
    );
    _headerFocusNode.dispose();
    _disclosureFocusNode.dispose();
    for (final timer in _enteringChips.values) {
      timer.cancel();
    }
    for (final timer in _removingChips.values) {
      timer.cancel();
    }
    _collapseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final recipients = widget.recipients;
    final includedRecipients = recipients.includedRecipients;
    final emailRecipientCount = includedRecipients.emailRecipients.length;
    final mode = _visibleDeliveryMode;
    final hasDeliverySelector = widget.onDeliveryModeChanged != null;
    final showDeliveryModes =
        hasDeliverySelector &&
        !_barCollapsed &&
        !widget.readOnly &&
        (widget.deliveryModes.length > 1 ||
            (widget.deliveryModes.isNotEmpty &&
                !widget.deliveryModes.contains(mode)));
    final choosingDelivery = showDeliveryModes && mode == null;
    final headerLabel =
        widget.headerLabel ??
        (hasDeliverySelector || mode != null
            ? l10n.emailRecipientTo
            : l10n.recipientsHeaderTitle);
    final emailRule =
        widget.suggestionScope == RecipientSuggestionScope.emailRules;
    final header = !showDeliveryModes && mode != null && !emailRule
        ? '$headerLabel · ${mode.label(l10n)}'
        : headerLabel;
    final avatarPathsByJid = _avatarPathsByJid;
    final showGroups = mode == RecipientDeliveryMode.mixed;
    final editors = <MessageTransport?, _RecipientEntry>{
      if (!hasDeliverySelector)
        null: _primaryEntry
      else if (showGroups) ...{
        if (_allowsEntry(MessageTransport.email))
          MessageTransport.email: _primaryEntry,
        if (_allowsEntry(MessageTransport.xmpp))
          MessageTransport.xmpp: _xmppEntry,
      } else if (mode != null && widget.deliveryModes.contains(mode))
        mode.transport:
            mode == RecipientDeliveryMode.xmpp &&
                widget.suggestionScope != RecipientSuggestionScope.contacts
            ? _xmppEntry
            : _primaryEntry,
    };
    late final pendingTransport = editors.entries
        .where((editor) => editor.value.controller.text.trim().isNotEmpty)
        .firstOrNull
        ?.key;
    final Widget? disclosure =
        !showGroups && recipients.length > _collapsedVisibleCount
        ? _ActionChip(
            key: const ValueKey('recipient-list-disclosure'),
            focusNode: _disclosureFocusNode,
            expanded: _expanded,
            label: _expanded
                ? l10n.recipientsCollapse
                : l10n.recipientsOverflowMore(
                    recipients.length - _collapsedVisibleCount,
                  ),
            icon: _expanded ? Icons.expand_less : Icons.add,
            onPressed: () => _toggleListExpansion(!_expanded),
          )
        : null;
    late final activeRecipients = Set<ComposerRecipient>.identity()
      ..addAll(recipients);
    final chipsByTransport = <MessageTransport?, List<Widget>>{};
    for (final recipient in _renderedRecipients) {
      final movable = showGroups && !recipient.pinned && recipient.available;
      final target = recipient.target;
      final address = target.chat == null
          ? target.resolvedAddress
          : target.composeAddress;
      final label = address ?? l10n.recipientsFallbackLabel;
      final transport = target.configuredTransport;
      final entry = editors[hasDeliverySelector ? transport : null];
      final removable =
          !widget.readOnly && widget.editingEnabled && !recipient.pinned;
      final chip = _AnimatedChipWrapper(
        key: ValueKey('recipient-${recipient.key}'),
        isEntering: _enteringChips.containsKey(recipient.key),
        isRemoving: _removingChips.containsKey(recipient.key),
        child: _RecipientChip(
          recipient: recipient,
          avatarPathsByJid: avatarPathsByJid,
          selfIdentity: widget.selfIdentity,
          label: label,
          status: _statusFor(recipient),
          draggable: movable,
          pendingRemoval: _pendingRemovalKey == recipient.key,
          onEdit:
              !removable ||
                  !widget.allowAddressTargets ||
                  recipient.isRoom ||
                  _pendingRecipientSubmission != null
              ? null
              : address != null && entry != null
              ? () => _editRecipient(entry, recipient, address)
              : recipient.needsTransportSelection &&
                    mode?.transport != null &&
                    widget.onRecipientMoved != null
              ? () => unawaited(_moveRecipient(recipient, mode!.transport!))
              : null,
          onRemove: removable ? () => _removeRecipient(recipient.key) : null,
        ),
      );
      final group = showGroups ? transport : null;
      (chipsByTransport[group] ??= []).add(
        movable
            ? _MovableRecipientChip(
                recipient: recipient,
                label: label,
                destinations: [
                  if (activeRecipients.contains(recipient))
                    for (final transport in MessageTransport.values)
                      if (_allowsRecipientMove(recipient, transport)) transport,
                ],
                onMove: (transport) =>
                    unawaited(_moveRecipient(recipient, transport)),
                child: chip,
              )
            : chip,
      );
    }
    final ungroupedChips = chipsByTransport[null] ?? const <Widget>[];
    final barBackground = switch (widget.presentation) {
      RecipientChipsBarPresentation.inlineComposer => Colors.transparent,
      RecipientChipsBarPresentation.form => chipsBarBackground(context, colors),
    };
    final spacing = context.spacing;
    final contentPadding = EdgeInsets.only(
      left: widget.horizontalPadding,
      right: widget.horizontalPadding,
      top: choosingDelivery ? 0 : spacing.s,
      bottom: spacing.s,
    );
    final showEmailDeliveryInfo =
        widget.showEmailDeliveryInfo && emailRecipientCount > 1;
    final headerMinHeight =
        showDeliveryModes ||
            widget.presentation == RecipientChipsBarPresentation.inlineComposer
        ? context.sizing.iconButtonTapTarget
        : chipsBarHeight;
    final headerPadding = EdgeInsetsDirectional.only(
      start: widget.horizontalPadding,
      end: showEmailDeliveryInfo ? spacing.xs : widget.horizontalPadding,
      top: spacing.s,
      bottom: spacing.s,
    );
    final arrowIcon = _barCollapsed
        ? Icons.keyboard_arrow_down
        : Icons.keyboard_arrow_up;
    final primaryDomain = context.select<SettingsCubit, String>(
      (cubit) => cubit.state.endpointConfig.domain,
    );
    final fields = <MessageTransport?, Widget>{
      for (final MapEntry(key: transport, value: entry) in editors.entries)
        transport: _AnimatedChipWrapper(
          key: GlobalObjectKey(entry),
          child: Focus(
            canRequestFocus: false,
            onFocusChange: (hasFocus) =>
                _handleEntryFocusChanged(entry, hasFocus),
            child: AutofillGroup(
              child: _RecipientAutocompleteOverlay(
                inputHint: widget.inputHint,
                allowAddressList: _allowAddressList,
                autofocus: widget.autofocus && identical(entry, _primaryEntry),
                editingEnabled: widget.editingEnabled,
                controller: entry.controller,
                focusNode: entry.focusNode,
                tapRegionGroup: _tapRegionGroup,
                fieldPadding:
                    chipsByTransport.containsKey(showGroups ? transport : null)
                    ? EdgeInsetsDirectional.only(start: spacing.s)
                    : EdgeInsets.symmetric(
                        horizontal: recipientHeaderTextInset(context),
                      ),
                avatarPathsByJid: _avatarPathsByJid,
                selfIdentity: widget.selfIdentity,
                showSuggestionsWhenEmpty: widget.showSuggestionsWhenEmpty,
                primaryDomain: primaryDomain,
                matchOptions: _optionsBuilders[transport]!,
                highlightedIndexListenable: entry.highlightedIndex,
                onOptionsChanged: entry.updateSuggestions,
                onSubmitted: () => _handleAutocompleteSubmit(entry),
                onRecipientAdded: (target) => _submitSuggestion(entry, target),
              ),
            ),
          ),
        ),
    };
    final input = fields[hasDeliverySelector ? mode?.transport : null];
    final headerToggle = FocusableActionDetector(
      enabled: widget.editingEnabled,
      focusNode: _headerFocusNode,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            unawaited(_toggleBarCollapsed());
            return null;
          },
        ),
      },
      onShowFocusHighlight: (focused) {
        if (_headerFocused == focused) return;
        setState(() => _headerFocused = focused);
      },
      child: Semantics(
        container: true,
        button: true,
        enabled: widget.editingEnabled,
        toggled: !_barCollapsed,
        label: l10n.recipientsSemantics(
          recipients.length,
          _barCollapsed
              ? l10n.recipientsStateCollapsed
              : l10n.recipientsStateExpanded,
        ),
        hint: _barCollapsed
            ? l10n.recipientsHintExpand
            : l10n.recipientsHintCollapse,
        onTap: widget.editingEnabled ? _toggleBarCollapsed : null,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.editingEnabled ? _toggleBarCollapsed : null,
            child: AnimatedContainer(
              duration: _animationDuration,
              curve: Curves.easeInOutCubic,
              constraints: BoxConstraints(minHeight: headerMinHeight),
              padding: headerPadding,
              decoration: BoxDecoration(
                border: _headerFocused
                    ? Border.fromBorderSide(
                        context.borderSide.copyWith(color: colors.primary),
                      )
                    : null,
              ),
              child: Row(
                mainAxisSize: showDeliveryModes
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                children: [
                  AnimatedSwitcher(
                    duration: _animationDuration,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _pendingRecipientSubmission != null
                        ? AxiProgressIndicator(
                            iconSize: context.sizing.menuItemIconSize,
                            color: colors.mutedForeground,
                          )
                        : Icon(
                            arrowIcon,
                            key: ValueKey<bool>(_barCollapsed),
                            size: context.sizing.menuItemIconSize,
                            color: colors.mutedForeground,
                          ),
                  ),
                  SizedBox(width: spacing.xxs),
                  Flexible(
                    fit: showDeliveryModes ? FlexFit.loose : FlexFit.tight,
                    child: AxiAdaptiveRow(
                      mainAxisSize: .min,
                      wrapWhenNeeded: !showDeliveryModes,
                      spacing: showDeliveryModes ? spacing.xs : spacing.s,
                      leading: Text(
                        header,
                        maxLines: showDeliveryModes ? 1 : null,
                        overflow: showDeliveryModes
                            ? TextOverflow.ellipsis
                            : null,
                        style: emailRule
                            ? context.textTheme.small.strong
                            : context.textTheme.secondaryControl,
                      ),
                      trailing: Row(
                        mainAxisSize: .min,
                        children: [
                          if (recipients.isNotEmpty)
                            Flexible(
                              child: _RecipientsAvatarStrip(
                                recipients: recipients,
                                avatarPathsByJid: avatarPathsByJid,
                                selfIdentity: widget.selfIdentity,
                              ),
                            ),
                          if (recipients.isNotEmpty)
                            SizedBox(width: spacing.xs),
                          Text(
                            '· ${recipients.length}',
                            style: context.textTheme.secondaryControl,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final prompt = Padding(
      padding: EdgeInsetsDirectional.only(
        start: widget.horizontalPadding + recipientHeaderTextInset(context),
      ),
      child: Text(
        widget.suggestionScope == RecipientSuggestionScope.contacts
            ? l10n.contactsChooseAddressType
            : '${l10n.chatTransportChoiceTitle}${l10n.commonLabelSeparator.trimRight()}',
        style: context.textTheme.small,
      ),
    );
    final surface = ChipsBarSurface(
      duration: _animationDuration,
      backgroundColor: barBackground,
      padding: .zero,
      borderSide:
          widget.includeBorders &&
              widget.presentation == RecipientChipsBarPresentation.form
          ? context.borderSide
          : BorderSide.none,
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Row(
            crossAxisAlignment: .start,
            children: [
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: choosingDelivery ? 1.0 : 0.0),
                  duration: _animationDuration,
                  curve: Curves.easeOutCubic,
                  child: showDeliveryModes
                      ? _RecipientDeliverySelector(
                          modes: widget.deliveryModes,
                          selected: mode,
                          onChanged:
                              widget.editingEnabled &&
                                  _pendingRecipientSubmission == null
                              ? _selectDeliveryMode
                              : null,
                        )
                      : null,
                  builder: (context, progress, selector) {
                    if (selector == null) return headerToggle;
                    final inline = choosingDelivery || progress > 0;
                    final position = choosingDelivery ? 1.0 : progress;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (inline)
                          Align(
                            alignment: AlignmentDirectional.topStart,
                            heightFactor: position,
                            child: headerToggle,
                          ),
                        Align(
                          alignment: AlignmentDirectional(1 - 2 * position, 0),
                          child: AxiAdaptiveRow(
                            mainAxisSize: inline ? .min : .max,
                            spacing: inline
                                ? spacing.s + spacing.xs
                                : spacing.xxs,
                            allowLeadingWrap: inline,
                            wrapWhenBothLong:
                                !inline &&
                                widget.presentation ==
                                    RecipientChipsBarPresentation
                                        .inlineComposer,
                            leading: inline
                                ? Visibility(
                                    visible: choosingDelivery,
                                    maintainSize: true,
                                    maintainAnimation: true,
                                    maintainState: true,
                                    child: prompt,
                                  )
                                : headerToggle,
                            trailing: Padding(
                              padding: EdgeInsetsDirectional.only(
                                end: showEmailDeliveryInfo
                                    ? spacing.xxs
                                    : widget.horizontalPadding,
                              ),
                              child: selector,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (showEmailDeliveryInfo)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: widget.horizontalPadding,
                  ),
                  child: _RecipientEmailDeliveryInfo(
                    message: emailRecipientCount == includedRecipients.length
                        ? l10n.draftSeparateEmails
                        : l10n.draftSeparateEmailsMixed,
                    tapRegionGroup:
                        widget.emailDeliveryInfoTapRegionGroup ??
                        _tapRegionGroup,
                  ),
                ),
            ],
          ),
          ClipRect(
            child: ExcludeFocus(
              excluding: _barCollapsed,
              child: ExcludeSemantics(
                excluding: _barCollapsed,
                child: IgnorePointer(
                  ignoring: _barCollapsed,
                  child: SizeTransition(
                    sizeFactor: _collapseAnimation,
                    alignment: AlignmentDirectional.topStart,
                    child: AxiAnimatedSize(
                      duration: _animationDuration,
                      curve: Curves.easeInOutCubic,
                      alignment: AlignmentDirectional.topStart,
                      child: Padding(
                        padding: contentPadding,
                        child: Column(
                          crossAxisAlignment: .start,
                          spacing: spacing.s,
                          children: [
                            if (showGroups)
                              for (final transport in [
                                MessageTransport.email,
                                MessageTransport.xmpp,
                              ])
                                _RecipientDeliverySection(
                                  label: transport.protocolLabel(l10n),
                                  feedback: transport == pendingTransport
                                      ? widget.pendingInputFeedback
                                      : null,
                                  labelInset:
                                      widget.presentation ==
                                          RecipientChipsBarPresentation.form
                                      ? recipientHeaderTextInset(context)
                                      : 0,
                                  count: widget.recipients
                                      .where(
                                        (recipient) =>
                                            recipient
                                                .target
                                                .configuredTransport ==
                                            transport,
                                      )
                                      .length,
                                  canMove: (recipient) =>
                                      _canMoveRecipient(recipient, transport),
                                  onMove: (recipient) => unawaited(
                                    _moveRecipient(recipient, transport),
                                  ),
                                  children: [
                                    ...?chipsByTransport[transport],
                                    if (!widget.readOnly &&
                                        _hasRecipientCapacity)
                                      ?fields[transport],
                                  ],
                                ),
                            if (!showGroups || ungroupedChips.isNotEmpty)
                              Wrap(
                                crossAxisAlignment: .center,
                                spacing: spacing.s,
                                runSpacing: spacing.s,
                                children: [
                                  for (final (index, chip)
                                      in ungroupedChips.indexed) ...[
                                    if (index == _collapsedVisibleCount &&
                                        disclosure != null)
                                      disclosure,
                                    chip,
                                  ],
                                  if (ungroupedChips.length <=
                                          _collapsedVisibleCount &&
                                      disclosure != null)
                                    disclosure,
                                  if (!widget.readOnly &&
                                      _hasRecipientCapacity &&
                                      !showGroups &&
                                      input != null)
                                    emailRule
                                        ? Semantics(
                                            label: headerLabel,
                                            child: input,
                                          )
                                        : input,
                                ],
                              ),
                            if (widget.inputError case final error?)
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  error,
                                  style: context.textTheme.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return FocusTraversalGroup(child: surface);
  }

  void _selectDeliveryMode(RecipientDeliveryMode mode) {
    final method = mode.transport;
    final move = widget.onMoveAll;
    final assignPending =
        method != null &&
        move != null &&
        widget.recipients.any(
          (recipient) => !recipient.pinned && recipient.needsTransportSelection,
        );
    if (!assignPending &&
        mode == widget.deliveryMode &&
        mode == _visibleDeliveryMode) {
      return;
    }
    if (_inputHiddenBy(method) case final otherInput?) {
      final l10n = context.l10n;
      if (otherInput.controller.text.trim().isNotEmpty) {
        context.showDisabledActionFeedback(
          reason: l10n.composerPendingRecipientRequired,
        );
        return;
      }
      if (widget.recipients.any(
        (recipient) =>
            (!recipient.pinned || assignPending) &&
            recipient.target.configuredTransport != null &&
            recipient.target.configuredTransport != method,
      )) {
        if (move != null && method != null) {
          unawaited(_confirmMoveAll(method));
        } else {
          context.showDisabledActionFeedback(
            reason: l10n.recipientModeConflict,
          );
        }
        return;
      }
      if (assignPending) {
        _unfocusRecipientFields();
        unawaited(_trackSubmission(move(method)));
        return;
      }
    }
    _unfocusRecipientFields();
    widget.onDeliveryModeChanged?.call(mode);
  }

  void _unfocusRecipientFields() {
    _primaryEntry.focusNode.unfocus();
    _xmppEntry.focusNode.unfocus();
  }

  Future<void> _confirmMoveAll(MessageTransport transport) async {
    final original = List.of(widget.recipients);
    final label = transport.protocolLabel(context.l10n);
    final approved = await confirm(
      context,
      message: context.l10n.recipientMoveAllPrompt(label),
      confirmLabel: context.l10n.recipientMoveToTransport(label),
      destructiveConfirm: false,
    );
    if (!mounted ||
        approved != true ||
        !widget.editingEnabled ||
        widget.readOnly ||
        _pendingRecipientSubmission != null ||
        !widget.deliveryModes.any((mode) => mode.transport == transport) ||
        !listEquals(original, widget.recipients)) {
      return;
    }
    if (widget.onMoveAll case final move?) {
      _unfocusRecipientFields();
      await _trackSubmission(move(transport));
    }
  }

  bool _canMoveRecipient(
    ComposerRecipient recipient,
    MessageTransport transport,
  ) =>
      _allowsRecipientMove(recipient, transport) &&
      widget.recipients.any((current) => identical(current, recipient));

  bool _allowsRecipientMove(
    ComposerRecipient recipient,
    MessageTransport transport,
  ) =>
      widget.onRecipientMoved != null &&
      widget.editingEnabled &&
      !widget.readOnly &&
      _pendingRecipientSubmission == null &&
      !recipient.pinned &&
      recipient.available &&
      recipient.target.configuredTransport != transport &&
      _allowsEntry(transport);

  bool _allowsEntry(MessageTransport transport) =>
      widget.deliveryModes.contains(RecipientDeliveryMode.mixed) ||
      widget.deliveryModes.contains(
        transport.isEmail
            ? RecipientDeliveryMode.email
            : RecipientDeliveryMode.xmpp,
      );

  Future<void> _moveRecipient(
    ComposerRecipient recipient,
    MessageTransport transport,
  ) async {
    if (!_canMoveRecipient(recipient, transport)) return;
    await _trackSubmission(widget.onRecipientMoved!(recipient, transport));
  }

  Future<bool> _trackSubmission(Future<bool> pending) async {
    setState(() {
      _pendingRecipientSubmission = pending;
    });
    try {
      return await pending;
    } finally {
      if (mounted) setState(() => _pendingRecipientSubmission = null);
    }
  }

  Map<String, String> _computeAvatarPaths() {
    final next = <String, String>{};
    void addAvatar(String? key, String? source) {
      final normalizedKey = key?.trim().toLowerCase();
      final normalizedPath = source?.trim();
      if (normalizedKey == null ||
          normalizedKey.isEmpty ||
          normalizedPath == null ||
          normalizedPath.isEmpty) {
        return;
      }
      next.putIfAbsent(normalizedKey, () => normalizedPath);
    }

    for (final item in widget.rosterItems) {
      addAvatar(item.jid, item.avatarPath ?? item.contactAvatarPath);
    }
    for (final chat in widget.availableChats) {
      final path = chat.effectiveAvatarPath;
      for (final key in chat.identityAddresses) {
        addAvatar(key, path);
      }
    }
    for (final recipient in widget.recipients) {
      final path = recipient.target.effectiveAvatarPath;
      for (final key in recipient.target.identityAddresses) {
        addAvatar(key, path);
      }
    }
    return next;
  }

  bool _sameRosterContacts(List<RosterItem> items) {
    if (items.length != _lastRosterItems.length) return false;
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final previous = _lastRosterItems[index];
      if (item.jid != previous.jid ||
          item.title != previous.title ||
          item.contactDisplayName != previous.contactDisplayName ||
          item.avatarPath != previous.avatarPath ||
          item.contactAvatarPath != previous.contactAvatarPath) {
        return false;
      }
    }
    return true;
  }

  void _refreshRecipientData([RecipientChipsBar? previous]) {
    final recipients = widget.recipients;
    if (previous == null ||
        !_sameRosterContacts(widget.rosterItems) ||
        !listEquals(widget.availableChats, _lastAvailableChats) ||
        !listEquals(recipients, _lastRecipients) ||
        recipients.indexed.any(
          (entry) =>
              entry.$2.target.effectiveAvatarPath !=
              _lastRecipients[entry.$1].target.effectiveAvatarPath,
        )) {
      _lastRosterItems = List.of(widget.rosterItems);
      _lastAvailableChats = List.of(widget.availableChats);
      _lastRecipients = List.of(recipients);
      _avatarPathsByJid = _computeAvatarPaths();
    } else if (previous.selfJid == widget.selfJid &&
        previous.allowAddressTargets == widget.allowAddressTargets &&
        previous.suggestionScope == widget.suggestionScope &&
        previous.deliveryMode == widget.deliveryMode &&
        previous._usesDeliverySuggestions == widget._usesDeliverySuggestions &&
        (widget._usesDeliverySuggestions ||
            _sameAddressSuggestions(previous))) {
      return;
    }

    _ownNormalizedJid = _normalizeAddress(widget.selfJid);
    final pools = _computeSuggestionPools();
    late final addresses = AddressAutocompleteIndex(pools.addresses);
    late final contacts = pools.availableChats.recipientSuggestionContacts();
    _availableAutocompleteChats = pools.availableChats;
    _deliverySuggestions = pools.deliverySuggestions;
    _optionsBuilders = {
      for (final transport in [null, ...MessageTransport.values])
        transport: (raw, domain) =>
            transport == null ||
                widget.suggestionScope == RecipientSuggestionScope.contacts
            ? _autocompleteOptions(
                raw,
                pools.availableChats,
                pools.domains,
                addresses,
                contacts,
                primaryDomain: domain,
                excludedKeys: _excludedSuggestionKeys(),
              )
            : _displayableDeliverySuggestions(transport, raw),
    };
  }

  bool _sameAddressSuggestions(RecipientChipsBar previous) =>
      setEquals(previous.suggestionDomains, widget.suggestionDomains) &&
      setEquals(previous.suggestionAddresses, widget.suggestionAddresses) &&
      (previous.databaseSuggestionAddresses ==
              widget.databaseSuggestionAddresses ||
          listEquals(
            previous.databaseSuggestionAddresses,
            widget.databaseSuggestionAddresses,
          ));

  ({
    List<Chat> availableChats,
    Set<String> domains,
    Set<String> addresses,
    Map<MessageTransport, List<Contact>> deliverySuggestions,
  })
  _computeSuggestionPools() {
    final hiddenAddresses = widget.availableChats
        .where(
          (chat) =>
              chat.hidden ||
              (widget.suggestionScope.excludesRoomAddresses && chat.isXmppRoom),
        )
        .expand((chat) => chat.identityAddresses)
        .map(_normalizeAddress)
        .whereType<String>()
        .toSet();
    final availableChats = widget.availableChats
        .where(
          (chat) =>
              !chat.hidden &&
              (widget.suggestionScope == RecipientSuggestionScope.blocklist ||
                  !chat.isXmppRoom),
        )
        .where((chat) => !chat.isAxichatWelcomeThread)
        .where((chat) => !chat.isAxiImServerAnnouncementThread)
        .toList(growable: false);
    final recipients = widget.recipients;
    final Set<String> nextDomains;
    final Set<String> nextAddresses;
    if (!widget.allowAddressTargets || widget._usesDeliverySuggestions) {
      nextDomains = const <String>{};
      nextAddresses = const <String>{};
    } else {
      final domains = <String>{
        ...switch (widget.deliveryMode) {
          RecipientDeliveryMode.email => defaultAddressAutocompleteDomains,
          RecipientDeliveryMode.xmpp => xmppAddressDomainHints,
          _ => knownMessageTransportDomainHints(),
        },
        ...widget.suggestionDomains,
      };
      final addresses = <String>{};
      void addAddress(String? raw) {
        final value = raw?.trim();
        if (value == null || value.isEmpty) return;
        if (_isRoomNick(value)) return;
        if (_isExcludedMucServiceAddress(value)) return;
        if (_isOwnAddress(value)) return;
        if (_isWelcomeThreadAddress(value)) return;
        final normalized = _normalizeAddress(value);
        if (normalized != null && hiddenAddresses.contains(normalized)) return;
        final domain = _extractDomain(value);
        if (domain != null) domains.add(domain);
        if (_acceptsAddressSuggestion(value)) {
          addresses.add(value);
        }
      }

      for (final suggestion in widget.suggestionAddresses) {
        addAddress(suggestion);
      }
      for (final suggestion in widget.databaseSuggestionAddresses) {
        addAddress(suggestion);
      }
      for (final chat in availableChats) {
        for (final address in chat.identityAddresses) {
          addAddress(address);
        }
      }
      for (final recipient in recipients) {
        for (final address in recipient.target.identityAddresses) {
          addAddress(address);
        }
      }
      nextDomains = domains;
      nextAddresses = addresses;
    }
    return (
      availableChats: availableChats,
      domains: nextDomains,
      addresses: nextAddresses,
      deliverySuggestions: !widget._usesDeliverySuggestions
          ? const {}
          : {
              for (final transport in MessageTransport.values)
                transport: _collectDeliverySuggestions(
                  transport,
                  availableChats,
                  hiddenAddresses,
                ),
            },
    );
  }

  List<Contact> _collectDeliverySuggestions(
    MessageTransport transport,
    List<Chat> chats,
    Set<String> hiddenAddresses,
  ) {
    final contacts = <String, Contact>{};
    void add(String? raw, String? name) {
      final address = transport.validatedAddress(raw);
      if (address == null ||
          _isRoomNick(raw) ||
          _isExcludedMucServiceAddress(raw, transport: transport) ||
          _isOwnAddress(address) ||
          _isWelcomeThreadAddress(address) ||
          hiddenAddresses.contains(_normalizeAddress(address))) {
        return;
      }
      final target = Contact.address(
        address: address,
        displayName: name,
        transport: transport,
      );
      if (!isAxiImServerAnnouncementRecipientTarget(target)) {
        contacts.putIfAbsent(address, () => target);
      }
    }

    for (final chat in chats) {
      if (chat.type != ChatType.chat ||
          chat.isDetachedArchive ||
          chat.provisional) {
        continue;
      }
      final supportsTransport = switch (transport) {
        MessageTransport.email =>
          chat.supportsEmail || chat.supportsAxiEmailOutboundOverride,
        MessageTransport.xmpp => chat.supportsXmpp,
      };
      if (!supportsTransport) {
        continue;
      }
      final target = Contact.chat(chat: chat, transport: transport);
      add(target.composeAddress, chat.recipientSuggestionName);
    }
    if (transport.isXmpp) {
      for (final item in widget.rosterItems) {
        add(item.jid, item.contactDisplayName ?? item.title);
      }
    }
    for (final recipient in widget.recipients) {
      if (recipient.target.configuredTransport == transport) {
        add(
          recipient.target.composeAddress,
          recipient.target.providedDisplayName,
        );
      }
    }
    return contacts.values.toList(growable: false);
  }

  List<Contact> _displayableDeliverySuggestions(
    MessageTransport transport,
    String raw,
  ) {
    final query = raw.trim().toLowerCase();
    final excludedKeys = _excludedSuggestionKeys();
    return (_deliverySuggestions[transport] ?? const <Contact>[])
        .where(
          (target) =>
              !excludedKeys.contains(_suggestionKey(target)) &&
              (target.displayName.toLowerCase().startsWith(query) ||
                  target.address!.toLowerCase().startsWith(query)),
        )
        .take(_maxRecipientSuggestions)
        .toList(growable: false);
  }

  KeyEventResult _handleKeyEvent(_RecipientEntry entry, KeyEvent event) {
    if (!widget.editingEnabled || widget.readOnly) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (entry.controller.value.composing.isValid &&
        !entry.controller.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      return _moveAutocompleteHighlight(entry, 1);
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      return _moveAutocompleteHighlight(entry, -1);
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      unawaited(_handleAutocompleteSubmit(entry));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        entry.controller.text.isEmpty) {
      _handleBackspacePress(entry);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _allowsManualAddress(String address) =>
      !_isRoomNick(address) &&
      !_isOwnAddress(address) &&
      !_isWelcomeThreadAddress(address);

  Future<bool> _handleManualEntry(_RecipientEntry entry, String value) async {
    final trimmed = value.trim();
    if (widget.suggestionScope == RecipientSuggestionScope.emailRules) {
      return widget.onRecipientAdded!(trimmed);
    }
    if (widget.allowAddressTargets && _acceptsTypedAddress(trimmed)) {
      if (!_allowsManualAddress(trimmed)) return false;
      return _handleRecipientAdded(entry, Contact.address(address: trimmed));
    }
    final transport = _entryTransport(entry);
    final displayNameTargets = transport == null
        ? _exactDisplayNameTargets(trimmed)
        : _exactDeliveryDisplayNameTargets(transport, trimmed);
    return displayNameTargets.length == 1 &&
        await _handleRecipientAdded(entry, displayNameTargets.single);
  }

  List<Contact> _exactDeliveryDisplayNameTargets(
    MessageTransport transport,
    String raw,
  ) {
    final query = raw.toLowerCase();
    final excludedKeys = _excludedSuggestionKeys();
    return (_deliverySuggestions[transport] ?? const <Contact>[])
        .where(
          (target) =>
              target.displayName.toLowerCase() == query &&
              !excludedKeys.contains(_suggestionKey(target)),
        )
        .toList(growable: false);
  }

  bool _acceptsAddressSuggestion(String address) =>
      widget.suggestionScope == RecipientSuggestionScope.contacts
      ? widget.deliveryMode?.transport?.acceptsContactAddress(address) == true
      : address.isValidEmailAddress;

  bool _acceptsTypedAddress(String address) {
    if (widget.onAddressWithTransportAdded != null ||
        widget.allowNewXmppAddresses) {
      return RecipientTransportOptions.isRecipientAddress(address);
    }
    return address.isValidEmailAddress ||
        (validatedAccountAddress(address) != null &&
            _availableAutocompleteChats.any(
              (chat) =>
                  chat.defaultTransport.isXmpp &&
                  sameNormalizedAddressValue(chat.peerJid, address),
            ));
  }

  List<Contact> _exactDisplayNameTargets(String value) {
    final query = value.trim().toLowerCase();
    if (query.isEmpty) {
      return const <Contact>[];
    }
    final excludedKeys = _excludedSuggestionKeys();
    final matchingKeys = <String>{};
    for (final chat in _availableAutocompleteChats) {
      final displayNames = <String>{
        ?chat.recipientSuggestionName,
        if (!chat.isSelfChat) chat.title,
      };
      if (displayNames.any((name) => name.trim().toLowerCase() == query)) {
        final key = _chatSuggestionKey(chat);
        if (key != null) matchingKeys.add(key);
      }
    }
    if (matchingKeys.length != 1) return const [];
    return _availableAutocompleteChats
        .recipientSuggestionContacts()
        .where((target) {
          final key = _suggestionKey(target);
          return matchingKeys.contains(key) && !excludedKeys.contains(key);
        })
        .toList(growable: false);
  }

  bool get _allowAddressList =>
      widget.allowAddressTargets && widget.maxRecipients != 1;

  List<String> _addressList(String text) {
    if (!_allowAddressList || !text.contains(_addressSeparator)) {
      return const [];
    }
    if (widget.suggestionScope == RecipientSuggestionScope.emailRules) {
      return text.split(_addressSeparator).map((item) => item.trim()).toList();
    }
    final addresses = <String>[];
    var start = 0;
    for (final match in _domainWithSeparator.allMatches(text)) {
      addresses.add(text.substring(start, match.end - 1).trim());
      start = match.end;
    }
    if (addresses.isEmpty) return const [];
    addresses.add(text.substring(start).trim());
    return addresses;
  }

  Future<bool> _submitAddressList(
    _RecipientEntry entry,
    List<String> addresses,
  ) async {
    final limit = widget.maxRecipients;
    if (limit != null && widget.recipients.length + addresses.length > limit) {
      return false;
    }
    final revision = entry.revision;
    final method = _entryTransport(entry);
    final transport = method ?? widget.deliveryMode?.transport;
    final emailRecipients =
        method == MessageTransport.email && widget.recipientAddError != null
        ? List.of(widget.recipients)
        : null;
    for (final (index, address) in addresses.indexed) {
      if (index > 0 && address.startsWith(_addressSeparator)) return false;
      if (widget.suggestionScope == RecipientSuggestionScope.emailRules) {
        if (widget.resolveRuleAddress(address) == null) return false;
        continue;
      }
      if (!_validateAddress(address, transport)) return false;
      if (emailRecipients == null) continue;
      final target = Contact.address(address: address, transport: method);
      if (emailRecipients.any(
        (recipient) => recipient.matchesComposeAddress(target),
      )) {
        continue;
      }
      if (exceedsComposeRecipientLimit(
        recipients: emailRecipients,
        target: target,
      )) {
        context.showDisabledActionFeedback(
          reason: context.l10n.fanOutErrorTooManyRecipients(
            composeRecipientLimit,
          ),
        );
        return false;
      }
      emailRecipients.add(ComposerRecipient(target: target));
    }
    if (widget.suggestionScope != RecipientSuggestionScope.emailRules) {
      for (final address in addresses) {
        if (!_allowsManualAddress(address) ||
            !await _canAddRecipient(entry, Contact.address(address: address))) {
          return false;
        }
      }
    }
    for (final address in addresses) {
      if (!mounted ||
          entry.revision != revision ||
          !widget.editingEnabled ||
          widget.readOnly ||
          method != _entryTransport(entry) ||
          !_hasRecipientCapacity ||
          !await _addAddress(address, method)) {
        return false;
      }
    }
    return true;
  }

  void _handleTextChanged(_RecipientEntry entry) {
    final previous = entry.lastInput;
    final previousMode = _visibleDeliveryMode;
    final value = entry.controller.value;
    entry.lastInput = value;
    if (previous.text == value.text) return;
    widget.onInputChanged?.call();
    if (previousMode != _visibleDeliveryMode) {
      _syncRenderedRecipients();
    }
    entry.revision += 1;
    final inserted =
        value.text.length -
        previous.text.length +
        previous.selection.end -
        previous.selection.start;
    if (inserted > 1 &&
        entry.focusNode.hasFocus &&
        _allowAddressList &&
        value.text.contains(_addressSeparator)) {
      unawaited(_handleAutocompleteSubmit(entry, listOnly: true));
    }
    if (_pendingRemovalKey != null && entry.controller.text.isNotEmpty) {
      _clearPendingRemoval();
    }
  }

  void _handleEntryFocusChanged(_RecipientEntry entry, bool hasFocus) {
    final next = FocusManager.instance.primaryFocus;
    if (!hasFocus &&
        next != null &&
        next.enclosingScope == entry.focusNode.enclosingScope &&
        next.isTextInputFocused) {
      unawaited(_handleAutocompleteSubmit(entry, onFocusTransfer: true));
    }
    if (widget.deliveryModes.contains(RecipientDeliveryMode.mixed) &&
        identical(entry, _inputHiddenBy(widget.deliveryMode?.transport)) &&
        entry.lastInput.text.trim().isEmpty) {
      _syncRenderedRecipients();
    }
  }

  KeyEventResult _moveAutocompleteHighlight(_RecipientEntry entry, int delta) {
    if (entry.suggestions.isEmpty) {
      return KeyEventResult.ignored;
    }
    var next = entry.highlightedIndex.value;
    if (next == null) {
      if (delta > 0) {
        next = 0;
      } else {
        return KeyEventResult.handled;
      }
    } else {
      final candidate = next + delta;
      if (candidate < 0) {
        next = null;
      } else if (candidate >= entry.suggestions.length) {
        next = entry.suggestions.length - 1;
      } else {
        next = candidate;
      }
    }
    if (next == entry.highlightedIndex.value) {
      return KeyEventResult.handled;
    }
    entry.highlightedIndex.value = next;
    return KeyEventResult.handled;
  }

  Future<bool> _handleAutocompleteSubmit(
    _RecipientEntry entry, {
    bool onFocusTransfer = false,
    bool listOnly = false,
  }) async {
    if (!widget.editingEnabled ||
        widget.readOnly ||
        !_hasRecipientCapacity ||
        _pendingRecipientSubmission != null) {
      return false;
    }
    if (entry.controller.value.composing.isValid &&
        !entry.controller.value.composing.isCollapsed) {
      return false;
    }
    final text = entry.controller.text.trim();
    final addresses = _addressList(text);
    if (addresses.length > 1) {
      if (onFocusTransfer) return false;
      return _submitRecipientInput(
        entry,
        () => _submitAddressList(entry, addresses),
        refocus: false,
      );
    }
    if (listOnly) return false;
    final highlighted = onFocusTransfer ? null : entry.highlightedIndex.value;
    if (highlighted != null &&
        highlighted >= 0 &&
        highlighted < entry.suggestions.length) {
      final target = entry.suggestions[highlighted];
      return await _submitSuggestion(entry, target);
    }
    if (text.isEmpty) return false;
    if (onFocusTransfer) {
      final transport = _entryTransport(entry);
      if (!widget.allowAddressTargets ||
          !(transport?.acceptsRecipientAddress(text) ??
              _acceptsTypedAddress(text))) {
        return false;
      }
    }
    return await _submitRecipientInput(
      entry,
      () => _handleManualEntry(entry, text),
      refocus: !onFocusTransfer,
    );
  }

  Future<bool> _submitSuggestion(_RecipientEntry entry, Contact target) async {
    if (_pendingRecipientSubmission != null ||
        !_hasRecipientCapacity ||
        widget.readOnly ||
        !widget.editingEnabled) {
      return false;
    }
    final address = target.composeAddress;
    if (widget.onAddressWithTransportAdded != null &&
        address != null &&
        entry.controller.text != address) {
      entry.controller.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
    }
    return _submitRecipientInput(
      entry,
      () => _handleRecipientAdded(entry, target),
    );
  }

  Future<bool> _submitRecipientInput(
    _RecipientEntry entry,
    Future<bool> Function() submit, {
    bool refocus = true,
  }) async {
    final initiatingFocus = FocusManager.instance.primaryFocus;
    final revision = entry.revision;
    final added = await _trackSubmission(submit());
    if (added && mounted && entry.revision == revision) {
      if (refocus &&
          identical(FocusManager.instance.primaryFocus, initiatingFocus)) {
        entry.focusNode.requestFocus();
      }
      entry.controller.clear();
      entry.updateSuggestions(const <Contact>[]);
    }
    return added;
  }

  void _handleBackspacePress(_RecipientEntry entry) {
    final transport = _entryTransport(entry);
    final removable = widget.recipients.where(
      (recipient) =>
          !recipient.pinned &&
          (transport == null ||
              transport == recipient.target.configuredTransport),
    );
    if (removable.isEmpty) return;
    final lastKey = removable.last.key;
    if (_pendingRemovalKey == lastKey) {
      _removeRecipient(lastKey);
      return;
    }
    _setPendingRemoval(lastKey);
  }

  void _setPendingRemoval(String key) {
    if (_pendingRemovalKey == key) return;
    setState(() => _pendingRemovalKey = key);
  }

  void _clearPendingRemoval() {
    if (_pendingRemovalKey == null) return;
    setState(() => _pendingRemovalKey = null);
  }

  void _prunePendingRemoval() {
    final key = _pendingRemovalKey;
    if (key == null) return;
    final exists = widget.recipients.any((recipient) => recipient.key == key);
    if (!exists) {
      _clearPendingRemoval();
    }
  }

  void _removeRecipient(String key) {
    if (_pendingRemovalKey == key) {
      _clearPendingRemoval();
    }
    widget.onRecipientRemoved(key);
  }

  void _editRecipient(
    _RecipientEntry entry,
    ComposerRecipient recipient,
    String address,
  ) {
    if (_pendingRecipientSubmission != null ||
        !widget.recipients.any((current) => identical(current, recipient))) {
      return;
    }
    if (entry.controller.text.trim().isNotEmpty) {
      context.showDisabledActionFeedback(
        reason: context.l10n.composerPendingRecipientRequired,
      );
      entry.focusNode.requestFocus();
      return;
    }

    entry.controller.value = TextEditingValue(
      text: address,
      selection: TextSelection(baseOffset: 0, extentOffset: address.length),
    );
    _removeRecipient(recipient.key);
    entry.focusNode.requestFocus();
  }

  MessageTransport? _entryTransport(_RecipientEntry entry) {
    if (widget.onDeliveryModeChanged == null || widget.deliveryMode == null) {
      return null;
    }
    if (widget.suggestionScope == RecipientSuggestionScope.contacts) {
      return widget.deliveryMode?.transport;
    }
    return identical(entry, _xmppEntry)
        ? MessageTransport.xmpp
        : MessageTransport.email;
  }

  Future<bool> _handleRecipientAdded(
    _RecipientEntry entry,
    Contact target,
  ) async {
    final address = target.composeAddress;
    final method = _entryTransport(entry);
    if (address == null || !await _canAddRecipient(entry, target) || !mounted) {
      return false;
    }
    return _addAddress(address, method);
  }

  FutureOr<bool> _addAddress(String address, MessageTransport? method) {
    final add = widget.onAddressWithTransportAdded;
    if (add == null) return widget.onRecipientAdded!(address);
    return method != null ? add(address, method) : false;
  }

  bool _validateAddress(String address, MessageTransport? transport) {
    if (transport?.acceptsRecipientAddress(address) ??
        _acceptsTypedAddress(address)) {
      return true;
    }
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return false;
  }

  Future<bool> _canAddRecipient(_RecipientEntry entry, Contact target) async {
    final revision = entry.revision;
    bool isCurrent() =>
        mounted &&
        revision == entry.revision &&
        !widget.readOnly &&
        widget.editingEnabled;
    if (isAxiImServerAnnouncementRecipientTarget(target)) return false;
    _clearPendingRemoval();
    final method = _entryTransport(entry);
    final add = widget.onAddressWithTransportAdded;
    final raw = target.chat == null ? target.address : target.composeAddress;
    if (_isRoomNick(raw)) return false;
    final address = target.composeAddress;
    if (address == null) return false;
    if (add != null) {
      if (method == null ||
          !_allowsEntry(method) ||
          _isOwnAddress(address) ||
          _isWelcomeThreadAddress(address)) {
        return false;
      }
      if (!_validateAddress(address, method)) return false;
    }
    final transport = method ?? widget.deliveryMode?.transport;
    if (widget.suggestionScope.excludesRoomAddresses &&
        !(widget.suggestionScope == RecipientSuggestionScope.contacts &&
            transport == MessageTransport.xmpp) &&
        target.chat?.isXmppRoom != false &&
        !await canAddRecipientAddress(
          context,
          address,
          transport: transport,
          knownRoom:
              target.chat?.isXmppRoom == true ||
              widget.availableChats.any(
                (chat) =>
                    chat.isXmppRoom &&
                    sameNormalizedAddressValue(chat.peerJid, address),
              ),
          roomError: _roomRecipientError,
          isCurrent: isCurrent,
        )) {
      return false;
    }
    if (!isCurrent()) return false;
    if (add == null) {
      return _validateRecipient(target);
    }
    if (method == null ||
        method != _entryTransport(entry) ||
        !_allowsEntry(method)) {
      return false;
    }
    return _validateRecipient(
      Contact.address(address: address, transport: method),
    );
  }

  bool _validateRecipient(Contact target) {
    final error = switch (widget.recipients.conflictingTransportRecipient(
      target,
    )) {
      ComposerRecipient(:final pinned) =>
        pinned
            ? context.l10n.recipientProtocolFixed
            : context.l10n.recipientProtocolConflict,
      null => widget.recipientAddError?.call(target),
    };
    if (error == null) return true;
    ShadToaster.maybeOf(context)?.show(FeedbackToast.warning(message: error));
    return false;
  }

  List<ComposerRecipient> _visibleRecipientsForState() {
    if (_expanded ||
        _visibleDeliveryMode == RecipientDeliveryMode.mixed ||
        widget.recipients.length <= _collapsedVisibleCount) {
      return List<ComposerRecipient>.from(widget.recipients);
    }
    return widget.recipients.take(_collapsedVisibleCount).toList();
  }

  void _toggleListExpansion(bool expand) {
    if (_expanded == expand) return;
    setState(() {
      _expanded = expand;
    });
    _syncRenderedRecipients();
  }

  void _expandForError() {
    _barCollapsed = false;
    _animateCollapse(false);
  }

  void revealInvalidInput(FocusNode node) {
    if (_barCollapsed) {
      setState(() {
        _barCollapsed = false;
        _collapseController.value = 1;
      });
    }
    if (node.canRequestFocus) node.requestFocus();
  }

  Future<void> _toggleBarCollapsed() async {
    if (!_barCollapsed &&
        widget.suggestionScope == RecipientSuggestionScope.emailRules &&
        _primaryEntry.controller.text.trim().isNotEmpty) {
      final added = await submitAddress();
      if (!mounted ||
          !added ||
          _barCollapsed ||
          _primaryEntry.controller.text.isNotEmpty) {
        return;
      }
    }
    final next = !_barCollapsed;
    setState(() {
      _barCollapsed = next;
    });
    if (next) _unfocusRecipientFields();
    _animateCollapse(next);
  }

  void _animateCollapse(bool collapsed) {
    if (_animationDuration == Duration.zero) {
      _collapseController.value = collapsed ? 0 : 1;
      return;
    }
    if (collapsed) {
      _collapseController.animateTo(0);
    } else {
      _collapseController.animateTo(1);
    }
  }

  void _syncRenderedRecipients() {
    final desired = _visibleRecipientsForState();
    if (_animationDuration == Duration.zero) {
      setState(() => _renderedRecipients = desired);
      return;
    }
    final current = List<ComposerRecipient>.from(_renderedRecipients);
    final desiredKeys = <String>{};

    for (var i = 0; i < desired.length; i++) {
      final recipient = desired[i];
      desiredKeys.add(recipient.key);
      final index = current.indexWhere(
        (item) => item.key == recipient.key,
        desiredKeys.length == i + 1 ? i : 0,
      );
      _removingChips.remove(recipient.key)?.cancel();
      if (index == -1) {
        current.insert(i, recipient);
        _flagEntering(recipient.key);
      } else {
        current[index] = recipient;
        if (index != i) {
          final item = current.removeAt(index);
          current.insert(i, item);
        }
      }
    }

    for (final recipient in current) {
      if (!desiredKeys.contains(recipient.key)) {
        _flagRemoving(recipient.key);
      }
    }

    setState(() {
      _renderedRecipients = current;
    });
  }

  void _flagEntering(String key) {
    if (_enteringChips.containsKey(key)) return;
    _enteringChips[key] = Timer(_animationDuration, () {
      setState(() {
        _enteringChips.remove(key);
      });
    });
  }

  void _flagRemoving(String key) {
    if (_removingChips.containsKey(key)) return;
    _enteringChips.remove(key)?.cancel();
    _removingChips[key] = Timer(_animationDuration, () {
      setState(() {
        _removingChips.remove(key);
        _renderedRecipients.removeWhere((recipient) => recipient.key == key);
      });
    });
  }

  bool _isRoomNick(String? raw) => hasXmppRecipientResource(raw);

  bool _isExcludedMucServiceAddress(
    String? address, {
    MessageTransport? transport,
  }) =>
      widget.suggestionScope.excludesRoomAddresses &&
      (transport ?? widget.deliveryMode?.transport) != MessageTransport.email &&
      isXmppMucServiceAddress(address, accountJid: widget.selfJid);

  String get _roomRecipientError =>
      widget.suggestionScope == RecipientSuggestionScope.contacts
      ? context.l10n.contactsRoomNotAllowed
      : context.l10n.recipientOpenGroupChat;

  FanOutRecipientState? _statusFor(ComposerRecipient recipient) {
    return widget.latestStatuses[recipient.recipientKey];
  }

  String? _extractDomain(String? raw) {
    final domain = addressDomainPart(raw)?.toLowerCase();
    return domain == null || domain.isEmpty ? null : domain;
  }

  String? _normalizeAddress(String? raw) {
    return normalizedAddressValue(raw);
  }

  bool _isOwnAddress(String? raw) {
    final normalized = _normalizeAddress(raw);
    final own = _ownNormalizedJid;
    return normalized != null && own != null && normalized == own;
  }

  bool _isWelcomeThreadAddress(String? raw) {
    final bare = bareAddress(raw) ?? raw?.trim();
    return isAxichatWelcomeThreadJid(bare);
  }

  Iterable<Contact> _autocompleteOptions(
    String raw,
    List<Chat> candidates,
    Set<String> knownDomains,
    AddressAutocompleteIndex addresses,
    List<Contact> targets, {
    required String primaryDomain,
    required Set<String> excludedKeys,
  }) {
    final trimmed = raw.trim();
    final query = trimmed.toLowerCase();
    final results = <Contact>[];
    final seen = <String>{};

    bool addTarget(Contact target) {
      final normalizedKey = _suggestionKey(target);
      if (normalizedKey == null ||
          normalizedKey.isEmpty ||
          seen.contains(normalizedKey) ||
          excludedKeys.contains(normalizedKey) ||
          _isExcludedMucServiceAddress(target.composeAddress) ||
          isAxiImServerAnnouncementRecipientTarget(target)) {
        return false;
      }
      results.add(target);
      seen.add(normalizedKey);
      return results.length >= _maxRecipientSuggestions;
    }

    bool addAddressTarget(String address) {
      if (!_acceptsAddressSuggestion(address)) {
        return false;
      }
      for (final target in targets) {
        if (sameNormalizedAddressValue(target.address, address)) {
          return addTarget(target);
        }
      }
      return addTarget(Contact.address(address: address));
    }

    if (query.isEmpty) {
      for (final target in targets) {
        if (addTarget(target)) return results;
      }
    } else {
      final matchingKeys = <String>{
        for (final chat in candidates)
          if (_chatMatchesQuery(chat, query)) ?_chatSuggestionKey(chat),
      };
      for (final target in targets) {
        if (!matchingKeys.contains(_suggestionKey(target))) continue;
        if (addTarget(target)) return results;
      }
    }

    for (final address in addresses.suggestions(
      input: trimmed,
      knownDomains: knownDomains,
      excludedAddresses: excludedKeys,
      primaryDomain: primaryDomain,
      requireEmailAddress:
          widget.suggestionScope != RecipientSuggestionScope.contacts,
      limit: _maxRecipientSuggestions - results.length,
    )) {
      if (addAddressTarget(address)) return results;
    }

    return results;
  }

  Set<String> _excludedSuggestionKeys() {
    final keys = <String>{
      if (widget.suggestionScope.excludesRoomAddresses)
        for (final chat in widget.availableChats)
          if (chat.isXmppRoom) ?_chatSuggestionKey(chat),
    };
    for (final recipient in widget.recipients) {
      final address = _normalizeAddress(recipient.target.composeAddress);
      if (address != null) keys.add(address);
    }
    return keys;
  }

  String? _suggestionKey(Contact target) =>
      _normalizeAddress(target.composeAddress);

  String? _chatSuggestionKey(Chat chat) => _normalizeAddress(chat.peerJid);

  bool _chatMatchesQuery(Chat chat, String query) {
    final title = chat.isSelfChat ? null : chat.title.toLowerCase();
    final display = chat.recipientSuggestionName?.toLowerCase();
    final remote = chat.peerJid?.toLowerCase() ?? '';
    return remote.startsWith(query) ||
        title?.startsWith(query) == true ||
        display?.startsWith(query) == true;
  }
}

class _RecipientDeliverySelector extends StatelessWidget {
  const _RecipientDeliverySelector({
    required this.modes,
    required this.selected,
    required this.onChanged,
  });

  final Set<RecipientDeliveryMode> modes;
  final RecipientDeliveryMode? selected;
  final ValueChanged<RecipientDeliveryMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final colors = context.colorScheme;
    final style = context.textTheme.compactBody;
    final options = RecipientDeliveryMode.values
        .where(modes.contains)
        .toList(growable: false);
    final selectMode = onChanged;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final segmentInset = desktop ? spacing.m : spacing.s;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );
    var segmentWidth = sizing.iconButtonTapTarget + spacing.s;
    var trackHeight = sizing.menuItemHeight;
    for (final mode in options) {
      painter.text = TextSpan(
        text: mode.label(l10n),
        style: MediaQuery.boldTextOf(context)
            ? style.copyWith(fontWeight: FontWeight.bold)
            : style,
      );
      painter.layout();
      segmentWidth = math.max(segmentWidth, painter.width + segmentInset * 2);
      trackHeight = math.max(trackHeight, painter.height + spacing.xxs * 2);
    }
    painter.dispose();
    final trackRadius = desktop
        ? BorderRadius.circular(context.radii.button)
        : context.radius;
    final trackInset = context.borderSide.width;
    final indicatorBorder = context.borderSide.copyWith(
      color: colors.primaryForeground.withValues(
        alpha: context.motion.tapSplashAlpha,
      ),
    );
    final width = segmentWidth * options.length + trackInset * 2;
    final hitHeight = math.max(trackHeight, sizing.iconButtonTapTarget);
    final selectedIndex = options.indexWhere((mode) => mode == selected);
    final theme = ShadTheme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (width > constraints.maxWidth) {
          return Wrap(
            spacing: spacing.xxs,
            children: [
              for (final mode in options)
                AxiButton(
                  variant: mode == selected
                      ? AxiButtonVariant.primary
                      : AxiButtonVariant.outline,
                  size: AxiButtonSize.sm,
                  selected: mode == selected,
                  minTapTargetHeight: sizing.iconButtonTapTarget,
                  onPressed: selectMode == null ? null : () => selectMode(mode),
                  child: Text(mode.label(l10n)),
                ),
            ],
          );
        }
        return SizedBox(
          width: width,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      height: trackHeight,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: colors.background,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: trackRadius,
                            side: context.borderSide,
                          ),
                        ),
                        child: Padding(
                          padding: .all(trackInset),
                          child: AnimatedAlign(
                            alignment: AlignmentDirectional(
                              options.length > 1 && selectedIndex >= 0
                                  ? 2 * selectedIndex / (options.length - 1) - 1
                                  : 0,
                              0,
                            ),
                            duration: context.reduceOrnamentalMotion
                                ? Duration.zero
                                : baseAnimationDuration,
                            curve: Curves.easeOutCubic,
                            child: SizedBox(
                              width: segmentWidth,
                              height: double.infinity,
                              child: selectedIndex < 0
                                  ? null
                                  : Padding(
                                      padding: .all(trackInset),
                                      child: DecoratedBox(
                                        decoration: ShapeDecoration(
                                          color: colors.primary,
                                          shape: RoundedSuperellipseBorder(
                                            borderRadius:
                                                trackRadius -
                                                BorderRadius.circular(
                                                  trackInset * 2,
                                                ),
                                            side: indicatorBorder,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ShadTheme(
                data: theme.copyWith(
                  ghostButtonTheme: theme.ghostButtonTheme.copyWith(
                    backgroundColor: Colors.transparent,
                    hoverBackgroundColor: Colors.transparent,
                  ),
                ),
                child: Padding(
                  padding: .symmetric(horizontal: trackInset),
                  child: Row(
                    mainAxisSize: .min,
                    children: [
                      for (final mode in options)
                        AxiButton.ghost(
                          width: segmentWidth,
                          size: AxiButtonSize.sm,
                          padding: .symmetric(horizontal: segmentInset),
                          minTapTargetHeight: hitHeight,
                          selected: mode == selected,
                          onPressed: selectMode == null
                              ? null
                              : () => selectMode(mode),
                          child: Text(
                            mode.label(l10n),
                            style: mode == selected
                                ? style.copyWith(
                                    color: colors.primaryForeground,
                                  )
                                : style,
                            softWrap: false,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RecipientEmailDeliveryInfo extends StatefulWidget {
  const _RecipientEmailDeliveryInfo({
    required this.message,
    required this.tapRegionGroup,
  });

  final String message;
  final Object tapRegionGroup;

  @override
  State<_RecipientEmailDeliveryInfo> createState() =>
      _RecipientEmailDeliveryInfoState();
}

class _RecipientEmailDeliveryInfoState
    extends State<_RecipientEmailDeliveryInfo> {
  final _controller = AxiPopoverController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiPopover(
      controller: _controller,
      avoidKeyboard: true,
      preserveTextInputFocus: true,
      areaGroupId: widget.tapRegionGroup,
      semanticsLabel: l10n.chatEmailDeliveryInfoLabel,
      child: AxiIconButton.ghost(
        iconData: LucideIcons.info,
        semanticLabel: l10n.chatEmailDeliveryInfoLabel,
        tooltip: l10n.chatEmailDeliveryInfoLabel,
        color: context.colorScheme.mutedForeground,
        backgroundColor: Colors.transparent,
        iconSize: context.sizing.inputSuffixIconSize,
        buttonSize: context.sizing.inputSuffixButtonSize,
        onPressed: _controller.toggle,
      ),
      popover: (context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: context.sizing.menuMaxWidth),
        child: SingleChildScrollView(
          primary: false,
          child: Text(widget.message, style: context.textTheme.small),
        ),
      ),
    );
  }
}

class _RecipientChip extends StatelessWidget {
  const _RecipientChip({
    required this.recipient,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.label,
    required this.onEdit,
    required this.onRemove,
    required this.draggable,
    this.pendingRemoval = false,
    this.status,
  });

  final ComposerRecipient recipient;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final String label;
  final bool draggable;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;
  final bool pendingRemoval;
  final FanOutRecipientState? status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final included = recipient.included;
    final colorfulAvatars = context.select<SettingsCubit, bool>(
      (cubit) => cubit.state.colorfulAvatars,
    );
    final baseColor = _chipColor(colors, colorfulAvatars);
    final overlayOpacity = included ? 0.78 : 0.32;
    final background = Color.alphaBlend(
      baseColor.withValues(alpha: overlayOpacity),
      colors.card,
    );
    final foreground = included
        ? _foregroundColor(background, colors)
        : colors.foreground;
    final accentColor = baseColor.withValues(alpha: 1);
    final removalColor = colors.destructive;
    final effectiveBackground = pendingRemoval
        ? Color.alphaBlend(removalColor.withValues(alpha: 0.12), background)
        : background;
    final effectiveForeground = pendingRemoval ? removalColor : foreground;
    final borderColor = pendingRemoval
        ? removalColor
        : (included ? accentColor : Colors.transparent);

    final chip = _SquircleChipButton(
      backgroundColor: effectiveBackground,
      foregroundColor: effectiveForeground,
      borderColor: borderColor,
      borderWidth: pendingRemoval || included ? 1.1 : 0,
      elevation: included ? 1.5 : 0,
      shadowColor: colors.foreground.withValues(alpha: 0.18),
      onPressed: onEdit,
      longPressFeedback: !draggable,
      disabledReason: !recipient.available
          ? context.l10n.chatComposerDraftRecipientsUnavailable
          : null,
      selected: false,
      semanticLabel: {
        label,
        if (recipient.target.configuredTransport case final method?)
          method.protocolLabel(context.l10n),
      }.join(', '),
      padding: .symmetric(horizontal: spacing.s),
      child: Row(
        mainAxisSize: .min,
        children: [
          ExcludeSemantics(
            child: _RecipientChipAvatar(
              target: recipient.target,
              avatarPathsByJid: avatarPathsByJid,
              selfIdentity: selfIdentity,
            ),
          ),
          SizedBox(width: spacing.xxs),
          Flexible(
            child: ExcludeSemantics(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (!recipient.available) SizedBox(width: spacing.xxs),
          if (!recipient.available)
            Tooltip(
              message: context.l10n.chatComposerDraftRecipientsUnavailable,
              child: Icon(
                Icons.warning_amber_rounded,
                size: context.sizing.menuItemIconSize,
                color: colors.destructive,
              ),
            ),
          if (onRemove != null) SizedBox(width: spacing.xxs),
          if (onRemove != null)
            _RecipientChipDeleteButton(
              color: effectiveForeground,
              onPressed: onRemove!,
              recipientLabel: label,
            ),
        ],
      ),
    );
    final badge = _RecipientChipStatusBadge(status: status);
    if (badge.isEmpty) {
      return chip;
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        chip,
        Positioned(right: -2, bottom: -2, child: IgnorePointer(child: badge)),
      ],
    );
  }

  Color _chipColor(ShadColorScheme colors, bool colorfulAvatars) {
    if (!colorfulAvatars) {
      return colors.secondary;
    }
    final address = normalizedAddressValue(recipient.target.composeAddress);
    return address == null ? colors.secondary : stringToColor(address);
  }

  Color _foregroundColor(Color background, ShadColorScheme scheme) {
    final brightness = ThemeData.estimateBrightnessForColor(background);
    if (brightness == Brightness.dark) return Colors.white;
    return scheme.foreground;
  }
}

class _RecipientChipAvatar extends StatelessWidget {
  const _RecipientChipAvatar({
    required this.target,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    this.size,
  });

  final Contact target;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final address = normalizedAddressValue(target.composeAddress);
    if (address == null) return const SizedBox.shrink();
    final avatarSize = size ?? context.sizing.recipientAvatarSize;
    final AvatarPresentation avatar;
    if (isAxichatWelcomeThreadJid(address) ||
        isAxiImServerAnnouncementJid(address)) {
      avatar = AvatarPresentation.appIcon(label: address, colorSeed: address);
    } else {
      final isSelf = sameNormalizedAddressValue(address, selfIdentity.jid);
      final storedAvatar = switch (target.chat) {
        final chat? => chat.effectiveAvatar,
        null => Avatar.tryParse(path: avatarPathsByJid[address], hash: null),
      };
      avatar = AvatarPresentation.avatar(
        label: address,
        colorSeed: address,
        avatar: isSelf ? selfIdentity.avatar ?? storedAvatar : storedAvatar,
        loading: isSelf && selfIdentity.hydrating,
      );
    }
    return SizedBox.square(
      dimension: avatarSize,
      child: avatar.isAppIcon
          ? AxichatAppIconAvatar(size: avatarSize)
          : HydratedAxiAvatar(
              avatar: avatar,
              size: avatarSize,
              shape: AxiAvatarShape.squircle,
            ),
    );
  }
}

class _RecipientChipStatusBadge extends StatelessWidget {
  const _RecipientChipStatusBadge({this.status});

  final FanOutRecipientState? status;

  bool get isEmpty =>
      status == null || status == FanOutRecipientState.submitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final badgeSize = sizing.menuItemIconSize;
    final indicatorSize = badgeSize - spacing.xxs;
    final badgeIcon = switch (status) {
      FanOutRecipientState.unknown => Icon(
        Icons.help_outline_rounded,
        size: indicatorSize,
        color: colors.destructiveForeground,
      ),
      FanOutRecipientState.notSubmitted => Icon(
        Icons.priority_high_rounded,
        size: indicatorSize,
        color: colors.destructiveForeground,
      ),
      FanOutRecipientState.queued ||
      FanOutRecipientState.sending => SizedBox.square(
        dimension: badgeSize,
        child: AxiProgressIndicator(color: colors.mutedForeground),
      ),
      FanOutRecipientState.submitted || null => null,
    };
    if (badgeIcon == null) return const SizedBox.shrink();
    final needsAttention =
        status == FanOutRecipientState.unknown ||
        status == FanOutRecipientState.notSubmitted;
    final badgeColor = needsAttention ? colors.destructive : colors.card;
    return Tooltip(
      message: status == FanOutRecipientState.unknown
          ? context.l10n.emailSubmissionUnknown
          : '',
      child: Container(
        width: badgeSize,
        height: badgeSize,
        decoration: BoxDecoration(
          color: badgeColor,
          shape: BoxShape.circle,
          border: Border.fromBorderSide(
            context.borderSide.copyWith(color: badgeColor),
          ),
        ),
        child: Center(child: badgeIcon),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.focusNode,
    required this.expanded,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode focusNode;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final foreground = colors.mutedForeground;
    return _SquircleChipButton(
      focusNode: focusNode,
      expanded: expanded,
      backgroundColor: Color.alphaBlend(
        colors.primary.withValues(alpha: 0.05),
        colors.card,
      ),
      foregroundColor: foreground,
      onPressed: onPressed,
      semanticLabel: label,
      padding: .symmetric(horizontal: spacing.s),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: .min,
          children: [
            Icon(icon, size: context.sizing.menuItemIconSize),
            SizedBox(width: spacing.xxs),
            Text(label),
          ],
        ),
      ),
    );
  }
}

class _RecipientChipDeleteButton extends StatelessWidget {
  const _RecipientChipDeleteButton({
    required this.color,
    required this.onPressed,
    required this.recipientLabel,
  });

  final Color color;
  final VoidCallback onPressed;
  final String recipientLabel;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final spacing = context.spacing;
    final iconButtonExtent = sizing.iconButtonTapTarget / 2;
    return AxiIconButton.ghost(
      iconData: Icons.close,
      iconSize: sizing.iconButtonIconSize - spacing.xxs,
      buttonSize: iconButtonExtent,
      tapTargetSize: iconButtonExtent,
      cornerRadius: context.radii.buttonSm,
      color: color,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      semanticLabel: context.l10n.recipientsRemoveLabel(recipientLabel),
      onPressed: onPressed,
    );
  }
}

class _SquircleChipButton extends StatefulWidget {
  const _SquircleChipButton({
    required this.child,
    required this.backgroundColor,
    required this.foregroundColor,
    this.onPressed,
    this.disabledReason,
    this.borderColor = Colors.transparent,
    this.borderWidth = 0,
    this.elevation = 0,
    this.shadowColor,
    this.selected = false,
    this.semanticLabel,
    this.padding = EdgeInsets.zero,
    this.focusNode,
    this.expanded,
    this.longPressFeedback = true,
  });

  final Widget child;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onPressed;
  final String? disabledReason;
  final Color borderColor;
  final double borderWidth;
  final double elevation;
  final Color? shadowColor;
  final bool selected;
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;
  final bool? expanded;
  final bool longPressFeedback;

  @override
  State<_SquircleChipButton> createState() => _SquircleChipButtonState();
}

class _SquircleChipButtonState extends State<_SquircleChipButton> {
  final AxiTapBounceController _bounceController = AxiTapBounceController();
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _setHovered(bool value) {
    if (_hovered == value) {
      return;
    }
    setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  void _setFocused(bool value) {
    if (_focused == value) {
      return;
    }
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focused && context.showKeyboardFocus;
    final enabled = widget.onPressed != null;
    final VoidCallback? onTap = enabled
        ? withSelectionHaptic(widget.onPressed)
        : null;
    final emphasized = _hovered || focused;
    final hoverBackground = Color.alphaBlend(
      context.colorScheme.primary.withValues(
        alpha: context.motion.tapHoverAlpha,
      ),
      widget.backgroundColor,
    );
    final pressedBackground = Color.alphaBlend(
      context.colorScheme.primary.withValues(
        alpha: context.motion.tapSplashAlpha,
      ),
      hoverBackground,
    );
    final resolvedBackground = _pressed
        ? pressedBackground
        : (emphasized ? hoverBackground : widget.backgroundColor);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(context.radii.button),
      side: focused
          ? context.borderSide.copyWith(
              color: AppTheme.focusIndicatorColor(
                preferred: widget.foregroundColor,
                fill: resolvedBackground,
                surfaces: context.colorScheme,
              ),
            )
          : widget.borderWidth > 0
          ? BorderSide(color: widget.borderColor, width: widget.borderWidth)
          : BorderSide.none,
    );

    Widget child = Material(
      color: resolvedBackground,
      shape: shape,
      elevation: widget.elevation,
      shadowColor: widget.shadowColor,
      clipBehavior: Clip.antiAlias,
      child: ShadGestureDetector(
        supportedDevices: enabled ? null : const {},
        excludeFromSemantics: true,
        cursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        behavior: HitTestBehavior.opaque,
        hoverStrategies: ShadTheme.of(context).hoverStrategies,
        onHoverChange: enabled ? _setHovered : null,
        onTap: onTap,
        onTapDown: enabled
            ? (details) {
                _setPressed(true);
                _bounceController.handleTapDown(details);
              }
            : null,
        onTapUp: enabled
            ? (details) {
                _setPressed(false);
                _bounceController.handleTapUp(details);
              }
            : null,
        onTapCancel: enabled
            ? () {
                _setPressed(false);
                _bounceController.handleTapCancel();
              }
            : null,
        onLongPressStart: enabled && widget.longPressFeedback
            ? (_) {
                _setPressed(true);
                _bounceController.setPressed(true);
              }
            : null,
        onLongPressEnd: enabled && widget.longPressFeedback
            ? (_) {
                _setPressed(false);
                _bounceController.setPressed(false);
              }
            : null,
        child: IconTheme.merge(
          data: IconThemeData(color: widget.foregroundColor),
          child: DefaultTextStyle(
            style: context.textTheme.small.copyWith(
              color: widget.foregroundColor,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: chipsBarHeight),
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );

    child = AxiTapBounce(
      enabled: enabled,
      controller: _bounceController,
      scale: context.motion.buttonCompactBounceScale,
      pressDuration: Duration(
        milliseconds:
            (baseAnimationDuration.inMilliseconds *
                    context.motion.buttonPressDurationFactor)
                .round(),
      ),
      releaseDuration: Duration(
        milliseconds:
            (baseAnimationDuration.inMilliseconds *
                    context.motion.buttonReleaseDurationFactor)
                .round(),
      ),
      child: child,
    );

    return Semantics(
      label: widget.semanticLabel,
      expanded: widget.expanded,
      child: AxiButtonInteraction(
        enabled: enabled,
        disabledReason: widget.disabledReason,
        busy: false,
        focusNode: widget.focusNode,
        onFocusChange: _setFocused,
        selected: widget.selected,
        onPressed: onTap,
        child: child,
      ),
    );
  }
}

class _AnimatedChipWrapper extends StatelessWidget {
  const _AnimatedChipWrapper({
    super.key,
    required this.child,
    this.isEntering = false,
    this.isRemoving = false,
  });

  final Widget child;
  final bool isEntering;
  final bool isRemoving;

  @override
  Widget build(BuildContext context) {
    final keyedChild = ExcludeFocus(
      excluding: isRemoving,
      child: ExcludeSemantics(
        excluding: isRemoving,
        child: IgnorePointer(ignoring: isRemoving, child: child),
      ),
    );
    final begin = isEntering && !context.reduceOrnamentalMotion ? 0.0 : 1.0;
    final end = isRemoving ? 0.0 : 1.0;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: begin, end: end),
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : chipsBarAnimationDuration,
      curve: Curves.easeInOutCubic,
      builder: (context, value, _) {
        final clamped = value.clamp(0.0, 1.0);
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: clamped,
          heightFactor: clamped,
          child: Opacity(
            opacity: clamped,
            child: Transform.translate(
              offset: Offset(
                (1 - clamped) *
                    (isRemoving ? context.spacing.m : -context.spacing.m),
                0,
              ),
              child: keyedChild,
            ),
          ),
        );
      },
    );
  }
}

class _RecipientAutocompleteOverlay extends StatefulWidget {
  const _RecipientAutocompleteOverlay({
    required this.autofocus,
    required this.editingEnabled,
    required this.controller,
    required this.focusNode,
    required this.tapRegionGroup,
    required this.fieldPadding,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.showSuggestionsWhenEmpty,
    required this.primaryDomain,
    required this.matchOptions,
    required this.highlightedIndexListenable,
    required this.onOptionsChanged,
    required this.allowAddressList,
    required this.onSubmitted,
    required this.onRecipientAdded,
    this.inputHint,
  });

  final String? inputHint;
  final bool autofocus;
  final bool editingEnabled;
  final TextEditingController controller;
  final FocusNode focusNode;
  final Object tapRegionGroup;
  final EdgeInsetsGeometry fieldPadding;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final bool showSuggestionsWhenEmpty;
  final String primaryDomain;
  final Iterable<Contact> Function(String raw, String primaryDomain)
  matchOptions;

  final ValueListenable<int?> highlightedIndexListenable;
  final ValueChanged<List<Contact>> onOptionsChanged;
  final bool allowAddressList;
  final Future<bool> Function() onSubmitted;
  final Future<bool> Function(Contact) onRecipientAdded;

  Iterable<Contact> optionsBuilder(String query) =>
      matchOptions(query, primaryDomain);

  @override
  State<_RecipientAutocompleteOverlay> createState() =>
      _RecipientAutocompleteOverlayState();
}

final class _RecipientAutocompleteOverlayState
    extends State<_RecipientAutocompleteOverlay>
    with
        AxiSurfaceRegistration<_RecipientAutocompleteOverlay>,
        WidgetsBindingObserver {
  final OverlayPortalController _portalController = OverlayPortalController();
  final AxiPopoverController _lifecycleController = AxiPopoverController();

  List<Contact> _options = const <Contact>[];

  @override
  bool get isAxiSurfaceOpen => _portalController.isShowing;

  @override
  VoidCallback? get onAxiSurfaceDismiss => () {
    _dismissOverlay();
  };

  bool get _shouldShowOverlayPortal =>
      widget.editingEnabled &&
      widget.focusNode.hasFocus &&
      (widget.controller.text.trim().isNotEmpty ||
          widget.showSuggestionsWhenEmpty) &&
      _options.isNotEmpty;

  void _showOverlayPortal() {
    if (_lifecycleController.isOpen) {
      return;
    }
    widget.onOptionsChanged(_options);
    _lifecycleController.show();
    if (_portalController.isShowing) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_lifecycleController.isOpen) {
        return;
      }
      if (!_shouldShowOverlayPortal) {
        _lifecycleController.hide();
        return;
      }
      if (_portalController.isShowing) {
        return;
      }
      _portalController.show();
      syncAxiSurfaceRegistration();
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _hideOverlayPortal() {
    if (!_lifecycleController.isOpen && !_portalController.isShowing) {
      return;
    }
    _lifecycleController.hide();
    if (!_portalController.isShowing) {
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_lifecycleController.isOpen) {
          _hideOverlayPortal();
        }
      });
      return;
    }
    _portalController.hide();
    syncAxiSurfaceRegistration();
    if (mounted) {
      setState(() {});
    }
  }

  void _recomputeOptions() {
    final query = widget.controller.text.trim();
    final next = query.isEmpty && !widget.showSuggestionsWhenEmpty
        ? const <Contact>[]
        : widget.optionsBuilder(query).toList(growable: false);
    if (listEquals(_options, next)) {
      _syncPortalVisibility();
      return;
    }
    setState(() => _options = next);
    widget.onOptionsChanged(next);
    _syncPortalVisibility();
  }

  void _syncPortalVisibility() {
    if (_shouldShowOverlayPortal) {
      _showOverlayPortal();
    } else {
      _hideOverlayPortal();
      widget.onOptionsChanged(const <Contact>[]);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_recomputeOptions);
    widget.focusNode.addListener(_syncPortalVisibility);
    _recomputeOptions();
  }

  @override
  void didChangeMetrics() {
    if (_portalController.isShowing) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _RecipientAutocompleteOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_recomputeOptions);
      widget.controller.addListener(_recomputeOptions);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_syncPortalVisibility);
      widget.focusNode.addListener(_syncPortalVisibility);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.matchOptions != widget.matchOptions ||
        oldWidget.primaryDomain != widget.primaryDomain ||
        oldWidget.showSuggestionsWhenEmpty != widget.showSuggestionsWhenEmpty) {
      _recomputeOptions();
    } else {
      _syncPortalVisibility();
    }
    syncAxiSurfaceRegistration(notify: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_recomputeOptions);
    widget.focusNode.removeListener(_syncPortalVisibility);
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    _lifecycleController.dispose();
    super.dispose();
  }

  void _dismissOverlay() {
    _hideOverlayPortal();
    widget.onOptionsChanged(const <Contact>[]);
  }

  void _handleOutsideTap(PointerDownEvent event) {
    final hasPendingText = widget.controller.text.trim().isNotEmpty;
    if ((!_lifecycleController.isOpen &&
            !(widget.focusNode.hasFocus && hasPendingText)) ||
        _lifecycleController.openedBy(event.pointer)) {
      return;
    }
    _dismissOverlay();
  }

  double _triggerWidth({
    required BuildContext context,
    required TextStyle textStyle,
    required String hintText,
    required String inputText,
  }) {
    final spacing = context.spacing;
    final clearButtonWidth = inputText.isNotEmpty
        ? context.sizing.iconButtonSize
        : 0.0;
    final horizontalPadding = widget.fieldPadding.horizontal + clearButtonWidth;
    final minWidth =
        context.sizing.iconButtonTapTarget + horizontalPadding + spacing.xs;
    final maxWidth = math.max(
      minWidth,
      context.sizing.menuMaxWidth - spacing.xl,
    );
    final availableTextWidth = math.max(
      0.0,
      maxWidth - horizontalPadding - spacing.s,
    );
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
      ellipsis: '…',
    );

    double measure(String value) {
      painter
        ..text = TextSpan(text: value, style: textStyle)
        ..layout(minWidth: 0, maxWidth: availableTextWidth);
      return painter.width;
    }

    final textWidth = math.max(measure(hintText), measure(inputText.trim()));
    final idealWidth = textWidth + horizontalPadding + spacing.s;
    return idealWidth.clamp(minWidth, maxWidth).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final hintColor = colors.mutedForeground.withValues(alpha: 0.8);
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final textStyle = desktop
        ? context.textTheme.fieldInput
        : context.textTheme.p;
    final hintText = widget.inputHint ?? context.l10n.recipientsAddHint;
    final Widget child = OverlayPortal.overlayChildLayoutBuilder(
      controller: _portalController,
      overlayChildBuilder: (overlayContext, info) {
        if (!widget.editingEnabled ||
            _options.isEmpty ||
            !widget.focusNode.hasFocus) {
          return const SizedBox.shrink();
        }
        final spacing = overlayContext.spacing;
        final sizing = overlayContext.sizing;
        final media = MediaQuery.of(overlayContext);
        final triggerRect = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final view = View.of(overlayContext);
        final overlayBox =
            Overlay.of(overlayContext).context.findRenderObject()! as RenderBox;
        final overlayOrigin = overlayBox.localToGlobal(Offset.zero);
        final safeArea = Rect.fromLTRB(
          math.max(
                0,
                view.padding.left / media.devicePixelRatio - overlayOrigin.dx,
              ) +
              spacing.m,
          math.max(
                0,
                view.padding.top / media.devicePixelRatio - overlayOrigin.dy,
              ) +
              spacing.s,
          math.min(
                info.overlaySize.width,
                (view.physicalSize.width - view.padding.right) /
                        media.devicePixelRatio -
                    overlayOrigin.dx,
              ) -
              spacing.m,
          math.min(
                info.overlaySize.height,
                (view.physicalSize.height -
                            math.max(
                              view.padding.bottom,
                              view.viewInsets.bottom,
                            )) /
                        media.devicePixelRatio -
                    overlayOrigin.dy,
              ) -
              spacing.s,
        );
        if (!safeArea.overlaps(triggerRect) || safeArea.width <= 0) {
          return const SizedBox.shrink();
        }
        final belowHeight = math.min(
          sizing.menuMaxHeight,
          math.max(0.0, safeArea.bottom - triggerRect.bottom - spacing.xs),
        );
        final aboveHeight = math.min(
          sizing.menuMaxHeight,
          math.max(0.0, triggerRect.top - safeArea.top - spacing.xs),
        );
        final placeBelow = belowHeight >= aboveHeight;
        final maxHeight = placeBelow ? belowHeight : aboveHeight;
        if (maxHeight <= 0) return const SizedBox.shrink();
        final width = math.min(sizing.menuMaxWidth, safeArea.width);
        return Stack(
          children: [
            Positioned(
              left: triggerRect.left.clamp(
                safeArea.left,
                safeArea.right - width,
              ),
              top: placeBelow ? triggerRect.bottom + spacing.xs : null,
              bottom: placeBelow
                  ? null
                  : info.overlaySize.height - triggerRect.top + spacing.xs,
              width: width,
              child: TapRegion(
                groupId: widget.tapRegionGroup,
                onTapOutside: _handleOutsideTap,
                child: AxiModalSurface(
                  child: _AutocompleteOptionsList(
                    options: _options,
                    avatarPathsByJid: widget.avatarPathsByJid,
                    selfIdentity: widget.selfIdentity,
                    onSelected: (option) async {
                      final added = await widget.onRecipientAdded(option);
                      if (!added || !mounted) return;
                      _recomputeOptions();
                    },
                    titleStyle: overlayContext.textTheme.body,
                    subtitleStyle: overlayContext.textTheme.metadata,
                    highlightedIndexListenable:
                        widget.highlightedIndexListenable,
                    maxHeight: maxHeight,
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: TapRegion(
        groupId: widget.tapRegionGroup,
        onTapOutside: _handleOutsideTap,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            final triggerWidth = _triggerWidth(
              context: context,
              textStyle: textStyle,
              hintText: hintText,
              inputText: value.text,
            );
            return ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: triggerWidth,
                maxWidth: triggerWidth,
                minHeight: chipsBarHeight,
              ),
              child: Padding(
                padding: widget.fieldPadding,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AxiTextField(
                    minimumTapHeight: context.sizing.iconButtonSize,
                    autofocus: widget.autofocus,
                    enabled: widget.editingEnabled,
                    groupId: widget.tapRegionGroup,
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    maxLines: 1,
                    keyboardType: TextInputType.emailAddress,
                    lineBreakFormatter: widget.allowAddressList
                        ? TextInputFormatter.withFunction(
                            (previous, next) =>
                                next.text.contains(RegExp(r'[\r\n]'))
                                ? previous
                                : next,
                          )
                        : null,

                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      suffixIcon: value.text.isNotEmpty
                          ? AxiIconButton.ghost(
                              iconData: LucideIcons.x,
                              semanticLabel: context.l10n.commonClear,
                              tooltip: context.l10n.commonClear,
                              buttonSize: context.sizing.inputSuffixButtonSize,
                              tapTargetSize: context.sizing.iconButtonSize,
                              iconSize: context.sizing.inputSuffixIconSize,
                              onPressed: widget.editingEnabled
                                  ? () {
                                      widget.controller.clear();
                                      widget.focusNode.requestFocus();
                                    }
                                  : null,
                            )
                          : null,
                      suffixIconConstraints: BoxConstraints(
                        minWidth: context.sizing.iconButtonSize,
                        minHeight: context.sizing.iconButtonSize,
                      ),
                      hintText: hintText,
                      hintStyle: textStyle.copyWith(color: hintColor),
                      isDense: true,
                      visualDensity: VisualDensity.standard,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: .zero,
                    ),
                    style: textStyle,
                    textInputAction: .go,
                    onEditingComplete: () => widget.focusNode.requestFocus(),
                    onTap: _syncPortalVisibility,
                    onTapOutside: _handleOutsideTap,
                    textAlignVertical: TextAlignVertical.center,
                    onSubmitted: (_) async {
                      await widget.onSubmitted();
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    if (AxiSurfaceScope.maybeControllerOf(context) != null) {
      return child;
    }
    final canPop = !_portalController.isShowing;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || canPop) {
          return;
        }
        _dismissOverlay();
      },
      child: child,
    );
  }
}

class _AutocompleteOptionsList extends StatefulWidget {
  const _AutocompleteOptionsList({
    required this.options,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.onSelected,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.highlightedIndexListenable,
    required this.maxHeight,
  });

  final List<Contact> options;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final ValueChanged<Contact> onSelected;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final ValueListenable<int?> highlightedIndexListenable;
  final double maxHeight;

  @override
  State<_AutocompleteOptionsList> createState() =>
      _AutocompleteOptionsListState();
}

class _AutocompleteOptionsListState extends State<_AutocompleteOptionsList> {
  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _optionKeys = [];
  int? _previousHighlightedIndex;

  @override
  void initState() {
    super.initState();
    _synchronizeOptionKeys();
    widget.highlightedIndexListenable.addListener(_highlightChanged);
  }

  @override
  void didUpdateWidget(covariant _AutocompleteOptionsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _synchronizeOptionKeys();
    if (oldWidget.highlightedIndexListenable !=
        widget.highlightedIndexListenable) {
      oldWidget.highlightedIndexListenable.removeListener(_highlightChanged);
      widget.highlightedIndexListenable.addListener(_highlightChanged);
    }
  }

  void _synchronizeOptionKeys() {
    while (_optionKeys.length < widget.options.length) {
      _optionKeys.add(GlobalKey());
    }
    if (_optionKeys.length > widget.options.length) {
      _optionKeys.removeRange(widget.options.length, _optionKeys.length);
    }
  }

  void _highlightChanged() {
    final index = widget.highlightedIndexListenable.value;
    final previous = _previousHighlightedIndex;
    _previousHighlightedIndex = index;
    setState(() {});
    if (index == null || index < 0 || index >= _optionKeys.length) return;
    final optionContext = _optionKeys[index].currentContext;
    if (optionContext == null) return;
    unawaited(
      Scrollable.ensureVisible(
        optionContext,
        alignmentPolicy: previous != null && index < previous
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  @override
  void dispose() {
    widget.highlightedIndexListenable.removeListener(_highlightChanged);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _scrollController,
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: .min,
              children: [
                for (var index = 0; index < widget.options.length; index++)
                  _AutocompleteOption(
                    key: _optionKeys[index],
                    option: widget.options[index],
                    avatarPathsByJid: widget.avatarPathsByJid,
                    selfIdentity: widget.selfIdentity,
                    onSelected: widget.onSelected,
                    titleStyle: widget.titleStyle,
                    subtitleStyle: widget.subtitleStyle,
                    selected: widget.highlightedIndexListenable.value == index,
                    showDivider: index != widget.options.length - 1,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AutocompleteOption extends StatelessWidget {
  const _AutocompleteOption({
    super.key,
    required this.option,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.onSelected,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.selected,
    required this.showDivider,
  });

  final Contact option;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final ValueChanged<Contact> onSelected;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final bool selected;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final title = option.localizedDisplayName(context.l10n);
    final subtitle = option.address;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: showDivider ? context.borderSide : BorderSide.none,
        ),
      ),
      child: AxiListButton(
        skipTraversal: true,
        selected: selected,
        onPressed: () => onSelected(option),
        leading: _RecipientChipAvatar(
          target: option,
          avatarPathsByJid: avatarPathsByJid,
          selfIdentity: selfIdentity,
          size: context.sizing.compactControlSize,
        ),
        trailing: Icon(
          Icons.north_east,
          size: context.sizing.iconButtonIconSize,
          color: context.colorScheme.mutedForeground,
        ),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(title, style: titleStyle),
            if (subtitle != null && subtitle != title)
              Text(subtitle, style: subtitleStyle),
          ],
        ),
      ),
    );
  }
}

class _RecipientsAvatarStrip extends StatelessWidget {
  const _RecipientsAvatarStrip({
    required this.recipients,
    required this.avatarPathsByJid,
    required this.selfIdentity,
  });

  final List<ComposerRecipient> recipients;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;

  @override
  Widget build(BuildContext context) {
    final avatarSize = context.sizing.recipientSummaryAvatarSize;
    final gap = context.spacing.xs;
    final step = avatarSize - gap;
    final borderWidth = context.borderSide.width;
    final leading = Directionality.of(context) == TextDirection.ltr;
    final shape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, avatarSize),
    );
    return LayoutBuilder(
      builder: (_, constraints) {
        if (recipients.isEmpty || constraints.maxWidth < avatarSize) {
          return const SizedBox.shrink();
        }
        double widthFor(int count) =>
            count == 0 ? 0 : avatarSize + (count - 1) * step;
        var visible = recipients.length;
        if (widthFor(visible) > constraints.maxWidth) {
          while (visible > 0 &&
              widthFor(visible) + gap + avatarSize > constraints.maxWidth) {
            visible--;
          }
        }
        final overflowed = visible < recipients.length;
        final lastAvatarEnd = widthFor(visible);
        final overflowStart = visible == 0 ? 0.0 : lastAvatarEnd + gap;
        return SizedBox(
          width: overflowed ? overflowStart + avatarSize : lastAvatarEnd,
          height: avatarSize,
          child: Stack(
            children: [
              for (var index = 0; index < visible; index++)
                PositionedDirectional(
                  start: index * step,
                  child: ClipPath(
                    clipper: index == visible - 1
                        ? null
                        : _RecipientAvatarCutout(
                            shape: shape,
                            offset: Offset(leading ? step : -step, 0),
                          ),
                    child: Padding(
                      padding: .all(borderWidth),
                      child: _RecipientChipAvatar(
                        target: recipients[index].target,
                        avatarPathsByJid: avatarPathsByJid,
                        selfIdentity: selfIdentity,
                        size: avatarSize - borderWidth * 2,
                      ),
                    ),
                  ),
                ),
              if (overflowed)
                PositionedDirectional(
                  start: overflowStart,
                  child: const _RecipientOverflowAvatar(),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RecipientAvatarCutout extends CustomClipper<Path> {
  const _RecipientAvatarCutout({required this.shape, required this.offset});

  final ShapeBorder shape;
  final Offset offset;

  @override
  Path getClip(Size size) {
    final bounds = Offset.zero & size;
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(bounds),
      shape.getOuterPath(bounds.shift(offset)),
    );
  }

  @override
  bool shouldReclip(_RecipientAvatarCutout oldClipper) =>
      shape != oldClipper.shape || offset != oldClipper.offset;
}

class _RecipientOverflowAvatar extends StatelessWidget {
  const _RecipientOverflowAvatar();

  @override
  Widget build(BuildContext context) {
    final recipientAvatarSize = context.sizing.recipientSummaryAvatarSize;
    return SizedBox(
      width: recipientAvatarSize,
      height: recipientAvatarSize,
      child: Center(
        child: Text(
          context.l10n.commonEllipsis,
          style: context.textTheme.small
              .copyWith(
                fontWeight: FontWeight.w700,
                color: context.colorScheme.mutedForeground,
                height: 1,
              )
              .apply(leadingDistribution: TextLeadingDistribution.even),
        ),
      ),
    );
  }
}
