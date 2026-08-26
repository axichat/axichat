// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

Future<void> showCalendarCriticalPathShareSheet({
  required BuildContext context,
  required CalendarCriticalPath path,
  required List<CalendarTask> tasks,
  Chat? initialChat,
}) async {
  final BuildContext modalContext = context.calendarModalContext;
  final locate = modalContext.read;
  final List<Chat> chats = await locate<ChatsCubit>().allChats();
  if (!context.mounted || !modalContext.mounted) {
    return;
  }
  final List<Chat> available = chats
      .where((chat) => chat.type != ChatType.note)
      .toList(growable: false);
  final result = await showAdaptiveBottomSheet<bool>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    preferDialogOnMobile: true,
    surfacePadding: EdgeInsets.zero,
    builder: (sheetContext) => MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
        BlocProvider<DraftCubit>.value(value: locate<DraftCubit>()),
      ],
      child: CalendarCriticalPathShareSheet(
        path: path,
        tasks: tasks,
        availableChats: available,
        initialChat: initialChat,
        locate: locate,
      ),
    ),
  );
  if (result != true || !context.mounted) {
    return;
  }
  FeedbackSystem.showSuccess(
    context,
    context.l10n.calendarCriticalPathShareSuccess,
  );
}

class CalendarCriticalPathShareSheet extends StatefulWidget {
  const CalendarCriticalPathShareSheet({
    super.key,
    required this.path,
    required this.tasks,
    required this.availableChats,
    required this.locate,
    this.initialChat,
  });

  final CalendarCriticalPath path;
  final List<CalendarTask> tasks;
  final List<Chat> availableChats;
  final T Function<T>() locate;
  final Chat? initialChat;

  @override
  State<CalendarCriticalPathShareSheet> createState() =>
      _CalendarCriticalPathShareSheetState();
}

class _CalendarCriticalPathShareSheetState
    extends State<CalendarCriticalPathShareSheet> {
  List<ComposerRecipient> _recipients = <ComposerRecipient>[];
  Chat? _initialChat;
  final Object _recipientTextInputTapRegionGroup = Object();
  final String _sendOwnerId = const Uuid().v4();
  bool _preparingSend = false;
  bool _didInitRecipients = false;

  @override
  void initState() {
    super.initState();
    _initialChat =
        widget.initialChat ??
        (widget.availableChats.isEmpty ? null : widget.availableChats.first);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitRecipients) {
      return;
    }
    _didInitRecipients = true;
    final Chat? initialChat = _initialChat;
    if (initialChat == null) {
      return;
    }
    final bool shareSignatureEnabled =
        initialChat.shareSignatureEnabled ??
        widget.locate<SettingsCubit>().state.shareTokenSignatureEnabled;
    _recipients = <ComposerRecipient>[
      ComposerRecipient(
        target: Contact.chat(
          chat: initialChat,
          shareSignatureEnabled: shareSignatureEnabled,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSending =
        _preparingSend ||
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
    final header = AxiSheetHeader(
      title: Text(l10n.calendarCriticalPathShareTitle),
      subtitle: Text(l10n.calendarCriticalPathShareSubtitle),
      onClose: () => Navigator.of(context).maybePop(),
    );
    return BlocListener<DraftCubit, DraftState>(
      listener: _handleDraftState,
      child: AxiSheetScaffold.sections(
        header: header,
        footer: AxiSheetActions(
          children: [
            AxiButton.outline(
              onPressed: isSending
                  ? null
                  : () => closeSheetWithKeyboardDismiss(
                      context,
                      () => Navigator.of(context).maybePop(),
                    ),
              child: Text(l10n.commonCancel),
            ),
            _CriticalPathShareActionRow(
              isBusy: isSending,
              onPressed: _handleSharePressed,
              label: l10n.commonShare,
            ),
          ],
        ),
        sections: [
          AxiSheetSection(
            child: _CriticalPathShareSectionLabel(
              text: l10n.calendarCriticalPathShareTargetLabel,
            ),
          ),
          AxiSheetSection.edge(
            child: BlocSelector<ChatsCubit, ChatsState, List<String>>(
              bloc: widget.locate<ChatsCubit>(),
              selector: (state) => state.recipientAddressSuggestions,
              builder: (context, recipientAddressSuggestions) =>
                  RecipientChipsBar(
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
                    onRecipientAdded: _handleRecipientAdded,
                    onRecipientRemoved: _handleRecipientRemoved,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  bool _handleRecipientAdded(Contact target) {
    if (_recipients.any((recipient) => recipient.key == target.key)) {
      return true;
    }
    if (!mounted) {
      return false;
    }
    setState(() {
      _recipients = List<ComposerRecipient>.from(_recipients)
        ..add(ComposerRecipient(target: target));
    });
    return true;
  }

  void _handleRecipientRemoved(String key) {
    if (!mounted) return;
    setState(() {
      _recipients = _recipients
          .where((recipient) => recipient.key != key)
          .toList(growable: false);
    });
  }

  Future<void> _handleSharePressed() async {
    setState(() => _preparingSend = true);
    try {
      await _prepareAndSend();
    } finally {
      if (mounted) setState(() => _preparingSend = false);
    }
  }

  Future<void> _prepareAndSend() async {
    final recipients = _recipients.includedRecipients;
    if (recipients.isEmpty) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarCriticalPathShareMissingRecipient,
      );
      return;
    }
    final partition = recipients.sendPartition;
    if (!partition.isSendable) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarCriticalPathShareFailed,
      );
      return;
    }
    if (partition.email.length > composeRecipientLimit) {
      FeedbackSystem.showError(
        context,
        context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
      );
      return;
    }
    if (partition.email.isNotEmpty &&
        !context.read<SettingsCubit>().state.endpointConfig.smtpEnabled) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarCriticalPathShareMissingService,
      );
      return;
    }
    final sendDraft = context.read<DraftCubit>().sendDraft;
    final releaseIcsAttachment = context
        .read<CalendarBloc>()
        .releaseIcsAttachment;
    final Attachment? attachment;
    try {
      attachment = await context
          .read<CalendarBloc>()
          .exportCriticalPathIcsAttachment(
            path: widget.path,
            tasks: widget.tasks,
          );
    } on CalendarIcsExportFailure catch (failure) {
      if (mounted) {
        FeedbackSystem.showError(context, failure.message(context.l10n));
      }
      return;
    }
    if (attachment == null) {
      if (mounted) {
        FeedbackSystem.showError(
          context,
          context.l10n.calendarCriticalPathShareFailed,
        );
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
              () => context.read<SettingsCubit>().toggleEmailSendConfirmation(
                false,
              ),
              operationName:
                  'CalendarCriticalPathShareSheet.'
                  'disableEmailSendConfirmation',
            ),
          );
        }
      }
      final DraftSendOutcome outcome = await sendDraft(
        xmppTargets: partition.xmpp,
        emailTargets: partition.email,
        body: '',
        shareTokenSignatureEnabled: false,
        emailSenderAddress: context.read<ProfileCubit>().state.jid,
        ownerId: _sendOwnerId,
        attachments: <Attachment>[attachment],
      );
      if (!mounted || !outcome.incomplete) {
        return;
      }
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

  void _handleDraftState(BuildContext context, DraftState state) {
    if (state is DraftSendComplete && state.ownerId == _sendOwnerId) {
      Navigator.of(context).pop(true);
      return;
    }
    if (state is! DraftFailure || state.ownerId != _sendOwnerId) {
      return;
    }
    FeedbackSystem.showError(
      context,
      context.l10n.calendarCriticalPathShareFailed,
    );
  }
}

class _CriticalPathShareSectionLabel extends StatelessWidget {
  const _CriticalPathShareSectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(), style: context.textTheme.sectionLabelM);
  }
}

class _CriticalPathShareActionRow extends StatelessWidget {
  const _CriticalPathShareActionRow({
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
