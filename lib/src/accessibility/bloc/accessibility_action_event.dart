// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_action_bloc.dart';

sealed class AccessibilityActionEvent extends Equatable {
  const AccessibilityActionEvent();

  @override
  List<Object?> get props => const [];
}

class AccessibilityMenuOpened extends AccessibilityActionEvent {
  const AccessibilityMenuOpened();
}

class AccessibilityMenuClosed extends AccessibilityActionEvent {
  const AccessibilityMenuClosed();
}

class AccessibilityMenuBack extends AccessibilityActionEvent {
  const AccessibilityMenuBack();
}

class AccessibilityMenuJumpedTo extends AccessibilityActionEvent {
  const AccessibilityMenuJumpedTo(this.index);

  final int index;

  @override
  List<Object?> get props => [index];
}

class AccessibilityDiscardWarningRequested extends AccessibilityActionEvent {
  const AccessibilityDiscardWarningRequested();
}

class AccessibilityMenuActionTriggered extends AccessibilityActionEvent {
  const AccessibilityMenuActionTriggered(this.action);

  final AccessibilityMenuAction action;

  @override
  List<Object?> get props => [action];
}

class AccessibilityComposerChanged extends AccessibilityActionEvent {
  const AccessibilityComposerChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

class AccessibilityComposerRecipientsResolved extends AccessibilityActionEvent {
  const AccessibilityComposerRecipientsResolved({
    required this.composerRevision,
    required this.recipients,
    required this.authoritativeDraftRecipients,
    required this.accepted,
  });

  final int composerRevision;
  final List<AccessibilityContact> recipients;
  final Map<ComposerRecipientKey, DraftRecipientData>
  authoritativeDraftRecipients;
  final Completer<int?> accepted;

  @override
  List<Object?> get props => [composerRevision, recipients, accepted];
}

class AccessibilityRecipientRemoved extends AccessibilityActionEvent {
  const AccessibilityRecipientRemoved(this.recipientKey);

  final String recipientKey;

  @override
  List<Object?> get props => [recipientKey];
}

class AccessibilityComposerFinished extends AccessibilityActionEvent {
  const AccessibilityComposerFinished({this.status, this.error});

  final AccessibilityActionStatus? status;
  final AccessibilityActionError? error;

  @override
  List<Object?> get props => [status, error];
}

class AccessibilityComposerFeedbackChanged extends AccessibilityActionEvent {
  const AccessibilityComposerFeedbackChanged({this.status, this.error});

  final AccessibilityActionStatus? status;
  final AccessibilityActionError? error;

  @override
  List<Object?> get props => [status, error];
}

class AccessibilityNewContactChanged extends AccessibilityActionEvent {
  const AccessibilityNewContactChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

class AccessibilityConfirmNewContact extends AccessibilityActionEvent {
  const AccessibilityConfirmNewContact({required this.transport});

  final MessageTransport transport;

  @override
  List<Object?> get props => [transport];
}

class AccessibilityDataUpdated extends AccessibilityActionEvent {
  const AccessibilityDataUpdated({
    this.chats,
    this.roster,
    this.invites,
    this.drafts,
  });

  final List<Chat>? chats;
  final List<RosterItem>? roster;
  final List<Invite>? invites;
  final List<Draft>? drafts;

  @override
  List<Object?> get props => [chats, roster, invites, drafts];
}

class AccessibilityComposerActivityChanged extends AccessibilityActionEvent {
  const AccessibilityComposerActivityChanged(this.busy);

  final bool busy;

  @override
  List<Object?> get props => [busy];
}

class AccessibilityDraftIdUpdated extends AccessibilityActionEvent {
  const AccessibilityDraftIdUpdated({
    required this.draftId,
    this.causalToken,
    this.status,
    this.error,
  });

  final int? draftId;
  final DraftCausalToken? causalToken;
  final AccessibilityActionStatus? status;
  final AccessibilityActionError? error;

  @override
  List<Object?> get props => [draftId, causalToken, status, error];
}

class AccessibilityResolvedDraftOpened extends AccessibilityActionEvent {
  const AccessibilityResolvedDraftOpened({
    required this.draft,
    required this.shareSignatureEnabled,
  });

  final ResolvedDraft draft;
  final bool shareSignatureEnabled;

  @override
  List<Object?> get props => [draft, shareSignatureEnabled];
}
