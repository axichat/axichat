// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'blocklist_cubit.dart';

extension ChatBlockAccountLabel on Chat {
  String? blockAccountLabel(String? principalJid, AppLocalizations l10n) {
    final account = accountJid;
    if (account == null || principalJid == null) return null;
    final label = l10n.chatsAccountLabel(account);
    return account == principalJid
        ? label
        : '$label · ${defaultTransport.menuLabel(l10n)}';
  }
}

class BlocklistEntry {
  const BlocklistEntry({
    required this.address,
    required this.blockedAt,
    required this.transport,
    this.accountJid,
    this.canUnblock = true,
  });

  final bool canUnblock;
  final String address;
  final DateTime blockedAt;
  final MessageTransport transport;
  final String? accountJid;

  bool get isGlobalEmailBlock => isEmail && accountJid == null;

  bool get isXmppDomainBlock {
    if (!isXmpp) return false;
    final jid = normalizedBlockJid(address);
    return jid != null && jid.local.isEmpty && jid.resource.isEmpty;
  }

  String? chatManagementReason(AppLocalizations l10n) {
    if (isGlobalEmailBlock) return l10n.emailGlobalBlockManagement;
    if (isXmppDomainBlock) return l10n.xmppDomainBlockManagement(address);
    return null;
  }

  bool isPrincipalAddressRule(String? principal) =>
      principal != null &&
      accountJid == principal &&
      validatedAccountAddress(address) == address &&
      validatedEmailAddress(address) == address;

  bool get isEmail => transport.isEmail;

  bool get isXmpp => transport.isXmpp;

  bool matchesAddress(String? address) {
    return BlocklistOperation(
      type: BlocklistOperationType.block,
      address: this.address,
      transport: transport,
    ).matches(address: address, transport: transport);
  }
}

class BlocklistAddressEntry {
  const BlocklistAddressEntry({
    required this.address,
    required this.blockedAt,
    required this.entries,
    this.accountLabel,
  });

  final String address;
  final DateTime blockedAt;
  final List<BlocklistEntry> entries;
  final String? accountLabel;

  bool get canUnblock => entries.every((entry) => entry.canUnblock);
  bool get hasEmail => entries.any((entry) => entry.isEmail);

  bool get hasXmpp => entries.any((entry) => entry.isXmpp);

  bool matchesAddress(String? address) {
    return entries.any((entry) => entry.matchesAddress(address));
  }
}

final class BlockAccountChoice {
  const BlockAccountChoice(
    this.address,
    this.transports, {
    this.linkedTransport,
  });
  final String address;
  final Map<MessageTransport, ConversationAccountChoice> transports;
  final MessageTransport? linkedTransport;

  (String, MessageTransport?) get key => (address, linkedTransport);

  Iterable<BlocklistTarget> targets(String peer) => [
    for (final transport in transports.keys)
      BlocklistTarget(
        address: peer,
        transport: transport,
        xmppAccountJid: transport.isXmpp ? address : null,
        mailbox: transport.isEmail ? address : null,
      ),
  ];

  String label(AppLocalizations l10n) => linkedTransport == null
      ? address
      : [address, linkedTransport!.menuLabel(l10n)].join(' · ');
}

final class BlocklistTarget extends Equatable {
  const BlocklistTarget({
    required this.address,
    required this.transport,
    this.mailbox,
    this.xmppAccountJid,
  });

  final String? mailbox;
  final String? xmppAccountJid;

  String? get accountAddress => transport.isEmail ? mailbox : xmppAccountJid;

  bool get isOwnXmppAddress =>
      transport.isXmpp && sameBareAddress(xmppAccountJid, address);

  bool get acceptsAddress =>
      !isOwnXmppAddress &&
      switch (transport) {
        MessageTransport.xmpp => transport.acceptsRecipientAddress(address),
        MessageTransport.email =>
          anti_abuse.EmailBlockRule.forMailbox(mailbox, address) != null,
      };

  BlocklistEntry? coveringEntry(Iterable<BlocklistEntry> entries) {
    late final xmppRules = matchingXmppBlockRules(address);
    for (final entry in entries) {
      if (transport != entry.transport) continue;
      if (transport.isEmail) {
        if ((entry.isGlobalEmailBlock ||
                sameNormalizedAddressValue(mailbox, entry.accountJid)) &&
            sameNormalizedAddressValue(address, entry.address)) {
          return entry;
        }
      } else if (sameBareAddress(xmppAccountJid, entry.accountJid) &&
          xmppRules.contains(normalizedBlockJid(entry.address)?.toString())) {
        return entry;
      }
    }
    return null;
  }

  String get emailRuleId {
    if (mailbox == null) return address;
    final rule = anti_abuse.EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) throw const EmailServiceMissingAddressException();
    return rule.id;
  }

  final String address;
  final MessageTransport transport;

  bool matches({String? address, MessageTransport? transport}) {
    if (transport != null && this.transport != transport) {
      return false;
    }
    return _normalizedBlocklistOperationAddress(address, this.transport) ==
        _normalizedBlocklistOperationAddress(this.address, this.transport);
  }

  @override
  List<Object?> get props => [address, transport, mailbox, xmppAccountJid];
}

extension BlocklistTargetFailures on Map<BlocklistTarget, BlocklistNotice> {
  String describe(AppLocalizations l10n) => [
    for (final result in entries)
      [
        result.key.address,
        ?result.key.accountAddress,
        result.key.transport.menuLabel(l10n),
        result.value.emailProjectionPending
            ? l10n.emailBlockProjectionPending
            : result.value.resolve(l10n),
      ].join(' · '),
  ].join('\n');
}

enum BlocklistOperationType {
  block,
  blockMany,
  blockContact,
  unblock,
  unblockContact,
  unblockAll,
}

final class BlocklistOperation extends Equatable {
  const BlocklistOperation({
    required this.type,
    this.address,
    this.transport,
    this.targets = const <BlocklistTarget>[],
    this.chatIds = const [],
    this.failures = const {},
    this.reportReason,
    this.xmppAccountJid,
  });

  const BlocklistOperation.block({
    required String address,
    required MessageTransport transport,
  }) : this(
         type: BlocklistOperationType.block,
         address: address,
         transport: transport,
       );

  const BlocklistOperation.blockContact({
    required String address,
    List<BlocklistTarget> targets = const [],
  }) : this(
         type: BlocklistOperationType.blockContact,
         address: address,
         targets: targets,
       );

  const BlocklistOperation.unblock({
    required String address,
    required MessageTransport transport,
    String? xmppAccountJid,
  }) : this(
         type: BlocklistOperationType.unblock,
         address: address,
         transport: transport,
         xmppAccountJid: xmppAccountJid,
       );

  const BlocklistOperation.unblockContact({
    required String address,
    List<BlocklistTarget> targets = const [],
  }) : this(
         type: BlocklistOperationType.unblockContact,
         address: address,
         targets: targets,
       );

  const BlocklistOperation.unblockAll()
    : this(type: BlocklistOperationType.unblockAll);

  final BlocklistOperationType type;
  final String? address;
  final MessageTransport? transport;
  final List<BlocklistTarget> targets;
  final List<String> chatIds;
  final Map<BlocklistTarget, BlocklistNotice> failures;
  final SpamReportReason? reportReason;
  final String? xmppAccountJid;

  bool get isBlock =>
      type == BlocklistOperationType.block ||
      type == BlocklistOperationType.blockMany ||
      type == BlocklistOperationType.blockContact;

  bool get isUnblock =>
      type == BlocklistOperationType.unblock ||
      type == BlocklistOperationType.unblockContact ||
      type == BlocklistOperationType.unblockAll;

  bool get isUnblockAll => type == BlocklistOperationType.unblockAll;

  bool matches({
    String? address,
    MessageTransport? transport,
    BlocklistOperationType? type,
  }) {
    if (type != null && this.type != type) {
      return false;
    }
    if (isUnblockAll) {
      return true;
    }
    if (targets.isNotEmpty) {
      return targets.any(
        (target) => target.matches(address: address, transport: transport),
      );
    }
    final operationTransport = this.transport;
    if (operationTransport != null &&
        transport != null &&
        operationTransport != transport) {
      return false;
    }
    final operationAddress = _normalizedBlocklistOperationAddress(
      this.address,
      operationTransport ?? transport,
    );
    final targetAddress = _normalizedBlocklistOperationAddress(
      address,
      transport ?? operationTransport,
    );
    if (operationAddress == null ||
        targetAddress == null ||
        operationAddress != targetAddress) {
      return false;
    }
    return true;
  }

  @override
  List<Object?> get props => [
    type,
    address,
    transport,
    targets,
    chatIds,
    failures,
    reportReason,
    xmppAccountJid,
  ];
}

String? _normalizedBlocklistOperationAddress(
  String? address,
  MessageTransport? transport,
) {
  if (transport?.isEmail == true) {
    return normalizedAddressValue(address);
  }
  if (transport?.isXmpp == true) {
    return normalizedAddressKey(address);
  }
  return normalizedAddressKey(address) ?? normalizedAddressValue(address);
}

sealed class BlocklistState extends Equatable {
  const BlocklistState({
    this.items,
    this.visibleItems,
    this.emailRuleIds,
    this.candidateChats = const <Chat>[],
  });

  final List<BlocklistEntry>? items;
  final List<BlocklistEntry>? visibleItems;
  final Set<String>? emailRuleIds;
  final List<Chat> candidateChats;

  bool? blocksEmailContent(Chat? chat, Message message) {
    final rule = chat?.emailContentBlockRule(message);
    final rules = emailRuleIds;
    if (rule == null || rules == null) return null;
    return rules.contains(rule.id) || rules.contains(rule.sender);
  }

  BlocklistEntry? entryForConversation(Chat chat) => blocklistEntryForChat(
    chat: chat,
    entries: items ?? const [],
    canManageBlock: true,
  );

  bool isUpdatingConversation(Chat chat) => switch (this) {
    BlocklistLoading(:final operation) when operation.targets.isNotEmpty =>
      operation.targets.any(
        (target) =>
            target.matches(
              address: chat.peerJid,
              transport: chat.defaultTransport,
            ) &&
            target.accountAddress == chat.accountJid,
      ),
    BlocklistLoading(:final operation) when operation.chatIds.isNotEmpty =>
      operation.chatIds.contains(chat.chatId),
    BlocklistLoading(:final operation) when operation.xmppAccountJid != null =>
      operation.xmppAccountJid == chat.accountJid &&
          chat.defaultTransport.isXmpp &&
          operation.address == chat.peerJid,
    BlocklistLoading(:final operation) => operation.matches(
      address: chat.peerJid,
      transport: chat.defaultTransport,
    ),
    _ => false,
  };

  bool isUpdatingEntry(BlocklistAddressEntry entry) => switch (this) {
    BlocklistLoading(:final operation) when operation.isUnblockAll => true,
    BlocklistLoading(:final operation) when operation.targets.isNotEmpty =>
      entry.entries.any(
        (item) => operation.targets.any(
          (target) =>
              target.matches(
                address: item.address,
                transport: item.transport,
              ) &&
              target.accountAddress == item.accountJid,
        ),
      ),
    BlocklistLoading(:final operation) when operation.xmppAccountJid != null =>
      entry.entries.any(
        (item) =>
            item.accountJid == operation.xmppAccountJid &&
            item.address == operation.address,
      ),
    BlocklistLoading(:final operation) =>
      entry.accountLabel == null && operation.matches(address: entry.address),
    _ => false,
  };

  bool get hasUnavailableBlock =>
      items?.any((entry) => !entry.canUnblock) == true;

  bool canManageBlockForChat(String chatId) =>
      candidateChats.any((chat) => chat.chatId == chatId);

  @override
  List<Object?> get props => [
    items,
    visibleItems,
    candidateChats,
    emailRuleIds,
  ];
}

List<BlocklistAddressEntry> groupBlocklistEntries(
  Iterable<BlocklistEntry> entries, {
  required String? principalJid,
}) {
  final groups = <(MessageTransport?, String?, String), List<BlocklistEntry>>{};
  for (final entry in entries) {
    final key = entry.isXmpp
        ? entry.address
        : entry.address.trim().toLowerCase();
    if (key.isEmpty) {
      continue;
    }
    groups
        .putIfAbsent((
          entry.isPrincipalAddressRule(principalJid) ? null : entry.transport,
          entry.accountJid,
          key,
        ), () => [])
        .add(entry);
  }
  final grouped = <BlocklistAddressEntry>[
    for (final item in groups.entries)
      BlocklistAddressEntry(
        address: item.value.first.address,
        accountLabel:
            item.key.$2 == principalJid &&
                item.value.any((entry) => entry.isXmpp)
            ? null
            : item.key.$2,
        blockedAt: item.value
            .map((entry) => entry.blockedAt)
            .reduce((a, b) => a.isAfter(b) ? a : b),
        entries: List<BlocklistEntry>.unmodifiable(item.value),
      ),
  ];
  return grouped;
}

List<BlocklistEntry> blocklistEntriesForAddress({
  required String address,
  required Iterable<BlocklistEntry> entries,
  required String? principalJid,
  bool includeXmppDomain = false,
}) {
  final rules = includeXmppDomain
      ? matchingXmppBlockRules(address)
      : const <String>{};
  return entries
      .where(
        (entry) =>
            (entry.isEmail ||
                sameBareAddress(entry.accountJid, principalJid)) &&
            (entry.matchesAddress(address) ||
                (entry.isXmppDomainBlock &&
                    rules.contains(normalizedBlockJid(entry.address)?.domain))),
      )
      .toList(growable: false);
}

BlocklistEntry? blocklistEntryForChat({
  required Chat chat,
  required Iterable<BlocklistEntry> entries,
  required bool canManageBlock,
}) {
  if (chat.type != ChatType.chat ||
      chat.isDetachedArchive ||
      (chat.defaultTransport.isEmail && !canManageBlock)) {
    return null;
  }
  if (chat.defaultTransport.isEmail) {
    final normalizedCandidate = normalizedAddressValue(chat.peerJid);
    if (normalizedCandidate == null || normalizedCandidate.isEmpty) {
      return null;
    }
    BlocklistEntry? scoped;
    for (final entry in entries) {
      if (!entry.isEmail ||
          normalizedAddressValue(entry.address) != normalizedCandidate) {
        continue;
      }
      if (entry.isGlobalEmailBlock) return entry;
      if (sameNormalizedAddressValue(entry.accountJid, chat.accountJid)) {
        scoped = entry;
      }
    }
    return scoped;
  }
  final peer = validatedBareAddress(chat.peerJid);
  if (peer == null ||
      chat.accountJid == null ||
      sameBareAddress(peer, chat.accountJid)) {
    return null;
  }
  final rules = matchingXmppBlockRules(peer);
  BlocklistEntry? direct;
  for (final entry in entries) {
    if (entry.isXmpp &&
        entry.accountJid == chat.accountJid &&
        rules.contains(normalizedBlockJid(entry.address)?.toString())) {
      if (entry.isXmppDomainBlock) return entry;
      direct = entry;
    }
  }
  return direct;
}

enum BlocklistNoticeType {
  accountUnavailable,
  globalEmailRule,
  xmppDomainRule,
  localSaveFailed,
  emailRuleChanged,
  changeUnconfirmed,
  invalidJid,
  blockFailed,
  blockMultipleFailed,
  unblockFailed,
  blocked,
  blockedMultiple,
  unblocked,
  blockUnsupported,
  unblockUnsupported,
  unblockAllFailed,
  unblockAllSuccess,
}

final class BlocklistNotice extends Equatable {
  const BlocklistNotice(
    this.type, {
    this.address,
    this.count,
    this.removedEmailRule,
    this.remainingEmailScopes = const [],
    this.emailProjectionPending = false,
  });

  bool get canRetry => switch (type) {
    BlocklistNoticeType.emailRuleChanged ||
    BlocklistNoticeType.invalidJid ||
    BlocklistNoticeType.globalEmailRule ||
    BlocklistNoticeType.xmppDomainRule => false,
    _ => true,
  };

  final BlocklistNoticeType type;
  final bool emailProjectionPending;
  final String? address;
  final int? count;
  final BlocklistTarget? removedEmailRule;
  final List<String?> remainingEmailScopes;

  @override
  List<Object?> get props => [
    type,
    address,
    count,
    emailProjectionPending,
    removedEmailRule,
    remainingEmailScopes,
  ];
}

final class BlocklistAvailable extends BlocklistState {
  const BlocklistAvailable({
    required super.items,
    required super.visibleItems,
    super.candidateChats,
    super.emailRuleIds,
  });
}

final class BlocklistLoading extends BlocklistState {
  const BlocklistLoading({
    required this.sessionEpoch,
    required this.operation,
    super.items,
    super.visibleItems,
    super.candidateChats,
    super.emailRuleIds,
  });

  final int sessionEpoch;
  final BlocklistOperation operation;

  String? get jid => operation.address;

  @override
  List<Object?> get props => [...super.props, operation, sessionEpoch];
}

final class BlocklistSuccess extends BlocklistState {
  const BlocklistSuccess(
    this.notice, {
    this.operation,
    super.items,
    super.visibleItems,
    super.candidateChats,
    super.emailRuleIds,
  });

  final BlocklistNotice notice;
  final BlocklistOperation? operation;

  @override
  List<Object?> get props => [...super.props, notice, operation];
}

final class BlocklistFailure extends BlocklistState {
  const BlocklistFailure(
    this.notice, {
    this.operation,
    super.items,
    super.visibleItems,
    super.candidateChats,
    super.emailRuleIds,
  });

  final BlocklistNotice notice;
  final BlocklistOperation? operation;

  @override
  List<Object?> get props => [...super.props, notice, operation];
}
