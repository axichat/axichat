// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/view/tasks/fragment_card.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

Future<void> showCalendarTaskShareSheet({
  required BuildContext context,
  required CalendarTask task,
}) async {
  final l10n = context.l10n;
  final BuildContext modalContext = context.calendarModalContext;
  final locate = context.read;
  final List<Chat> chats = await locate<ChatsCubit>().allChats();
  if (!context.mounted || !modalContext.mounted) {
    return;
  }
  final List<Chat> available = chats
      .where((chat) => chat.type != ChatType.note)
      .toList(growable: false);
  final result = await showAdaptiveBottomSheet<bool>(
    context: modalContext,
    enableDrag: false,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    builder: (sheetContext) => MultiBlocProvider(
      providers: [
        BlocProvider<CalendarBloc>.value(value: locate<CalendarBloc>()),
        BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
        BlocProvider<DraftCubit>.value(value: locate<DraftCubit>()),
      ],
      child: CalendarTaskShareSheet(
        task: task,
        availableChats: available,
        locate: locate,
      ),
    ),
  );
  if (result != true || !context.mounted) {
    return;
  }
  FeedbackSystem.showSuccess(context, l10n.calendarTaskShareSuccess);
}

class CalendarTaskShareSheet extends StatefulWidget {
  const CalendarTaskShareSheet({
    super.key,
    required this.task,
    required this.availableChats,
    required this.locate,
  });

  final CalendarTask task;
  final List<Chat> availableChats;
  final T Function<T>() locate;

  @override
  State<CalendarTaskShareSheet> createState() => _CalendarTaskShareSheetState();
}

class _CalendarTaskShareSheetState extends State<CalendarTaskShareSheet> {
  List<ComposerRecipient> _recipients = <ComposerRecipient>[];
  final TextEditingController _bodyController = TextEditingController();
  final Object _recipientTextInputTapRegionGroup = Object();
  final String _sendOwnerId = const Uuid().v4();
  final TextEditingController _recipientInput = TextEditingController();
  final FocusNode _recipientFocus = FocusNode();
  Future<void>? _sendRequest;
  String? _errorMessage;
  bool _showPendingInputError = false;

  @override
  void initState() {
    super.initState();
    _recipientInput.addListener(_recipientInputChanged);
  }

  void _recipientInputChanged() {
    if (_showPendingInputError && _recipientInput.text.trim().isEmpty) {
      setState(() => _showPendingInputError = false);
    }
  }

  @override
  void dispose() {
    _bodyController.dispose();
    _recipientInput.dispose();
    _recipientFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSending =
        _sendRequest != null ||
        context.watch<DraftCubit>().state.isSendingOwner(_sendOwnerId);
    final rosterItems =
        context.read<RosterCubit>().state.items ??
        (context.read<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final chatsSelfJid = widget.locate<ChatsCubit>().selfJid;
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
    const int messageMinLines = 2;
    const int messageMaxLines = 4;
    final EdgeInsets messageContentPadding = EdgeInsets.symmetric(
      horizontal: context.spacing.m,
      vertical: context.spacing.m,
    );
    final header = AxiSheetHeader(
      title: Text(l10n.calendarTaskShareTitle),
      subtitle: Text(l10n.calendarTaskShareSubtitle),
      onClose: () => Navigator.of(context).maybePop(),
      showCloseButton: !isSending,
    );
    return PopScope(
      canPop: !isSending,
      child: AxiSheetScaffold.sections(
        header: header,
        footer: AxiSheetActions(
          children: [
            _TaskShareActionRow(
              isBusy: isSending,
              onPressed: _handleSharePressed,
              label: l10n.commonShare,
            ),
          ],
        ),
        sections: [
          if (context.designMode.isRefined)
            AxiSheetSection(
              child: CalendarFragmentCard(
                fragment: CalendarFragment.task(task: widget.task),
              ),
            ),
          AxiSheetSection.edge(
            child: BlocSelector<ChatsCubit, ChatsState, List<String>>(
              bloc: widget.locate<ChatsCubit>(),
              selector: (state) => state.recipientAddressSuggestions,
              builder: (context, recipientAddressSuggestions) =>
                  RecipientChipsBar(
                    presentation: RecipientChipsBarPresentation.form,
                    autofocus: false,
                    inputController: _recipientInput,
                    inputFocusNode: _recipientFocus,
                    editingEnabled: !isSending,
                    inputError: _showPendingInputError
                        ? l10n.composerPendingRecipientRequired
                        : null,
                    recipients: _recipients,
                    availableChats: widget.availableChats,
                    rosterItems: rosterItems,
                    databaseSuggestionAddresses: recipientAddressSuggestions,
                    selfJid: chatsSelfJid,
                    selfIdentity: selfIdentity,
                    latestStatuses: const {},
                    collapsedByDefault: false,
                    allowAddressTargets: true,
                    showSuggestionsWhenEmpty: true,
                    horizontalPadding: 0,
                    tapRegionGroup: _recipientTextInputTapRegionGroup,
                    onAddressWithTransportAdded: _handleRecipientAdded,
                    onRecipientRemoved: _handleRecipientRemoved,
                  ),
            ),
          ),
          AxiSheetSection(
            child: TaskDescriptionField(
              controller: _bodyController,
              enabled: !isSending,
              labelText: context.designMode.isRefined
                  ? l10n.calendarDescriptionLabel
                  : l10n.calendarDescriptionHint,
              hintText: context.designMode.isRefined
                  ? ''
                  : l10n.calendarDescriptionHint,
              minLines: messageMinLines,
              maxLines: messageMaxLines,
              contentPadding: messageContentPadding,
              groupId: _recipientTextInputTapRegionGroup,
            ),
          ),
          if (_errorMessage != null)
            AxiSheetSection(
              child: Semantics(
                liveRegion: true,
                child: AxiErrorText(_errorMessage!),
              ),
            ),
        ],
      ),
    );
  }

  Future<bool> _handleRecipientAdded(
    String address,
    MessageTransport transport,
  ) async {
    final target = Contact.address(address: address, transport: transport);
    if (transport.isXmpp && !await canAddRecipientAddress(context, address)) {
      return false;
    }
    if (!mounted) return false;
    if (_sendRequest != null) return false;
    if (_recipients.any((recipient) => recipient.key == target.key)) {
      return true;
    }
    setState(() {
      _recipients = List<ComposerRecipient>.from(_recipients)
        ..add(ComposerRecipient(target: target));
    });
    return true;
  }

  void _handleRecipientRemoved(String key) {
    if (!mounted || _sendRequest != null) return;
    setState(() {
      _recipients = _recipients
          .where((recipient) => recipient.key != key)
          .toList(growable: false);
    });
  }

  Future<void> _handleSharePressed() async {
    if (_sendRequest != null ||
        context.read<DraftCubit>().state.isSendingOwner(_sendOwnerId)) {
      return;
    }
    if (_recipientInput.text.trim().isNotEmpty) {
      setState(() => _showPendingInputError = true);
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _recipientFocus,
      );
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
    final List<ComposerRecipient> includedRecipients = _recipients
        .where((recipient) => recipient.included)
        .toList(growable: false);
    if (includedRecipients.isEmpty) {
      _showError(context.l10n.calendarTaskShareMissingRecipient);
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _recipientFocus,
      );
      return;
    }
    final ComposerSendSource source;
    try {
      final prepared = await prepareMessageSend(
        context,
        recipients: _recipients,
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
      _showError(context.l10n.calendarTaskShareSendFailed);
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
      _showError(context.l10n.calendarTaskShareServiceUnavailable);
      return;
    }
    final String body = _bodyController.text.trim();
    final sendDraft = context.read<DraftCubit>().sendDraft;
    final releaseIcsAttachment = context
        .read<CalendarBloc>()
        .releaseIcsAttachment;
    final attachment = await context
        .read<CalendarBloc>()
        .exportTaskIcsAttachment(widget.task);
    if (attachment == null) {
      if (mounted) {
        _showError(context.l10n.calendarTaskShareSendFailed);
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
          body: body,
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
                  'CalendarTaskShareSheet.disableEmailSendConfirmation',
            ),
          );
        }
      }
      final DraftSendOutcome outcome = await sendDraft(
        recipients: sendRecipients,
        source: source,
        body: body,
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
      _showError(context.l10n.calendarTaskShareSendFailed);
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
}

class _TaskShareActionRow extends StatelessWidget {
  const _TaskShareActionRow({
    required this.isBusy,
    required this.onPressed,
    required this.label,
  });

  final bool isBusy;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AxiButton.primary(
      onPressed: isBusy ? null : onPressed,
      loading: isBusy,
      widthBehavior: AxiButtonWidth.fit,
      leading: Icon(LucideIcons.send, size: context.sizing.iconButtonIconSize),
      child: Text(label),
    );
  }
}
