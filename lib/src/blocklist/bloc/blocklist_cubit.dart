// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:async/async.dart';

import 'package:axichat/src/common/anti_abuse_sync.dart' as anti_abuse;
import 'package:axichat/src/common/bloc_cache.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'blocklist_state.dart';

extension BlocklistNoticeLocalization on BlocklistNotice {
  String resolve(AppLocalizations l10n) => switch (type) {
    BlocklistNoticeType.localSaveFailed => l10n.blocklistSaveFailed,
    BlocklistNoticeType.accountUnavailable => l10n.senderActionUnavailable,
    BlocklistNoticeType.changeUnconfirmed => l10n.blocklistChangeUnconfirmed,
    BlocklistNoticeType.globalEmailRule => l10n.emailGlobalBlockManagement,
    BlocklistNoticeType.xmppDomainRule => l10n.xmppDomainBlockManagement(
      address!,
    ),
    BlocklistNoticeType.emailRuleChanged => l10n.emailBlockRuleChanged,
    BlocklistNoticeType.invalidJid => l10n.blocklistInvalidJid,
    BlocklistNoticeType.blockFailed => l10n.blocklistBlockFailed(address ?? ''),
    BlocklistNoticeType.blockMultipleFailed =>
      l10n.blocklistBlockMultipleFailed(count ?? 0),
    BlocklistNoticeType.unblockFailed => l10n.blocklistUnblockFailed(
      address ?? '',
    ),
    BlocklistNoticeType.blocked => l10n.blocklistBlocked(address ?? ''),
    BlocklistNoticeType.blockedMultiple => l10n.blocklistBlockedMultiple(
      count ?? 0,
    ),
    BlocklistNoticeType.unblocked => _unblockedMessage(l10n),
    BlocklistNoticeType.blockUnsupported => l10n.blocklistBlockingUnsupported,
    BlocklistNoticeType.unblockUnsupported =>
      l10n.blocklistUnblockingUnsupported,
    BlocklistNoticeType.unblockAllFailed => l10n.blocklistUnblockAllFailed,
    BlocklistNoticeType.unblockAllSuccess => l10n.blocklistUnblockAllSuccess,
  };

  String _unblockedMessage(AppLocalizations l10n) {
    final rule = removedEmailRule;
    if (rule == null) return l10n.blocklistUnblocked(address ?? '');
    final scope = rule.mailbox ?? l10n.chatsAllAccounts;
    if (remainingEmailScopes.isEmpty) {
      return l10n.emailBlockRuleRemoved(rule.address, scope);
    }
    final remaining = remainingEmailScopes.contains(null)
        ? l10n.chatsAllAccounts
        : remainingEmailScopes.join(', ');
    return l10n.emailBlockRuleRemovedStillBlocked(
      rule.address,
      scope,
      remaining,
    );
  }
}

class BlocklistCubit extends Cubit<BlocklistState>
    with BlocCache<BlocklistState> {
  static const String blocklistItemsCacheKey = 'items';
  static const String blocklistVisibleItemsCacheKey = 'visibleItems';

  BlocklistCubit({
    required XmppService xmppService,
    EmailService? emailService,
    bool xmppEnabled = true,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       _xmppEnabled = xmppEnabled,
       super(const BlocklistAvailable(items: null, visibleItems: null)) {
    var observedEpoch = sessionEpoch;
    _databaseReloadSubscription = _xmppService.databaseReloadStream.listen((_) {
      if (observedEpoch != sessionEpoch) {
        observedEpoch = sessionEpoch;
        _xmppBlocklist = null;
        _emailBlocklist = null;
        emit(const BlocklistAvailable(items: null, visibleItems: null));
      }
    });
    _xmppBlocklistSubscription = _xmppService.accountBlocklistStream().listen(
      _handleXmppBlocklist,
    );
    _emailBlocklistSubscription = _xmppService.addressBlocklistStream().listen(
      _handleEmailBlocklist,
    );
    _addressBlockSyncSubscription = _xmppService.addressBlockSyncUpdateStream
        .listen(_handleAddressBlockSyncUpdate);
    _candidateChatsSubscription = _xmppService
        .blocklistCandidateChatsStream()
        .listen(_handleCandidateChats);
  }

  final XmppService _xmppService;
  EmailService? _emailService;
  bool _xmppEnabled;
  BlocklistOperation? _retryableOperation;
  Stream<void> get blockAccountChanges => StreamGroup.merge<void>([
    _xmppService.blockAccountChanges,
    _xmppService.connectivityStream.map<void>((_) {}),
    if (_emailService case final service?)
      service.externalAccountsStream.map<void>((_) {}),
  ]);

  String? get principalJid => _xmppService.myJid;

  List<({XmppPeerBlock entry, bool canUnblock})>? _xmppBlocklist;
  List<EmailBlocklistEntry>? _emailBlocklist;
  String _filterQuery = '';
  SearchSortOrder _filterSortOrder = SearchSortOrder.newestFirst;

  late final StreamSubscription<List<({XmppPeerBlock entry, bool canUnblock})>>
  _xmppBlocklistSubscription;
  late final StreamSubscription<List<EmailBlocklistEntry>>
  _emailBlocklistSubscription;
  late final StreamSubscription<anti_abuse.AddressBlockSyncUpdate>
  _addressBlockSyncSubscription;
  late final StreamSubscription<List<Chat>> _candidateChatsSubscription;
  late final StreamSubscription<void> _databaseReloadSubscription;

  @override
  void onChange(Change<BlocklistState> change) {
    super.onChange(change);
    final next = change.nextState;
    if (next is BlocklistAvailable || next.items != null) {
      cache[blocklistItemsCacheKey] = next.items;
    }
    if (next is BlocklistAvailable || next.visibleItems != null) {
      cache[blocklistVisibleItemsCacheKey] = next.visibleItems;
    }
  }

  @override
  Future<void> close() async {
    await _databaseReloadSubscription.cancel();
    await _xmppBlocklistSubscription.cancel();
    await _emailBlocklistSubscription.cancel();
    await _addressBlockSyncSubscription.cancel();
    await _candidateChatsSubscription.cancel();
    return super.close();
  }

  void updateEmailService(EmailService? emailService, {bool? xmppEnabled}) {
    if (xmppEnabled != null) _xmppEnabled = xmppEnabled;
    _emailService = emailService;
  }

  Future<List<BlockAccountChoice>> accountChoices() async {
    final epoch = sessionEpoch;
    final principal = validatedAccountAddress(principalJid);
    if (principal == null) return const [];
    final service = _emailService;
    final choices = <BlockAccountChoice>[];
    final principalSides = <MessageTransport, ConversationAccountChoice>{};
    for (final transport in MessageTransport.values) {
      if (transport.isXmpp ? !_xmppEnabled : service == null) continue;
      final accounts = transport.isXmpp
          ? await _xmppService.xmppConversationAccountChoices()
          : await service!.emailConversationAccountChoices();
      if (epoch != sessionEpoch) return const [];
      principalSides[transport] = ConversationAccountChoice(
        address: principal,
        unavailableReason: ConversationAccountUnavailableReason.unavailable,
      );
      if (transport.isEmail &&
          !sameNormalizedAddressValue(
            service?.activeAccount?.address,
            principal,
          )) {
        continue;
      }
      for (final account in accounts) {
        final choice = _blockAccountChoice(account, transport);
        if (account.address == principal) {
          principalSides[transport] = choice;
        } else {
          choices.add(
            BlockAccountChoice(account.address, {
              transport: choice,
            }, linkedTransport: transport),
          );
        }
      }
    }
    return [
      if (principalSides.isNotEmpty)
        BlockAccountChoice(principal, principalSides),
      ...choices,
    ];
  }

  ConversationAccountChoice _blockAccountChoice(
    ConversationAccountChoice account,
    MessageTransport transport,
  ) => ConversationAccountChoice.forRecipients(
    address: account.address,
    requiredTransports: {transport},
    forSending: false,
    email: transport.isEmail ? account : null,
    xmpp: transport.isXmpp ? account : null,
  );

  List<BlocklistTarget> _accountTargets(BlocklistTarget target) {
    final owner = target.accountAddress;
    if (owner == null || owner != principalJid || !target.acceptsAddress) {
      return [target];
    }
    return [
      if (_xmppEnabled)
        BlocklistTarget(
          address: target.address,
          transport: MessageTransport.xmpp,
          xmppAccountJid: owner,
        ),
      if (_emailService != null)
        BlocklistTarget(
          address: target.address,
          transport: MessageTransport.email,
          mailbox: owner,
        ),
    ].where((side) => side.acceptsAddress).toList();
  }

  Future<void> block({
    required String address,
    required MessageTransport transport,
    String? mailbox,
    SpamReportReason? reportReason,
  }) async {
    if (state is BlocklistLoading) return;
    final target = BlocklistTarget(
      address: _normalizeOperationAddress(
        address: address,
        transport: transport,
      ),
      transport: transport,
      mailbox: mailbox,
      xmppAccountJid: transport.isXmpp ? principalJid : null,
    );
    await _changeTargets(
      operation: BlocklistOperation(
        type: BlocklistOperationType.block,
        address: target.address,
        targets: _accountTargets(target),
        reportReason: reportReason,
      ),
      expectedSessionEpoch: sessionEpoch,
    );
  }

  Future<void> blockRosterPeer({
    required String accountJid,
    required String peerJid,
    SpamReportReason? reportReason,
  }) async {
    if (state is BlocklistLoading) return;
    await _changeTargets(
      operation: BlocklistOperation(
        type: BlocklistOperationType.block,
        address: peerJid,
        targets: [
          BlocklistTarget(
            address: peerJid,
            transport: MessageTransport.xmpp,
            xmppAccountJid: accountJid,
          ),
        ],
        reportReason: reportReason,
      ),
      expectedSessionEpoch: sessionEpoch,
    );
  }

  Future<void> setConversationBlocked({
    required String chatId,
    required bool blocked,
  }) async {
    if (state is BlocklistLoading) return;
    final epoch = sessionEpoch;
    var operation = BlocklistOperation(
      type: blocked
          ? BlocklistOperationType.block
          : BlocklistOperationType.unblock,
      chatIds: [chatId],
    );
    _emitLoading(operation: operation);
    try {
      final chat = await _xmppService.loadChat(chatId);
      if (epoch != sessionEpoch) return;
      if (chat == null || !_xmppService.canManageChatBlock(chat)) {
        throw XmppBlockUnavailableException();
      }
      final address = chat.defaultTransport.isEmail
          ? validatedEmailAddress(chat.peerJid)
          : validatedBareAddress(chat.peerJid);
      if (address == null ||
          (chat.defaultTransport.isEmail && !address.isValidEmailAddress)) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      if (chat.chatId != chatId || chat.accountJid == null) {
        throw XmppBlockUnavailableException();
      }
      final target = BlocklistTarget(
        address: address,
        transport: chat.defaultTransport,
        xmppAccountJid: chat.defaultTransport.isXmpp ? chat.accountJid : null,
        mailbox: chat.defaultTransport.isEmail ? chat.accountJid : null,
      );
      operation = BlocklistOperation(
        type: operation.type,
        address: address,
        chatIds: [chatId],
        targets: _accountTargets(target),
      );
      await _changeTargets(operation: operation, expectedSessionEpoch: epoch);
    } on XmppException catch (error) {
      if (epoch != sessionEpoch) return;
      final notice = switch (error) {
        XmppBlockSaveException() => BlocklistNoticeType.localSaveFailed,
        XmppBlockUnsupportedException() =>
          blocked
              ? BlocklistNoticeType.blockUnsupported
              : BlocklistNoticeType.unblockUnsupported,
        XmppBlockUnconfirmedException() =>
          BlocklistNoticeType.changeUnconfirmed,
        XmppBlockUnavailableException() =>
          BlocklistNoticeType.accountUnavailable,
        _ =>
          blocked
              ? BlocklistNoticeType.blockFailed
              : BlocklistNoticeType.unblockFailed,
      };
      _emitFailure(
        BlocklistNotice(notice, address: operation.address),
        operation: operation,
      );
    }
  }

  Future<Map<BlocklistTarget, BlocklistNotice>?> blockTargets({
    required Iterable<BlocklistTarget> targets,
    required int expectedSessionEpoch,
    Map<BlocklistTarget, BlocklistNotice> previousResults = const {},
  }) async {
    if (state is BlocklistLoading || expectedSessionEpoch != sessionEpoch) {
      return null;
    }
    final batch = targets.toSet().toList(growable: false);
    if (batch.isEmpty) return null;
    return _changeTargets(
      operation: BlocklistOperation(
        type: BlocklistOperationType.blockMany,
        targets: batch,
      ),
      expectedSessionEpoch: expectedSessionEpoch,
      previousResults: previousResults,
      reportFailures: false,
    );
  }

  Future<void> retryFailedTargets(
    BlocklistFailure failure, {
    required int expectedSessionEpoch,
  }) async {
    final operation = failure.operation;
    if (operation == null ||
        !identical(operation, _retryableOperation) ||
        !operation.failures.values.any((failure) => failure.canRetry) ||
        state is BlocklistLoading ||
        expectedSessionEpoch != sessionEpoch) {
      return;
    }
    await _changeTargets(
      operation: BlocklistOperation(
        type: operation.type,
        targets: operation.failures.keys.toList(),
        chatIds: operation.chatIds,
        reportReason: operation.reportReason,
        address: operation.address,
      ),
      expectedSessionEpoch: expectedSessionEpoch,
      previousResults: operation.failures,
    );
  }

  Future<Map<BlocklistTarget, BlocklistNotice>?> _changeTargets({
    required BlocklistOperation operation,
    required int expectedSessionEpoch,
    Map<BlocklistTarget, BlocklistNotice> previousResults = const {},
    bool reportFailures = true,
  }) async {
    final batch = operation.targets;
    if (expectedSessionEpoch != sessionEpoch) return null;
    if (batch.isEmpty) {
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.accountUnavailable),
        operation: operation,
      );
      return null;
    }
    final blocked = operation.isBlock;
    final failure = blocked
        ? BlocklistNoticeType.blockFailed
        : BlocklistNoticeType.unblockFailed;
    _emitLoading(operation: operation);
    final remaining = <BlocklistTarget, BlocklistNotice>{};
    for (final target in batch) {
      if (expectedSessionEpoch != sessionEpoch) return null;
      final previousResult = previousResults[target];
      if (previousResult != null && !previousResult.canRetry) {
        remaining[target] = previousResult;
        continue;
      }
      try {
        if (!target.acceptsAddress) {
          remaining[target] = const BlocklistNotice(
            BlocklistNoticeType.invalidJid,
          );
          continue;
        }
        if (target.transport.isXmpp) {
          final account = validatedAccountAddress(target.xmppAccountJid);
          if (account == null) {
            remaining[target] = const BlocklistNotice(
              BlocklistNoticeType.invalidJid,
            );
            continue;
          }
          final previous = previousResults[target]?.type;
          if (!_xmppEnabled) throw XmppBlockUnavailableException();
          final refreshFirst =
              previous == BlocklistNoticeType.localSaveFailed ||
              previous == BlocklistNoticeType.changeUnconfirmed;
          if (!blocked) {
            await _xmppService.unblockAccountAddress(
              accountJid: account,
              jid: target.address,
              refreshFirst: refreshFirst,
            );
          } else if (operation.reportReason != null &&
              account == principalJid &&
              !refreshFirst) {
            await _blockAndReportXmpp(
              address: target.address,
              reportReason: operation.reportReason!,
            );
          } else {
            await _xmppService.blockAccountPeer(
              accountJid: account,
              jid: target.address,
              refreshFirst: refreshFirst,
            );
          }
        } else {
          final notice = await _changeEmailTarget(
            target,
            blocked: blocked,
            expectedSessionEpoch: expectedSessionEpoch,
            previousResult: previousResult,
          );
          if (notice != null) remaining[target] = notice;
        }
      } on XmppException catch (error) {
        remaining[target] = switch (error) {
          XmppBlockDomainCoveredException(:final domain) => BlocklistNotice(
            BlocklistNoticeType.xmppDomainRule,
            address: domain,
          ),
          XmppBlockSaveException() => const BlocklistNotice(
            BlocklistNoticeType.localSaveFailed,
          ),
          XmppBlockUnconfirmedException() => const BlocklistNotice(
            BlocklistNoticeType.changeUnconfirmed,
          ),
          XmppBlockUnavailableException() => const BlocklistNotice(
            BlocklistNoticeType.accountUnavailable,
          ),
          XmppBlockUnsupportedException() => BlocklistNotice(
            blocked
                ? BlocklistNoticeType.blockUnsupported
                : BlocklistNoticeType.unblockUnsupported,
          ),
          _ => BlocklistNotice(failure, address: target.address),
        };
      } on EmailServiceMissingAddressException {
        remaining[target] = const BlocklistNotice(
          BlocklistNoticeType.invalidJid,
        );
      } on EmailServiceException {
        remaining[target] = BlocklistNotice(failure, address: target.address);
      } on DeltaChatException {
        remaining[target] = BlocklistNotice(failure, address: target.address);
      }
    }
    if (expectedSessionEpoch != sessionEpoch) return null;
    if (remaining.isEmpty) {
      final addresses = batch.map((target) => target.address).toSet();
      _emitSuccess(
        addresses.length == 1
            ? BlocklistNotice(
                blocked
                    ? BlocklistNoticeType.blocked
                    : BlocklistNoticeType.unblocked,
                address: addresses.single,
              )
            : BlocklistNotice(
                BlocklistNoticeType.blockedMultiple,
                count: addresses.length,
              ),
        operation: operation,
      );
    } else if (reportFailures) {
      _emitFailure(
        remaining.values.first,
        operation: BlocklistOperation(
          type: operation.type,
          address: operation.address,
          chatIds: operation.chatIds,
          targets: batch,
          failures: Map.unmodifiable(remaining),
          reportReason: operation.reportReason,
        ),
      );
    } else {
      emit(
        BlocklistAvailable(
          items: state.items,
          emailRuleIds: state.emailRuleIds,
          visibleItems: state.visibleItems,
          candidateChats: state.candidateChats,
        ),
      );
    }
    return Map.unmodifiable(remaining);
  }

  Future<BlocklistNotice?> _changeEmailTarget(
    BlocklistTarget target, {
    required bool blocked,
    required int expectedSessionEpoch,
    required BlocklistNotice? previousResult,
  }) async {
    final service = _emailService;
    if (service == null ||
        !sameNormalizedAddressValue(
          service.activeAccount?.address,
          principalJid,
        ) ||
        !(await service.emailConversationAccountChoices()).any(
          (account) =>
              account.address == target.mailbox &&
              _blockAccountChoice(account, MessageTransport.email).isAvailable,
        )) {
      return const BlocklistNotice(BlocklistNoticeType.accountUnavailable);
    }
    if (expectedSessionEpoch != sessionEpoch) return null;
    final globalRule =
        !blocked && await _xmppService.hasGlobalEmailBlock(target.address);
    if (globalRule &&
        state.emailRuleIds?.contains(target.emailRuleId) != true &&
        previousResult?.emailProjectionPending != true) {
      return const BlocklistNotice(BlocklistNoticeType.globalEmailRule);
    }
    if (expectedSessionEpoch != sessionEpoch) return null;
    final result = previousResult?.emailProjectionPending == true
        ? await _applyEmailBlocklistCoreState(
            address: target.emailRuleId,
            blocked: blocked,
          )
        : blocked
        ? await _blockEmail(address: target.address, mailbox: target.mailbox)
        : await _unblockEmail(address: target.address, mailbox: target.mailbox);
    if (result == EmailCoreBlockStateResult.deferred) {
      return BlocklistNotice(
        blocked ? BlocklistNoticeType.blocked : BlocklistNoticeType.unblocked,
        address: target.address,
        emailProjectionPending: true,
      );
    } else if (result == EmailCoreBlockStateResult.superseded) {
      return const BlocklistNotice(BlocklistNoticeType.emailRuleChanged);
    } else if (globalRule) {
      return const BlocklistNotice(BlocklistNoticeType.globalEmailRule);
    }
    return null;
  }

  Future<void> blockContact({
    required String address,
    required bool includeEmail,
    required bool includeXmpp,
    String? mailbox,
    SpamReportReason? reportReason,
  }) => _changeContactBlock(
    address: address,
    includeEmail: includeEmail,
    includeXmpp: includeXmpp,
    mailbox: mailbox,
    reportReason: reportReason,
    blocked: true,
  );

  Future<void> unblockContact({
    required String address,
    required bool includeEmail,
    required bool includeXmpp,
    String? mailbox,
  }) => _changeContactBlock(
    address: address,
    includeEmail: includeEmail,
    includeXmpp: includeXmpp,
    mailbox: mailbox,
    blocked: false,
  );

  Future<void> _changeContactBlock({
    required String address,
    required bool includeEmail,
    required bool includeXmpp,
    required String? mailbox,
    required bool blocked,
    SpamReportReason? reportReason,
  }) async {
    if (state is BlocklistLoading) return;
    final targets = <BlocklistTarget>{
      if (includeXmpp)
        ..._accountTargets(
          BlocklistTarget(
            address: _normalizeOperationAddress(
              address: address,
              transport: MessageTransport.xmpp,
            ),
            transport: MessageTransport.xmpp,
            xmppAccountJid: principalJid,
          ),
        ),
      if (includeEmail)
        ..._accountTargets(
          BlocklistTarget(
            address: _normalizeOperationAddress(
              address: address,
              transport: MessageTransport.email,
            ),
            transport: MessageTransport.email,
            mailbox: mailbox,
          ),
        ),
    };
    await _changeTargets(
      operation: BlocklistOperation(
        type: blocked
            ? BlocklistOperationType.blockContact
            : BlocklistOperationType.unblockContact,
        targets: targets.toList(),
        address: address,
        reportReason: reportReason,
      ),
      expectedSessionEpoch: sessionEpoch,
    );
  }

  Future<EmailCoreBlockStateResult> _blockEmail({
    required String address,
    required String? mailbox,
  }) async {
    final rule = anti_abuse.EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) throw const EmailServiceMissingAddressException();
    final actionEpoch = _xmppService.lifecycleEpoch;
    if (await _xmppService.hasGlobalEmailBlock(address)) {
      if (actionEpoch != sessionEpoch) {
        return EmailCoreBlockStateResult.superseded;
      }
      return EmailCoreBlockStateResult.applied;
    }
    if (actionEpoch != sessionEpoch) {
      return EmailCoreBlockStateResult.superseded;
    }
    await _xmppService.setAddressBlockStatus(address: rule.id, blocked: true);
    if (actionEpoch != _xmppService.lifecycleEpoch) {
      return EmailCoreBlockStateResult.superseded;
    }
    return _applyEmailBlocklistCoreState(address: rule.id, blocked: true);
  }

  Future<EmailCoreBlockStateResult> _unblockEmail({
    required String address,
    required String? mailbox,
  }) async {
    final rule = mailbox == null
        ? anti_abuse.EmailBlockRule.fromId(address)
        : anti_abuse.EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) throw const EmailServiceMissingAddressException();
    final actionEpoch = _xmppService.lifecycleEpoch;
    await _xmppService.setAddressBlockStatus(address: rule.id, blocked: false);
    if (actionEpoch != _xmppService.lifecycleEpoch) {
      return EmailCoreBlockStateResult.superseded;
    }
    return _applyEmailBlocklistCoreState(address: rule.id, blocked: false);
  }

  Future<EmailCoreBlockStateResult?> _runEmailBlocklistAction({
    required Future<EmailCoreBlockStateResult> Function() action,
    required BlocklistNoticeType failureNotice,
    required String address,
    required BlocklistOperation operation,
  }) async {
    final actionEpoch = _xmppService.lifecycleEpoch;
    try {
      final result = await action();
      if (actionEpoch != _xmppService.lifecycleEpoch) return null;
      if (result == EmailCoreBlockStateResult.superseded) {
        _emitSuccess(
          const BlocklistNotice(BlocklistNoticeType.emailRuleChanged),
          operation: operation,
        );
        return null;
      }
      return result;
    } on EmailServiceException catch (_) {
    } on DeltaChatException catch (_) {
    } on XmppException catch (_) {}
    if (actionEpoch != _xmppService.lifecycleEpoch) return null;
    _emitFailure(
      BlocklistNotice(failureNotice, address: address),
      operation: operation,
    );
    return null;
  }

  int get sessionEpoch => _xmppService.lifecycleEpoch;

  BlocklistNotice _emailRuleRemovedNotice(
    BlocklistTarget target, {
    required bool pending,
  }) => BlocklistNotice(
    BlocklistNoticeType.unblocked,
    address: target.address,
    removedEmailRule: target,
    remainingEmailScopes: [
      for (final entry in state.items ?? const <BlocklistEntry>[])
        if (entry.isEmail &&
            entry.address == target.address &&
            entry.accountJid != target.mailbox)
          entry.accountJid,
    ],
    emailProjectionPending: pending,
  );

  Future<void> retryEmailProjection(
    BlocklistOperation operation, {
    required int expectedSessionEpoch,
  }) async {
    if (state is BlocklistLoading) return;
    final generation = _xmppService.lifecycleEpoch;
    if (generation != expectedSessionEpoch) return;
    final targets = operation.targets.isNotEmpty
        ? operation.targets
        : [
            if (operation.transport == MessageTransport.email)
              if (operation.address case final address?)
                BlocklistTarget(
                  address: address,
                  transport: MessageTransport.email,
                ),
          ];
    _emitLoading(operation: operation);
    var pending = false;
    var superseded = false;
    try {
      for (final target in targets.where(
        (target) => target.transport.isEmail,
      )) {
        if (generation != _xmppService.lifecycleEpoch) return;
        final result = await _applyEmailBlocklistCoreState(
          address: target.emailRuleId,
          blocked: operation.isBlock,
        );
        if (result == EmailCoreBlockStateResult.deferred) pending = true;
        if (result == EmailCoreBlockStateResult.superseded) superseded = true;
      }
    } on EmailServiceException {
      pending = true;
    } on DeltaChatException {
      pending = true;
    }
    if (generation != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(
        superseded
            ? BlocklistNoticeType.emailRuleChanged
            : operation.type == BlocklistOperationType.unblockAll
            ? BlocklistNoticeType.unblockAllSuccess
            : operation.targets.length > 1
            ? BlocklistNoticeType.blockedMultiple
            : operation.isBlock
            ? BlocklistNoticeType.blocked
            : BlocklistNoticeType.unblocked,
        count: operation.targets.length,
        address: operation.targets.length == 1
            ? operation.targets.single.address
            : operation.address,
        emailProjectionPending: pending,
      ),
      operation: operation,
    );
  }

  Future<EmailCoreBlockStateResult> _applyEmailBlocklistCoreState({
    required String address,
    required bool blocked,
  }) async {
    final rule = anti_abuse.EmailBlockRule.fromId(address);
    if (rule == null) throw const EmailServiceMissingAddressException();
    if (!blocked && !rule.sender.isValidEmailAddress) {
      return EmailCoreBlockStateResult.applied;
    }
    final emailService = _emailService;
    if (emailService == null) {
      return EmailCoreBlockStateResult.deferred;
    }
    return emailService.applyEmailBlocklistCoreState(
      address: address,
      blocked: blocked,
    );
  }

  Future<void> _blockAndReportXmpp({
    required String address,
    required SpamReportReason reportReason,
  }) async {
    try {
      await _xmppService.blockAndReport(jid: address, reason: reportReason);
    } on XmppSpamReportUnsupportedException catch (_) {
      await _xmppService.block(jid: address);
    } on XmppSpamReportException catch (_) {
      await _xmppService.block(jid: address);
    }
  }

  Future<void> unblock({required BlocklistEntry entry}) async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    final normalized = entry.isXmpp
        ? entry.address
        : _normalizeOperationAddress(
            address: entry.address,
            transport: entry.transport,
          );
    if (entry.isPrincipalAddressRule(principalJid)) {
      final target = BlocklistTarget(
        address: normalized,
        transport: entry.transport,
        mailbox: entry.isEmail ? entry.accountJid : null,
        xmppAccountJid: entry.isXmpp ? entry.accountJid : null,
      );
      final targets = {..._accountTargets(target), target};
      await _changeTargets(
        operation: BlocklistOperation(
          type: BlocklistOperationType.unblock,
          address: normalized,
          targets: targets.toList(),
        ),
        expectedSessionEpoch: actionEpoch,
      );
      return;
    }
    final operation = BlocklistOperation(
      type: BlocklistOperationType.unblock,
      targets: [
        if (entry.isEmail)
          BlocklistTarget(
            address: normalized,
            transport: entry.transport,
            mailbox: entry.accountJid,
          ),
      ],
      address: normalized,
      transport: entry.transport,
      xmppAccountJid: entry.isXmpp ? entry.accountJid : null,
    );
    if (normalized.isEmpty) {
      return;
    }
    _emitLoading(operation: operation);
    if (entry.transport.isEmail) {
      final unblocked = await _runEmailBlocklistAction(
        action: () =>
            _unblockEmail(address: normalized, mailbox: entry.accountJid),
        failureNotice: BlocklistNoticeType.unblockFailed,
        address: normalized,
        operation: operation,
      );
      if (unblocked == null) {
        return;
      }
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitSuccess(
        BlocklistNotice(
          BlocklistNoticeType.unblocked,
          address: normalized,
          emailProjectionPending:
              unblocked == EmailCoreBlockStateResult.deferred,
        ),
        operation: operation,
      );
      return;
    }
    try {
      final account = entry.accountJid;
      if (account == null) throw StateError('Unknown blocklist owner.');
      await _xmppService.unblockAccountPeer(
        accountJid: account,
        jid: normalized,
      );
    } on XmppBlockSaveException {
      if (actionEpoch == sessionEpoch) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.localSaveFailed),
          operation: operation,
        );
      }
      return;
    } on XmppBlockUnavailableException {
      if (actionEpoch != sessionEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.accountUnavailable),
        operation: operation,
      );
      return;
    } on XmppBlockUnconfirmedException {
      if (actionEpoch != sessionEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.changeUnconfirmed),
        operation: operation,
      );
      return;
    } on XmppBlockUnsupportedException catch (_) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.unblockUnsupported),
        operation: operation,
      );
      return;
    } on XmppBlocklistException catch (_) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        BlocklistNotice(BlocklistNoticeType.unblockFailed, address: normalized),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(BlocklistNoticeType.unblocked, address: normalized),
      operation: operation,
    );
  }

  Future<void> unblockAll() async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    var operation = const BlocklistOperation(
      type: BlocklistOperationType.unblockAll,
    );
    if (state.hasUnavailableBlock || _xmppBlocklist == null) {
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.accountUnavailable),
        operation: operation,
      );
      return;
    }
    final linkedBlocks = [
      for (final row in _xmppBlocklist!)
        if (row.entry.accountJid != principalJid) row.entry,
    ];
    _emitLoading(operation: operation);
    try {
      final addresses = await _xmppService.savedAddressBlocks();
      operation = BlocklistOperation(
        type: BlocklistOperationType.unblockAll,
        targets: [
          for (final id in addresses)
            if (anti_abuse.EmailBlockRule.fromId(id) case final rule?)
              BlocklistTarget(
                address: rule.sender,
                mailbox: rule.mailbox,
                transport: MessageTransport.email,
              ),
        ],
      );
    } on XmppException {
      if (actionEpoch == sessionEpoch) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.unblockAllFailed),
          operation: operation,
        );
      }
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitLoading(operation: operation);
    var failed = false;
    var saveFailed = false;
    var unconfirmed = false;
    var superseded = false;
    var emailProjectionPending = false;
    try {
      for (final target in operation.targets) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        final result = await _unblockEmail(
          address: target.address,
          mailbox: target.mailbox,
        );
        if (result == EmailCoreBlockStateResult.superseded) superseded = true;
        if (result == EmailCoreBlockStateResult.deferred) {
          emailProjectionPending = true;
        }
      }
    } on EmailServiceException {
      failed = true;
    } on DeltaChatException {
      failed = true;
    } on XmppException {
      failed = true;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    try {
      final byAccount = <String, Set<String>>{};
      for (final entry in linkedBlocks) {
        (byAccount[entry.accountJid] ??= {}).add(entry.jid);
      }
      for (final account in byAccount.entries) {
        if (actionEpoch != sessionEpoch) return;
        try {
          await _xmppService.unblockLinkedAccountPeers(
            account.key,
            account.value,
          );
        } on XmppBlockSaveException {
          failed = true;
          saveFailed = true;
        } on XmppBlockUnconfirmedException {
          failed = true;
          unconfirmed = true;
        } on XmppException {
          failed = true;
        }
      }
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      await _xmppService.unblockAll();
    } on XmppBlockUnconfirmedException {
      failed = true;
      unconfirmed = true;
    } on XmppBlockUnsupportedException catch (_) {
      failed = true;
    } on XmppBlocklistException catch (_) {
      failed = true;
    }
    if (failed) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        BlocklistNotice(
          saveFailed
              ? BlocklistNoticeType.localSaveFailed
              : unconfirmed
              ? BlocklistNoticeType.changeUnconfirmed
              : BlocklistNoticeType.unblockAllFailed,
        ),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(
        superseded
            ? BlocklistNoticeType.emailRuleChanged
            : BlocklistNoticeType.unblockAllSuccess,
        emailProjectionPending: emailProjectionPending,
      ),
      operation: operation,
    );
  }

  void updateFilter({
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    if (_filterQuery == normalizedQuery && _filterSortOrder == sortOrder) {
      return;
    }
    _filterQuery = normalizedQuery;
    _filterSortOrder = sortOrder;
    final items = state.items;
    if (items == null) {
      return;
    }
    final visibleItems = _applyFilters(items);
    emit(_stateWithVisible(state, visibleItems));
  }

  void _handleXmppBlocklist(
    List<({XmppPeerBlock entry, bool canUnblock})> items,
  ) {
    _xmppBlocklist = items;
    _emitMerged();
  }

  void _handleEmailBlocklist(List<EmailBlocklistEntry> items) {
    _emailBlocklist = items;
    _emitMerged();
  }

  void _handleCandidateChats(List<Chat> items) {
    emit(_stateWithCandidateChats(state, List<Chat>.unmodifiable(items)));
  }

  void _handleAddressBlockSyncUpdate(anti_abuse.AddressBlockSyncUpdate update) {
    final current = _emailBlocklist;
    if (current == null) return;
    final normalized = normalizedAddressValue(update.address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final items = List<EmailBlocklistEntry>.of(current);
    final index = items.indexWhere((item) => item.ruleId == normalized);
    if (!update.blocked) {
      if (index != -1) {
        items.removeAt(index);
        _emailBlocklist = items;
        _emitMerged();
      }
      return;
    }
    final updatedAt = update.updatedAt.toUtc();
    final entry = EmailBlocklistEntry(
      ruleId: normalized,
      blockedAt: updatedAt,
      sourceId: update.sourceId,
    );
    if (index == -1) {
      items.add(entry);
    } else if (!items[index].blockedAt.toUtc().isAfter(updatedAt)) {
      items[index] = entry;
    }
    _emailBlocklist = items;
    _emitMerged();
  }

  void _emitMerged() {
    if (_xmppBlocklist == null && _emailBlocklist == null) {
      emit(
        BlocklistAvailable(
          items: null,
          visibleItems: null,
          candidateChats: state.candidateChats,
        ),
      );
      return;
    }
    final entries = <BlocklistEntry>[
      if (_xmppBlocklist != null)
        for (final (:entry, :canUnblock) in _xmppBlocklist!)
          BlocklistEntry(
            address: entry.jid,
            accountJid: entry.accountJid,
            blockedAt: entry.blockedAt,
            transport: MessageTransport.xmpp,
            canUnblock: canUnblock,
          ),
      if (_emailBlocklist != null)
        for (final item in _emailBlocklist!)
          BlocklistEntry(
            address: item.rule.sender,
            accountJid: item.rule.mailbox,
            blockedAt: item.blockedAt,
            transport: MessageTransport.email,
          ),
    ];
    final visibleItems = _applyFilters(entries);
    final emailRuleIds = _emailBlocklist?.map((item) => item.ruleId).toSet();
    final current = state;
    if (current is BlocklistLoading) {
      emit(
        BlocklistLoading(
          sessionEpoch: current.sessionEpoch,
          operation: current.operation,
          items: entries,
          emailRuleIds: emailRuleIds,
          visibleItems: visibleItems,
          candidateChats: current.candidateChats,
        ),
      );
      return;
    }
    emit(
      BlocklistAvailable(
        items: entries,
        emailRuleIds: emailRuleIds,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
    );
  }

  BlocklistState _stateWithVisible(
    BlocklistState current,
    List<BlocklistEntry> visibleItems,
  ) {
    final items = current.items;
    return switch (current) {
      BlocklistAvailable() => BlocklistAvailable(
        items: items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistLoading() => BlocklistLoading(
        sessionEpoch: current.sessionEpoch,
        operation: current.operation,
        items: items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistSuccess() => BlocklistSuccess(
        current.notice,
        operation: current.operation,
        items: items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistFailure() => BlocklistFailure(
        current.notice,
        operation: current.operation,
        items: items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
    };
  }

  BlocklistState _stateWithCandidateChats(
    BlocklistState current,
    List<Chat> candidateChats,
  ) {
    return switch (current) {
      BlocklistAvailable() => BlocklistAvailable(
        items: current.items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistLoading() => BlocklistLoading(
        sessionEpoch: current.sessionEpoch,
        operation: current.operation,
        items: current.items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistSuccess() => BlocklistSuccess(
        current.notice,
        operation: current.operation,
        items: current.items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistFailure() => BlocklistFailure(
        current.notice,
        operation: current.operation,
        items: current.items,
        emailRuleIds: current.emailRuleIds,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
    };
  }

  List<BlocklistEntry> _applyFilters(List<BlocklistEntry> items) {
    List<BlocklistEntry> visibleItems = items;
    if (_filterQuery.isNotEmpty) {
      visibleItems = visibleItems
          .where((item) => item.address.toLowerCase().contains(_filterQuery))
          .toList();
    } else {
      visibleItems = List<BlocklistEntry>.from(visibleItems);
    }
    visibleItems.sort(
      (a, b) => _filterSortOrder.isNewestFirst
          ? b.blockedAt.compareTo(a.blockedAt)
          : a.blockedAt.compareTo(b.blockedAt),
    );
    return visibleItems;
  }

  String _normalizeOperationAddress({
    required String address,
    required MessageTransport transport,
  }) {
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (transport.isEmail) {
      return normalizedAddressValue(trimmed) ?? trimmed.toLowerCase();
    }
    return normalizedAddressValue(validatedAccountAddress(trimmed)) ?? '';
  }

  void _emitLoading({required BlocklistOperation operation}) {
    _retryableOperation = null;
    emit(
      BlocklistLoading(
        sessionEpoch: sessionEpoch,
        operation: operation,
        items: state.items,
        emailRuleIds: state.emailRuleIds,
        visibleItems: state.visibleItems,
        candidateChats: state.candidateChats,
      ),
    );
  }

  void _emitSuccess(
    BlocklistNotice notice, {
    required BlocklistOperation operation,
  }) {
    emit(
      BlocklistSuccess(
        switch (operation.targets) {
          [final target]
              when notice.type == BlocklistNoticeType.unblocked &&
                  operation.type == BlocklistOperationType.unblock &&
                  target.transport.isEmail =>
            _emailRuleRemovedNotice(
              target,
              pending: notice.emailProjectionPending,
            ),
          _ => notice,
        },
        operation: operation,
        items: state.items,
        emailRuleIds: state.emailRuleIds,
        visibleItems: state.visibleItems,
        candidateChats: state.candidateChats,
      ),
    );
  }

  void _emitFailure(
    BlocklistNotice notice, {
    required BlocklistOperation operation,
  }) {
    _retryableOperation = operation;
    emit(
      BlocklistFailure(
        notice,
        operation: operation,
        items: state.items,
        emailRuleIds: state.emailRuleIds,
        visibleItems: state.visibleItems,
        candidateChats: state.candidateChats,
      ),
    );
  }
}
