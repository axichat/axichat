// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_action_bloc.dart';

class AccessibilityActionState extends Equatable {
  static const Object _unset = Object();

  const AccessibilityActionState({
    this.visible = false,
    this.contacts = const [],
    this.invites = const [],
    this.drafts = const [],
    this.myJid,
    this.dismissedHighlights = const <String>{},
  });

  final bool visible;
  final List<AccessibilityContact> contacts;
  Iterable<AccessibilityContact> get sendableContacts =>
      contacts.where((contact) => contact.target.chat?.isXmppRoom != true);
  final List<Invite> invites;
  final List<Draft> drafts;
  final String? myJid;
  final Set<String> dismissedHighlights;

  AccessibilityActionState copyWith({
    bool? visible,
    List<AccessibilityContact>? contacts,
    List<Invite>? invites,
    List<Draft>? drafts,
    Object? myJid = _unset,
    Set<String>? dismissedHighlights,
  }) => AccessibilityActionState(
    visible: visible ?? this.visible,
    contacts: contacts ?? this.contacts,
    invites: invites ?? this.invites,
    drafts: drafts ?? this.drafts,
    myJid: myJid == _unset ? this.myJid : myJid as String?,
    dismissedHighlights: dismissedHighlights ?? this.dismissedHighlights,
  );

  @override
  List<Object?> get props => [
    visible,
    contacts,
    invites,
    drafts,
    myJid,
    dismissedHighlights,
  ];
}
