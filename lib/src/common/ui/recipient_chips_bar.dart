// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/avatar/view/app_icon_avatar.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/address_autocomplete.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum RecipientChipsBarPresentation { inlineComposer, form }

enum RecipientSuggestionScope { messaging, emailGuests, blocklist }

class RecipientChipsBar extends StatefulWidget {
  const RecipientChipsBar({
    super.key,
    this.presentation = RecipientChipsBarPresentation.form,
    this.suggestionScope = RecipientSuggestionScope.messaging,
    required this.recipients,
    required this.availableChats,
    this.rosterItems = const <RosterItem>[],
    this.databaseSuggestionAddresses = const <String>[],
    this.selfJid,
    this.onRecipientAdded,
    this.onAddressWithTransportAdded,
    this.transportPreference,
    this.resolvingRecipientTransports = false,
    this.onTransportPreferenceChanged,
    required this.onRecipientRemoved,
    required this.latestStatuses,
    required this.selfIdentity,
    this.collapsedByDefault = false,
    this.suggestionAddresses = const <String>{},
    this.suggestionDomains = const <String>{},
    this.horizontalPadding = chipsBarHorizontalPadding,
    this.showEmailDeliveryInfo = false,
    this.emailDeliveryInfoTapRegionGroup,
    this.headerLabel,
    this.tapRegionGroup,
    this.allowAddressTargets = true,
    this.allowNewXmppAddresses = false,
    this.showSuggestionsWhenEmpty = true,
    this.recipientAddError,
    this.readOnly = false,
    this.editingEnabled = true,
    this.autofocus = false,
    this.inputController,
    this.inputFocusNode,
    this.inputError,
    this.inputHint,
  }) : assert(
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
  final MessageTransport? transportPreference;
  final bool resolvingRecipientTransports;
  final Future<void> Function(
    MessageTransport,
    Future<Map<ComposerRecipient, Contact>>,
  )?
  onTransportPreferenceChanged;
  final ValueChanged<String> onRecipientRemoved;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final SelfAvatar selfIdentity;
  final bool collapsedByDefault;
  final Set<String> suggestionAddresses;
  final Set<String> suggestionDomains;
  final double horizontalPadding;
  final bool showEmailDeliveryInfo;
  final Object? emailDeliveryInfoTapRegionGroup;
  final String? headerLabel;
  final Object? tapRegionGroup;
  final bool allowAddressTargets;
  final bool allowNewXmppAddresses;
  final bool showSuggestionsWhenEmpty;
  final String? Function(Contact target)? recipientAddError;
  final bool readOnly;
  final bool editingEnabled;
  final bool autofocus;
  final TextEditingController? inputController;
  final FocusNode? inputFocusNode;
  final String? inputError;
  final String? inputHint;

  @override
  State<RecipientChipsBar> createState() => _RecipientChipsBarState();
}

class _RecipientChipsBarState extends State<RecipientChipsBar>
    with SingleTickerProviderStateMixin {
  static const _collapsedVisibleCount = 4;

  late Object _tapRegionGroup;
  final Object _fallbackTapRegionGroup = Object();
  String _lastInput = '';
  late TextEditingController _controller;
  late FocusNode _focusNode;
  final FocusNode _headerFocusNode = FocusNode();
  final FocusNode _disclosureFocusNode = FocusNode();
  List<String> _databaseSuggestionAddresses = const [];
  bool _expanded = false;
  late bool _barCollapsed;
  bool _headerFocused = false;
  late List<ComposerRecipient> _renderedRecipients;
  final Map<String, Timer> _enteringChips = <String, Timer>{};
  final Map<String, Timer> _removingChips = <String, Timer>{};
  Duration _animationDuration = chipsBarAnimationDuration;
  final Set<String> _revealedAddressKeys = <String>{};
  List<Contact> _suggestions = const <Contact>[];
  final ValueNotifier<int?> _highlightedSuggestionIndex = ValueNotifier<int?>(
    null,
  );
  Future<bool>? _pendingRecipientSubmission;
  Future<void>? _transportChange;
  int _inputRevision = 0;
  String? _pendingRemovalKey;
  late final AnimationController _collapseController;
  late final Animation<double> _collapseAnimation;
  String? _ownNormalizedJid;
  List<RosterItem> _lastRosterItems = const <RosterItem>[];
  List<Chat> _lastAvailableChats = const <Chat>[];
  List<ComposerRecipient> _lastRecipients = const <ComposerRecipient>[];
  Map<String, String> _avatarPathsByJid = const <String, String>{};
  List<Chat> _availableAutocompleteChats = const <Chat>[];
  Set<String> _knownDomains = const <String>{};
  Set<String> _knownAddresses = const <String>{};

  @override
  void initState() {
    super.initState();
    _controller = widget.inputController ?? TextEditingController();
    _focusNode = widget.inputFocusNode ?? FocusNode();
    _tapRegionGroup = widget.tapRegionGroup ?? _fallbackTapRegionGroup;
    _focusNode.onKeyEvent = _handleKeyEvent;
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
    _controller.addListener(_handleTextChanged);
    _lastRosterItems = List<RosterItem>.from(widget.rosterItems);
    _lastAvailableChats = List<Chat>.from(widget.availableChats);
    _lastRecipients = List<ComposerRecipient>.from(widget.recipients);
    _avatarPathsByJid = _computeAvatarPaths();
    _databaseSuggestionAddresses = widget.databaseSuggestionAddresses;
    final pools = _computeSuggestionPools();
    _availableAutocompleteChats = pools.availableChats;
    _knownDomains = pools.domains;
    _knownAddresses = pools.addresses;
    _updateOwnJid(widget.selfJid);
  }

  void _updateOwnJid(String? jid) {
    final normalized = _normalizeAddress(jid);
    if (normalized == _ownNormalizedJid) return;
    setState(() {
      _ownNormalizedJid = normalized;
    });
    _refreshSuggestionPools();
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
    if (oldWidget.inputController != widget.inputController) {
      _inputRevision += 1;
      _controller.removeListener(_handleTextChanged);
      final value = _controller.value;
      if (oldWidget.inputController == null) {
        _controller.dispose();
      }
      _controller =
          widget.inputController ?? TextEditingController.fromValue(value);
      _lastInput = _controller.text;
      _controller.addListener(_handleTextChanged);
    }
    if (oldWidget.inputFocusNode != widget.inputFocusNode) {
      _focusNode.onKeyEvent = null;
      if (oldWidget.inputFocusNode == null) {
        _focusNode.dispose();
      }
      _focusNode = widget.inputFocusNode ?? FocusNode();
      _focusNode.onKeyEvent = _handleKeyEvent;
    }
    if (!identical(oldWidget.tapRegionGroup, widget.tapRegionGroup)) {
      _tapRegionGroup = widget.tapRegionGroup ?? _fallbackTapRegionGroup;
    }
    if (oldWidget.collapsedByDefault != widget.collapsedByDefault) {
      _barCollapsed = widget.collapsedByDefault;
      _animateCollapse(_barCollapsed);
    }
    if (widget.inputError != null &&
        oldWidget.inputError != widget.inputError) {
      _barCollapsed = false;
      _animateCollapse(false);
    }
    if (!listEquals(
      oldWidget.databaseSuggestionAddresses,
      widget.databaseSuggestionAddresses,
    )) {
      _databaseSuggestionAddresses = widget.databaseSuggestionAddresses;
    }
    if (oldWidget.selfJid != widget.selfJid) {
      _updateOwnJid(widget.selfJid);
    }
    _syncRenderedRecipients();
    _prunePendingRemoval();
    _pruneRevealedAddresses();
    _refreshAvatarPaths();
    _refreshSuggestionPools();
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _focusNode.onKeyEvent = null;
    if (widget.inputController == null) {
      _controller.dispose();
    }
    if (widget.inputFocusNode == null) {
      _focusNode.dispose();
    }
    _highlightedSuggestionIndex.dispose();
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
    final methods = recipients.includedTransports;
    final preference = widget.transportPreference;
    final recipientCounts = <MessageTransport, int>{};
    if (preference != null) {
      for (final recipient in includedRecipients) {
        final transport = recipient.target.configuredTransport;
        if (transport != null) {
          recipientCounts.update(
            transport,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
        }
      }
    }
    final transportCounts = [
      for (final method in [MessageTransport.email, MessageTransport.xmpp])
        if (recipientCounts[method] case final count?)
          '${method.protocolLabel(l10n)} · $count',
    ].join(l10n.commonListSeparator);

    final header = transportCounts.isNotEmpty
        ? transportCounts
        : widget.headerLabel ??
              (widget.onAddressWithTransportAdded == null
                  ? l10n.recipientsHeaderTitle
                  : methods.recipientsHeading(l10n));
    final input = _controller.text.trim();
    final endpoint = context.select(
      (SettingsCubit cubit) => cubit.state.endpointConfig,
    );
    final transportOptions =
        preference == null &&
            widget.onAddressWithTransportAdded != null &&
            RecipientTransportOptions.isRecipientAddress(input) &&
            !_isRoomNick(input) &&
            !_isOwnAddress(input) &&
            !_isWelcomeThreadAddress(input)
        ? RecipientTransportOptions(input, endpoint, {})
        : null;
    final avatarPathsByJid = _avatarPathsByJid;
    final showGroups = preference != null && methods.length > 1;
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
    final chips = <(ComposerRecipient, Widget)>[
      for (final recipient in _renderedRecipients)
        (
          recipient,
          _AnimatedChipWrapper(
            key: ValueKey('recipient-${recipient.key}'),
            isEntering: _enteringChips.containsKey(recipient.key),
            isRemoving: _removingChips.containsKey(recipient.key),
            child: _RecipientChip(
              showTransport:
                  preference == null &&
                  widget.onAddressWithTransportAdded != null &&
                  methods.length > 1,
              recipient: recipient,
              avatarPathsByJid: avatarPathsByJid,
              selfIdentity: widget.selfIdentity,
              showAddress: _revealedAddressKeys.contains(recipient.key),
              status: _statusFor(recipient),
              pendingRemoval: _pendingRemovalKey == recipient.key,
              onToggle:
                  widget.readOnly ||
                      !widget.editingEnabled ||
                      !recipient.available
                  ? null
                  : () => _toggleRecipientLabel(recipient.key),
              onRemove:
                  widget.readOnly || !widget.editingEnabled || recipient.pinned
                  ? null
                  : () => _removeRecipient(recipient.key),
            ),
          ),
        ),
    ];

    final barBackground = switch (widget.presentation) {
      RecipientChipsBarPresentation.inlineComposer => Colors.transparent,
      RecipientChipsBarPresentation.form => chipsBarBackground(context, colors),
    };
    final availableAutocompleteChats = _availableAutocompleteChats;
    final knownDomains = _knownDomains;
    final knownAddresses = _knownAddresses;
    final spacing = context.spacing;
    final contentPadding = EdgeInsets.symmetric(
      horizontal: widget.horizontalPadding,
      vertical: spacing.s,
    );
    final headerStyle = chipsBarHeaderTextStyle(context);
    final showEmailDeliveryInfo =
        widget.showEmailDeliveryInfo && emailRecipientCount > 1;
    final headerMinHeight = switch (widget.presentation) {
      RecipientChipsBarPresentation.inlineComposer =>
        context.sizing.iconButtonTapTarget,
      RecipientChipsBarPresentation.form => chipsBarHeight,
    };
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
            _toggleBarCollapsed();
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
                children: [
                  AnimatedSwitcher(
                    duration: _animationDuration,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: Icon(
                      arrowIcon,
                      key: ValueKey<bool>(_barCollapsed),
                      size: context.sizing.menuItemIconSize,
                      color: colors.mutedForeground,
                    ),
                  ),
                  SizedBox(width: spacing.xxs),
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          fit: FlexFit.loose,
                          child: Text(
                            context.designMode.isRefined
                                ? header
                                : header.toUpperCase(),
                            style: context.designMode.isRefined
                                ? context.textTheme.secondaryControl
                                : headerStyle,
                          ),
                        ),
                        if (recipients.isNotEmpty) ...[
                          SizedBox(width: spacing.m),
                          Flexible(
                            fit: FlexFit.loose,
                            child: _RecipientsAvatarStrip(
                              recipients: recipients,
                              avatarPathsByJid: avatarPathsByJid,
                              selfIdentity: widget.selfIdentity,
                              backgroundColor: barBackground,
                            ),
                          ),
                        ],
                        if (context.designMode.isRefined &&
                            transportCounts.isEmpty) ...[
                          SizedBox(width: spacing.s),
                          Text(
                            recipients.length.toString(),
                            style: context.textTheme.metadata,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!context.designMode.isRefined &&
                      transportCounts.isEmpty) ...[
                    SizedBox(width: spacing.s),
                    ChipsBarCountBadge(
                      duration: _animationDuration,
                      count: recipients.length,
                      expanded: !_barCollapsed,
                      colors: colors,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return ChipsBarSurface(
      duration: _animationDuration,
      backgroundColor: barBackground,
      padding: EdgeInsets.zero,
      borderSide: switch (widget.presentation) {
        RecipientChipsBarPresentation.inlineComposer => BorderSide.none,
        RecipientChipsBarPresentation.form => context.borderSide,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: headerToggle),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: spacing.s,
                          children: [
                            if (preference != null &&
                                widget.onTransportPreferenceChanged != null &&
                                endpoint.smtpEnabled &&
                                endpoint.xmppEnabled &&
                                !widget.readOnly)
                              AxiDropdown<MessageTransport>(
                                value: preference,
                                busy:
                                    _transportChange != null ||
                                    widget.resolvingRecipientTransports,
                                enabled:
                                    widget.editingEnabled &&
                                    _pendingRecipientSubmission == null,
                                options: [
                                  AxiDropdownOption(
                                    value: MessageTransport.email,
                                    label: l10n.recipientsPreferEmail,
                                  ),
                                  AxiDropdownOption(
                                    value: MessageTransport.xmpp,
                                    label: l10n.recipientsPreferXmpp,
                                  ),
                                ],
                                onChanged: (transport) {
                                  if (transport != preference) {
                                    unawaited(
                                      _changeTransportPreference(transport),
                                    );
                                  }
                                },
                              ),
                            if (showGroups)
                              for (final method in [
                                MessageTransport.email,
                                MessageTransport.xmpp,
                              ])
                                if (chips.any(
                                  (chip) =>
                                      chip.$1.target.configuredTransport ==
                                      method,
                                ))
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: spacing.xs,
                                    children: [
                                      Text(
                                        method.protocolLabel(l10n),
                                        style: context.textTheme.metadata,
                                      ),
                                      Wrap(
                                        spacing: spacing.s,
                                        runSpacing: spacing.s,
                                        children: [
                                          for (final (recipient, chip) in chips)
                                            if (recipient
                                                    .target
                                                    .configuredTransport ==
                                                method)
                                              chip,
                                        ],
                                      ),
                                    ],
                                  ),
                            Wrap(
                              spacing: spacing.s,
                              runSpacing: spacing.s,
                              children: [
                                for (final (index, (recipient, chip))
                                    in chips.indexed) ...[
                                  if (index == _collapsedVisibleCount &&
                                      disclosure != null)
                                    disclosure,
                                  if (!showGroups ||
                                      recipient.target.configuredTransport ==
                                          null)
                                    chip,
                                ],
                                if (chips.length <= _collapsedVisibleCount &&
                                    disclosure != null)
                                  disclosure,
                                if (!widget.readOnly)
                                  _AnimatedChipWrapper(
                                    key: const ValueKey('autocomplete-field'),
                                    child: _RecipientAutocompleteField(
                                      inputHint: widget.inputHint,
                                      autofocus: widget.autofocus,
                                      editingEnabled: widget.editingEnabled,
                                      controller: _controller,
                                      focusNode: _focusNode,
                                      tapRegionGroup: _tapRegionGroup,
                                      fieldOuterPadding: spacing.s,
                                      fieldInnerPadding:
                                          recipientHeaderTextInset(context) -
                                          spacing.s,
                                      backgroundColor: barBackground,
                                      avatarPathsByJid: avatarPathsByJid,
                                      selfIdentity: widget.selfIdentity,
                                      showSuggestionsWhenEmpty:
                                          widget.showSuggestionsWhenEmpty,
                                      transportChoice:
                                          transportOptions != null &&
                                              transportOptions
                                                      .available
                                                      .length >
                                                  1
                                          ? RecipientTransportChoiceButton(
                                              onPressed:
                                                  widget.editingEnabled &&
                                                      _pendingRecipientSubmission ==
                                                          null
                                                  ? () => _submitRecipientInput(
                                                      () =>
                                                          _handleRecipientAdded(
                                                            Contact.address(
                                                              address: input,
                                                            ),
                                                            review: true,
                                                          ),
                                                    )
                                                  : null,
                                            )
                                          : null,
                                      optionsBuilder: (raw) =>
                                          transportOptions?.known.isNotEmpty ==
                                              true
                                          ? []
                                          : _autocompleteOptions(
                                              raw,
                                              availableAutocompleteChats,
                                              knownDomains,
                                              knownAddresses,
                                              primaryDomain: primaryDomain,
                                              excludedKeys:
                                                  _excludedSuggestionKeys(),
                                            ),
                                      highlightedIndexListenable:
                                          _highlightedSuggestionIndex,
                                      onOptionsChanged: _updateSuggestions,
                                      onSubmitted: _handleAutocompleteSubmit,
                                      onRecipientAdded: _submitSuggestion,
                                    ),
                                  ),
                                if (_pendingRecipientSubmission != null &&
                                    (preference != null ||
                                        widget.onAddressWithTransportAdded ==
                                            null))
                                  const AxiProgressIndicator(),
                                if (widget.inputError case final String error)
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      error,
                                      style: context.textTheme.muted,
                                    ),
                                  ),
                              ],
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

  void _refreshAvatarPaths() {
    final rosterItems = widget.rosterItems;
    final availableChats = widget.availableChats;
    final recipients = widget.recipients;
    if (listEquals(rosterItems, _lastRosterItems) &&
        listEquals(availableChats, _lastAvailableChats) &&
        listEquals(recipients, _lastRecipients)) {
      return;
    }
    _lastRosterItems = List<RosterItem>.from(rosterItems);
    _lastAvailableChats = List<Chat>.from(availableChats);
    _lastRecipients = List<ComposerRecipient>.from(recipients);
    final next = _computeAvatarPaths();
    if (mapEquals(next, _avatarPathsByJid)) {
      return;
    }
    setState(() {
      _avatarPathsByJid = next;
    });
  }

  ({List<Chat> availableChats, Set<String> domains, Set<String> addresses})
  _computeSuggestionPools() {
    final allowAddressTargets = widget.allowAddressTargets;
    final hiddenAddresses = widget.availableChats
        .where(
          (chat) =>
              chat.hidden ||
              (widget.suggestionScope == RecipientSuggestionScope.messaging &&
                  chat.isXmppRoom),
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
    if (!allowAddressTargets) {
      nextDomains = const <String>{};
      nextAddresses = const <String>{};
    } else {
      final domains = knownMessageTransportDomainHints()
        ..addAll(widget.suggestionDomains);
      void addDomainFrom(String? address) {
        if (_isRoomNick(address)) return;
        if (_isOwnAddress(address)) return;
        if (_isWelcomeThreadAddress(address)) return;
        final normalized = _normalizeAddress(address);
        if (normalized != null && hiddenAddresses.contains(normalized)) return;
        final domain = _extractDomain(address);
        if (domain != null) {
          domains.add(domain);
        }
      }

      for (final suggestion in widget.suggestionAddresses) {
        addDomainFrom(suggestion);
      }
      for (final suggestion in _databaseSuggestionAddresses) {
        addDomainFrom(suggestion);
      }
      for (final chat in availableChats) {
        for (final address in chat.identityAddresses) {
          addDomainFrom(address);
        }
      }
      for (final recipient in recipients) {
        for (final address in recipient.target.identityAddresses) {
          addDomainFrom(address);
        }
      }

      final addresses = <String>{};
      void addAddress(String? raw) {
        final value = raw?.trim();
        if (value == null || value.isEmpty) return;
        if (_isRoomNick(value)) return;
        if (_isOwnAddress(value)) return;
        if (_isWelcomeThreadAddress(value)) return;
        final normalized = _normalizeAddress(value);
        if (normalized != null && hiddenAddresses.contains(normalized)) return;
        if (value.isValidEmailAddress) {
          addresses.add(value);
        }
      }

      for (final suggestion in widget.suggestionAddresses) {
        addAddress(suggestion);
      }
      for (final suggestion in _databaseSuggestionAddresses) {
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
    );
  }

  void _refreshSuggestionPools() {
    final pools = _computeSuggestionPools();
    if (listEquals(pools.availableChats, _availableAutocompleteChats) &&
        setEquals(pools.domains, _knownDomains) &&
        setEquals(pools.addresses, _knownAddresses)) {
      return;
    }
    setState(() {
      _availableAutocompleteChats = pools.availableChats;
      _knownDomains = pools.domains;
      _knownAddresses = pools.addresses;
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.editingEnabled || widget.readOnly) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_controller.value.composing.isValid &&
        !_controller.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      return _moveAutocompleteHighlight(1);
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      return _moveAutocompleteHighlight(-1);
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      unawaited(_handleAutocompleteSubmit());
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        _controller.text.isEmpty) {
      _handleBackspacePress();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<bool> _handleManualEntry(String value) async {
    final trimmed = value.trim();
    if (widget.allowAddressTargets && _acceptsTypedAddress(trimmed)) {
      if (_isRoomNick(trimmed)) {
        return false;
      }
      if (_isOwnAddress(trimmed)) {
        return false;
      }
      if (_isWelcomeThreadAddress(trimmed)) {
        return false;
      }
      return _handleRecipientAdded(Contact.address(address: trimmed));
    }
    final displayNameTargets = _exactDisplayNameTargets(trimmed);
    return displayNameTargets.length == 1 &&
        await _handleRecipientAdded(displayNameTargets.single);
  }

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

  void _updateSuggestions(List<Contact> suggestions) {
    _suggestions = suggestions;
    _highlightedSuggestionIndex.value = null;
  }

  void _handleTextChanged() {
    if (_lastInput == _controller.text) return;
    _lastInput = _controller.text;
    if (widget.onAddressWithTransportAdded != null) {
      setState(() {});
    }
    _inputRevision += 1;
    if (_pendingRemovalKey != null && _controller.text.isNotEmpty) {
      _clearPendingRemoval();
    }
  }

  KeyEventResult _moveAutocompleteHighlight(int delta) {
    if (_suggestions.isEmpty) {
      return KeyEventResult.ignored;
    }
    int? next = _highlightedSuggestionIndex.value;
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
      } else if (candidate >= _suggestions.length) {
        next = _suggestions.length - 1;
      } else {
        next = candidate;
      }
    }
    if (next == _highlightedSuggestionIndex.value) {
      return KeyEventResult.handled;
    }
    _highlightedSuggestionIndex.value = next;
    return KeyEventResult.handled;
  }

  Future<bool> _handleAutocompleteSubmit() async {
    if (!widget.editingEnabled || widget.readOnly) return false;
    if (_controller.value.composing.isValid &&
        !_controller.value.composing.isCollapsed) {
      return false;
    }
    final text = _controller.text.trim();
    final highlighted = _highlightedSuggestionIndex.value;
    if (highlighted != null &&
        highlighted >= 0 &&
        highlighted < _suggestions.length) {
      final target = _suggestions[highlighted];
      return await _submitSuggestion(target);
    }
    if (text.isEmpty) {
      return false;
    }
    return await _submitRecipientInput(() => _handleManualEntry(text));
  }

  Future<bool> _submitSuggestion(Contact target) async {
    if (_pendingRecipientSubmission != null ||
        widget.readOnly ||
        !widget.editingEnabled) {
      return false;
    }
    final address = target.composeAddress;
    if (widget.onAddressWithTransportAdded != null &&
        address != null &&
        _controller.text != address) {
      _controller.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
    }
    return _submitRecipientInput(() => _handleRecipientAdded(target));
  }

  Future<bool> _submitRecipientInput(Future<bool> Function() submit) async {
    final initiatingFocus = FocusManager.instance.primaryFocus;
    final revision = _inputRevision;
    final added = await submit();
    if (added && mounted && _inputRevision == revision) {
      if (identical(FocusManager.instance.primaryFocus, initiatingFocus)) {
        _focusNode.requestFocus();
      }
      _controller.clear();
      _updateSuggestions(const <Contact>[]);
    }
    return added;
  }

  void _handleBackspacePress() {
    final removable = _removableRecipients();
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

  void _pruneRevealedAddresses() {
    final validKeys = widget.recipients
        .map((recipient) => recipient.key)
        .toSet();
    _revealedAddressKeys.removeWhere((key) => !validKeys.contains(key));
  }

  void _removeRecipient(String key) {
    if (_pendingRemovalKey == key) {
      _clearPendingRemoval();
    }
    widget.onRecipientRemoved(key);
  }

  void _toggleRecipientLabel(String key) {
    _clearPendingRemoval();
    setState(() {
      if (!_revealedAddressKeys.add(key)) {
        _revealedAddressKeys.remove(key);
      }
    });
  }

  List<ComposerRecipient> _removableRecipients() =>
      widget.recipients.where((recipient) => !recipient.pinned).toList();

  Future<bool> _handleRecipientAdded(
    Contact target, {
    bool review = false,
  }) async {
    if (!widget.editingEnabled ||
        widget.readOnly ||
        _transportChange != null ||
        widget.resolvingRecipientTransports) {
      return false;
    }
    final pendingSubmission = _pendingRecipientSubmission;
    if (pendingSubmission != null) {
      return false;
    }
    final submission = Future<bool>.sync(() async {
      if (isAxiImServerAnnouncementRecipientTarget(target)) {
        return false;
      }
      _clearPendingRemoval();
      final address = target.composeAddress;
      if (address == null) return false;
      final add = widget.onAddressWithTransportAdded;
      if (add == null) {
        return _validateRecipient(target) &&
            await widget.onRecipientAdded!(address);
      }
      if (_isRoomNick(address) ||
          _isOwnAddress(address) ||
          _isWelcomeThreadAddress(address)) {
        return false;
      }
      final revision = _inputRevision;
      bool isCurrent() =>
          mounted &&
          revision == _inputRevision &&
          !widget.readOnly &&
          widget.editingEnabled;
      final preference = widget.transportPreference;
      if (preference != null) {
        if (_isMessagingRoom(target)) {
          ShadToaster.maybeOf(context)?.show(
            FeedbackToast.info(message: context.l10n.recipientOpenGroupChat),
          );
          return false;
        }
        if (!await canAddRecipientAddress(context, address)) return false;
      }
      if (!mounted || !isCurrent()) return false;
      final method = await resolveAddressTransportChoice(
        context,
        address: address,
        hintBehavior: review
            ? AddressTransportHintBehavior.promptWithHint
            : AddressTransportHintBehavior.autoAcceptHint,
        preferredTransport: preference,
        isCurrent: isCurrent,
      );
      if (!isCurrent() || method == null) return false;
      return _validateRecipient(target.withTransport(method)) &&
          await add(address, method);
    });
    setState(() {
      _pendingRecipientSubmission = submission;
    });
    try {
      return await submission;
    } finally {
      if (mounted) {
        setState(() => _pendingRecipientSubmission = null);
      } else {
        _pendingRecipientSubmission = null;
      }
    }
  }

  bool _isMessagingRoom(Contact target) =>
      target.chat?.isXmppRoom == true ||
      widget.availableChats.any(
        (chat) =>
            chat.isXmppRoom &&
            sameNormalizedAddressValue(chat.peerJid, target.composeAddress),
      );

  Future<void> _changeTransportPreference(MessageTransport preference) async {
    final update = widget.onTransportPreferenceChanged;
    if (update == null ||
        _transportChange != null ||
        _pendingRecipientSubmission != null) {
      return;
    }
    final candidates = widget.recipients.where(
      (recipient) =>
          recipient.available &&
          !recipient.pinned &&
          recipient.target.chat == null,
    );

    final operation = Future.wait([
      for (final recipient in candidates)
        () async {
          final target = recipient.target;
          final address = target.composeAddress;
          if (address == null) return (recipient, target);
          final transport = await resolveAddressTransportChoice(
            context,
            address: address,
            preferredTransport: preference,
          );
          return (
            recipient,
            transport == null ? target : target.withTransport(transport),
          );
        }(),
    ]);
    setState(() {
      _transportChange = operation;
    });
    try {
      await update(
        preference,
        operation.then(
          (resolved) => {
            if (mounted)
              for (final (recipient, target) in resolved)
                if (widget.recipients.any(
                  (current) => identical(current, recipient),
                ))
                  recipient: target,
          },
        ),
      );
    } finally {
      if (mounted) setState(() => _transportChange = null);
    }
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
        (widget.transportPreference != null &&
            widget.recipients.includedTransports.length > 1) ||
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

  void _toggleBarCollapsed() {
    final next = !_barCollapsed;
    setState(() {
      _barCollapsed = next;
    });
    if (next) {
      _focusNode.unfocus();
    }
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

    for (var i = 0; i < desired.length; i++) {
      final recipient = desired[i];
      final index = current.indexWhere((item) => item.key == recipient.key);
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

    final desiredKeys = desired.map((recipient) => recipient.key).toSet();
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

  bool _isRoomNick(String? raw) {
    final value = raw?.trim();
    if (value == null || value.isEmpty) return false;
    return value.contains('/') && validatedEmailAddress(value) == null;
  }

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
    Set<String> knownAddresses, {
    required String primaryDomain,
    required Set<String> excludedKeys,
  }) {
    const maxSuggestions = 8;
    final targets = candidates.recipientSuggestionContacts();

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
          isAxiImServerAnnouncementRecipientTarget(target)) {
        return false;
      }
      results.add(target);
      seen.add(normalizedKey);
      return results.length >= maxSuggestions;
    }

    bool addAddressTarget(String address) {
      if (!address.isValidEmailAddress) {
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
        if (addTarget(target)) {
          return results;
        }
      }
      for (final address in addressAutocompleteSuggestions(
        input: trimmed,
        knownDomains: knownDomains,
        knownAddresses: knownAddresses,
        excludedAddresses: excludedKeys,
        primaryDomain: primaryDomain,
        limit: maxSuggestions - results.length,
      )) {
        if (addAddressTarget(address)) {
          return results;
        }
      }
      return results;
    }

    final matchingKeys = <String>{
      for (final chat in candidates)
        if (_chatMatchesQuery(chat, query)) ?_chatSuggestionKey(chat),
    };
    for (final target in targets) {
      if (!matchingKeys.contains(_suggestionKey(target))) continue;
      if (addTarget(target)) return results;
    }

    for (final address in addressAutocompleteSuggestions(
      input: trimmed,
      knownDomains: knownDomains,
      knownAddresses: knownAddresses,
      excludedAddresses: excludedKeys,
      primaryDomain: primaryDomain,
      limit: maxSuggestions - results.length,
    )) {
      if (addAddressTarget(address)) {
        if (results.length >= maxSuggestions) {
          return results;
        }
      }
    }

    return results;
  }

  Set<String> _excludedSuggestionKeys() {
    final keys = <String>{
      if (widget.suggestionScope == RecipientSuggestionScope.messaging)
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
    required this.showAddress,
    required this.showTransport,
    required this.onToggle,
    required this.onRemove,
    this.pendingRemoval = false,
    this.status,
  });

  final ComposerRecipient recipient;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final bool showAddress;
  final bool showTransport;
  final VoidCallback? onToggle;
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
      onPressed: onToggle,
      disabledReason: !recipient.available
          ? context.l10n.chatComposerDraftRecipientsUnavailable
          : null,
      selected: false,
      semanticLabel: {
        _label(context),
        ?recipient.target.composeAddress,
        if (recipient.target.configuredTransport case final method?)
          method.protocolLabel(context.l10n),
      }.join(', '),
      padding: EdgeInsets.symmetric(horizontal: spacing.s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: _RecipientChipAvatar(
              target: recipient.target,
              avatarPathsByJid: avatarPathsByJid,
              selfIdentity: selfIdentity,
            ),
          ),
          SizedBox(width: spacing.xxs),
          if (recipient.target.configuredTransport case final method?
              when showTransport) ...[
            Icon(
              method.isEmail ? LucideIcons.mail : LucideIcons.messageCircle,
              size: context.sizing.menuItemIconSize,
              color: effectiveForeground,
            ),
            SizedBox(width: spacing.xxs),
          ],
          Flexible(
            child: ExcludeSemantics(
              child: Text(
                _label(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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
              recipientLabel: _label(context),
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

  String _label(BuildContext context) {
    final label = showAddress
        ? recipient.target.composeAddress
        : recipient.target.localizedDisplayName(context.l10n).trim();
    final name = label == null || label.isEmpty
        ? context.l10n.recipientsFallbackLabel
        : label;
    return name;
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
    if (brightness == Brightness.light) return scheme.foreground;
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
      final storedAvatar = Avatar.tryParse(
        path: avatarPathsByJid[address],
        hash: null,
      );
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
      padding: EdgeInsets.symmetric(horizontal: spacing.s),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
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
      cornerRadius: context.radii.squircleSm,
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
    final bool enabled = widget.onPressed != null;
    final VoidCallback? onTap = enabled
        ? withSelectionHaptic(widget.onPressed)
        : null;
    final bool emphasized = _hovered || _focused;
    final Color hoverBackground = Color.alphaBlend(
      context.colorScheme.primary.withValues(
        alpha: context.motion.tapHoverAlpha,
      ),
      widget.backgroundColor,
    );
    final Color pressedBackground = Color.alphaBlend(
      context.colorScheme.primary.withValues(
        alpha: context.motion.tapSplashAlpha,
      ),
      hoverBackground,
    );
    final Color resolvedBackground = _pressed
        ? pressedBackground
        : (emphasized ? hoverBackground : widget.backgroundColor);
    final RoundedSuperellipseBorder shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(context.radii.squircle),
      side: _focused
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
        excludeFromSemantics: true,
        cursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        behavior: HitTestBehavior.opaque,
        hoverStrategies: ShadTheme.of(context).hoverStrategies,
        onHoverChange: enabled ? _setHovered : null,
        onTap: enabled
            ? onTap
            : () => context.showDisabledActionFeedback(
                reason: widget.disabledReason,
              ),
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
        onLongPressStart: enabled
            ? (_) {
                _setPressed(true);
                _bounceController.setPressed(true);
              }
            : null,
        onLongPressEnd: enabled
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

    if (enabled) {
      child = AxiTapBounce(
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
    }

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

class _RecipientAutocompleteField extends StatelessWidget {
  const _RecipientAutocompleteField({
    this.inputHint,
    this.transportChoice,
    required this.autofocus,
    required this.editingEnabled,
    required this.controller,
    required this.focusNode,
    required this.tapRegionGroup,
    required this.fieldOuterPadding,
    required this.fieldInnerPadding,
    required this.backgroundColor,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.showSuggestionsWhenEmpty,
    required this.optionsBuilder,
    required this.highlightedIndexListenable,
    required this.onOptionsChanged,
    required this.onSubmitted,
    required this.onRecipientAdded,
  });

  final String? inputHint;
  final Widget? transportChoice;
  final bool autofocus;
  final bool editingEnabled;
  final TextEditingController controller;
  final FocusNode focusNode;
  final Object tapRegionGroup;
  final double fieldOuterPadding;
  final double fieldInnerPadding;
  final Color backgroundColor;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final bool showSuggestionsWhenEmpty;
  final Iterable<Contact> Function(String raw) optionsBuilder;
  final ValueListenable<int?> highlightedIndexListenable;
  final ValueChanged<List<Contact>> onOptionsChanged;
  final Future<bool> Function() onSubmitted;
  final Future<bool> Function(Contact) onRecipientAdded;

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: _RecipientAutocompleteOverlay(
        inputHint: inputHint,
        transportChoice: transportChoice,
        autofocus: autofocus,
        editingEnabled: editingEnabled,
        controller: controller,
        focusNode: focusNode,
        tapRegionGroup: tapRegionGroup,
        fieldOuterPadding: fieldOuterPadding,
        fieldInnerPadding: fieldInnerPadding,
        backgroundColor: backgroundColor,
        avatarPathsByJid: avatarPathsByJid,
        selfIdentity: selfIdentity,
        showSuggestionsWhenEmpty: showSuggestionsWhenEmpty,
        optionsBuilder: optionsBuilder,
        highlightedIndexListenable: highlightedIndexListenable,
        onOptionsChanged: onOptionsChanged,
        onSubmitted: onSubmitted,
        onRecipientAdded: onRecipientAdded,
      ),
    );
  }
}

class _RecipientAutocompleteOverlay extends StatefulWidget {
  const _RecipientAutocompleteOverlay({
    this.inputHint,
    this.transportChoice,
    required this.autofocus,
    required this.editingEnabled,
    required this.controller,
    required this.focusNode,
    required this.tapRegionGroup,
    required this.fieldOuterPadding,
    required this.fieldInnerPadding,
    required this.backgroundColor,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.showSuggestionsWhenEmpty,
    required this.optionsBuilder,
    required this.highlightedIndexListenable,
    required this.onOptionsChanged,
    required this.onSubmitted,
    required this.onRecipientAdded,
  });

  final String? inputHint;
  final Widget? transportChoice;
  final bool autofocus;
  final bool editingEnabled;
  final TextEditingController controller;
  final FocusNode focusNode;
  final Object tapRegionGroup;
  final double fieldOuterPadding;
  final double fieldInnerPadding;
  final Color backgroundColor;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final bool showSuggestionsWhenEmpty;
  final Iterable<Contact> Function(String raw) optionsBuilder;
  final ValueListenable<int?> highlightedIndexListenable;
  final ValueChanged<List<Contact>> onOptionsChanged;
  final Future<bool> Function() onSubmitted;
  final Future<bool> Function(Contact) onRecipientAdded;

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
    _recomputeOptions();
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
    final clearButtonWidth =
        context.designMode.isRefined && inputText.isNotEmpty
        ? context.sizing.iconButtonSize
        : 0.0;
    final horizontalPadding =
        (widget.fieldOuterPadding + widget.fieldInnerPadding) * 2 +
        clearButtonWidth +
        (widget.transportChoice != null ? context.sizing.iconButtonSize : 0);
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
    final textStyle = context.textTheme.p;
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
                    titleStyle: overlayContext.designMode.isRefined
                        ? overlayContext.textTheme.body
                        : overlayContext.textTheme.small,
                    subtitleStyle: overlayContext.designMode.isRefined
                        ? overlayContext.textTheme.metadata
                        : overlayContext.textTheme.muted,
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
                padding: EdgeInsets.symmetric(
                  horizontal: widget.fieldOuterPadding,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: widget.backgroundColor,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(
                          context.radii.squircle,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.fieldInnerPadding,
                      ),
                      child: AxiTextField(
                        autofocus: widget.autofocus,
                        readOnly: !widget.editingEnabled,
                        groupId: widget.tapRegionGroup,
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        maxLines: 1,
                        keyboardType: TextInputType.emailAddress,
                        textCapitalization: TextCapitalization.none,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(
                          suffixIcon:
                              widget.transportChoice != null ||
                                  context.designMode.isRefined &&
                                      value.text.isNotEmpty
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ?widget.transportChoice,
                                    if (context.designMode.isRefined &&
                                        value.text.isNotEmpty)
                                      AxiIconButton.ghost(
                                        iconData: LucideIcons.x,
                                        semanticLabel: context.l10n.commonClear,
                                        tooltip: context.l10n.commonClear,
                                        buttonSize: context
                                            .sizing
                                            .inputSuffixButtonSize,
                                        tapTargetSize:
                                            context.sizing.iconButtonSize,
                                        iconSize:
                                            context.sizing.inputSuffixIconSize,
                                        onPressed: widget.editingEnabled
                                            ? () {
                                                widget.controller.clear();
                                                widget.focusNode.requestFocus();
                                              }
                                            : null,
                                      ),
                                  ],
                                )
                              : null,
                          suffixIconConstraints: BoxConstraints(
                            minWidth: context.sizing.iconButtonSize,
                            minHeight: context.sizing.iconButtonSize,
                          ),
                          hintText: hintText,
                          hintStyle: textStyle.copyWith(color: hintColor),
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        style: textStyle,
                        cursorHeight: textStyle.fontSize,
                        textInputAction: TextInputAction.go,
                        onEditingComplete: () =>
                            widget.focusNode.requestFocus(),
                        onTapOutside: _handleOutsideTap,
                        textAlignVertical: TextAlignVertical.center,
                        onSubmitted: (_) async {
                          await widget.onSubmitted();
                        },
                      ),
                    ),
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
      child: Scrollbar(
        controller: _scrollController,
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
    required this.backgroundColor,
  });

  final List<ComposerRecipient> recipients;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    if (recipients.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = context.spacing;
        final recipientAvatarSize = context.sizing.recipientSummaryAvatarSize;
        final recipientAvatarOverlap = spacing.xs;
        final recipientOverflowGap = spacing.xs;
        final maxWidth =
            constraints.hasBoundedWidth &&
                constraints.maxWidth.isFinite &&
                constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;
        final layout = _layoutRecipientStrip(
          context: context,
          participants: recipients,
          maxContentWidth: maxWidth,
        );
        final visible = layout.items;
        final overflowed = layout.overflowed;
        final children = <Widget>[];
        for (var i = 0; i < visible.length; i++) {
          final offset = i * (recipientAvatarSize - recipientAvatarOverlap);
          children.add(
            Positioned(
              left: offset,
              child: _RecipientHeaderAvatar(
                target: visible[i].target,
                avatarPathsByJid: avatarPathsByJid,
                selfIdentity: selfIdentity,
                backgroundColor: backgroundColor,
              ),
            ),
          );
        }
        if (overflowed) {
          final offset = visible.isEmpty
              ? 0.0
              : visible.length *
                        (recipientAvatarSize - recipientAvatarOverlap) +
                    recipientOverflowGap;
          children.add(
            Positioned(left: offset, child: const _RecipientOverflowAvatar()),
          );
        }
        final baseWidth = layout.totalWidth;
        final totalWidth = overflowed
            ? baseWidth + recipientOverflowGap + recipientAvatarSize
            : math.max(baseWidth, recipientAvatarSize);
        return SizedBox(
          width: totalWidth,
          height: recipientAvatarSize,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }
}

_CutoutLayoutResult<ComposerRecipient> _layoutRecipientStrip({
  required BuildContext context,
  required List<ComposerRecipient> participants,
  required double maxContentWidth,
}) {
  if (participants.isEmpty || maxContentWidth <= 0) {
    return const _CutoutLayoutResult(
      items: <ComposerRecipient>[],
      overflowed: false,
      totalWidth: 0,
    );
  }
  final spacing = context.spacing;
  final recipientAvatarSize = context.sizing.recipientSummaryAvatarSize;
  final recipientAvatarOverlap = spacing.xs;
  final visible = <ComposerRecipient>[];
  final additions = <double>[];
  double used = 0;

  for (final participant in participants) {
    final addition = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    if (used + addition > maxContentWidth) {
      break;
    }
    visible.add(participant);
    additions.add(addition);
    used += addition;
  }

  final truncated = visible.length < participants.length;
  double totalWidth = used;

  if (truncated) {
    var ellipsisWidth = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    while (visible.isNotEmpty && totalWidth + ellipsisWidth > maxContentWidth) {
      totalWidth -= additions.removeLast();
      visible.removeLast();
      ellipsisWidth = visible.isEmpty
          ? recipientAvatarSize
          : recipientAvatarSize - recipientAvatarOverlap;
    }
    if (visible.isEmpty) {
      totalWidth = math.min(ellipsisWidth, maxContentWidth);
    } else {
      totalWidth = math.min(maxContentWidth, totalWidth + ellipsisWidth);
    }
  }

  return _CutoutLayoutResult(
    items: visible,
    overflowed: truncated,
    totalWidth: totalWidth,
  );
}

class _CutoutLayoutResult<T> {
  const _CutoutLayoutResult({
    required this.items,
    required this.overflowed,
    required this.totalWidth,
  });

  final List<T> items;
  final bool overflowed;
  final double totalWidth;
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

class _RecipientHeaderAvatar extends StatelessWidget {
  const _RecipientHeaderAvatar({
    required this.target,
    required this.avatarPathsByJid,
    required this.selfIdentity,
    required this.backgroundColor,
  });

  final Contact target;
  final Map<String, String> avatarPathsByJid;
  final SelfAvatar selfIdentity;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final borderWidth = context.borderSide.width;
    final recipientAvatarSize = context.sizing.recipientSummaryAvatarSize;
    final shape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, recipientAvatarSize),
    );
    return Container(
      width: recipientAvatarSize,
      height: recipientAvatarSize,
      padding: EdgeInsets.all(borderWidth),
      decoration: ShapeDecoration(color: backgroundColor, shape: shape),
      child: _RecipientChipAvatar(
        target: target,
        avatarPathsByJid: avatarPathsByJid,
        selfIdentity: selfIdentity,
        size: recipientAvatarSize - (borderWidth * 2),
      ),
    );
  }
}
