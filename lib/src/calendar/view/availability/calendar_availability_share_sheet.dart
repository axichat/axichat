// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:animations/animations.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_preset_store.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_coordinator.dart';
import 'package:axichat/src/calendar/models/calendar_availability_share_state.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/availability/calendar_free_busy_editor.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

const int _availabilityDefaultRangeDays = 7;
const int _availabilityPresetMaxCount = 5;
const double _availabilitySheetSectionSpacing = 16.0;
const double _availabilitySheetSectionGap = 8.0;
EdgeInsets _availabilityRecipientsContentPadding(BuildContext context) =>
    EdgeInsets.symmetric(horizontal: context.spacing.m);
const double _availabilityEditorPanelGap = 16.0;
const double _availabilityEditorPanelMaxWidth = 420.0;
const bool _calendarUseRootNavigator = false;
const double _availabilityPresetChipSpacing = 8.0;
const double _availabilityShareEditorFallbackHeight = 360.0;
const double _availabilityShareHeaderSpacing = 12.0;
const double _availabilityShareHeaderGap = 4.0;

const Uuid _availabilityPresetIdGenerator = Uuid();

Future<void> showCalendarAvailabilityShareSheet({
  required BuildContext context,
  required CalendarModel model,
  required String ownerJid,
  Chat? initialChat,
  bool lockToChat = false,
}) async {
  final BuildContext modalContext = context.calendarModalContext;
  final locate = context.read;
  final l10n = context.l10n;
  final List<Chat> chats = await locate<ChatsCubit>().allChats();
  if (!context.mounted || !modalContext.mounted) {
    return;
  }
  final Chat? lockedChat = lockToChat ? initialChat : null;
  final bool canLockToChat =
      lockedChat != null &&
      lockedChat.type != ChatType.note &&
      !lockedChat.isXmppRoom;
  final List<Chat> available = lockToChat
      ? (canLockToChat ? <Chat>[lockedChat] : const <Chat>[])
      : chats
            .where((chat) => chat.type != ChatType.note)
            .toList(growable: false);
  if (lockToChat && available.isEmpty) {
    FeedbackSystem.showInfo(
      context,
      lockToChat
          ? l10n.calendarAvailabilityShareLockedChatUnavailable
          : l10n.calendarAvailabilityShareMissingChats,
    );
    return;
  }
  final screen = MultiBlocProvider(
    providers: [
      BlocProvider<CalendarBloc>.value(value: locate<CalendarBloc>()),
      BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
      BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
      BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
      BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
      BlocProvider<DraftCubit>.value(value: locate<DraftCubit>()),
    ],
    child: CalendarAvailabilityShareScreen(
      model: model,
      ownerJid: ownerJid,
      availableChats: available,
      initialChat: initialChat,
      lockToChat: lockToChat,
    ),
  );
  final shared = await Navigator.of(modalContext).push<bool>(
    axiVerticalPageRoute<bool>(
      platform: defaultTargetPlatform,
      duration: baseAnimationDuration,
      opaque: !axiShouldEnableIosEdgeSwipe(defaultTargetPlatform),
      builder: (_) => screen,
    ),
  );
  if (shared != true || !context.mounted) {
    return;
  }
  FeedbackSystem.showSuccess(context, l10n.calendarAvailabilityShareSuccess);
}

enum _AvailabilityShareStep {
  editor,
  recipients;

  bool get isEditor => this == _AvailabilityShareStep.editor;
  bool get isRecipients => this == _AvailabilityShareStep.recipients;
}

class CalendarAvailabilityShareScreen extends StatefulWidget {
  const CalendarAvailabilityShareScreen({
    super.key,
    required this.model,
    required this.ownerJid,
    required this.availableChats,
    required this.lockToChat,
    this.initialChat,
  });

  final CalendarModel model;
  final String ownerJid;
  final List<Chat> availableChats;
  final bool lockToChat;
  final Chat? initialChat;

  @override
  State<CalendarAvailabilityShareScreen> createState() =>
      _CalendarAvailabilityShareScreenState();
}

class _CalendarAvailabilityShareScreenState
    extends State<CalendarAvailabilityShareScreen> {
  late DateTime? _rangeStart;
  late DateTime? _rangeEnd;
  late CalendarModel _localModel;
  late CalendarAvailabilityPresetStore _presetStore;
  List<CalendarFreeBusyInterval> _draftIntervals =
      const <CalendarFreeBusyInterval>[];
  List<CalendarAvailabilityPreset> _presets = <CalendarAvailabilityPreset>[];
  final Object _recipientTextInputTapRegionGroup = Object();
  Chat? _lockedChat;
  final String _sendOwnerId = const Uuid().v4();
  final TextEditingController _recipientInput = TextEditingController();
  final FocusNode _recipientFocus = FocusNode();
  final TextEditingController _xmppRecipientInput = TextEditingController();
  final FocusNode _xmppRecipientFocus = FocusNode();
  RecipientDeliveryMode _deliveryMode = RecipientDeliveryMode.xmpp;
  Future<void>? _sendRequest;
  Future<Contact?>? _recipientMove;
  String? _errorMessage;
  bool _showPendingInputError = false;
  bool _hasCustomDraft = false;
  _AvailabilityShareStep _step = _AvailabilityShareStep.editor;
  bool _stepReversing = false;
  List<ComposerRecipient> _recipients = <ComposerRecipient>[];
  bool _didInitDraftIntervals = false;
  bool _didInitRecipients = false;

  @override
  void initState() {
    super.initState();
    _recipientInput.addListener(_recipientInputChanged);
    _xmppRecipientInput.addListener(_recipientInputChanged);
    final now = DateTime.now();
    final start = _normalizeRangeStart(now);
    _rangeStart = start;
    _rangeEnd = start.add(const Duration(days: _availabilityDefaultRangeDays));
    _localModel = widget.model;
    _presetStore = CalendarAvailabilityPresetStore();
    _presets = _loadPresets();
    _lockedChat = widget.lockToChat ? widget.initialChat : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitDraftIntervals) {
      _didInitDraftIntervals = true;
      _resetDraftIntervals();
    }
    if (_didInitRecipients) {
      return;
    }
    _didInitRecipients = true;
    final Chat? lockedChat = _lockedChat;
    if (lockedChat == null) {
      return;
    }
    _recipients = <ComposerRecipient>[
      ComposerRecipient(target: Contact.chat(chat: lockedChat), pinned: true),
    ];
  }

  @override
  void didUpdateWidget(covariant CalendarAvailabilityShareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model) {
      _localModel = widget.model;
      _resetDraftIntervals();
    }
  }

  @override
  void dispose() {
    _recipientInput.dispose();
    _recipientFocus.dispose();
    _xmppRecipientInput.dispose();
    _xmppRecipientFocus.dispose();
    super.dispose();
  }

  void _recipientInputChanged() {
    if (_showPendingInputError &&
        _recipientInput.text.trim().isEmpty &&
        _xmppRecipientInput.text.trim().isEmpty) {
      setState(() => _showPendingInputError = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final modes = RecipientDeliveryMode.availableFor(
      context.watch<SettingsCubit>().state.endpointConfig,
    );
    final mode = modes.contains(_deliveryMode)
        ? _deliveryMode
        : modes.firstOrNull;
    final isSending =
        _sendRequest != null ||
        context.watch<DraftCubit>().state.isSendingOwner(_sendOwnerId);
    final String subtitleText = widget.lockToChat
        ? l10n.calendarAvailabilityShareChatSubtitle
        : l10n.calendarAvailabilityShareSubtitle;
    final Widget stepChild = _step.isEditor
        ? _AvailabilityEditorStep(
            rangeStart: _rangeStart,
            rangeEnd: _rangeEnd,
            presets: _presets,
            editor: _AvailabilityEditorContent(
              rangeStart: _rangeStart,
              rangeEnd: _rangeEnd,
              intervals: _draftIntervals,
              tzid: _resolveTimeZone(_localModel),
              invalidMessage:
                  context.l10n.calendarAvailabilityShareInvalidRange,
              onIntervalsChanged: _handleDraftIntervalsChanged,
            ),
            onStartChanged: _handleRangeStartChanged,
            onEndChanged: _handleRangeEndChanged,
            onPresetSelected: _handlePresetSelected,
            onSavePreset: _handleSavePresetPressed,
            onSharePressed: _handleSharePressed,
          )
        : _AvailabilityRecipientsStep(
            rangeLabel: _rangeSummaryLabel(),
            recipients: _recipients,
            availableChats: widget.availableChats,
            allowAddressTargets: !widget.lockToChat,
            isBusy: isSending,
            onRecipientAdded: _handleRecipientAdded,
            onRecipientRemoved: _handleRecipientRemoved,
            onRecipientMoved: _handleRecipientMoved,
            onBack: _handleBackToEditor,
            onSend: _recipientMove == null ? _handleSendPressed : null,
            tapRegionGroup: _recipientTextInputTapRegionGroup,
            inputController: _recipientInput,
            inputFocusNode: _recipientFocus,
            xmppInputController: _xmppRecipientInput,
            xmppInputFocusNode: _xmppRecipientFocus,
            deliveryModes: widget.lockToChat ? const {} : modes,
            deliveryMode: widget.lockToChat
                ? RecipientDeliveryMode.forTransports(
                    _recipients.includedTransports,
                  )
                : mode,
            onDeliveryModeChanged: (mode) =>
                setState(() => _deliveryMode = mode),
            inputError: _showPendingInputError
                ? l10n.composerPendingRecipientRequired
                : null,
            errorMessage: _errorMessage,
          );
    final Widget paddedStepChild = _step.isEditor
        ? Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
            child: stepChild,
          )
        : stepChild;
    return PopScope(
      canPop: !isSending,
      child: AxiIosEdgeSwipeDismiss(
        enabled: !isSending && Navigator.canPop(context),
        onDismissRequested: () => Navigator.of(context).maybePop(),
        child: Scaffold(
          backgroundColor: _availabilityShareBackgroundColor(context),
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _AvailabilityShareHeader(
                    title: l10n.calendarAvailabilityShareTitle,
                    subtitle: subtitleText,
                    onClose: isSending
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  ),
                ),
                SliverFillRemaining(
                  child: PageTransitionSwitcher(
                    duration: baseAnimationDuration,
                    reverse: _stepReversing,
                    transitionBuilder:
                        (child, primaryAnimation, secondaryAnimation) {
                          return SharedAxisTransition(
                            animation: primaryAnimation,
                            secondaryAnimation: secondaryAnimation,
                            transitionType: SharedAxisTransitionType.horizontal,
                            child: child,
                          );
                        },
                    child: KeyedSubtree(
                      key: ValueKey<_AvailabilityShareStep>(_step),
                      child: paddedStepChild,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _stepIndex(_AvailabilityShareStep step) {
    return switch (step) {
      _AvailabilityShareStep.editor => 0,
      _AvailabilityShareStep.recipients => 1,
    };
  }

  void _updateStep(_AvailabilityShareStep next) {
    if (_step == next) {
      return;
    }
    final int currentIndex = _stepIndex(_step);
    final int nextIndex = _stepIndex(next);
    setState(() {
      _stepReversing = nextIndex < currentIndex;
      _step = next;
    });
  }

  String _rangeSummaryLabel() {
    final DateTime? start = _rangeStart;
    final DateTime? end = _rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      return context.l10n.calendarAvailabilityShareInvalidRange;
    }
    final String startLabel = TimeFormatter.formatFriendlyDateTime(
      context.l10n,
      start,
    );
    final String endLabel = TimeFormatter.formatFriendlyDateTime(
      context.l10n,
      end,
    );
    if (startLabel == endLabel) {
      return startLabel;
    }
    return context.l10n.commonRangeLabel(startLabel, endLabel);
  }

  void _handleRangeStartChanged(DateTime? value) {
    setState(() {
      _rangeStart = value;
      final end = _rangeEnd;
      if (value != null && end != null && !end.isAfter(value)) {
        _rangeEnd = value.add(
          const Duration(days: _availabilityDefaultRangeDays),
        );
      }
      _hasCustomDraft = false;
      _resetDraftIntervals();
    });
  }

  void _handleRangeEndChanged(DateTime? value) {
    setState(() {
      _rangeEnd = value;
      _hasCustomDraft = false;
      _resetDraftIntervals();
    });
  }

  void _handleSharePressed() {
    _updateStep(_AvailabilityShareStep.recipients);
  }

  void _handleBackToEditor() {
    _updateStep(_AvailabilityShareStep.editor);
  }

  void _handleDraftIntervalsChanged(List<CalendarFreeBusyInterval> intervals) {
    setState(() {
      _draftIntervals = intervals;
      _hasCustomDraft = true;
    });
  }

  void _handlePresetSelected(CalendarAvailabilityPreset preset) {
    setState(() {
      _rangeStart = preset.overlay.rangeStart.value;
      _rangeEnd = preset.overlay.rangeEnd.value;
      _draftIntervals = preset.overlay.intervals;
      _hasCustomDraft = true;
    });
    _updateStep(_AvailabilityShareStep.editor);
  }

  Future<void> _handleSavePresetPressed() async {
    final DateTime? start = _rangeStart;
    final DateTime? end = _rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarAvailabilityShareInvalidRange,
      );
      return;
    }
    final String? name = await _promptPresetName();
    if (!mounted) {
      return;
    }
    final String trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (name != null) {
        FeedbackSystem.showError(
          context,
          context.l10n.calendarAvailabilitySharePresetNameMissing,
        );
      }
      return;
    }
    final String ownerJid = widget.ownerJid.trim().isNotEmpty
        ? widget.ownerJid.trim()
        : context.l10n.commonOwnerFallback;
    final String? tzid = _resolveTimeZone(_localModel);
    final CalendarAvailabilityOverlay overlay = CalendarAvailabilityOverlay(
      owner: ownerJid,
      rangeStart: CalendarDateTime(value: start, tzid: tzid),
      rangeEnd: CalendarDateTime(value: end, tzid: tzid),
      intervals: _draftIntervals,
      isRedacted: false,
    );
    await _savePreset(overlay, name: trimmed);
  }

  Future<String?> _promptPresetName() async {
    final TextEditingController controller = TextEditingController();
    try {
      return await showFadeScaleDialog<String>(
        context: context,
        useRootNavigator: _calendarUseRootNavigator,
        builder: (dialogContext) => AxiInputDialog(
          primaryButtonWidth: AxiButtonWidth.expand,
          title: Text(context.l10n.calendarAvailabilitySharePresetNameTitle),
          callbackText: context.l10n.commonSave,
          callback: () => Navigator.of(dialogContext).pop(controller.text),
          content: _AvailabilityPresetNameField(controller: controller),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  bool _handleRecipientAdded(String address, MessageTransport transport) {
    if (_sendRequest != null || _lockedChat != null) return false;
    final target = Contact.address(address: address, transport: transport);
    setState(() {
      final existingIndex = _recipients.indexWhere(
        (recipient) => recipient.key == target.key,
      );
      if (existingIndex >= 0) {
        _recipients[existingIndex] = _recipients[existingIndex].withIncluded(
          true,
        );
      } else {
        _recipients = <ComposerRecipient>[
          ..._recipients,
          ComposerRecipient(target: target, pinned: _lockedChat != null),
        ];
      }
    });
    return true;
  }

  Future<bool> _handleRecipientMoved(
    ComposerRecipient recipient,
    MessageTransport transport,
  ) async {
    if (_sendRequest != null || _recipientMove != null) return false;
    final move = resolveRecipientMove(context, recipient, transport);
    setState(() {
      _recipientMove = move;
    });
    try {
      final target = await move;
      if (target == null || !mounted) return false;
      final index = _recipients.indexWhere(
        (item) => identical(item, recipient),
      );
      if (index < 0) return false;
      setState(() => _recipients[index] = recipient.withTarget(target));
      return true;
    } finally {
      if (mounted) setState(() => _recipientMove = null);
    }
  }

  void _handleRecipientRemoved(String key) {
    if (_sendRequest != null) return;
    setState(() {
      _recipients = _recipients
          .where((recipient) => recipient.key != key)
          .toList();
    });
  }

  Future<void> _handleSendPressed() async {
    if (_recipientMove != null ||
        _sendRequest != null ||
        context.read<DraftCubit>().state.isSendingOwner(_sendOwnerId)) {
      return;
    }
    final pendingFocus = _recipientInput.text.trim().isNotEmpty
        ? _recipientFocus
        : _xmppRecipientInput.text.trim().isNotEmpty
        ? _xmppRecipientFocus
        : null;
    if (pendingFocus != null) {
      setState(() => _showPendingInputError = true);
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(pendingFocus);
      return;
    }
    setState(() => _errorMessage = null);
    final request = _prepareAndSend();
    setState(() {
      _sendRequest = request;
    });
    try {
      await request;
    } finally {
      if (mounted && identical(_sendRequest, request)) {
        setState(() => _sendRequest = null);
      }
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _errorMessage = message);
  }

  Future<void> _prepareAndSend() async {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    final DateTime? start = _rangeStart;
    final DateTime? end = _rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      _showError(context.l10n.calendarAvailabilityShareInvalidRange);
      return;
    }
    final recipients = _recipients.includedRecipients;
    if (recipients.isEmpty) {
      _showError(context.l10n.calendarAvailabilityShareRecipientsRequired);
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _xmppRecipientFocus.context != null
            ? _xmppRecipientFocus
            : _recipientFocus,
      );
      return;
    }
    final lockedChat = _lockedChat;
    final ComposerSendSource source;
    try {
      final prepared = await prepareMessageSend(
        context,
        recipients: _recipients,
        conversation: lockedChat == null
            ? null
            : ExistingSendConversation(lockedChat.chatId),
      );
      if (!mounted || prepared == null) return;
      setState(() => _recipients = List.of(prepared.recipients));
      source = prepared.source;
    } on XmppException {
      if (mounted) _showError(context.l10n.conversationAccountUnavailable);
      return;
    } on EmailProvisioningException {
      if (mounted) _showError(context.l10n.conversationAccountUnavailable);
      return;
    } on EmailServiceException {
      if (mounted) _showError(context.l10n.conversationAccountUnavailable);
      return;
    }
    final sendRecipients = _recipients.includedRecipients;
    final partition = sendRecipients.sendPartition;
    if (!sendRecipients.canSend) {
      _showError(context.l10n.calendarAvailabilityShareFailed);
      return;
    }
    if (partition.email.length > composeRecipientLimit) {
      _showError(
        context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
      );
      return;
    }
    if (partition.email.isNotEmpty &&
        !context.read<SettingsCubit>().state.endpointConfig.smtpEnabled) {
      _showError(context.l10n.calendarAvailabilityShareFailed);
      return;
    }
    final ownerJid = switch (source) {
      ChosenSendAccount(:final accountJid) => accountJid,
      ExistingSendConversation() => normalizedBareAddressValue(
        lockedChat?.accountJid,
      ),
    };
    if (ownerJid == null) {
      _showError(context.l10n.conversationAccountUnavailable);
      return;
    }
    final String? tzid = _resolveTimeZone(_localModel);
    final CalendarAvailabilityOverlay? customOverlay = _hasCustomDraft
        ? _buildCustomOverlay(ownerJid, tzid)
        : null;
    final CalendarAvailabilityOverlay recentOverlay = _buildRecentOverlay(
      ownerJid,
      tzid,
    );
    final sendDraft = context.read<DraftCubit>().sendDraft;
    final releaseIcsAttachment = context
        .read<CalendarBloc>()
        .releaseIcsAttachment;
    final Attachment? attachment;
    try {
      attachment = await context
          .read<CalendarBloc>()
          .exportAvailabilityIcsAttachment(
            model: _localModel,
            ownerJid: ownerJid,
            rangeStart: CalendarDateTime(value: start, tzid: tzid),
            rangeEnd: CalendarDateTime(value: end, tzid: tzid),
            overrideOverlay: customOverlay,
          );
    } on CalendarIcsExportFailure catch (failure) {
      if (mounted) {
        _showError(failure.message(context.l10n));
      }
      return;
    }
    if (attachment == null) {
      if (mounted) {
        _showError(context.l10n.calendarAvailabilityShareFailed);
      }
      return;
    }
    try {
      if (!mounted) {
        return;
      }
      if (partition.email.isNotEmpty &&
          context.read<SettingsCubit>().state.emailSendConfirmationEnabled) {
        final decision = await confirmEmailSend(
          context,
          recipients: partition.email
              .map((recipient) => recipient.address)
              .toList(growable: false),
          body: '',
          attachmentNames: <String>[attachment.fileName],
        );
        if (!mounted || decision == null || !decision.confirmed) {
          return;
        }
        if (decision.dontShowAgain) {
          unawaited(
            fireAndForget(
              () =>
                  context.read<SettingsCubit>().setEmailSendConfirmation(false),
              operationName:
                  'CalendarAvailabilityShareSheet.'
                  'disableEmailSendConfirmation',
            ),
          );
        }
      }
      await _saveRecentPreset(recentOverlay);
      if (!mounted) {
        return;
      }
      final DraftSendOutcome outcome = await sendDraft(
        recipients: sendRecipients,
        source: source,
        body: '',
        ownerId: _sendOwnerId,
        attachments: <Attachment>[attachment],
      );
      if (!mounted) return;
      if (outcome.succeeded) {
        if (route?.isActive == true) {
          if (route!.isCurrent) {
            navigator.pop(true);
          } else {
            navigator.removeRoute(route, true);
          }
        }
        return;
      }
      _showError(context.l10n.calendarAvailabilityShareFailed);
      if (!outcome.incomplete) return;
      setState(() {
        _recipients = _recipients
            .where(
              (recipient) =>
                  !recipient.included ||
                  outcome.incompleteRecipients.contains(recipient.recipientKey),
            )
            .toList(growable: false);
      });
    } finally {
      await releaseIcsAttachment(attachment);
    }
  }

  CalendarAvailabilityOverlay? _buildCustomOverlay(
    String ownerJid,
    String? tzid,
  ) {
    final DateTime? start = _rangeStart;
    final DateTime? end = _rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      return null;
    }
    final String resolvedOwner = ownerJid.isEmpty
        ? context.l10n.commonOwnerFallback
        : ownerJid;
    return CalendarAvailabilityOverlay(
      owner: resolvedOwner,
      rangeStart: CalendarDateTime(value: start, tzid: tzid),
      rangeEnd: CalendarDateTime(value: end, tzid: tzid),
      intervals: _draftIntervals,
      isRedacted: false,
    );
  }

  CalendarAvailabilityOverlay _buildRecentOverlay(
    String ownerJid,
    String? tzid,
  ) {
    final DateTime start = _rangeStart ?? DateTime.now();
    final DateTime end = _rangeEnd ?? start;
    final String resolvedOwner = ownerJid.isEmpty
        ? context.l10n.commonOwnerFallback
        : ownerJid;
    return CalendarAvailabilityOverlay(
      owner: resolvedOwner,
      rangeStart: CalendarDateTime(value: start, tzid: tzid),
      rangeEnd: CalendarDateTime(value: end, tzid: tzid),
      intervals: _draftIntervals,
      isRedacted: false,
    );
  }

  void _resetDraftIntervals() {
    final DateTime? start = _rangeStart;
    final DateTime? end = _rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      _draftIntervals = const <CalendarFreeBusyInterval>[];
      return;
    }
    final String? tzid = _resolveTimeZone(_localModel);
    final CalendarAvailabilityOverlay base = CalendarAvailabilityOverlay(
      owner: context.l10n.commonOwnerFallback,
      rangeStart: CalendarDateTime(value: start, tzid: tzid),
      rangeEnd: CalendarDateTime(value: end, tzid: tzid),
      isRedacted: false,
    );
    final CalendarAvailabilityOverlay overlay = deriveAvailabilityOverlay(
      model: _localModel,
      base: base,
    );
    CalendarDateTime inEditorClock(CalendarDateTime date) {
      if (tzid == null) return date.copyWith(value: date.value.toLocal());
      final wall = const CalendarIcsCodec().schedulingWallTimeForSource(
        instant: date.value,
        source: base.rangeStart,
        collection: _localModel.collection,
      );
      return wall == null
          ? date
          : CalendarDateTime(
              value: const CalendarDisplayTimeZone.device().wallTime(
                wall.wallTime,
              ),
              tzid: tzid,
            );
    }

    _draftIntervals = overlay.intervals
        .map(
          (interval) => interval.copyWith(
            start: inEditorClock(interval.start),
            end: inEditorClock(interval.end),
            type: interval.type.isFree
                ? CalendarFreeBusyType.free
                : CalendarFreeBusyType.busy,
          ),
        )
        .toList(growable: false);
  }

  List<CalendarAvailabilityPreset> _loadPresets() {
    final records = _presetStore.readAll();
    final List<CalendarAvailabilityPreset> presets = records.values
        .where((preset) => preset.name?.trim().isNotEmpty == true)
        .toList(growable: false);
    presets.sort(
      (a, b) => (b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0)),
    );
    return presets.take(_availabilityPresetMaxCount).toList(growable: false);
  }

  Future<void> _savePreset(
    CalendarAvailabilityOverlay overlay, {
    required String name,
  }) async {
    final String trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return;
    }
    final CalendarAvailabilityPreset preset = CalendarAvailabilityPreset(
      id: _availabilityPresetIdGenerator.v4(),
      overlay: overlay,
      name: trimmedName,
      updatedAt: DateTime.now(),
    );
    final records = _presetStore.readAll()..[preset.id] = preset;
    final List<CalendarAvailabilityPreset> sorted =
        records.values
            .where((preset) => preset.name?.trim().isNotEmpty == true)
            .toList(growable: false)
          ..sort(
            (a, b) => (b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                ),
          );
    final Map<String, CalendarAvailabilityPreset> trimmed = {
      for (final preset in sorted.take(_availabilityPresetMaxCount))
        preset.id: preset,
    };
    await _presetStore.writeAll(trimmed);
    if (!mounted) return;
    setState(() {
      _presets = sorted
          .take(_availabilityPresetMaxCount)
          .toList(growable: false);
    });
  }

  Future<void> _saveRecentPreset(CalendarAvailabilityOverlay overlay) async {
    final DateTime start = overlay.rangeStart.value;
    final DateTime end = overlay.rangeEnd.value;
    if (!end.isAfter(start)) {
      return;
    }
    final String name = _autoPresetName(start, end);
    await _savePreset(overlay, name: name);
  }

  String _autoPresetName(DateTime start, DateTime end) {
    final String startLabel = TimeFormatter.formatShortDate(start);
    final String endLabel = TimeFormatter.formatShortDate(end);
    final String rangeLabel = startLabel == endLabel
        ? startLabel
        : context.l10n.commonRangeLabel(startLabel, endLabel);
    return context.l10n.calendarAvailabilityShareRecentPreset(rangeLabel);
  }
}

class _AvailabilityEditorStep extends StatelessWidget {
  const _AvailabilityEditorStep({
    required this.rangeStart,
    required this.rangeEnd,
    required this.presets,
    required this.editor,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onPresetSelected,
    required this.onSavePreset,
    required this.onSharePressed,
  });

  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final List<CalendarAvailabilityPreset> presets;
  final Widget editor;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final ValueChanged<CalendarAvailabilityPreset> onPresetSelected;
  final VoidCallback onSavePreset;
  final VoidCallback onSharePressed;

  @override
  Widget build(BuildContext context) {
    final CalendarResponsiveSpec spec = ResponsiveHelper.spec(context);
    final Widget panel = _AvailabilityEditorPanel(
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      presets: presets,
      onStartChanged: onStartChanged,
      onEndChanged: onEndChanged,
      onPresetSelected: onPresetSelected,
      onSavePreset: onSavePreset,
      onSharePressed: onSharePressed,
    );
    return spec.sizeClass == CalendarSizeClass.expanded
        ? _AvailabilityEditorWideLayout(panel: panel, editor: editor)
        : _AvailabilityEditorCompactLayout(panel: panel, editor: editor);
  }
}

class _AvailabilityEditorCompactLayout extends StatelessWidget {
  const _AvailabilityEditorCompactLayout({
    required this.panel,
    required this.editor,
  });

  final Widget panel;
  final Widget editor;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          panel,
          SizedBox(height: context.spacing.m),
          editor,
        ],
      ),
    );
  }
}

class _AvailabilityEditorWideLayout extends StatelessWidget {
  const _AvailabilityEditorWideLayout({
    required this.panel,
    required this.editor,
  });

  final Widget panel;
  final Widget editor;

  @override
  Widget build(BuildContext context) {
    final CalendarSidebarDimensions sidebar =
        ResponsiveHelper.sidebarDimensions(context);
    final double panelWidth = sidebar.defaultWidth
        .clamp(0, _availabilityEditorPanelMaxWidth)
        .toDouble();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: panelWidth,
          child: SingleChildScrollView(child: panel),
        ),
        const SizedBox(width: _availabilityEditorPanelGap),
        Expanded(child: editor),
      ],
    );
  }
}

class _AvailabilityEditorPanel extends StatelessWidget {
  const _AvailabilityEditorPanel({
    required this.rangeStart,
    required this.rangeEnd,
    required this.presets,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onPresetSelected,
    required this.onSavePreset,
    required this.onSharePressed,
  });

  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final List<CalendarAvailabilityPreset> presets;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final ValueChanged<CalendarAvailabilityPreset> onPresetSelected;
  final VoidCallback onSavePreset;
  final VoidCallback onSharePressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final TextStyle hintStyle = context.textTheme.small.copyWith(
      color: context.colorScheme.mutedForeground,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AvailabilitySheetSectionLabel(
          text: l10n.calendarAvailabilityShareRangeLabel,
        ),
        ScheduleRangeFields(
          start: rangeStart,
          end: rangeEnd,
          onStartChanged: onStartChanged,
          onEndChanged: onEndChanged,
        ),
        const SizedBox(height: _availabilitySheetSectionGap),
        Text(l10n.calendarAvailabilityShareEditHint, style: hintStyle),
        const SizedBox(height: _availabilitySheetSectionSpacing),
        _AvailabilityPresetSection(
          presets: presets,
          onPresetSelected: onPresetSelected,
        ),
        const SizedBox(height: _availabilitySheetSectionSpacing),
        _AvailabilityDualActionRow(
          primaryLabel: l10n.calendarAvailabilityShareSavePreset,
          secondaryLabel: l10n.commonShare,
          onPrimaryPressed: onSavePreset,
          onSecondaryPressed: onSharePressed,
        ),
      ],
    );
  }
}

class _AvailabilityEditorGrid extends StatelessWidget {
  const _AvailabilityEditorGrid({
    required this.rangeStart,
    required this.rangeEnd,
    required this.intervals,
    required this.tzid,
    required this.onIntervalsChanged,
  });

  final DateTime rangeStart;
  final DateTime rangeEnd;
  final List<CalendarFreeBusyInterval> intervals;
  final String? tzid;
  final ValueChanged<List<CalendarFreeBusyInterval>> onIntervalsChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : _availabilityShareEditorFallbackHeight;
        return CalendarFreeBusyEditor(
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          intervals: intervals,
          tzid: tzid,
          onIntervalsChanged: onIntervalsChanged,
          viewportHeight: height,
        );
      },
    );
  }
}

class _AvailabilityShareHeader extends StatelessWidget {
  const _AvailabilityShareHeader({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final TextStyle titleStyle = context.textTheme.h4.strong;
    final TextStyle subtitleStyle = context.textTheme.small.copyWith(
      color: context.colorScheme.mutedForeground,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colorScheme.border)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AxiIconButton.ghost(
              iconData: LucideIcons.arrowLeft,
              semanticLabel: context.l10n.commonBack,
              tooltip: context.l10n.commonBack,
              onPressed: onClose,
            ),
            const SizedBox(width: _availabilityShareHeaderSpacing),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: titleStyle),
                  const SizedBox(height: _availabilityShareHeaderGap),
                  Text(subtitle, style: subtitleStyle),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvailabilityRecipientsStep extends StatelessWidget {
  const _AvailabilityRecipientsStep({
    required this.rangeLabel,
    required this.recipients,
    required this.availableChats,
    required this.allowAddressTargets,
    required this.isBusy,
    required this.onRecipientAdded,
    required this.onRecipientRemoved,
    required this.onRecipientMoved,
    required this.onBack,
    required this.onSend,
    required this.tapRegionGroup,
    required this.inputController,
    required this.inputFocusNode,
    required this.xmppInputController,
    required this.xmppInputFocusNode,
    required this.deliveryModes,
    required this.deliveryMode,
    required this.onDeliveryModeChanged,
    required this.inputError,
    required this.errorMessage,
  });

  final String rangeLabel;
  final List<ComposerRecipient> recipients;
  final List<Chat> availableChats;
  final bool allowAddressTargets;
  final bool isBusy;
  final bool Function(String address, MessageTransport transport)
  onRecipientAdded;
  final ValueChanged<String> onRecipientRemoved;
  final Future<bool> Function(ComposerRecipient, MessageTransport)
  onRecipientMoved;
  final VoidCallback onBack;
  final VoidCallback? onSend;
  final Object tapRegionGroup;
  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final TextEditingController xmppInputController;
  final FocusNode xmppInputFocusNode;
  final Set<RecipientDeliveryMode> deliveryModes;
  final RecipientDeliveryMode? deliveryMode;
  final ValueChanged<RecipientDeliveryMode> onDeliveryModeChanged;
  final String? inputError;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final rosterItems =
        context.watch<RosterCubit>().state.items ??
        (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final chatsSelfJid = context.select((ChatsCubit cubit) => cubit.selfJid);
    final profileJid = context.watch<ProfileCubit>().state.jid;
    final resolvedProfileJid = profileJid.trim();
    final String? selfJid = resolvedProfileJid.isNotEmpty
        ? resolvedProfileJid
        : null;
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParse(
        path: context.watch<ProfileCubit>().state.avatarPath,
        hash: null,
      ),
      hydrating: context.watch<ProfileCubit>().state.avatarHydrating,
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: _availabilityRecipientsContentPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AvailabilitySheetSectionLabel(
                  text: context.l10n.commonRecipients,
                ),
                Text(
                  rangeLabel,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.mutedForeground,
                  ),
                ),
                const SizedBox(height: _availabilitySheetSectionGap),
              ],
            ),
          ),
          RecipientChipsBar(
            presentation: RecipientChipsBarPresentation.form,
            autofocus: false,
            inputController: inputController,
            inputFocusNode: inputFocusNode,
            xmppInputController: xmppInputController,
            xmppInputFocusNode: xmppInputFocusNode,
            deliveryModes: deliveryModes,
            deliveryMode: deliveryMode,
            onDeliveryModeChanged: onDeliveryModeChanged,
            onRecipientMoved: onRecipientMoved,
            inputError: inputError,
            editingEnabled: !isBusy,
            recipients: recipients,
            availableChats: availableChats,
            rosterItems: rosterItems,
            selfJid: chatsSelfJid,
            selfIdentity: selfIdentity,
            latestStatuses: const {},
            collapsedByDefault: false,
            readOnly: !allowAddressTargets,
            showSuggestionsWhenEmpty: true,
            horizontalPadding: 0,
            tapRegionGroup: tapRegionGroup,
            onAddressWithTransportAdded: onRecipientAdded,
            onRecipientRemoved: onRecipientRemoved,
          ),
          if (errorMessage != null)
            Padding(
              padding: _availabilityRecipientsContentPadding(context),
              child: Semantics(
                liveRegion: true,
                child: AxiErrorText(errorMessage!),
              ),
            ),
          const SizedBox(height: _availabilitySheetSectionSpacing),
          Padding(
            padding: _availabilityRecipientsContentPadding(context),
            child: _AvailabilityActionRow(
              isBusy: isBusy,
              label: context.l10n.commonShare,
              onBack: onBack,
              onPressed: onSend,
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailabilityEditorContent extends StatelessWidget {
  const _AvailabilityEditorContent({
    required this.rangeStart,
    required this.rangeEnd,
    required this.intervals,
    required this.tzid,
    required this.invalidMessage,
    required this.onIntervalsChanged,
  });

  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final List<CalendarFreeBusyInterval> intervals;
  final String? tzid;
  final String invalidMessage;
  final ValueChanged<List<CalendarFreeBusyInterval>> onIntervalsChanged;

  @override
  Widget build(BuildContext context) {
    final DateTime? start = rangeStart;
    final DateTime? end = rangeEnd;
    if (start == null || end == null || !end.isAfter(start)) {
      return _AvailabilitySheetEmptyMessage(message: invalidMessage);
    }
    return _AvailabilityEditorGrid(
      rangeStart: start,
      rangeEnd: end,
      intervals: intervals,
      tzid: tzid,
      onIntervalsChanged: onIntervalsChanged,
    );
  }
}

class _AvailabilitySheetSectionLabel extends StatelessWidget {
  const _AvailabilitySheetSectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: _availabilitySheetSectionGap),
      child: Text(text, style: context.textTheme.sectionLabelM),
    );
  }
}

class _AvailabilitySheetEmptyMessage extends StatelessWidget {
  const _AvailabilitySheetEmptyMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: _availabilitySheetSectionGap),
      child: Text(
        message,
        style: context.textTheme.small.copyWith(
          color: context.colorScheme.mutedForeground,
        ),
      ),
    );
  }
}

class _AvailabilityPresetNameField extends StatelessWidget {
  const _AvailabilityPresetNameField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.calendarAvailabilitySharePresetNameLabel,
          style: context.textTheme.small.copyWith(
            color: context.colorScheme.mutedForeground,
          ),
        ),
        SizedBox(height: context.spacing.xs),
        AxiTextInput(
          semanticsLabel: context.l10n.calendarAvailabilitySharePresetNameLabel,
          controller: controller,
          autofocus: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.of(context).pop(controller.text),
          variant: AxiInputVariant.ghost,
          placeholder: Text(
            context.l10n.calendarAvailabilitySharePresetNameHint,
          ),
        ),
      ],
    );
  }
}

class _AvailabilityPresetSection extends StatelessWidget {
  const _AvailabilityPresetSection({
    required this.presets,
    required this.onPresetSelected,
  });

  final List<CalendarAvailabilityPreset> presets;
  final ValueChanged<CalendarAvailabilityPreset> onPresetSelected;

  @override
  Widget build(BuildContext context) {
    final List<Widget> chips = presets
        .map(
          (preset) => _AvailabilityPresetChip(
            preset: preset,
            onPressed: () => onPresetSelected(preset),
          ),
        )
        .toList(growable: false);
    final List<Widget> chipRow = <Widget>[];
    for (final chip in chips) {
      if (chipRow.isNotEmpty) {
        chipRow.add(const SizedBox(width: _availabilityPresetChipSpacing));
      }
      chipRow.add(chip);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AvailabilitySheetSectionLabel(
          text: context.l10n.calendarAvailabilitySharePresetLabel,
        ),
        if (chips.isEmpty)
          _AvailabilitySheetEmptyMessage(
            message: context.l10n.calendarAvailabilitySharePresetEmpty,
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: chipRow),
          ),
      ],
    );
  }
}

class _AvailabilityPresetChip extends StatelessWidget {
  const _AvailabilityPresetChip({
    required this.preset,
    required this.onPressed,
  });

  final CalendarAvailabilityPreset preset;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String label =
        preset.name?.trim() ?? _presetRangeLabel(context, preset);
    return AxiButton.ghost(onPressed: onPressed, child: Text(label));
  }

  String _presetRangeLabel(
    BuildContext context,
    CalendarAvailabilityPreset preset,
  ) {
    final DateTime start = preset.overlay.rangeStart.value;
    final DateTime end = preset.overlay.rangeEnd.value;
    return context.l10n.commonRangeLabel(
      DateFormat.Md().format(start),
      DateFormat.Md().format(end),
    );
  }
}

class _AvailabilityDualActionRow extends StatelessWidget {
  const _AvailabilityDualActionRow({
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.onPrimaryPressed,
    required this.onSecondaryPressed,
  });

  final String primaryLabel;
  final String secondaryLabel;
  final VoidCallback onPrimaryPressed;
  final VoidCallback onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: context.spacing.s,
      runSpacing: context.spacing.s,
      children: [
        AxiButton.ghost(
          constrainChild: true,
          onPressed: onPrimaryPressed,
          child: Text(primaryLabel),
        ),
        AxiButton.primary(
          constrainChild: true,
          onPressed: onSecondaryPressed,
          child: Text(secondaryLabel),
        ),
      ],
    );
  }
}

class _AvailabilityActionRow extends StatelessWidget {
  const _AvailabilityActionRow({
    required this.isBusy,
    required this.label,
    required this.onBack,
    required this.onPressed,
  });

  final bool isBusy;
  final String label;
  final VoidCallback onBack;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: context.spacing.s,
      runSpacing: context.spacing.s,
      children: [
        AxiButton.ghost(
          constrainChild: true,
          onPressed: isBusy ? null : onBack,
          child: Text(context.l10n.commonBack),
        ),
        AxiButton.primary(
          constrainChild: true,
          onPressed: isBusy ? null : onPressed,
          loading: isBusy,
          widthBehavior: AxiButtonWidth.fit,
          leading: Icon(
            LucideIcons.send,
            size: context.sizing.iconButtonIconSize,
          ),
          child: Text(label),
        ),
      ],
    );
  }
}

DateTime _normalizeRangeStart(DateTime now) {
  return DateTime(now.year, now.month, now.day, now.hour, now.minute);
}

String? _resolveTimeZone(CalendarModel model) {
  final raw = model.collection?.timeZone?.trim();
  if (raw == null || raw.isEmpty) {
    return null;
  }
  return raw;
}

Color _availabilityShareBackgroundColor(BuildContext context) {
  final scheme = context.colorScheme;
  return context.brightness == Brightness.dark
      ? scheme.card
      : calendarSidebarBackgroundColor;
}
