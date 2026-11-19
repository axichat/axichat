// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/anti_abuse_sync.dart' as anti_abuse;
import 'package:axichat/src/common/bloc_cache.dart';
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

  BlocklistCubit({required XmppService xmppService, EmailService? emailService})
    : _xmppService = xmppService,
      _emailService = emailService,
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

  void updateEmailService(EmailService? emailService) {
    _emailService = emailService;
  }

  Future<void> block({
    required String address,
    required MessageTransport transport,
    String? mailbox,
    SpamReportReason? reportReason,
  }) async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    final normalized = _normalizeOperationAddress(
      address: address,
      transport: transport,
    );
    final operation = BlocklistOperation(
      type: BlocklistOperationType.block,
      address: normalized,
      transport: transport,
      targets: [
        if (transport.isEmail)
          BlocklistTarget(
            address: normalized,
            transport: transport,
            mailbox: mailbox,
          ),
      ],
    );
    if (normalized.isEmpty) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    _emitLoading(operation: operation);
    if (transport.isEmail) {
      if (!normalized.isValidEmailAddress) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      final blocked = await _runEmailBlocklistAction(
        action: () => _blockEmail(address: normalized, mailbox: mailbox),
        failureNotice: BlocklistNoticeType.blockFailed,
        address: normalized,
        operation: operation,
      );
      if (blocked == null) {
        return;
      }
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitSuccess(
        BlocklistNotice(
          BlocklistNoticeType.blocked,
          address: normalized,
          emailProjectionPending: blocked == EmailCoreBlockStateResult.deferred,
        ),
        operation: operation,
      );
      return;
    }
    if (!normalized.isValidJid) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    try {
      await _blockXmpp(address: normalized, reportReason: reportReason);
    } on XmppBlockUnconfirmedException {
      if (actionEpoch == sessionEpoch) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.changeUnconfirmed),
          operation: operation,
        );
      }
      return;
    } on XmppBlockUnsupportedException catch (_) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.blockUnsupported),
        operation: operation,
      );
      return;
    } on XmppBlocklistException catch (_) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        BlocklistNotice(BlocklistNoticeType.blockFailed, address: normalized),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(BlocklistNoticeType.blocked, address: normalized),
      operation: operation,
    );
  }

  Future<void> blockTargets({required List<BlocklistTarget> targets}) async {
    await blockSelections(xmppChatIds: const <String>[], targets: targets);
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
      operation = BlocklistOperation(
        type: operation.type,
        chatIds: [chatId],
        address: address,
        transport: chat.defaultTransport,
        xmppAccountJid: chat.defaultTransport.isXmpp ? chat.accountJid : null,
        targets: [
          if (chat.defaultTransport.isEmail)
            BlocklistTarget(
              address: address,
              transport: MessageTransport.email,
              mailbox: chat.accountJid,
            ),
        ],
      );
      var projectionPending = false;
      if (chat.defaultTransport.isEmail) {
        if (!blocked && await _xmppService.hasGlobalEmailBlock(address)) {
          throw XmppBlockUnavailableException();
        }
        if (epoch != sessionEpoch) return;
        final result = await _runEmailBlocklistAction(
          action: () => blocked
              ? _blockEmail(address: address, mailbox: chat.accountJid)
              : _unblockEmail(address: address, mailbox: chat.accountJid),
          failureNotice: blocked
              ? BlocklistNoticeType.blockFailed
              : BlocklistNoticeType.unblockFailed,
          address: address,
          operation: operation,
        );
        if (result == null) return;
        projectionPending = result == EmailCoreBlockStateResult.deferred;
      } else {
        final performed = blocked
            ? await _xmppService.blockXmppChatPeer(chatId: chatId)
            : await _xmppService.unblockXmppChatPeer(chatId: chatId);
        if (!performed) throw XmppBlockUnavailableException();
      }
      if (epoch != sessionEpoch) return;
      _emitSuccess(
        BlocklistNotice(
          blocked ? BlocklistNoticeType.blocked : BlocklistNoticeType.unblocked,
          address: address,
          emailProjectionPending: projectionPending,
        ),
        operation: operation,
      );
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

  Future<void> blockSelections({
    required List<String> xmppChatIds,
    required List<BlocklistTarget> targets,
  }) async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    final normalizedChatIds = <String>[];
    final seenChatIds = <String>{};
    for (final chatId in xmppChatIds) {
      final normalizedChatId = chatId.trim();
      if (normalizedChatId.isEmpty) {
        throw StateError('Cannot block without a chat identity.');
      }
      if (seenChatIds.add(normalizedChatId)) {
        normalizedChatIds.add(normalizedChatId);
      }
    }
    final normalizedTargets = _normalizeBlocklistTargets(targets);
    _emitLoading(
      operation: BlocklistOperation(
        type: BlocklistOperationType.blockMany,
        chatIds: normalizedChatIds,
        targets: normalizedTargets,
      ),
    );
    final chatTargets = <BlocklistTarget>[];
    try {
      for (final chatId in normalizedChatIds) {
        if (actionEpoch != sessionEpoch) return;
        chatTargets.add(await _xmppTargetForChatId(chatId));
      }
    } on XmppException {
      if (actionEpoch == sessionEpoch) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.blockUnsupported),
          operation: BlocklistOperation(
            type: BlocklistOperationType.blockMany,
            chatIds: normalizedChatIds,
            targets: normalizedTargets,
          ),
        );
      }
      return;
    }
    final operationTargets = [...chatTargets, ...normalizedTargets];
    final operation = BlocklistOperation(
      type: BlocklistOperationType.blockMany,
      targets: operationTargets,
      chatIds: normalizedChatIds,
    );
    if (operationTargets.isEmpty) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    if (operationTargets.any(_isInvalidBlocklistTarget)) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitLoading(operation: operation);
    final failed = <BlocklistTarget>[];
    var unsupported = false;
    var unavailable = false;
    var saveFailed = false;
    var unconfirmed = false;
    var emailProjectionPending = false;
    final completedTargets = List.of(operationTargets);
    for (var index = 0; index < normalizedChatIds.length; index += 1) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      final target = chatTargets[index];
      try {
        final performed = await _xmppService.blockXmppChatPeer(
          chatId: normalizedChatIds[index],
        );
        if (!performed) {
          failed.add(target);
          unavailable = true;
        }
      } on XmppBlockSaveException {
        failed.add(target);
        saveFailed = true;
      } on XmppBlockUnavailableException {
        failed.add(target);
        unavailable = true;
      } on XmppBlockUnsupportedException catch (_) {
        failed.add(target);
        unsupported = true;
      } on XmppBlocklistException catch (_) {
        failed.add(target);
      } on XmppBlockUnconfirmedException {
        failed.add(target);
        unconfirmed = true;
      }
    }
    for (final target in normalizedTargets) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      try {
        if (target.transport.isEmail) {
          final result = await _blockEmail(
            address: target.address,
            mailbox: target.mailbox,
          );
          if (result == EmailCoreBlockStateResult.superseded) {
            completedTargets.remove(target);
          }
          if (result == EmailCoreBlockStateResult.deferred) {
            emailProjectionPending = true;
          }
        } else {
          await _blockXmpp(address: target.address);
        }
      } on XmppBlockUnconfirmedException {
        failed.add(target);
        unconfirmed = true;
      } on XmppBlockUnsupportedException catch (_) {
        failed.add(target);
        unsupported = true;
      } on XmppBlocklistException catch (_) {
        failed.add(target);
      } on EmailServiceException catch (_) {
        failed.add(target);
      } on DeltaChatException catch (_) {
        failed.add(target);
      } on XmppException catch (_) {
        failed.add(target);
      }
    }
    if (failed.isNotEmpty) {
      if (actionEpoch != sessionEpoch) return;
      if (saveFailed) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.localSaveFailed),
          operation: operation,
        );
        return;
      }
      if (unconfirmed) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.changeUnconfirmed),
          operation: operation,
        );
        return;
      }
      if (unavailable && failed.length == operationTargets.length) {
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.accountUnavailable),
          operation: operation,
        );
        return;
      }
      if (unsupported && failed.length == operationTargets.length) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.blockUnsupported),
          operation: operation,
        );
        return;
      }
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        failed.length == 1
            ? BlocklistNotice(
                BlocklistNoticeType.blockFailed,
                address: failed.single.address,
              )
            : BlocklistNotice(
                BlocklistNoticeType.blockMultipleFailed,
                count: failed.length,
              ),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      completedTargets.isEmpty
          ? const BlocklistNotice(BlocklistNoticeType.emailRuleChanged)
          : completedTargets.length == 1
          ? BlocklistNotice(
              BlocklistNoticeType.blocked,
              address: completedTargets.single.address,
              emailProjectionPending: emailProjectionPending,
            )
          : BlocklistNotice(
              BlocklistNoticeType.blockedMultiple,
              count: completedTargets.length,
              emailProjectionPending: emailProjectionPending,
            ),
      operation: operation,
    );
  }

  Future<BlocklistTarget> _xmppTargetForChatId(String chatId) async {
    final chat = await _xmppService.loadChat(chatId);
    if (chat == null) {
      throw XmppBlockUnsupportedException();
    }
    if (!chat.defaultTransport.isXmpp || chat.peerJid == null) {
      throw XmppBlockUnsupportedException();
    }
    return BlocklistTarget(
      address: chat.peerJid!,
      transport: MessageTransport.xmpp,
    );
  }

  Future<void> blockContact({
    required String address,
    required bool includeEmail,
    required bool includeXmpp,
    String? mailbox,
    SpamReportReason? reportReason,
  }) async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    final normalized =
        normalizedAddressKey(address) ??
        normalizedAddressValue(address) ??
        address.trim();
    final operation = BlocklistOperation.blockContact(
      address: normalized,
      targets: [
        if (includeEmail)
          BlocklistTarget(
            address: normalizedAddressValueOrEmpty(address),
            transport: MessageTransport.email,
            mailbox: mailbox,
          ),
      ],
    );
    if (normalized.isEmpty || (!includeEmail && !includeXmpp)) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitLoading(operation: operation);
    var emailProjectionPending = false;
    if (includeEmail) {
      final emailAddress = _normalizeOperationAddress(
        address: address,
        transport: MessageTransport.email,
      );
      if (emailAddress.isEmpty || !emailAddress.isValidEmailAddress) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      final blocked = await _runEmailBlocklistAction(
        action: () => _blockEmail(address: emailAddress, mailbox: mailbox),
        failureNotice: BlocklistNoticeType.blockFailed,
        address: emailAddress,
        operation: operation,
      );
      if (blocked == null || actionEpoch != _xmppService.lifecycleEpoch) {
        return;
      }
      emailProjectionPending = blocked == EmailCoreBlockStateResult.deferred;
    }
    if (includeXmpp) {
      if (!normalized.isValidJid) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      try {
        await _blockXmpp(address: normalized, reportReason: reportReason);
      } on XmppBlockUnconfirmedException {
        if (actionEpoch == sessionEpoch) {
          _emitFailure(
            const BlocklistNotice(BlocklistNoticeType.changeUnconfirmed),
            operation: operation,
          );
        }
        return;
      } on XmppBlockUnsupportedException catch (_) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.blockUnsupported),
          operation: operation,
        );
        return;
      } on XmppBlocklistException catch (_) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          BlocklistNotice(BlocklistNoticeType.blockFailed, address: normalized),
          operation: operation,
        );
        return;
      }
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(
        BlocklistNoticeType.blocked,
        address: normalized,
        emailProjectionPending: emailProjectionPending,
      ),
      operation: operation,
    );
  }

  Future<EmailCoreBlockStateResult> _blockEmail({
    required String address,
    required String? mailbox,
  }) async {
    final rule = anti_abuse.EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) throw const EmailServiceMissingAddressException();
    final actionEpoch = _xmppService.lifecycleEpoch;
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

  Future<void> _blockXmpp({
    required String address,
    SpamReportReason? reportReason,
  }) async {
    if (reportReason == null) {
      await _xmppService.block(jid: address);
      return;
    }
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

  Future<void> unblockContact({
    String? mailbox,
    required String address,
    required bool includeEmail,
    required bool includeXmpp,
  }) async {
    if (state is BlocklistLoading) return;
    final actionEpoch = _xmppService.lifecycleEpoch;
    final normalized =
        normalizedAddressKey(address) ??
        normalizedAddressValue(address) ??
        address.trim();
    final operation = BlocklistOperation.unblockContact(
      address: normalized,
      targets: [
        if (includeEmail)
          BlocklistTarget(
            address: normalizedAddressValueOrEmpty(address),
            transport: MessageTransport.email,
            mailbox: mailbox,
          ),
      ],
    );
    if (normalized.isEmpty || (!includeEmail && !includeXmpp)) {
      if (actionEpoch != _xmppService.lifecycleEpoch) return;
      _emitFailure(
        const BlocklistNotice(BlocklistNoticeType.invalidJid),
        operation: operation,
      );
      return;
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitLoading(operation: operation);
    var emailProjectionPending = false;
    if (includeEmail) {
      final emailAddress = normalizedAddressValue(address);
      if (emailAddress == null || !emailAddress.isValidEmailAddress) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      final unblocked = await _runEmailBlocklistAction(
        action: () => _unblockEmail(address: emailAddress, mailbox: mailbox),
        failureNotice: BlocklistNoticeType.unblockFailed,
        address: normalized,
        operation: operation,
      );
      if (unblocked == null || actionEpoch != _xmppService.lifecycleEpoch) {
        return;
      }
      emailProjectionPending = unblocked == EmailCoreBlockStateResult.deferred;
    }
    if (includeXmpp) {
      final jid = normalizedAddressKey(address);
      if (jid == null || !jid.isValidJid) {
        if (actionEpoch != _xmppService.lifecycleEpoch) return;
        _emitFailure(
          const BlocklistNotice(BlocklistNoticeType.invalidJid),
          operation: operation,
        );
        return;
      }
      try {
        await _xmppService.unblock(jid: jid);
      } on XmppBlockUnconfirmedException {
        if (actionEpoch == sessionEpoch) {
          _emitFailure(
            const BlocklistNotice(BlocklistNoticeType.changeUnconfirmed),
            operation: operation,
          );
        }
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
          BlocklistNotice(
            BlocklistNoticeType.unblockFailed,
            address: normalized,
          ),
          operation: operation,
        );
        return;
      }
    }
    if (actionEpoch != _xmppService.lifecycleEpoch) return;
    _emitSuccess(
      BlocklistNotice(
        BlocklistNoticeType.unblocked,
        address: normalized,
        emailProjectionPending: emailProjectionPending,
      ),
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
    final normalized = normalizedAddressValue(update.address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final items = List<EmailBlocklistEntry>.of(
      _emailBlocklist ?? const <EmailBlocklistEntry>[],
    );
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
    final current = state;
    if (current is BlocklistLoading) {
      emit(
        BlocklistLoading(
          sessionEpoch: current.sessionEpoch,
          operation: current.operation,
          items: entries,
          visibleItems: visibleItems,
          candidateChats: current.candidateChats,
        ),
      );
      return;
    }
    emit(
      BlocklistAvailable(
        items: entries,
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
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistLoading() => BlocklistLoading(
        sessionEpoch: current.sessionEpoch,
        operation: current.operation,
        items: items,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistSuccess() => BlocklistSuccess(
        current.notice,
        operation: current.operation,
        items: items,
        visibleItems: visibleItems,
        candidateChats: current.candidateChats,
      ),
      BlocklistFailure() => BlocklistFailure(
        current.notice,
        operation: current.operation,
        items: items,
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
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistLoading() => BlocklistLoading(
        sessionEpoch: current.sessionEpoch,
        operation: current.operation,
        items: current.items,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistSuccess() => BlocklistSuccess(
        current.notice,
        operation: current.operation,
        items: current.items,
        visibleItems: current.visibleItems,
        candidateChats: candidateChats,
      ),
      BlocklistFailure() => BlocklistFailure(
        current.notice,
        operation: current.operation,
        items: current.items,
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
    return normalizedAddressKey(trimmed) ?? trimmed;
  }

  List<BlocklistTarget> _normalizeBlocklistTargets(
    Iterable<BlocklistTarget> targets,
  ) {
    final normalizedTargets = <BlocklistTarget>[];
    final seen = <String>{};
    for (final target in targets) {
      final normalized = _normalizeOperationAddress(
        address: target.address,
        transport: target.transport,
      );
      if (normalized.isEmpty) {
        continue;
      }
      final key = '${target.transport.wireValue}:${target.mailbox}:$normalized';
      if (!seen.add(key)) {
        continue;
      }
      normalizedTargets.add(
        BlocklistTarget(
          address: normalized,
          transport: target.transport,
          mailbox: target.mailbox,
        ),
      );
    }
    return normalizedTargets;
  }

  bool _isInvalidBlocklistTarget(BlocklistTarget target) {
    if (target.transport.isEmail) {
      return anti_abuse.EmailBlockRule.forMailbox(
            target.mailbox,
            target.address,
          ) ==
          null;
    }
    return !target.address.isValidJid;
  }

  void _emitLoading({required BlocklistOperation operation}) {
    emit(
      BlocklistLoading(
        sessionEpoch: sessionEpoch,
        operation: operation,
        items: state.items,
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
        visibleItems: state.visibleItems,
        candidateChats: state.candidateChats,
      ),
    );
  }

  void _emitFailure(
    BlocklistNotice notice, {
    required BlocklistOperation operation,
  }) {
    emit(
      BlocklistFailure(
        notice,
        operation: operation,
        items: state.items,
        visibleItems: state.visibleItems,
        candidateChats: state.candidateChats,
      ),
    );
  }
}
