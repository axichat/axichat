// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/accessibility/accessibility_flow.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'accessibility_action_event.dart';
part 'accessibility_action_state.dart';

class AccessibilityActionBloc
    extends Bloc<AccessibilityActionEvent, AccessibilityActionState> {
  AccessibilityActionBloc({
    required ChatsService chatsService,
    required MessageService messageService,
    RosterService? rosterService,
  }) : _chatsService = chatsService,
       _messageService = messageService,
       _rosterService = rosterService,
       super(const AccessibilityActionState()) {
    on<AccessibilityMenuOpened>((event, emit) {
      emit(state.copyWith(visible: true));
    });
    on<AccessibilityMenuClosed>((event, emit) {
      emit(state.copyWith(visible: false));
    });
    on<AccessibilityDataUpdated>(_onDataUpdated);
    on<AccessibilityHighlightDismissed>((event, emit) {
      emit(
        state.copyWith(
          dismissedHighlights: Set<String>.of(state.dismissedHighlights)
            ..add(event.highlightId),
        ),
      );
    });

    _chatSubscription = _chatsService
        .allChatsStream(includePreviews: false)
        .listen((items) => add(AccessibilityDataUpdated(chats: items)));
    _draftSubscription = _messageService.draftsStream().listen(
      (items) => add(AccessibilityDataUpdated(drafts: items)),
    );
    if (_rosterService != null) {
      _rosterSubscription = _rosterService.rosterStream().listen(
        (items) => add(AccessibilityDataUpdated(roster: items)),
      );
      _inviteSubscription = _rosterService.invitesStream().listen(
        (items) => add(AccessibilityDataUpdated(invites: items)),
      );
    }
  }

  final ChatsService _chatsService;
  final MessageService _messageService;
  final RosterService? _rosterService;

  late final StreamSubscription<List<Chat>> _chatSubscription;
  StreamSubscription<List<RosterItem>>? _rosterSubscription;
  StreamSubscription<List<Invite>>? _inviteSubscription;
  StreamSubscription<List<Draft>>? _draftSubscription;

  List<Chat> _chats = const [];
  List<RosterItem> _roster = const [];
  List<Invite> _invites = const [];
  List<Draft> _drafts = const [];
  List<AccessibilityContact> _contacts = const [];

  @override
  Future<void> close() async {
    await _chatSubscription.cancel();
    await _rosterSubscription?.cancel();
    await _inviteSubscription?.cancel();
    await _draftSubscription?.cancel();
    return super.close();
  }

  Future<void> _onDataUpdated(
    AccessibilityDataUpdated event,
    Emitter<AccessibilityActionState> emit,
  ) async {
    if (event.chats != null) {
      _chats = event.chats!;
    }
    if (event.roster != null) {
      _roster = event.roster!;
    }
    if (event.invites != null) {
      _invites = event.invites!;
    }
    if (event.drafts != null) {
      final sortedDrafts = List<Draft>.of(event.drafts!)
        ..sort((a, b) => b.id.compareTo(a.id));
      _drafts = sortedDrafts;
    }
    if (event.chats != null ||
        event.roster != null ||
        state.myJid != _chatsService.myJid) {
      _refreshContacts();
    }
    final nextState = state.copyWith(
      contacts: _contacts,
      invites: _invites,
      drafts: _drafts,
      myJid: _chatsService.myJid,
      dismissedHighlights: event.chats != null || event.invites != null
          ? _purgeDismissedHighlights(state.dismissedHighlights)
          : state.dismissedHighlights,
    );
    if (nextState != state) {
      emit(nextState);
    }
  }

  void _refreshContacts() {
    final orderedChats = <AccessibilityContact>[];
    final principalJid = normalizedBareAddressValue(_chatsService.myJid);
    final principalPeerKeys = <String>{};
    for (final chat in _chats) {
      if (chat.isDetachedArchive) continue;
      final contact = _accessibilityContactForChat(chat);
      orderedChats.add(contact);
      if (principalJid != null &&
          chat.defaultTransport.isXmpp &&
          (chat.type == ChatType.chat || chat.isXmppRoom) &&
          chat.ownsXmppAccount(principalJid)) {
        final peerKey = normalizedAddressKey(chat.peerJid);
        if (peerKey != null) {
          principalPeerKeys.add(peerKey);
        }
      }
    }
    final rosterOnly = <AccessibilityContact>[];
    for (final item in _roster) {
      final rosterKey = normalizedAddressKey(item.jid);
      if (rosterKey != null && principalPeerKeys.contains(rosterKey)) continue;
      rosterOnly.add(
        AccessibilityContact(
          recipient: ComposerRecipient(
            target: Contact.address(
              address: item.jid,
              displayName: item.contactDisplayName ?? item.displayTitle,
              transport: MessageTransport.xmpp,
            ),
          ),
          subtitle: item.jid,
          source: AccessibilityContactSource.roster,
          unreadCount: 0,
        ),
      );
    }
    rosterOnly.sort(
      (a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    _contacts = [...orderedChats, ...rosterOnly];
  }

  Set<String> _purgeDismissedHighlights(Set<String> dismissedHighlights) {
    if (dismissedHighlights.isEmpty) return dismissedHighlights;
    final pruned = Set<String>.of(dismissedHighlights);
    final validInviteIds = {
      for (final invite in _invites)
        'invite-${invite.accountJid}/${invite.jid}',
    };
    pruned.removeWhere(
      (id) => id.startsWith('invite-') && !validInviteIds.contains(id),
    );
    final unreadDigests = _unreadDigest();
    pruned.removeWhere(
      (id) =>
          id.startsWith('unread-') &&
          !id.startsWith('unread-summary-') &&
          !unreadDigests.contains(id),
    );
    return pruned;
  }

  Set<String> _unreadDigest() {
    final digests = <String>{};
    for (final chat in _chats.where((chat) => chat.unreadCount > 0)) {
      digests.add('unread-${chat.chatId}-${chat.unreadCount}');
    }
    return digests;
  }

  AccessibilityContact _accessibilityContactForChat(Chat chat) {
    final String address;
    if (chat.defaultTransport.isXmpp) {
      final peerJid = normalizedBareAddressValue(chat.peerJid);
      if (peerJid == null) {
        throw StateError('XMPP chat ${chat.chatId} has no peer JID.');
      }
      address = peerJid;
    } else {
      address = chat.antiAbuseTargetAddress;
    }
    return AccessibilityContact(
      recipient: ComposerRecipient(target: Contact.chat(chat: chat)),
      subtitle: address,
      source: AccessibilityContactSource.chat,
      unreadCount: chat.unreadCount,
    );
  }

  Future<void> openConversation(String chatId) async {
    Chat? chat;
    for (final candidate in _chats) {
      if (candidate.chatId == chatId) {
        chat = candidate;
        break;
      }
    }
    if (chat?.open != true) await _chatsService.openChat(chatId);
  }

  Future<AccessibilityContact> continueAsPrincipal(
    AccessibilityContact contact,
  ) async {
    final principalJid = normalizedBareAddressValue(_chatsService.myJid);
    final chatId = contact.chatId;
    if (chatId == null ||
        principalJid == null ||
        !contact.isLinkedChat(principalJid)) {
      throw const FormatException('Linked chat is unavailable.');
    }
    final chat = await _chatsService.ensurePrincipalChatFor(chatId);
    return _accessibilityContactForChat(chat);
  }

  Future<void> decideInvite(Invite invite, {required bool accept}) async {
    final roster = _rosterService;
    if (roster == null) throw const FormatException('Roster is unavailable.');
    await roster.decideRosterInvitation(invite, accept: accept);
  }

  void dismissHighlight(String highlightId) {
    add(AccessibilityHighlightDismissed(highlightId));
  }
}
