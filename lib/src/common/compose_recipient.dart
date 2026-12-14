// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';

const int composeRecipientLimit = 12;

enum ConversationAccountUnavailableReason {
  xmppOnly,
  emailOnly,
  mixedTransports,
  disabled,
  unavailable,
  authenticationRequired,
  sendingAccessUnknown,
  subscriptionRequired;

  String resolve(AppLocalizations l10n) => switch (this) {
    xmppOnly => l10n.conversationAccountXmppOnly,
    emailOnly => l10n.conversationAccountEmailOnly,
    mixedTransports => l10n.conversationAccountMixedTransports,
    disabled => l10n.conversationAccountDisabled,
    unavailable => l10n.conversationAccountUnavailable,
    authenticationRequired => l10n.conversationAccountSignInRequired,
    sendingAccessUnknown => l10n.conversationAccountAccessUnknown,
    subscriptionRequired => l10n.conversationAccountPlanRestricted,
  };
}

final class ConversationAccountChoice {
  const ConversationAccountChoice({
    required this.address,
    this.unavailableReason,
  });

  factory ConversationAccountChoice.forRecipients({
    required String address,
    required Set<MessageTransport> requiredTransports,
    required ConversationAccountChoice? email,
    required ConversationAccountChoice? xmpp,
    required bool forSending,
  }) {
    final needsEmail = requiredTransports.contains(MessageTransport.email);
    final needsXmpp = requiredTransports.contains(MessageTransport.xmpp);
    final emailReason = switch (email?.unavailableReason) {
      ConversationAccountUnavailableReason.subscriptionRequired ||
      ConversationAccountUnavailableReason.sendingAccessUnknown
          when !forSending =>
        null,
      final reason => reason,
    };
    final ConversationAccountUnavailableReason? reason;
    if (needsEmail &&
        (emailReason ==
                ConversationAccountUnavailableReason.subscriptionRequired ||
            emailReason ==
                ConversationAccountUnavailableReason.sendingAccessUnknown)) {
      reason = emailReason;
    } else if (needsEmail && email == null) {
      reason = ConversationAccountUnavailableReason.xmppOnly;
    } else if (needsXmpp && xmpp == null) {
      reason = ConversationAccountUnavailableReason.emailOnly;
    } else if (needsXmpp && xmpp?.unavailableReason != null) {
      reason = xmpp!.unavailableReason;
    } else {
      reason = needsEmail ? emailReason : null;
    }
    return ConversationAccountChoice(
      address: address,
      unavailableReason: reason,
    );
  }

  final String address;
  final ConversationAccountUnavailableReason? unavailableReason;

  bool get isAvailable => unavailableReason == null;
}

extension type const ComposerRecipientKey(String value) {
  bool get isEmpty => value.isEmpty;
}

enum SendRecipientOutcome { completed, failed, notAttempted, unknown }

enum ComposerSendOutcomeStatus { completed, blocked, incomplete }

final class ComposerSendProgress {
  ComposerSendProgress(Iterable<ComposerRecipientKey> rawSubmittedKeys)
    : this._(_uniqueSubmittedKeys(rawSubmittedKeys));

  ComposerSendProgress._(List<ComposerRecipientKey> submittedKeys)
    : submittedKeys = List<ComposerRecipientKey>.unmodifiable(submittedKeys),
      _submittedKeySet = Set<ComposerRecipientKey>.unmodifiable(submittedKeys);

  final List<ComposerRecipientKey> submittedKeys;
  final Set<ComposerRecipientKey> _submittedKeySet;
  final Map<ComposerRecipientKey, SendRecipientOutcome> _outcomes =
      <ComposerRecipientKey, SendRecipientOutcome>{};
  bool _partSubmitted = false;

  bool get resendMayDuplicate =>
      _partSubmitted ||
      _outcomes.containsValue(SendRecipientOutcome.completed) ||
      _outcomes.containsValue(SendRecipientOutcome.unknown);

  void markPartSubmitted() => _partSubmitted = true;

  bool get hasSubmittedRecipients => submittedKeys.isNotEmpty;

  bool get allCompleted =>
      hasSubmittedRecipients &&
      submittedKeys.every(
        (key) => _outcomes[key] == SendRecipientOutcome.completed,
      );

  Map<ComposerRecipientKey, SendRecipientOutcome> get outcomes {
    return Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable({
      for (final key in submittedKeys)
        key: _outcomes[key] ?? SendRecipientOutcome.notAttempted,
    });
  }

  Set<ComposerRecipientKey> get incompleteKeys {
    return Set<ComposerRecipientKey>.unmodifiable(
      submittedKeys.where(
        (key) => _outcomes[key] != SendRecipientOutcome.completed,
      ),
    );
  }

  Set<ComposerRecipientKey> get completedKeys {
    return Set<ComposerRecipientKey>.unmodifiable(
      submittedKeys.where(
        (key) => _outcomes[key] == SendRecipientOutcome.completed,
      ),
    );
  }

  void markCompleted(ComposerRecipientKey key) {
    _mark(key, SendRecipientOutcome.completed);
  }

  void markFailed(ComposerRecipientKey key) {
    _mark(key, SendRecipientOutcome.failed);
  }

  void markUnknown(ComposerRecipientKey key) {
    _mark(key, SendRecipientOutcome.unknown);
  }

  void markNotAttempted(ComposerRecipientKey key) {
    _mark(key, SendRecipientOutcome.notAttempted);
  }

  void markCompletedAll(Iterable<ComposerRecipientKey> keys) {
    for (final key in keys) {
      markCompleted(key);
    }
  }

  void markFailedAll(Iterable<ComposerRecipientKey> keys) {
    for (final key in keys) {
      markFailed(key);
    }
  }

  void markNotAttemptedAll(Iterable<ComposerRecipientKey> keys) {
    for (final key in keys) {
      markNotAttempted(key);
    }
  }

  void applyOutcomes(Map<ComposerRecipientKey, SendRecipientOutcome> outcomes) {
    for (final entry in outcomes.entries) {
      _mark(entry.key, entry.value);
    }
  }

  void markMissingAs(
    Iterable<ComposerRecipientKey> keys,
    SendRecipientOutcome outcome,
  ) {
    for (final key in keys) {
      if (_outcomes.containsKey(key)) {
        continue;
      }
      _mark(key, outcome);
    }
  }

  List<ComposerRecipient> incompleteRecipientsFor(
    Iterable<ComposerRecipient> submittedRecipients,
  ) {
    final keys = incompleteKeys;
    return submittedRecipients
        .where((recipient) => keys.contains(recipient.recipientKey))
        .toList(growable: false);
  }

  void _mark(ComposerRecipientKey key, SendRecipientOutcome outcome) {
    if (!_submittedKeySet.contains(key)) {
      return;
    }
    _outcomes[key] = outcome;
  }

  static List<ComposerRecipientKey> _uniqueSubmittedKeys(
    Iterable<ComposerRecipientKey> rawSubmittedKeys,
  ) {
    final keys = <ComposerRecipientKey>[];
    final seen = <ComposerRecipientKey>{};
    for (final key in rawSubmittedKeys) {
      if (key.isEmpty) {
        continue;
      }
      if (seen.add(key)) {
        keys.add(key);
      }
    }
    return keys;
  }
}

bool isAxiImServerAnnouncementRecipientTarget(Contact target) {
  for (final address in target.identityAddresses) {
    if (isAxiImServerAnnouncementJid(address)) {
      return true;
    }
  }
  return false;
}

bool exceedsComposeRecipientLimit({
  required Iterable<ComposerRecipient> recipients,
  required Contact target,
  ComposerRecipient? replacing,
  int maxRecipients = composeRecipientLimit,
  String? forceEmailDomain,
}) {
  if (replacing != null) {
    recipients = recipients.where(
      (recipient) => !identical(recipient, replacing),
    );
  }
  if (recipients.any((recipient) => recipient.matchesComposeAddress(target))) {
    return false;
  }
  if (forceEmailDomain != null) {
    final targetIntent = ComposerRecipient(
      target: target,
    ).forcedEmailIntent(emailDomain: forceEmailDomain);
    if (targetIntent == null) {
      return false;
    }
    final emailSlots = recipients
        .where(
          (recipient) =>
              recipient.forcedEmailIntent(emailDomain: forceEmailDomain) !=
              null,
        )
        .length;
    return emailSlots >= maxRecipients;
  }
  final targetIntent = ComposerRecipient(target: target).intent;
  if (targetIntent is XmppRecipientIntent ||
      targetIntent is UnresolvedRecipient) {
    return false;
  }
  var emailSlots = 0;
  for (final recipient in recipients) {
    switch (recipient.intent) {
      case EmailRecipientIntent() || PendingTransportRecipient():
        emailSlots += 1;
      case XmppRecipientIntent() || UnresolvedRecipient():
        break;
    }
  }
  return emailSlots >= maxRecipients;
}

enum UnresolvedRecipientReason {
  missingAddress,
  missingEmailAddress,
  accountUnavailable,
}

sealed class ComposerSendSource {
  const ComposerSendSource();
}

final class ChosenSendAccount extends ComposerSendSource {
  const ChosenSendAccount(this.accountJid);

  final String accountJid;
}

final class ExistingSendConversation extends ComposerSendSource {
  const ExistingSendConversation(this.chatId);

  final String chatId;
}

sealed class RecipientIntent extends Equatable {
  const RecipientIntent();
}

final class XmppRecipientIntent extends RecipientIntent {
  const XmppRecipientIntent({required this.chatId, required this.recipientKey});

  final String chatId;
  final ComposerRecipientKey recipientKey;

  @override
  List<Object?> get props => [chatId, recipientKey];
}

final class EmailRecipientIntent extends RecipientIntent {
  const EmailRecipientIntent({
    required this.address,
    required this.displayName,
    required this.recipientKey,
    this.sourceChatId,
    this.nativeID,
  });

  final String address;
  final String displayName;
  final ComposerRecipientKey recipientKey;
  final String? sourceChatId;
  final String? nativeID;

  @override
  List<Object?> get props => [
    address,
    displayName,
    recipientKey,
    sourceChatId,
    nativeID,
  ];
}

final class PendingTransportRecipient extends RecipientIntent {
  const PendingTransportRecipient();

  @override
  List<Object?> get props => const [];
}

final class UnresolvedRecipient extends RecipientIntent {
  const UnresolvedRecipient({required this.reason});

  final UnresolvedRecipientReason reason;

  @override
  List<Object?> get props => [reason];
}

extension ComposeContactAddress on Contact {
  String? get composeAddress {
    final value = chat == null
        ? address
        : configuredTransport?.isEmail == true
        ? preferredEmailAddress
        : chat!.peerJid;
    return switch (configuredTransport) {
      final transport? => transport.validatedAddress(value),
      null => normalizeAddress(value),
    };
  }

  Contact get asComposeAddress {
    if (chatType != ChatType.chat || chat?.isAxichatWelcomeThread == true) {
      return this;
    }
    final peer = composeAddress;
    if (peer == null) {
      throw const FormatException('The recipient has no address.');
    }
    return Contact.address(
      address: peer,
      displayName: chat?.recipientSuggestionName ?? providedDisplayName,
      transport: configuredTransport,
    );
  }
}

extension ChatRecipientSuggestions on Iterable<Chat> {
  List<Contact> recipientSuggestionContacts() {
    final chatsByAddress = <String, Chat?>{};
    for (final chat in this) {
      final address = chat.defaultTransport.validatedAddress(chat.peerJid);
      if (address == null) continue;
      chatsByAddress.update(
        address,
        (previous) => previous?.isSelfChat == chat.isSelfChat ? previous : null,
        ifAbsent: () => chat,
      );
    }
    return chatsByAddress.entries
        .map(
          (entry) => Contact.address(
            address: entry.key,
            displayName: entry.value?.recipientSuggestionName,
          ),
        )
        .toList(growable: false);
  }
}

class ComposerRecipient extends Equatable {
  ComposerRecipient({
    required this.target,
    ComposerRecipientKey? recipientKey,
    this.included = true,
    this.pinned = false,
    bool available = true,
    this.isRosterRoom = false,
  }) : available = available && !isRosterRoom,
       recipientKey = recipientKey ?? ComposerRecipientKey(target.key);

  final Contact target;
  final ComposerRecipientKey recipientKey;
  final bool included;
  final bool pinned;
  final bool available;
  final bool isRosterRoom;

  bool get isRoom => isRosterRoom || target.chatType == ChatType.groupChat;

  String get key => recipientKey.value;

  Contact? targetForTransport(MessageTransport transport) {
    final address = target.composeAddress;
    if (address == null ||
        isRoom ||
        hasXmppRecipientResource(target.address) ||
        !transport.acceptsRecipientAddress(address)) {
      return null;
    }
    return Contact.address(
      address: address,
      nativeID: target.nativeID,
      displayName:
          target.chat?.recipientSuggestionName ?? target.providedDisplayName,
      transport: transport,
    );
  }

  bool get isPinned => pinned;

  bool get needsTransportSelection => target.needsTransportSelection;

  RecipientIntent get intent {
    if (!available) {
      return const UnresolvedRecipient(
        reason: UnresolvedRecipientReason.accountUnavailable,
      );
    }
    if (target.needsTransportSelection) {
      return const PendingTransportRecipient();
    }
    final transport = target.configuredTransport;
    if (transport == null) {
      return const UnresolvedRecipient(
        reason: UnresolvedRecipientReason.missingAddress,
      );
    }
    if (transport.isEmail) {
      return _emailIntent() ??
          const UnresolvedRecipient(
            reason: UnresolvedRecipientReason.missingEmailAddress,
          );
    }
    final chat = target.chat;
    if (chat == null || chat.chatId.isEmpty) {
      return const UnresolvedRecipient(
        reason: UnresolvedRecipientReason.missingAddress,
      );
    }
    return XmppRecipientIntent(chatId: chat.chatId, recipientKey: recipientKey);
  }

  EmailRecipientIntent? forcedEmailIntent({required String? emailDomain}) {
    final resolved = intent;
    if (resolved is EmailRecipientIntent) {
      return resolved;
    }
    if (resolved is UnresolvedRecipient) {
      return null;
    }
    final chat = target.chat;
    if (chat != null &&
        !chat.supportsEmail &&
        !chat.supportsEmailOutboundOverrideForDomain(emailDomain)) {
      return null;
    }
    return _emailIntent();
  }

  EmailRecipientIntent? _emailIntent() {
    final address = target.preferredEmailAddress?.trim();
    if (address == null || normalizedAddressValue(address) == null) {
      return null;
    }
    return EmailRecipientIntent(
      address: address,
      displayName: target.providedDisplayName ?? address,
      recipientKey: recipientKey,
      sourceChatId: target.chat?.chatId,
      nativeID: target.nativeID,
    );
  }

  bool get hasEmailComposeHint => switch (intent) {
    EmailRecipientIntent() => true,
    PendingTransportRecipient() => target.hintedTransport?.isEmail ?? false,
    _ => false,
  };

  ComposerRecipient withIncluded(bool included) => copyWith(included: included);

  bool matchesComposeAddress(Contact other) =>
      sameNormalizedAddressValue(target.composeAddress, other.composeAddress);

  ComposerRecipient withTarget(Contact target) => copyWith(target: target);

  ComposerRecipient copyWith({
    Contact? target,
    ComposerRecipientKey? recipientKey,
    bool? included,
    bool? pinned,
    bool? available,
  }) => ComposerRecipient(
    target: target ?? this.target,
    recipientKey: recipientKey ?? this.recipientKey,
    included: included ?? this.included,
    pinned: pinned ?? this.pinned,
    available: available ?? this.available,
    isRosterRoom: isRosterRoom,
  );

  @override
  List<Object?> get props => [
    target,
    recipientKey,
    included,
    pinned,
    available,
    isRosterRoom,
  ];
}

extension ResolvedDraftRecipientComposer on ResolvedDraftRecipient {
  ComposerRecipientKey get composerRecipientKey => ComposerRecipientKey(
    jsonEncode([
      recipient.transport?.wireValue,
      recipient.displayAddress.trim().toLowerCase(),
    ]),
  );

  ComposerRecipient toComposerRecipient() {
    final address = recipient.displayAddress;
    final destination = switch (recipient.transport) {
      final transport? => transport.validatedAddress(address),
      null => normalizeAddress(address),
    };
    final storedChat = chat;
    final boundChat =
        storedChat?.isXmppRoom == true ||
            (recipient.transport == MessageTransport.xmpp &&
                storedChat?.isAxichatWelcomeThread == true)
        ? storedChat
        : null;
    return ComposerRecipient(
      target: boundChat != null
          ? Contact.chat(chat: boundChat, transport: recipient.transport)
          : Contact.address(
              address: address,
              displayName: chat?.recipientSuggestionName,
              transport: recipient.transport,
            ),
      recipientKey: composerRecipientKey,
      isRosterRoom: availability == DraftRecipientAvailability.room,
      available:
          storedChat?.isXmppRoom != true &&
          !recipient.isUnresolvedAddressForTransport &&
          !hasXmppRecipientResource(address) &&
          destination != null &&
          !destination.isDeltaPlaceholderJid,
    );
  }
}

extension ResolvedDraftRecipientsComposer on Iterable<ResolvedDraftRecipient> {
  ({
    List<ComposerRecipient> recipients,
    Map<ComposerRecipientKey, DraftRecipientData> draftRecipients,
  })
  toComposerRecipientSnapshot() {
    final composerRecipients = <ComposerRecipient>[];
    final draftRecipients = <ComposerRecipientKey, DraftRecipientData>{};
    for (final resolved in this) {
      final key = resolved.composerRecipientKey;
      if (draftRecipients.containsKey(key)) continue;
      composerRecipients.add(resolved.toComposerRecipient());
      draftRecipients[key] = resolved.recipient;
    }
    return (
      recipients: List<ComposerRecipient>.unmodifiable(composerRecipients),
      draftRecipients:
          Map<ComposerRecipientKey, DraftRecipientData>.unmodifiable(
            draftRecipients,
          ),
    );
  }
}

final class SendIntentPartition {
  const SendIntentPartition({
    required this.xmpp,
    required this.email,
    required this.pending,
    required this.unresolved,
  });

  final List<XmppRecipientIntent> xmpp;
  final List<EmailRecipientIntent> email;
  final List<ComposerRecipient> pending;
  final List<ComposerRecipient> unresolved;

  bool get isSendable =>
      pending.isEmpty &&
      unresolved.isEmpty &&
      (xmpp.isNotEmpty || email.isNotEmpty);
}

extension ComposerRecipients on Iterable<ComposerRecipient> {
  ComposerRecipient? conflictingTransportRecipient(Contact target) {
    final method = target.configuredTransport;
    if (method == null) return null;
    return where(
      (recipient) =>
          recipient.matchesComposeAddress(target) &&
          recipient.target.configuredTransport != null &&
          recipient.target.configuredTransport != method,
    ).firstOrNull;
  }

  Set<MessageTransport> get includedTransports => {
    for (final recipient in this)
      if (recipient.included) ?recipient.target.configuredTransport,
  };

  bool get canSaveDraft => includedRecipients.every(
    (recipient) =>
        !recipient.isRoom &&
        !hasXmppRecipientResource(recipient.target.address),
  );

  bool get canSend =>
      isNotEmpty &&
      every(
        (recipient) =>
            recipient.available &&
            recipient.target.configuredTransport != null &&
            !hasXmppRecipientResource(recipient.target.address) &&
            recipient.target.composeAddress != null,
      );

  List<ComposerRecipient> get includedRecipients =>
      where((recipient) => recipient.included).toList(growable: false);

  SendIntentPartition get sendPartition {
    final xmpp = <XmppRecipientIntent>[];
    final email = <EmailRecipientIntent>[];
    final pending = <ComposerRecipient>[];
    final unresolved = <ComposerRecipient>[];
    for (final recipient in this) {
      switch (recipient.intent) {
        case final XmppRecipientIntent intent:
          xmpp.add(intent);
        case final EmailRecipientIntent intent:
          email.add(intent);
        case PendingTransportRecipient():
          pending.add(recipient);
        case UnresolvedRecipient():
          unresolved.add(recipient);
      }
    }
    return SendIntentPartition(
      xmpp: xmpp,
      email: email,
      pending: pending,
      unresolved: unresolved,
    );
  }

  bool get hasEmailRecipients =>
      any((recipient) => recipient.intent is EmailRecipientIntent);

  bool get hasXmppRecipients => any(
    (recipient) =>
        recipient.target.configuredTransport == MessageTransport.xmpp,
  );

  bool get hasEmailComposeHint =>
      any((recipient) => recipient.hasEmailComposeHint);

  int get emailComposeHintCount =>
      where((recipient) => recipient.hasEmailComposeHint).length;

  List<ComposerRecipient> get emailRecipients => where(
    (recipient) => recipient.intent is EmailRecipientIntent,
  ).toList(growable: false);

  List<ComposerRecipient> get xmppRecipients => where(
    (recipient) =>
        recipient.target.configuredTransport == MessageTransport.xmpp,
  ).toList(growable: false);

  String? sendFailureDetails(
    Map<ComposerRecipientKey, SendRecipientOutcome> outcomes,
    AppLocalizations l10n,
  ) {
    final selected = includedRecipients;
    final labels = <ComposerRecipientKey, String>{};
    final counts = <String, int>{};
    final addresses = <(String, String?)>{};
    final repeatedAddresses = <(String, String?)>{};
    for (final recipient in selected) {
      final name = recipient.target.localizedDisplayName(l10n);
      labels[recipient.recipientKey] = name;
      counts.update(name, (n) => n + 1, ifAbsent: () => 1);
      final destination = (name, recipient.target.composeAddress);
      if (!addresses.add(destination)) repeatedAddresses.add(destination);
    }
    String namesFor(SendRecipientOutcome outcome) => selected
        .where((recipient) => outcomes[recipient.recipientKey] == outcome)
        .map((recipient) {
          final name = labels[recipient.recipientKey]!;
          final address = recipient.target.composeAddress;
          if (counts[name] == 1 || address == null) return name;
          final label = l10n.calendarAlarmRecipientDisplay(name, address);
          final transport = recipient.target.configuredTransport;
          if (transport != null &&
              repeatedAddresses.contains((name, address))) {
            return '$label (${transport.protocolLabel(l10n)})';
          }
          return label;
        })
        .join(l10n.commonListSeparator);
    final failed = namesFor(SendRecipientOutcome.failed);
    final unknown = namesFor(SendRecipientOutcome.unknown);
    final unattempted = namesFor(SendRecipientOutcome.notAttempted);
    if (failed.isEmpty &&
        unknown.isEmpty &&
        (unattempted.isEmpty ||
            !outcomes.containsValue(SendRecipientOutcome.completed))) {
      return null;
    }
    return [
      if (failed.isNotEmpty) l10n.composerSendFailedTo(failed),
      if (unknown.isNotEmpty) l10n.composerSendUnconfirmedFor(unknown),
      if (unattempted.isNotEmpty) l10n.composerSendNotAttemptedFor(unattempted),
    ].join('\n');
  }

  List<String> get visibleRecipientAddresses => List<String>.unmodifiable(
    map((recipient) {
      final address = recipient.target.composeAddress;
      if (address == null) {
        throw StateError('The recipient has no valid address.');
      }
      return address;
    }),
  );

  List<String> get recipientTransportSignatures {
    final signatures = <String>[];
    for (final recipient in where((recipient) => recipient.included)) {
      final key = recipient.recipientKey.value.trim();
      final transport = recipient.target.configuredTransport;
      if (key.isEmpty || transport == null) {
        continue;
      }
      signatures.add('$key:${transport.wireValue}');
    }
    signatures.sort();
    return List<String>.unmodifiable(signatures);
  }

  List<DraftRecipientSelection> draftRecipientSelections({
    Map<ComposerRecipientKey, DraftRecipientData> authoritativeRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
    MessageTransport? preferredTransport,
  }) => draftRecipientSelectionsByKey(
    authoritativeRecipients: authoritativeRecipients,
    preferredTransport: preferredTransport,
  ).values.toList(growable: false);

  Map<ComposerRecipientKey, DraftRecipientSelection>
  draftRecipientSelectionsByKey({
    Map<ComposerRecipientKey, DraftRecipientData> authoritativeRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
    MessageTransport? preferredTransport,
  }) {
    final selections = <ComposerRecipientKey, DraftRecipientSelection>{};
    for (final recipient in includedRecipients) {
      final stored = authoritativeRecipients[recipient.recipientKey];
      final role = stored == null ? 'to' : stored.role;
      final chat = recipient.target.chat;
      if (chat != null) {
        selections[recipient.recipientKey] = DraftRecipientSelection.chat(
          chatId: chat.chatId,
          role: role,
          transport: recipient.target.configuredTransport,
          preferredTransport: preferredTransport,
        );
        continue;
      }
      if (stored != null &&
          (!recipient.available ||
              ((stored.kind == DraftRecipientKind.xmpp ||
                      stored.kind == DraftRecipientKind.email) &&
                  stored.transport == recipient.target.configuredTransport &&
                  sameNormalizedAddressValue(
                    stored.displayAddress,
                    recipient.target.composeAddress,
                  )))) {
        selections[recipient.recipientKey] = DraftRecipientSelection.portable(
          recipient: stored.copyWith(preferredTransport: preferredTransport),
        );
        continue;
      }
      final address = recipient.target.composeAddress;
      if (address == null) {
        throw const FormatException('Draft recipient has no valid address.');
      }
      selections[recipient.recipientKey] = DraftRecipientSelection.portable(
        recipient: DraftRecipientData.address(
          address: address,
          role: role,
          transport: recipient.target.configuredTransport,
          preferredTransport: preferredTransport,
        ),
      );
    }
    return Map.unmodifiable(selections);
  }

  List<String> get recipientKeys {
    final resolved = <String>{};
    for (final recipient in this) {
      final recipientKey = recipient.recipientKey.value.trim();
      if (recipientKey.isNotEmpty) {
        resolved.add(recipientKey);
      }
    }
    return resolved.toList(growable: false);
  }

  bool shouldFanOut(Chat chat) {
    final recipients = toList(growable: false);
    if (recipients.isEmpty) {
      return false;
    }
    if (recipients.length == 1 &&
        recipients.single.target.matchesChatId(chat.chatId)) {
      return false;
    }
    return true;
  }
}
