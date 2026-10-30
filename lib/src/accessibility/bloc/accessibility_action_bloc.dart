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
import 'package:logging/logging.dart';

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
       _log = Logger('AccessibilityActionBloc'),
       super(const AccessibilityActionState.initial()) {
    on<AccessibilityMenuOpened>(_onMenuOpened);
    on<AccessibilityMenuClosed>(_onMenuClosed);
    on<AccessibilityMenuBack>(_onMenuBack);
    on<AccessibilityMenuActionTriggered>(_onMenuActionTriggered);
    on<AccessibilityComposerChanged>(_onComposerChanged);
    on<AccessibilityComposerRecipientsResolved>((event, emit) {
      if (state.composerRevision != event.composerRevision ||
          state.currentEntry.kind != AccessibilityStepKind.composer) {
        emit(
          state.copyWith(
            errorMessage: AccessibilityActionError.draftSendFailed,
          ),
        );
        event.accepted.complete(null);
        return;
      }
      final stack = List<AccessibilityStepEntry>.of(state.stack);
      stack[stack.length - 1] = state.currentEntry.copyWith(
        recipients: event.recipients,
        authoritativeDraftRecipients: event.authoritativeDraftRecipients,
      );
      emit(state.copyWith(stack: stack));
      event.accepted.complete(state.composerRevision);
    });
    on<AccessibilityComposerActivityChanged>((event, emit) {
      emit(
        state.copyWith(
          busy: event.busy,
          statusMessage: event.busy ? null : state.statusMessage,
          errorMessage: event.busy ? null : state.errorMessage,
        ),
      );
    });
    on<AccessibilityRecipientRemoved>(_onRecipientRemoved);
    on<AccessibilityComposerFinished>(_onComposerFinished);
    on<AccessibilityComposerFeedbackChanged>((event, emit) {
      emit(
        state.copyWith(statusMessage: event.status, errorMessage: event.error),
      );
    });
    on<AccessibilityNewContactChanged>(_onNewContactChanged);
    on<AccessibilityConfirmNewContact>(_onConfirmNewContact);
    on<AccessibilityDiscardWarningRequested>(_onDiscardWarningRequested);
    on<AccessibilityMenuJumpedTo>(_onMenuJumpedTo);
    on<AccessibilityDataUpdated>(_onDataUpdated);
    on<AccessibilityDraftIdUpdated>(_onDraftIdUpdated);
    on<AccessibilityResolvedDraftOpened>(_onResolvedDraftOpened);

    _chatSubscription = _chatsService.allChatsStream().listen(
      (items) => add(AccessibilityDataUpdated(chats: items)),
    );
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
  final Logger _log;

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

  void _onMenuOpened(
    AccessibilityMenuOpened event,
    Emitter<AccessibilityActionState> emit,
  ) {
    final nextState = state.copyWith(
      visible: true,
      statusMessage: null,
      errorMessage: null,
      discardWarningActive: false,
    );
    emit(nextState);
  }

  void _onMenuClosed(
    AccessibilityMenuClosed event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (_blockUnsafeExit(emit, targetIndex: -1)) {
      return;
    }
    final nextState = state.copyWith(
      visible: false,
      stack: const [AccessibilityStepEntry(kind: AccessibilityStepKind.root)],
      composerText: '',
      newContactInput: '',
      statusMessage: null,
      errorMessage: null,
      discardWarningActive: false,
    );
    emit(nextState);
  }

  void _onMenuBack(
    AccessibilityMenuBack event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (_blockUnsafeExit(emit, targetIndex: state.stack.length - 2)) {
      return;
    }
    if (state.stack.length <= 1) {
      emit(
        state.copyWith(
          visible: false,
          composerText: '',
          newContactInput: '',
          statusMessage: null,
          errorMessage: null,
          discardWarningActive: false,
        ),
      );
      return;
    }
    final nextStack = List<AccessibilityStepEntry>.of(state.stack)
      ..removeLast();
    if (state.currentEntry.kind == AccessibilityStepKind.contactPicker &&
        nextStack.last.kind == AccessibilityStepKind.composer) {
      nextStack[nextStack.length - 1] = nextStack.last.copyWith(
        addingRecipient: false,
      );
    }
    final nextState = state.copyWith(
      stack: nextStack,
      statusMessage: null,
      errorMessage: null,
      composerText: _composerEntryIndex(nextStack) == -1
          ? ''
          : state.composerText,
      newContactInput: '',
      discardWarningActive: false,
    );
    emit(nextState);
  }

  void _onDiscardWarningRequested(
    AccessibilityDiscardWarningRequested event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (!_hasUnsavedInput(state, targetIndex: -1) ||
        state.discardWarningActive) {
      return;
    }
    emit(
      state.copyWith(
        discardWarningActive: true,
        statusMessage: AccessibilityActionStatus.discardWarning,
        errorMessage: null,
      ),
    );
  }

  void _onMenuJumpedTo(
    AccessibilityMenuJumpedTo event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (event.index < 0 || event.index >= state.stack.length) return;
    if (event.index < state.stack.length - 1 &&
        _blockUnsafeExit(emit, targetIndex: event.index)) {
      return;
    }
    final nextStack = state.stack.take(event.index + 1).toList();
    if (state.currentEntry.kind == AccessibilityStepKind.contactPicker &&
        nextStack.last.kind == AccessibilityStepKind.composer) {
      nextStack[nextStack.length - 1] = nextStack.last.copyWith(
        addingRecipient: false,
      );
    }
    emit(
      state.copyWith(
        stack: nextStack,
        composerText: _composerEntryIndex(nextStack) == -1
            ? ''
            : state.composerText,
        newContactInput: nextStack.last.kind == AccessibilityStepKind.newContact
            ? state.newContactInput
            : '',
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _onMenuActionTriggered(
    AccessibilityMenuActionTriggered event,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final action = event.action;
    if (state.busy) return;
    if (action is AccessibilityNoopAction) {
      return;
    }
    if (action is AccessibilityNavigateAction) {
      _handleNavigateAction(action, emit);
      return;
    }
    if (action is AccessibilityCommandAction) {
      await _handleCommandAction(action, emit);
      return;
    }
    if (action is AccessibilitySelectContactAction) {
      await _handleContactSelection(action.contact, emit);
      return;
    }
    if (action is AccessibilityInviteDecisionAction) {
      _handleInviteDecision(action, emit);
      return;
    }
    if (action is AccessibilityDismissHighlightAction) {
      _handleDismissHighlight(action.highlightId, emit);
    }
  }

  void _onComposerChanged(
    AccessibilityComposerChanged event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (event.value == state.composerText) return;
    emit(
      state.copyWith(
        composerText: event.value,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  void _onRecipientRemoved(
    AccessibilityRecipientRemoved event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (state.stack.length <= 1) return;
    final nextStack = List<AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final filtered = entry.recipients
        .where((recipient) => recipient.recipientKey != event.recipientKey)
        .toList();
    nextStack[index] = entry.copyWith(recipients: filtered);
    emit(
      state.copyWith(
        stack: nextStack,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  void _onComposerFinished(
    AccessibilityComposerFinished event,
    Emitter<AccessibilityActionState> emit,
  ) {
    if (state.stack.length <= 1) return;
    final nextStack = List<AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final recipients = entry.kind == AccessibilityStepKind.composer
        ? const <AccessibilityContact>[]
        : entry.recipients;
    nextStack[index] = entry.copyWith(
      recipients: recipients,
      draftId: null,
      draftCausalToken: null,
      authoritativeDraftRecipients:
          const <ComposerRecipientKey, DraftRecipientData>{},
      savedComposerText: '',
      savedRecipientKeys: recipients
          .map((recipient) => recipient.recipientKey)
          .toList(growable: false),
    );
    emit(
      state.copyWith(
        stack: nextStack,
        composerText: '',
        statusMessage: event.status,
        errorMessage: event.error,
        discardWarningActive: false,
      ),
    );
  }

  void _onNewContactChanged(
    AccessibilityNewContactChanged event,
    Emitter<AccessibilityActionState> emit,
  ) {
    emit(
      state.copyWith(
        newContactInput: event.value,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _onConfirmNewContact(
    AccessibilityConfirmNewContact event,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final trimmed = state.newContactInput.trim();
    if (!trimmed.isValidJid) {
      emit(
        state.copyWith(errorMessage: AccessibilityActionError.jidInputInvalid),
      );
      return;
    }
    final contact = AccessibilityContact(
      recipient: ComposerRecipient(
        target: Contact.address(address: trimmed, transport: event.transport),
      ),
      subtitle: null,
      source: AccessibilityContactSource.manual,
      unreadCount: 0,
    );
    await _handleContactSelection(contact, emit);
  }

  void _onDraftIdUpdated(
    AccessibilityDraftIdUpdated event,
    Emitter<AccessibilityActionState> emit,
  ) {
    final nextStack = List<AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final recipientKeys = entry.recipients
        .map((recipient) => recipient.recipientKey)
        .toList(growable: false);
    nextStack[index] = entry.copyWith(
      draftId: event.draftId,
      draftCausalToken: event.causalToken,
      savedComposerText: state.composerText,
      savedRecipientKeys: recipientKeys,
    );
    emit(
      state.copyWith(
        stack: nextStack,
        statusMessage: event.status,
        errorMessage: event.error,
      ),
    );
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
    _refreshContacts();
    final dismissedHighlights = _purgeDismissedHighlights(
      state.dismissedHighlights,
    );
    var nextState = state.copyWith(
      contacts: _contacts,
      invites: _invites,
      drafts: _drafts,
      myJid: _chatsService.myJid,
      dismissedHighlights: dismissedHighlights,
    );
    final refreshedStack = _refreshRecipientSnapshots(nextState.stack);
    if (!identical(refreshedStack, nextState.stack)) {
      nextState = nextState.copyWith(
        stack: refreshedStack,
        composerRevision: nextState.composerRevision,
      );
    }
    if (nextState != state) {
      emit(nextState);
    }
  }

  void _refreshContacts() {
    final orderedChats = <AccessibilityContact>[];
    final principalJid = normalizedBareAddressValue(_chatsService.myJid);
    final principalPeerKeys = <String>{};
    for (final chat in _chats) {
      final contact = _accessibilityContactForChat(chat);
      orderedChats.add(contact);
      if (principalJid != null &&
          chat.defaultTransport.isXmpp &&
          chat.type == ChatType.chat &&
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
              displayName: item.contactDisplayName ?? item.title,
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

  List<AccessibilityStepEntry> _refreshRecipientSnapshots(
    List<AccessibilityStepEntry> stack,
  ) {
    var changed = false;
    final refreshed = <AccessibilityStepEntry>[];
    for (final entry in stack) {
      if (entry.recipients.isEmpty) {
        refreshed.add(entry);
        continue;
      }
      final updatedRecipients = entry.recipients.map((recipient) {
        for (final contact in _contacts) {
          if (contact.target.key == recipient.target.key) {
            final chat = contact.target.chat;
            return contact.copyWith(
              recipient: chat == null
                  ? recipient.recipient
                  : recipient.recipient.withTarget(
                      Contact.chat(
                        chat: chat,
                        shareSignatureEnabled:
                            recipient.target.shareSignatureEnabled,
                        transport: recipient.target.transport,
                      ),
                    ),
            );
          }
        }
        return recipient;
      }).toList();
      if (_sameRecipients(entry.recipients, updatedRecipients)) {
        refreshed.add(entry);
        continue;
      }
      refreshed.add(entry.copyWith(recipients: updatedRecipients));
      changed = true;
    }
    return changed ? refreshed : stack;
  }

  bool _sameRecipients(
    List<AccessibilityContact> current,
    List<AccessibilityContact> updated,
  ) {
    if (current.length != updated.length) return false;
    for (var index = 0; index < current.length; index++) {
      if (current[index] != updated[index]) {
        return false;
      }
    }
    return true;
  }

  Set<String> _purgeDismissedHighlights(Set<String> dismissedHighlights) {
    final pruned = Set<String>.of(dismissedHighlights);
    final validInviteIds = _invites.map((invite) => 'invite-${invite.jid}');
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

  int _composerEntryIndex(List<AccessibilityStepEntry> stack) {
    return stack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
  }

  bool _hasUnsavedInput(
    AccessibilityActionState state, {
    required int targetIndex,
  }) {
    final composerIndex = _composerEntryIndex(state.stack);
    if (composerIndex != -1 && targetIndex < composerIndex) {
      return state.stack[composerIndex].hasComposerChanges(state.composerText);
    }
    if (state.currentEntry.kind == AccessibilityStepKind.newContact &&
        targetIndex < state.stack.length - 1) {
      return state.newContactInput.trim().isNotEmpty;
    }
    return false;
  }

  bool _blockUnsafeExit(
    Emitter<AccessibilityActionState> emit, {
    required int targetIndex,
  }) {
    if (state.busy) return true;
    if (!_hasUnsavedInput(state, targetIndex: targetIndex) ||
        state.discardWarningActive) {
      return false;
    }
    emit(
      state.copyWith(
        discardWarningActive: true,
        statusMessage: AccessibilityActionStatus.discardWarning,
        errorMessage: null,
      ),
    );
    return true;
  }

  Set<String> _unreadDigest() {
    final digests = <String>{};
    for (final chat in _chats.where((chat) => chat.unreadCount > 0)) {
      digests.add('unread-${chat.chatId}-${chat.unreadCount}');
    }
    return digests;
  }

  void _handleNavigateAction(
    AccessibilityNavigateAction action,
    Emitter<AccessibilityActionState> emit,
  ) {
    final nextEntry = AccessibilityStepEntry(
      kind: action.step,
      purpose: action.purpose,
      recipients: state.stack.last.recipients,
      savedComposerText: state.composerText,
      savedRecipientKeys: state.stack.last.recipients
          .map((recipient) => recipient.recipientKey)
          .toList(growable: false),
    );
    final nextStack = List<AccessibilityStepEntry>.of(state.stack)
      ..add(nextEntry);
    emit(
      state.copyWith(
        stack: nextStack,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _handleCommandAction(
    AccessibilityCommandAction action,
    Emitter<AccessibilityActionState> emit,
  ) async {
    if (state.discardWarningActive) {
      emit(state.copyWith(discardWarningActive: false));
    }
    switch (action.command) {
      case AccessibilityCommand.openChat:
        final contact = action.contact;
        if (contact == null) return;
        await _openChatMessages(contact, emit);
        break;
      case AccessibilityCommand.continueLinkedChat:
        final contact = action.contact;
        final principalJid = normalizedBareAddressValue(_chatsService.myJid);
        if (contact == null ||
            principalJid == null ||
            !contact.isLinkedChat(principalJid)) {
          return;
        }
        await _continueLinkedChatAsPrincipal(contact, emit);
        break;
      case AccessibilityCommand.addRecipient:
        _enterRecipientPicker(emit);
        break;
      case AccessibilityCommand.backToContacts:
        add(const AccessibilityMenuBack());
        break;
      case AccessibilityCommand.closeMenu:
        add(const AccessibilityMenuClosed());
        break;
      case AccessibilityCommand.confirmNewContact:
        final transport = action.transport;
        if (transport == null) return;
        add(AccessibilityConfirmNewContact(transport: transport));
        break;
      case AccessibilityCommand.resumeDraft:
        break;
    }
  }

  void _onResolvedDraftOpened(
    AccessibilityResolvedDraftOpened event,
    Emitter<AccessibilityActionState> emit,
  ) {
    final draft = event.draft.draft;
    final snapshot = event.draft.recipients.toComposerRecipientSnapshot(
      shareSignatureEnabled: event.shareSignatureEnabled,
    );
    final recipients = <AccessibilityContact>[];
    for (var index = 0; index < event.draft.recipients.length; index += 1) {
      final resolved = event.draft.recipients[index];
      final composerRecipient = snapshot.recipients[index];
      recipients.add(
        AccessibilityContact(
          recipient: composerRecipient,
          subtitle: resolved.recipient.displayAddress,
          source: resolved.chat == null
              ? AccessibilityContactSource.manual
              : AccessibilityContactSource.chat,
          unreadCount: resolved.chat?.unreadCount ?? 0,
        ),
      );
    }
    final nextStack = List<AccessibilityStepEntry>.of(state.stack)
      ..add(
        AccessibilityStepEntry(
          kind: AccessibilityStepKind.composer,
          purpose: AccessibilityFlowPurpose.sendMessage,
          recipients: recipients,
          draftId: draft.id,
          draftCausalToken: draft.causalToken,
          authoritativeDraftRecipients: snapshot.draftRecipients,
          savedComposerText: draft.body ?? '',
          savedRecipientKeys: recipients
              .map((recipient) => recipient.recipientKey)
              .toList(growable: false),
        ),
      );
    final nextState = state.copyWith(
      stack: nextStack,
      composerText: draft.body ?? '',
      newContactInput: '',
      statusMessage: AccessibilityActionStatus.draftLoaded,
      errorMessage: null,
      discardWarningActive: false,
    );
    emit(nextState);
  }

  void _enterRecipientPicker(Emitter<AccessibilityActionState> emit) {
    final nextStack = List<AccessibilityStepEntry>.of(state.stack);
    final composerIndex = nextStack.lastIndexWhere(
      (entry) => entry.kind == AccessibilityStepKind.composer,
    );
    if (composerIndex == -1) return;
    nextStack[composerIndex] = nextStack[composerIndex].copyWith(
      addingRecipient: true,
    );
    nextStack.add(
      AccessibilityStepEntry(
        kind: AccessibilityStepKind.contactPicker,
        purpose: AccessibilityFlowPurpose.sendMessage,
        recipients: nextStack[composerIndex].recipients,
        addingRecipient: true,
      ),
    );
    emit(
      state.copyWith(stack: nextStack, statusMessage: null, errorMessage: null),
    );
  }

  Future<void> _handleContactSelection(
    AccessibilityContact contact,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final stack = List<AccessibilityStepEntry>.of(state.stack);
    if (state.stack.last.kind == AccessibilityStepKind.contactPicker) {
      final entry = state.stack.last;
      if (entry.purpose == AccessibilityFlowPurpose.sendMessage) {
        final recipients = _mergeRecipients(entry.recipients, contact);
        final nextStack = List<AccessibilityStepEntry>.of(state.stack);
        final previousIndex = nextStack.length - 2;
        if (previousIndex >= 0 &&
            nextStack[previousIndex].kind == AccessibilityStepKind.composer) {
          nextStack[previousIndex] = nextStack[previousIndex].copyWith(
            recipients: recipients,
            addingRecipient: false,
          );
          nextStack.removeLast();
        } else {
          nextStack[nextStack.length - 1] = entry.copyWith(
            recipients: recipients,
            addingRecipient: false,
          );
          nextStack.add(
            AccessibilityStepEntry(
              kind: AccessibilityStepKind.composer,
              purpose: AccessibilityFlowPurpose.sendMessage,
              recipients: recipients,
              savedComposerText: state.composerText,
              savedRecipientKeys: entry.recipients
                  .map((recipient) => recipient.recipientKey)
                  .toList(growable: false),
            ),
          );
        }
        final nextState = state.copyWith(
          stack: nextStack,
          composerText: state.composerText,
          newContactInput: '',
          statusMessage: null,
          errorMessage: null,
          discardWarningActive: false,
        );
        emit(nextState);
        return;
      }
      if (entry.purpose == AccessibilityFlowPurpose.openChat) {
        await _openChatMessages(contact, emit);
        return;
      }
    }
    if (stack.last.kind == AccessibilityStepKind.newContact) {
      final savedRecipientKeys = stack.last.recipients
          .map((recipient) => recipient.recipientKey)
          .toList(growable: false);
      final recipients = _mergeRecipients(stack.last.recipients, contact);
      final composerIndex = stack.lastIndexWhere(
        (entry) => entry.kind == AccessibilityStepKind.composer,
      );
      final List<AccessibilityStepEntry> nextStack;
      if (composerIndex >= 0) {
        nextStack = stack.take(composerIndex + 1).toList();
        nextStack[composerIndex] = nextStack[composerIndex].copyWith(
          recipients: recipients,
          addingRecipient: false,
        );
      } else {
        nextStack = stack
          ..removeLast()
          ..add(
            AccessibilityStepEntry(
              kind: AccessibilityStepKind.composer,
              purpose: AccessibilityFlowPurpose.sendMessage,
              recipients: recipients,
              savedComposerText: state.composerText,
              savedRecipientKeys: savedRecipientKeys,
            ),
          );
      }
      emit(
        state.copyWith(
          stack: nextStack,
          newContactInput: '',
          statusMessage: null,
          errorMessage: null,
          discardWarningActive: false,
        ),
      );
    }
  }

  List<AccessibilityContact> _mergeRecipients(
    List<AccessibilityContact> recipients,
    AccessibilityContact next,
  ) {
    final existing = Map<String, AccessibilityContact>.fromEntries(
      recipients.map((entry) => MapEntry(entry.recipientKey, entry)),
    );
    existing[next.recipientKey] = next;
    return existing.values.toList();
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
      recipient: ComposerRecipient(
        target: Contact.chat(chat: chat, shareSignatureEnabled: false),
      ),
      subtitle: address,
      source: AccessibilityContactSource.chat,
      unreadCount: chat.unreadCount,
    );
  }

  Future<void> _continueLinkedChatAsPrincipal(
    AccessibilityContact contact,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final chatId = contact.chatId;
    if (chatId == null) {
      throw StateError('A linked chat must have a stored chat ID.');
    }
    final principalChat = await _chatsService.ensurePrincipalChatFor(chatId);
    await _openChatMessages(_accessibilityContactForChat(principalChat), emit);
  }

  void _handleInviteDecision(
    AccessibilityInviteDecisionAction action,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final roster = _rosterService;
    if (roster == null) return;
    if (state.busy) return;
    emit(state.copyWith(busy: true, statusMessage: null, errorMessage: null));
    try {
      if (action.accept) {
        await roster.addToRoster(
          jid: action.invite.jid,
          title: action.invite.title,
        );
      } else {
        await roster.rejectSubscriptionRequest(action.invite.jid);
      }
      emit(
        state.copyWith(
          busy: false,
          statusMessage: action.accept
              ? AccessibilityActionStatus.inviteAccepted
              : AccessibilityActionStatus.inviteDismissed,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.warning('Invite decision failed', error, stackTrace);
      emit(
        state.copyWith(
          busy: false,
          errorMessage: AccessibilityActionError.inviteUpdateFailed,
        ),
      );
    }
  }

  void _handleDismissHighlight(
    String highlightId,
    Emitter<AccessibilityActionState> emit,
  ) {
    final dismissed = Set<String>.of(state.dismissedHighlights)
      ..add(highlightId);
    emit(state.copyWith(dismissedHighlights: dismissed));
  }

  Future<void> _openChatMessages(
    AccessibilityContact contact,
    Emitter<AccessibilityActionState> emit,
  ) async {
    final chatId = contact.chatId;
    if (chatId == null) {
      emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
      return;
    }
    Chat? chat;
    for (final entry in _chats) {
      if (entry.chatId == chatId) {
        chat = entry;
        break;
      }
    }
    if (chat?.open != true) {
      await _chatsService.openChat(chatId);
    }
    final nextStack = List<AccessibilityStepEntry>.of(state.stack);
    final newEntry = AccessibilityStepEntry(
      kind: AccessibilityStepKind.conversation,
      purpose: AccessibilityFlowPurpose.openChat,
      recipients: [contact],
      savedComposerText: state.composerText,
      savedRecipientKeys: <String>[contact.recipientKey],
    );
    if (nextStack.isNotEmpty &&
        (nextStack.last.kind == AccessibilityStepKind.chatMessages ||
            nextStack.last.kind == AccessibilityStepKind.conversation ||
            nextStack.last.kind == AccessibilityStepKind.composer)) {
      nextStack[nextStack.length - 1] = nextStack.last.copyWith(
        recipients: [contact],
        savedComposerText: state.composerText,
        savedRecipientKeys: <String>[contact.recipientKey],
      );
    } else {
      nextStack.add(newEntry);
    }
    final nextState = state.copyWith(
      visible: true,
      stack: nextStack,
      statusMessage: null,
      errorMessage: null,
      discardWarningActive: false,
    );
    emit(nextState);
  }
}
