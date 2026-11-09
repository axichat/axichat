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

class AccessibilityHighlightDismissed extends AccessibilityActionEvent {
  const AccessibilityHighlightDismissed(this.highlightId);
  final String highlightId;
  @override
  List<Object?> get props => [highlightId];
}
