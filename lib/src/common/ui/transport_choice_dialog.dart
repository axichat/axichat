// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/account_address_label.dart';
import 'package:axichat/src/common/ui/axi_confirm.dart';
import 'package:axichat/src/common/ui/axi_dialog.dart';
import 'package:axichat/src/common/ui/axi_error_text.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/axi_snack_bar.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_list_button.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';
import 'package:axichat/src/common/ui/feedback_toast.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AddressTransportHintBehavior { autoAcceptHint, promptWithHint }

class PrincipalAccountActionNotice extends StatelessWidget {
  const PrincipalAccountActionNotice({super.key, this.messageForAccount});

  final String Function(String account)? messageForAccount;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<ProfileCubit, ProfileState, String>(
        selector: (state) => state.jid,
        builder: (context, jid) {
          final account = normalizedBareAddressValue(jid);
          return AxiSelectionArea(
            child: Text(
              account == null
                  ? context.l10n.conversationAccountUnavailable
                  : messageForAccount != null
                  ? messageForAccount!(account)
                  : context.l10n.conversationPrincipalOnly(account),
              style: context.textTheme.muted,
            ),
          );
        },
      );
}

Future<
  ({
    List<ComposerRecipient> recipients,
    ComposerSendSource source,
    EmailSendConfirmationDecision? emailConfirmation,
  })?
>
prepareMessageSend(
  BuildContext context, {
  required List<ComposerRecipient> recipients,
  ExistingSendConversation? conversation,
  String? suggestedAccount,
  bool confirmSourceAccount = false,
  ({String body, List<String> attachmentNames})? emailPreview,
}) async {
  final prepared = <ComposerRecipient>[
    for (final recipient in recipients)
      conversation == null
          ? recipient.withTarget(recipient.target.asComposeAddress)
          : recipient,
  ];
  for (var index = 0; index < prepared.length; index++) {
    final recipient = prepared[index];
    if (!recipient.included || !recipient.needsTransportSelection) continue;
    final address = recipient.target.composeAddress;
    if (address == null) throw XmppMessageException();
    final transport = await resolveAddressTransportChoice(
      context,
      address: address,
    );
    if (!context.mounted || transport == null) return null;
    final target = await composeTargetForProtocol(
      context,
      recipient.target,
      transport,
    );
    if (!context.mounted || target == null) return null;
    prepared[index] = recipient.withTarget(target);
  }
  final included = prepared.includedRecipients;
  if (!included.canSend) throw XmppMessageException();
  final endpoint = context.read<SettingsCubit>().state.endpointConfig;
  if ((!endpoint.smtpEnabled && included.hasEmailRecipients) ||
      (!endpoint.xmppEnabled && included.hasXmppRecipients)) {
    throw XmppMessageException();
  }
  final snapshot = List<ComposerRecipient>.unmodifiable(prepared);
  if (conversation != null) {
    return (
      recipients: snapshot,
      source: conversation,
      emailConfirmation: null,
    );
  }
  final requiredAccounts = <String>{};
  for (final recipient in included) {
    final chat = recipient.target.chat;
    if (chat?.isXmppRoom == true) throw XmppMessageException();
    if (chat == null ||
        (chat.type != ChatType.groupChat && !chat.isAxichatWelcomeThread)) {
      continue;
    }
    final owner = normalizedBareAddressValue(chat.accountJid);
    if (owner == null) throw XmppMessageException();
    requiredAccounts.add(owner);
  }
  final accounts = await context.read<ChatsCubit>().conversationAccountChoices(
    xmppRecipientAddresses: [
      for (final recipient in included)
        if (recipient.target.configuredTransport?.isXmpp == true)
          recipient.target.composeAddress!,
    ],
    transports: included.includedTransports,
  );
  if (!context.mounted) return null;
  final scoped = switch (requiredAccounts.length) {
    0 => accounts,
    1 =>
      accounts
          .where(
            (choice) => sameNormalizedAddressValue(
              choice.address,
              requiredAccounts.single,
            ),
          )
          .toList(growable: false),
    _ => const <ConversationAccountChoice>[],
  };
  final available = scoped
      .where((choice) => choice.isAvailable)
      .toList(growable: false);
  final principal = context.read<ChatsCubit>().selfJid;
  if (available.length == 1 &&
      sameNormalizedAddressValue(available.single.address, principal) &&
      (!confirmSourceAccount ||
          sameNormalizedAddressValue(
            available.single.address,
            suggestedAccount,
          ))) {
    return (
      recipients: snapshot,
      source: ChosenSendAccount(available.single.address),
      emailConfirmation: null,
    );
  }
  final selection = await _showConversationAccountDialog(
    context,
    confirmSend: true,
    selectedAccount: suggestedAccount,
    preselectSingleAvailableAccount:
        !confirmSourceAccount || suggestedAccount == null,
    accounts: scoped,
    emailSend: included.hasEmailRecipients,
    review: emailPreview == null || !included.hasEmailRecipients
        ? null
        : (
            recipients: included.visibleRecipientAddresses,
            body: emailPreview.body,
            attachmentNames: emailPreview.attachmentNames,
          ),
  );
  if (!context.mounted || selection == null) return null;
  return (
    recipients: snapshot,
    source: ChosenSendAccount(selection.account),
    emailConfirmation: selection.emailConfirmation,
  );
}

Future<Contact?> composeTargetForProtocol(
  BuildContext context,
  Contact candidate,
  MessageTransport method,
) async {
  final target = candidate.withTransport(method);
  if (target.chat?.isXmppRoom == true) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.info(message: context.l10n.recipientOpenGroupChat));
    return null;
  }
  if (!method.isXmpp || target.chat != null) return target;
  final address = target.composeAddress;
  return address != null &&
          await canAddRecipientAddress(context, address, transport: method)
      ? target
      : null;
}

Future<bool> canAddRecipientAddress(
  BuildContext context,
  String address, {
  required MessageTransport? transport,
  bool knownRoom = false,
  String? roomError,
  bool Function()? isCurrent,
}) async {
  if (transport == MessageTransport.email) return true;
  try {
    final isRoom =
        knownRoom ||
        transport == MessageTransport.xmpp &&
            isXmppMucServiceAddress(
              address,
              accountJid: context.read<ChatsCubit>().selfJid,
            ) ||
        await context.read<ChatsCubit>().isComposeRoomAddress(address);
    if (!context.mounted || isCurrent?.call() == false) return false;
    if (!isRoom) return true;
    AxiSnackBar.showMessage(
      context,
      roomError ?? context.l10n.recipientOpenGroupChat,
    );
  } on XmppException {
    if (context.mounted && isCurrent?.call() != false) {
      AxiSnackBar.showMessage(
        context,
        context.l10n.conversationAccountUnavailable,
      );
    }
  }
  return false;
}

Future<Contact?> selectRecipientAddress(
  BuildContext context,
  Contact target, {
  bool offerAlternative = false,
}) async {
  if (target.chatType == ChatType.chat && target.composeAddress == null) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  final candidate = target.asComposeAddress;
  if (!candidate.needsTransportSelection) {
    final endpoint = context.read<SettingsCubit>().state.endpointConfig;
    final method = candidate.configuredTransport!;
    if (method.isEmail ? endpoint.smtpEnabled : endpoint.xmppEnabled) {
      return composeTargetForProtocol(context, candidate, method);
    }
    final address = candidate.composeAddress;
    if (offerAlternative && address != null && candidate.chat == null) {
      final options = RecipientTransportOptions(address, endpoint, {});
      if (options.available.isNotEmpty) {
        final choice = await showTransportChoiceDialog(
          context,
          address: address,
          available: options.available,
        );
        if (!context.mounted || choice == null) return null;
        final current = context.read<SettingsCubit>().state.endpointConfig;
        if (choice.isEmail ? current.smtpEnabled : current.xmppEnabled) {
          return composeTargetForProtocol(context, candidate, choice);
        }
      }
    }
    if (context.mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
    return null;
  }
  final address = candidate.composeAddress;
  if (address == null) return null;
  final transport = await resolveAddressTransportChoice(
    context,
    address: address,
  );
  if (!context.mounted || transport == null) return null;
  return composeTargetForProtocol(context, candidate, transport);
}

Future<Contact?> selectChatAccount(
  BuildContext context, {
  required Chat chat,
  required MessageTransport composerTransport,
  ConversationAccountPicker? accountPicker,
}) => selectConversationRecipient(
  context,
  target: Contact.chat(
    chat: chat,
    transport: chat.peerJid?.isAxiJid == true
        ? MessageTransport.xmpp
        : composerTransport,
  ),
  chooseAccount: true,
  skipCurrentAccount: true,
  accountPicker: accountPicker,
  hintBehavior: AddressTransportHintBehavior.autoAcceptHint,
);

Future<Contact?> selectConversationRecipient(
  BuildContext context, {
  required Contact target,
  String? accountAddress,
  bool chooseAccount = false,
  bool skipCurrentAccount = false,
  ConversationAccountPicker? accountPicker,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.promptWithHint,
}) async {
  var candidate = target;
  try {
    if (candidate.needsTransportSelection ||
        (chooseAccount &&
            hintBehavior == AddressTransportHintBehavior.promptWithHint &&
            candidate.bareRemoteAddress?.isAxiJid == true)) {
      final address = candidate.bareRemoteAddress;
      if (address == null) return null;
      final transport = await resolveAddressTransportChoice(
        context,
        address: address,
        hintBehavior: hintBehavior,
      );
      if (!context.mounted || transport == null) return null;
      final chat = candidate.chat;
      candidate = chat == null
          ? candidate.withTransport(transport)
          : Contact.chat(chat: chat, transport: transport);
    }
    final endpoint = context.read<SettingsCubit>().state.endpointConfig;
    final transport = candidate.configuredTransport;
    if (transport == null ||
        (transport.isEmail && !endpoint.smtpEnabled) ||
        (transport.isXmpp && !endpoint.xmppEnabled)) {
      throw XmppMessageException();
    }
    var account = accountAddress;
    if (account == null) {
      final chat = candidate.chat;
      if (chat != null && !chooseAccount) {
        account = transport.addressKey(chat.accountJid);
        if (account == null) throw XmppMessageException();
      } else {
        final accounts = await context
            .read<ChatsCubit>()
            .conversationAccountChoices(
              transports: {transport},
              forSending: false,
              includeIncompatible: chat != null && accountPicker != null,
            );
        if (!context.mounted) return null;
        account = accountPicker == null
            ? await showConversationAccountDialog(
                context,
                accounts: accounts,
                selectedAccount: chat?.accountJid,
                transport: candidate.configuredTransport,
                title: context.l10n.conversationOpenWith,
              )
            : await accountPicker.pick(
                accounts: accounts,
                selectedAccount: chat?.accountJid,
                transport: candidate.configuredTransport,
              );
      }
    }
    if (!context.mounted || account == null) return null;
    if (skipCurrentAccount &&
        sameNormalizedAddressValue(account, candidate.chat?.accountJid)) {
      return null;
    }
    return await context.read<ChatsCubit>().resolveConversationRecipient(
      target: candidate,
      accountAddress: account,
      provisional: true,
    );
  } on XmppException {
    if (!context.mounted) return null;
  } on EmailProvisioningException {
    if (!context.mounted) return null;
  } on EmailServiceException {
    if (!context.mounted) return null;
  } on FormatException {
    if (!context.mounted) return null;
  }
  ShadToaster.maybeOf(context)?.show(
    FeedbackToast.error(message: context.l10n.conversationAccountUnavailable),
  );
  return null;
}

Future<void> openContactConversation(
  BuildContext context, {
  required Contact target,
  VoidCallback? onChatSelected,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
}) async {
  final existing = target.chat;
  if (existing != null && !existing.canChooseConversationAccount) {
    await context.read<ChatsCubit>().openChat(jid: existing.chatId);
    if (context.mounted &&
        context.read<ChatsCubit>().state.openJid == existing.chatId) {
      onChatSelected?.call();
    }
    return;
  }
  final recipient = await selectConversationRecipient(
    context,
    target: target,
    chooseAccount: true,
    hintBehavior: hintBehavior,
  );
  if (!context.mounted || recipient == null) return;
  final chat = recipient.chat;
  if (chat == null) return;
  if (context.read<ChatsCubit>().state.openJid != chat.chatId) {
    await context.read<ChatsCubit>().openChat(
      jid: chat.chatId,
      composerTransport: recipient.configuredTransport,
    );
  }
  if (context.mounted &&
      context.read<ChatsCubit>().state.openJid == chat.chatId) {
    onChatSelected?.call();
  }
}

Future<MessageTransport?> resolveAddressTransportChoice(
  BuildContext context, {
  required String address,
  String? title,
  String? message,
  MessageTransport? preferredTransport,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
  bool Function()? isCurrent,
}) async {
  final Set<MessageTransport> known;
  try {
    known = await context.read<ChatsCubit>().knownRecipientTransports(address);
  } on XmppException {
    if (context.mounted && (isCurrent?.call() ?? true)) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
    return null;
  }
  if (!context.mounted || isCurrent?.call() == false) return null;
  final options = RecipientTransportOptions(
    address,
    context.read<SettingsCubit>().state.endpointConfig,
    known,
  );
  if (options.available.isEmpty) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  final domain = addressDomainPart(address);
  final automatic = switch (preferredTransport) {
    final preferred? when options.available.contains(preferred) => preferred,
    _ => options.automatic,
  };
  if (automatic != null &&
      (options.available.length == 1 ||
          hintBehavior == AddressTransportHintBehavior.autoAcceptHint)) {
    return automatic;
  }
  final method = await showTransportChoiceDialog(
    context,
    address: address,
    available: options.available,
    title: title,
    message: message,
    defaultTransport: automatic ?? options.suggested,
    domainHint: options.known.isEmpty && domain != null
        ? context.read<ChatsCubit>().recipientDomainHint(domain)
        : null,
  );
  if (!context.mounted || isCurrent?.call() == false || method == null) {
    return null;
  }
  final endpoint = context.read<SettingsCubit>().state.endpointConfig;
  if (method.isEmail ? endpoint.smtpEnabled : endpoint.xmppEnabled) {
    return method;
  }
  ShadToaster.maybeOf(context)?.show(
    FeedbackToast.error(message: context.l10n.conversationAccountUnavailable),
  );
  return null;
}

Future<MessageTransport?> showTransportChoiceDialog(
  BuildContext context, {
  required String address,
  Set<MessageTransport> available = const {
    MessageTransport.email,
    MessageTransport.xmpp,
  },
  MessageTransport? defaultTransport,
  Future<MessageTransport?>? domainHint,
  String? title,
  String? message,
}) => showFadeScaleDialog<MessageTransport>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final methods = context.isMobilePlatform && defaultTransport != null
        ? [
            defaultTransport,
            ...MessageTransport.values.where(
              (method) => method != defaultTransport,
            ),
          ]
        : MessageTransport.values;
    final cancel = AxiButton.secondary(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(l10n.commonCancel),
    );
    return FutureBuilder<MessageTransport?>(
      future: domainHint,
      initialData: defaultTransport,
      builder: (context, snapshot) => AxiDialog(
        mobileActionDirection: VerticalDirection.down,
        title: Text(
          title ?? l10n.chatTransportChoiceTitle,
          style: context.modalHeaderTextStyle,
        ),
        actions: [
          if (!context.isMobilePlatform) cancel,
          for (final method in methods)
            if (available.contains(method))
              AxiButton.outline(
                onPressed: () {
                  if (ModalRoute.isCurrentOf(context) == true) {
                    Navigator.of(context).pop(method);
                  }
                },
                child: Text(method.protocolLabel(l10n)),
              ),
          if (context.isMobilePlatform) cancel,
        ],
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(
              message ?? l10n.chatTransportChoiceMessage(address),
              style: context.textTheme.small,
            ),
            if (domainHint != null || defaultTransport != null)
              Semantics(
                liveRegion: true,
                child: IndexedStack(
                  index: available.contains(snapshot.data)
                      ? snapshot.data?.index
                      : null,
                  children: [
                    for (final method in MessageTransport.values)
                      Text(
                        '${method.protocolLabel(l10n)} · ${l10n.calendarLocationSuggestedSuggestion}',
                        style: context.textTheme.metadata,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  },
);

class RecipientTransportChoiceButton extends StatelessWidget {
  const RecipientTransportChoiceButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AxiIconButton.ghost(
    iconData: LucideIcons.chevronDown,
    semanticLabel: context.l10n.chatTransportChoiceTitle,
    tooltip: context.l10n.chatTransportChoiceTitle,
    buttonSize: context.sizing.inputSuffixButtonSize,
    tapTargetSize: context.sizing.iconButtonSize,
    iconSize: context.sizing.inputSuffixIconSize,
    onPressed: onPressed,
  );
}

Future<String?> chooseBlockMailbox(BuildContext context) async {
  final accounts = await context.read<ChatsCubit>().conversationAccountChoices(
    transports: {MessageTransport.email},
    forSending: false,
  );
  if (!context.mounted) return null;
  return showConversationAccountDialog(
    context,
    accounts: accounts,
    transport: MessageTransport.email,
    title: context.l10n.meetingAccountRequired,
  );
}

Future<String?> showConversationAccountDialog(
  BuildContext context, {
  required List<ConversationAccountChoice> accounts,
  String? selectedAccount,
  MessageTransport? transport,
  String? title,
  bool confirmSend = false,
  bool preselectSingleAvailableAccount = true,
}) async {
  final selection = await _showConversationAccountDialog(
    context,
    accounts: accounts,
    selectedAccount: selectedAccount,
    transport: transport,
    title: title,
    confirmSend: confirmSend,
    preselectSingleAvailableAccount: preselectSingleAvailableAccount,
  );
  return selection?.account;
}

Future<({String account, EmailSendConfirmationDecision? emailConfirmation})?>
_showConversationAccountDialog(
  BuildContext context, {
  required List<ConversationAccountChoice> accounts,
  required bool confirmSend,
  required bool preselectSingleAvailableAccount,
  bool emailSend = false,
  String? selectedAccount,
  MessageTransport? transport,
  String? title,
  ({List<String> recipients, String body, List<String> attachmentNames})?
  review,
}) {
  final available = accounts
      .where((account) => account.isAvailable)
      .toList(growable: false);
  if (!confirmSend && accounts.length == 1 && available.length == 1) {
    return Future.value((
      account: available.single.address,
      emailConfirmation: null,
    ));
  }
  var selected = available
      .where(
        (account) =>
            sameNormalizedAddressValue(account.address, selectedAccount),
      )
      .firstOrNull
      ?.address;
  if (selected == null &&
      available.length == 1 &&
      preselectSingleAvailableAccount) {
    selected = available.single.address;
  }
  final showReview = review != null && available.isNotEmpty;
  var dontShowAgain = false;
  final dialog = withConversationAccountProviders(
    locate: context.read,
    child: StatefulBuilder(
      builder: (context, setSelection) {
        final l10n = context.l10n;
        final options = Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            for (final account in accounts)
              _ConversationAccountDialogOption(
                key: ValueKey(account.address),
                account: account,
                transport: transport,
                current:
                    !confirmSend &&
                    sameNormalizedAddressValue(
                      account.address,
                      selectedAccount,
                    ),
                confirmSend: confirmSend,
                emailSend:
                    emailSend ||
                    (confirmSend && transport == MessageTransport.email),
                onOpen: confirmSend
                    ? null
                    : () => Navigator.of(context).pop((
                        account: account.address,
                        emailConfirmation: null,
                      )),
              ),
          ],
        );
        final accountRows = confirmSend && available.isNotEmpty
            ? RadioGroup<String>(
                groupValue: selected,
                onChanged: (address) => setSelection(() => selected = address),
                child: options,
              )
            : options;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: showReview
                ? context.sizing.dialogMaxWidth
                : context.sizing.accountMenuMaxWidth,
          ),
          insetPadding: .symmetric(
            horizontal: context.spacing.m,
            vertical: context.spacing.l,
          ),
          edgeToEdgeBody: accounts.isNotEmpty && !showReview,
          title: Text(
            available.isEmpty
                ? (confirmSend
                      ? l10n.noSendingAccountForRecipients
                      : l10n.conversationAccountUnavailable)
                : showReview
                ? l10n.emailSendConfirmTitle
                : title ?? l10n.chatForwardedFromLabel,
            style: context.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.secondary(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            if (confirmSend && available.isNotEmpty)
              AxiButton.primary(
                onPressed: switch (selected) {
                  final account? => () => Navigator.of(context).pop((
                    account: account,
                    emailConfirmation: showReview
                        ? EmailSendConfirmationDecision(
                            confirmed: true,
                            dontShowAgain: dontShowAgain,
                          )
                        : null,
                  )),
                  null => null,
                },
                child: Text(l10n.commonSend),
              ),
          ],
          child: showReview
              ? Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  spacing: context.spacing.s,
                  children: [
                    Text(
                      l10n.chatForwardedFromLabel,
                      style: context.textTheme.small,
                    ),
                    accountRows,
                    EmailSendReviewContent(
                      recipients: review.recipients,
                      body: review.body,
                      attachmentNames: review.attachmentNames,
                      onDontShowAgainChanged: (value) => dontShowAgain = value,
                    ),
                  ],
                )
              : accounts.isEmpty
              ? (confirmSend
                    ? const SizedBox.shrink()
                    : AxiErrorText(l10n.conversationAccountUnavailable))
              : Padding(
                  padding: .symmetric(
                    horizontal: context.spacing.xs,
                    vertical: context.spacing.s,
                  ),
                  child: accountRows,
                ),
        );
      },
    ),
  );
  return showFadeScaleDialog<
    ({String account, EmailSendConfirmationDecision? emailConfirmation})
  >(context: context, builder: (_) => dialog);
}

class _ConversationAccountDialogOption extends StatefulWidget {
  const _ConversationAccountDialogOption({
    super.key,
    required this.account,
    required this.transport,
    required this.current,
    required this.confirmSend,
    required this.emailSend,
    required this.onOpen,
  });

  final ConversationAccountChoice account;
  final MessageTransport? transport;
  final bool current;
  final bool confirmSend;
  final bool emailSend;
  final VoidCallback? onOpen;

  @override
  State<_ConversationAccountDialogOption> createState() =>
      _ConversationAccountDialogOptionState();
}

class _ConversationAccountDialogOptionState
    extends State<_ConversationAccountDialogOption>
    with RadioClient<String> {
  FocusNode? _focusNode;

  @override
  FocusNode get focusNode =>
      _focusNode ??= (FocusNode()..addListener(_revealFocusedRow));

  void _revealFocusedRow() {
    if (focusNode.hasPrimaryFocus) {
      context.findRenderObject()?.showOnScreen();
    }
  }

  @override
  String get radioValue => widget.account.address;

  @override
  bool get enabled => widget.account.isAvailable;

  @override
  bool get tristate => false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateRegistry();
  }

  @override
  void didUpdateWidget(covariant _ConversationAccountDialogOption oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.confirmSend != oldWidget.confirmSend ||
        enabled != oldWidget.account.isAvailable) {
      _updateRegistry();
    }
  }

  void _updateRegistry() {
    registry = widget.confirmSend && enabled
        ? RadioGroup.maybeOf<String>(context)
        : null;
  }

  @override
  void dispose() {
    registry = null;
    _focusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final group = registry;
    final radioSelected = group == null ? null : group.groupValue == radioValue;
    final Widget? indicator = switch (radioSelected) {
      final selected? => Icon(
        selected ? LucideIcons.circleDot : LucideIcons.circle,
        size: context.sizing.popupMenuItemIconSize,
        color: selected
            ? context.colorScheme.primary
            : context.colorScheme.mutedForeground,
      ),
      null
          when account.unavailableReason ==
              ConversationAccountUnavailableReason.sendingDenied =>
        Icon(
          LucideIcons.lock,
          size: context.sizing.popupMenuItemIconSize,
          color: context.colorScheme.mutedForeground,
        ),
      null => null,
    };
    return AxiListButton(
      padding: .all(context.spacing.s),
      textStyle: context.textTheme.menuLabel,
      onPressed: enabled
          ? group == null
                ? widget.onOpen
                : () {
                    focusNode.requestFocus();
                    group.onChanged(radioValue);
                  }
          : null,
      focusNode: group == null ? null : focusNode,
      radioSelected: radioSelected,
      selected: widget.current ? true : null,
      dimWhenDisabled: false,
      leading: ConversationAccountChoiceAvatar(account: account),
      trailing: indicator,
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        spacing: context.spacing.xxs,
        children: [
          ConversationAccountChoiceAddress(
            account: account,
            onEdit: widget.emailSend ? (edit) => edit(context) : null,
          ),
          if (widget.current || !enabled || widget.transport != null)
            ConversationAccountChoiceDetails(
              account: account,
              transport: widget.transport,
              current: widget.current,
            ),
        ],
      ),
    );
  }
}
