// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/bloc_cache.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'roster_state.dart';

class RosterCubit extends Cubit<RosterState> with BlocCache<RosterState> {
  static const String itemsCacheKey = 'items';
  static const String invitesCacheKey = 'invites';
  static const String visibleItemsCacheKey = 'visibleItems';
  static const String visibleInvitesCacheKey = 'visibleInvites';

  RosterCubit({required RosterService rosterService})
    : _rosterService = rosterService,
      super(const RosterState()) {
    _rosterSubscription = _rosterService.rosterStream().listen(_handleRoster);
    _invitesSubscription = _rosterService.invitesStream().listen(
      _handleInvites,
    );
  }

  final RosterService _rosterService;

  late final StreamSubscription<List<RosterItem>> _rosterSubscription;
  late final StreamSubscription<List<Invite>> _invitesSubscription;

  List<RosterItem>? _items;
  List<Invite>? _invites;
  var _contactsCriteria = const RosterViewCriteria();
  var _invitesCriteria = const RosterViewCriteria();

  int get inviteCount => state.visibleInvites?.length ?? 0;

  final _inviteActions = <Future<void>>{};

  void updateInviteAccount(String? accountJid) {
    if (accountJid == _inviteAccountJid) return;
    _inviteAccountJid = accountJid;
    _emitViewState();
  }

  String? _inviteAccountJid;
  var contacts = <String>{};

  @override
  Future<void> close() async {
    await _rosterSubscription.cancel();
    await _invitesSubscription.cancel();
    await Future.wait(_inviteActions);
    return super.close();
  }

  void updateContactsCriteria({
    required String query,
    required SearchSortOrder sort,
  }) {
    final next = RosterViewCriteria(
      query: query.trim().toLowerCase(),
      sort: sort,
    );
    if (next == _contactsCriteria) return;
    _contactsCriteria = next;
    _emitViewState();
  }

  void updateInvitesCriteria({
    required String query,
    required SearchSortOrder sort,
  }) {
    final next = RosterViewCriteria(
      query: query.trim().toLowerCase(),
      sort: sort,
    );
    if (next == _invitesCriteria) return;
    _invitesCriteria = next;
    _emitViewState();
  }

  Future<void> addContact({required String jid, String? title}) async {
    if (!jid.isValidJid) {
      emit(
        state.copyWith(
          actionState: RosterActionFailure(
            action: RosterActionType.add,
            jid: jid,
            reason: RosterFailureReason.invalidJid,
          ),
        ),
      );
      return;
    }
    final loading = RosterActionLoading(action: RosterActionType.add, jid: jid);
    if (state.isRosterJidLoading(jid)) return;
    emit(state.markRosterActionLoading(loading));
    try {
      await _rosterService.addToRoster(jid: jid, title: title);
    } on XmppRosterException catch (_) {
      emit(
        state
            .clearRosterActionLoading(loading)
            .copyWith(
              actionState: RosterActionFailure(
                action: RosterActionType.add,
                jid: jid,
                reason: RosterFailureReason.addFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearRosterActionLoading(loading)
          .copyWith(
            actionState: RosterActionSuccess(
              action: RosterActionType.add,
              jid: jid,
            ),
          ),
    );
  }

  Future<void> removeContact({required String jid}) async {
    final loading = RosterActionLoading(
      action: RosterActionType.remove,
      jid: jid,
    );
    if (state.isRosterJidLoading(jid)) return;
    emit(state.markRosterActionLoading(loading));
    try {
      await _rosterService.removeFromRoster(jid: jid);
    } on XmppRosterException catch (_) {
      emit(
        state
            .clearRosterActionLoading(loading)
            .copyWith(
              actionState: RosterActionFailure(
                action: RosterActionType.remove,
                jid: jid,
                reason: RosterFailureReason.removeFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearRosterActionLoading(loading)
          .copyWith(
            actionState: RosterActionSuccess(
              action: RosterActionType.remove,
              jid: jid,
            ),
          ),
    );
  }

  Future<void> decideInvite(Invite invite, {required bool accept}) async {
    final action = accept ? RosterActionType.accept : RosterActionType.reject;
    final loading = RosterActionLoading(
      action: action,
      jid: invite.jid,
      accountJid: invite.accountJid,
    );
    if (state.isRosterJidLoading(invite.jid, accountJid: invite.accountJid)) {
      return;
    }
    emit(state.markRosterActionLoading(loading));
    final operation = _finishInviteDecision(invite, loading, accept: accept);
    _inviteActions.add(operation);
    try {
      await operation;
    } finally {
      _inviteActions.remove(operation);
    }
  }

  Future<void> _finishInviteDecision(
    Invite invite,
    RosterActionLoading loading, {
    required bool accept,
  }) async {
    RosterActionState? result;
    try {
      await _rosterService.decideRosterInvitation(invite, accept: accept);
      result = RosterActionSuccess(
        action: loading.action,
        jid: invite.jid,
        accountJid: invite.accountJid,
      );
    } on XmppException {
      result = RosterActionFailure(
        action: loading.action,
        jid: invite.jid,
        accountJid: invite.accountJid,
        reason: accept
            ? RosterFailureReason.addFailed
            : RosterFailureReason.rejectFailed,
      );
    } finally {
      emit(
        state.clearRosterActionLoading(loading).copyWith(actionState: result),
      );
    }
  }

  void _handleRoster(List<RosterItem> items) {
    _items = List<RosterItem>.unmodifiable(items);
    contacts = items.map((e) => e.jid).toSet();
    cache[itemsCacheKey] = _items;
    _emitViewState();
  }

  void _handleInvites(List<Invite> invites) {
    _invites = List<Invite>.unmodifiable(invites);
    cache[invitesCacheKey] = _invites;
    _emitViewState();
  }

  void _emitViewState() {
    final visibleItems = _items == null
        ? null
        : List<RosterItem>.unmodifiable(
            _applyRosterCriteria(_items!, _contactsCriteria),
          );
    final visibleInvites = _invites == null
        ? null
        : List<Invite>.unmodifiable(
            _applyInviteCriteria(_invites!, _invitesCriteria),
          );
    cache[visibleItemsCacheKey] = visibleItems;
    cache[visibleInvitesCacheKey] = visibleInvites;
    emit(
      state.copyWith(
        items: _items,
        invites: _invites,
        visibleItems: visibleItems,
        visibleInvites: visibleInvites,
        contactsCriteria: _contactsCriteria,
        invitesCriteria: _invitesCriteria,
      ),
    );
  }

  List<RosterItem> _applyRosterCriteria(
    List<RosterItem> items,
    RosterViewCriteria criteria,
  ) {
    Iterable<RosterItem> filtered = items;

    if (criteria.query.isNotEmpty) {
      filtered = filtered.where((item) => _matchesRosterQuery(item, criteria));
    }

    final sorted = filtered.toList();
    sorted.sort(
      (a, b) => criteria.sort.isNewestFirst
          ? a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase())
          : b.displayTitle.toLowerCase().compareTo(
              a.displayTitle.toLowerCase(),
            ),
    );
    return sorted;
  }

  List<Invite> _applyInviteCriteria(
    List<Invite> invites,
    RosterViewCriteria criteria,
  ) {
    Iterable<Invite> filtered = invites;
    if (_inviteAccountJid case final accountJid?) {
      filtered = filtered.where((invite) => invite.accountJid == accountJid);
    }
    if (criteria.query.isNotEmpty) {
      filtered = filtered.where(
        (invite) => _matchesInviteQuery(invite, criteria),
      );
    }
    final sorted = filtered.toList();
    sorted.sort(
      (a, b) => criteria.sort.isNewestFirst
          ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
          : b.title.toLowerCase().compareTo(a.title.toLowerCase()),
    );
    return sorted;
  }

  bool _matchesRosterQuery(RosterItem item, RosterViewCriteria criteria) {
    final query = criteria.query;
    return item.displayTitle.toLowerCase().contains(query) ||
        item.jid.toLowerCase().contains(query) ||
        (item.status?.toLowerCase().contains(query) ?? false);
  }

  bool _matchesInviteQuery(Invite invite, RosterViewCriteria criteria) {
    final query = criteria.query;
    return invite.title.toLowerCase().contains(query) ||
        invite.jid.toLowerCase().contains(query) ||
        invite.accountJid.toLowerCase().contains(query);
  }
}
