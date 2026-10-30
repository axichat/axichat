// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';

const int composeRecipientLimit = 12;

extension type const ComposerRecipientKey(String value) {
  bool get isEmpty => value.isEmpty;
}

enum SendRecipientOutcome { completed, failed, notAttempted }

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
  int maxRecipients = composeRecipientLimit,
  String? forceEmailDomain,
}) {
  if (recipients.any((recipient) => recipient.key == target.key)) {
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
    required this.shareSignatureEnabled,
    required this.recipientKey,
    this.sourceChatId,
    this.nativeID,
  });

  final String address;
  final String displayName;
  final bool shareSignatureEnabled;
  final ComposerRecipientKey recipientKey;
  final String? sourceChatId;
  final String? nativeID;

  @override
  List<Object?> get props => [
    address,
    displayName,
    shareSignatureEnabled,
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

extension ChatRecipientSuggestions on Iterable<Chat> {
  List<Contact> recipientSuggestionContacts({
    required bool allowAddressTargets,
    required bool shareSignatureEnabled,
  }) {
    final targets = <String, Contact>{};
    for (final chat in this) {
      if (!allowAddressTargets || chat.type != ChatType.chat) {
        targets['chat:${chat.chatId}'] = Contact.chat(
          chat: chat,
          shareSignatureEnabled:
              chat.shareSignatureEnabled ?? shareSignatureEnabled,
        );
        continue;
      }
      final peer = validatedBareAddress(chat.peerJid);
      final key = normalizedAddressKey(peer);
      if (peer == null || key == null) continue;
      final existing = targets[key];
      if (existing != null) {
        if (chat.defaultTransport.isXmpp) {
          targets[key] = existing.withTransport(MessageTransport.xmpp);
        }
        continue;
      }
      targets[key] = Contact.address(
        address: peer,
        displayName: chat.displayName,
        shareSignatureEnabled: shareSignatureEnabled,
        transport: chat.defaultTransport,
      );
    }
    return targets.values.toList(growable: false);
  }
}

class ComposerRecipient extends Equatable {
  ComposerRecipient({
    required this.target,
    ComposerRecipientKey? recipientKey,
    this.included = true,
    this.pinned = false,
    this.available = true,
  }) : recipientKey = recipientKey ?? ComposerRecipientKey(target.key);

  final Contact target;
  final ComposerRecipientKey recipientKey;
  final bool included;
  final bool pinned;
  final bool available;

  String get key => recipientKey.value;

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
      displayName: target.displayName,
      shareSignatureEnabled: target.shareSignatureEnabled,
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

  ComposerRecipient withTarget(Contact target) => copyWith(target: target);

  ComposerRecipient withShareSignatureDefault(bool enabled) {
    final resolvedChat = target.chat;
    if (resolvedChat != null) {
      return withTarget(
        Contact.chat(
          chat: resolvedChat,
          shareSignatureEnabled: resolvedChat.shareSignatureEnabled ?? enabled,
          transport: target.configuredTransport,
        ),
      );
    }
    final address = target.resolvedAddress;
    if (address == null) {
      throw StateError('The recipient has no address.');
    }
    return withTarget(
      Contact.address(
        nativeID: target.nativeID,
        address: address,
        displayName: target.providedDisplayName,
        shareSignatureEnabled: enabled,
        transport: target.transport,
      ),
    );
  }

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
  );

  @override
  List<Object?> get props => [
    target,
    recipientKey,
    included,
    pinned,
    available,
  ];
}

extension ResolvedDraftRecipientComposer on ResolvedDraftRecipient {
  ComposerRecipientKey get composerRecipientKey {
    final resolvedChat = chat;
    if (resolvedChat != null) {
      return ComposerRecipientKey(resolvedChat.chatId);
    }
    if (recipient.kind == DraftRecipientKind.xmpp) {
      final accountJid = recipient.accountJid;
      final peerJid = recipient.peerJid;
      if (accountJid == null || peerJid == null) {
        throw StateError('The XMPP draft recipient identity is incomplete.');
      }
      return ComposerRecipientKey(
        'draft-xmpp:${jsonEncode(<String>[accountJid, peerJid])}',
      );
    }
    if (recipient.kind == DraftRecipientKind.email) {
      final accountAddress = recipient.accountAddress;
      final peerAddress = recipient.peerAddress;
      if (accountAddress == null || peerAddress == null) {
        throw StateError('The email draft recipient identity is incomplete.');
      }
      return ComposerRecipientKey(
        'draft-email:${jsonEncode(<String>[accountAddress, peerAddress])}',
      );
    }
    return ComposerRecipientKey(recipient.displayAddress);
  }

  ComposerRecipient toComposerRecipient({required bool shareSignatureEnabled}) {
    final resolvedChat = chat;
    final target = resolvedChat == null
        ? Contact.address(
            address: recipient.displayAddress,
            shareSignatureEnabled: shareSignatureEnabled,
            transport: recipient.transport,
          )
        : Contact.chat(
            chat: resolvedChat,
            shareSignatureEnabled:
                resolvedChat.shareSignatureEnabled ?? shareSignatureEnabled,
            transport: recipient.transport,
          );
    return ComposerRecipient(
      target: target,
      recipientKey: composerRecipientKey,
      available: isAvailable,
    );
  }
}

extension ResolvedDraftRecipientsComposer on Iterable<ResolvedDraftRecipient> {
  ({
    List<ComposerRecipient> recipients,
    Map<ComposerRecipientKey, DraftRecipientData> draftRecipients,
  })
  toComposerRecipientSnapshot({required bool shareSignatureEnabled}) {
    final composerRecipients = <ComposerRecipient>[];
    final draftRecipients = <ComposerRecipientKey, DraftRecipientData>{};
    for (final resolved in this) {
      final key = resolved.composerRecipientKey;
      composerRecipients.add(
        resolved.toComposerRecipient(
          shareSignatureEnabled: shareSignatureEnabled,
        ),
      );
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
  String? get sendingAccountAddress {
    String? account;
    for (final recipient in this) {
      final candidate = normalizedBareAddressValue(
        recipient.target.chat?.accountJid,
      );
      if (candidate == null || (account != null && account != candidate)) {
        return null;
      }
      account = candidate;
    }
    return account;
  }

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

  bool get hasXmppRecipients =>
      any((recipient) => recipient.intent is XmppRecipientIntent);

  bool get hasEmailComposeHint =>
      any((recipient) => recipient.hasEmailComposeHint);

  int get emailComposeHintCount =>
      where((recipient) => recipient.hasEmailComposeHint).length;

  List<ComposerRecipient> get emailRecipients => where(
    (recipient) => recipient.intent is EmailRecipientIntent,
  ).toList(growable: false);

  List<ComposerRecipient> get xmppRecipients => where(
    (recipient) => recipient.intent is XmppRecipientIntent,
  ).toList(growable: false);

  List<String> get visibleRecipientAddresses {
    final addresses = <String>[];
    for (final recipient in this) {
      switch (recipient.intent) {
        case final XmppRecipientIntent intent:
          final chat = recipient.target.chat;
          final peerJid = validatedBareAddress(chat?.peerJid);
          if (chat == null || chat.chatId != intent.chatId || peerJid == null) {
            throw StateError(
              'The selected XMPP chat has no valid protocol peer.',
            );
          }
          addresses.add(peerJid);
        case final EmailRecipientIntent intent:
          addresses.add(intent.address);
        case PendingTransportRecipient() || UnresolvedRecipient():
          break;
      }
    }
    return List<String>.unmodifiable(addresses);
  }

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
  }) => draftRecipientSelectionsByKey(
    authoritativeRecipients: authoritativeRecipients,
  ).values.toList(growable: false);

  List<DraftRecipientSelection> standaloneDraftRecipientSelections({
    Map<ComposerRecipientKey, DraftRecipientData> authoritativeRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
  }) {
    final selections = <DraftRecipientSelection>[];
    for (final recipient in includedRecipients) {
      final chat = recipient.target.chat;
      if (recipient.pinned || (chat != null && chat.type != ChatType.chat)) {
        selections.addAll(
          [recipient].draftRecipientSelections(
            authoritativeRecipients: authoritativeRecipients,
          ),
        );
        continue;
      }
      final address = chat == null ? recipient.target.address : chat.peerJid;
      if (address == null || validatedBareAddress(address) == null) {
        throw const FormatException(
          'Draft recipient has no valid peer address.',
        );
      }
      final stored = authoritativeRecipients[recipient.recipientKey];
      selections.add(
        DraftRecipientSelection.portable(
          recipient: DraftRecipientData.address(
            address: address,
            role: stored == null ? 'to' : stored.role,
            transport: recipient.target.configuredTransport,
          ),
        ),
      );
    }
    return selections;
  }

  Map<ComposerRecipientKey, DraftRecipientSelection>
  draftRecipientSelectionsByKey({
    Map<ComposerRecipientKey, DraftRecipientData> authoritativeRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
  }) {
    final selections = <ComposerRecipientKey, DraftRecipientSelection>{};
    final selectedKeys = <String>{};
    for (final recipient in where((recipient) => recipient.included)) {
      final authoritativeRecipient =
          authoritativeRecipients[recipient.recipientKey];
      final role = switch (authoritativeRecipient?.role.trim()) {
        final value? when value.isNotEmpty => value,
        _ => 'to',
      };
      final chatId = recipient.target.chatId;
      if (chatId != null && chatId.isNotEmpty) {
        if (selectedKeys.add('chat:$chatId')) {
          selections[recipient.recipientKey] = DraftRecipientSelection.chat(
            chatId: chatId,
            role: role,
            transport: recipient.target.configuredTransport,
          );
        }
        continue;
      }
      if (authoritativeRecipient != null &&
          authoritativeRecipient.kind != DraftRecipientKind.legacy) {
        final portableKey = jsonEncode(authoritativeRecipient.toJson());
        if (selectedKeys.add('portable:$portableKey')) {
          selections[recipient.recipientKey] = DraftRecipientSelection.portable(
            recipient: authoritativeRecipient,
          );
        }
        continue;
      }
      final address = recipient.target.normalizedOrResolvedAddress;
      final addressKey = normalizedAddressKey(address);
      if (address == null || addressKey == null) {
        continue;
      }
      if (selectedKeys.add('address:$addressKey')) {
        selections[recipient.recipientKey] = DraftRecipientSelection.portable(
          recipient: DraftRecipientData.address(
            address: address,
            role: role,
            transport: recipient.target.configuredTransport,
          ),
        );
      }
    }
    return Map<ComposerRecipientKey, DraftRecipientSelection>.unmodifiable(
      selections,
    );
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
