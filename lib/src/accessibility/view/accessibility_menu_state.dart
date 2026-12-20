// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_action_menu.dart';

class _AccessibilityMenuState extends Equatable {
  const _AccessibilityMenuState({
    required this.data,
    required this.stack,
    required this.composerText,
    required this.newContactInput,
    required this.busy,
    required this.statusMessage,
    required this.errorMessage,
    required this.discardWarningActive,
    this.composerRevision = 0,
  });

  const _AccessibilityMenuState.initial(this.data)
    : stack = const [_AccessibilityStepEntry(kind: AccessibilityStepKind.root)],
      composerText = '',
      newContactInput = '',
      busy = false,
      statusMessage = null,
      errorMessage = null,
      discardWarningActive = false,
      composerRevision = 0;

  final AccessibilityActionState data;

  bool get visible => data.visible;
  List<AccessibilityContact> get contacts => data.contacts;
  List<Invite> get invites => data.invites;
  List<Draft> get drafts => data.drafts;
  String? get myJid => data.myJid;
  Set<String> get dismissedHighlights => data.dismissedHighlights;
  final List<_AccessibilityStepEntry> stack;
  final String composerText;
  final String newContactInput;
  final bool busy;
  final AccessibilityActionStatus? statusMessage;
  final AccessibilityActionError? errorMessage;
  final bool discardWarningActive;
  final int composerRevision;

  _AccessibilityStepEntry get currentEntry => stack.last;

  _AccessibilityMenuState withError(AccessibilityActionError error) =>
      copyWith(feedback: (status: statusMessage, error: error));

  _AccessibilityMenuState copyWith({
    AccessibilityActionState? data,
    List<_AccessibilityStepEntry>? stack,
    String? composerText,
    String? newContactInput,
    bool? busy,
    ({AccessibilityActionStatus? status, AccessibilityActionError? error})?
    feedback,
    bool? discardWarningActive,
    int? composerRevision,
  }) => _AccessibilityMenuState(
    data: data ?? this.data,
    stack: stack ?? this.stack,
    composerText: composerText ?? this.composerText,
    newContactInput: newContactInput ?? this.newContactInput,
    busy: busy ?? this.busy,
    statusMessage: feedback == null ? statusMessage : feedback.status,
    errorMessage: feedback == null ? errorMessage : feedback.error,
    discardWarningActive: discardWarningActive ?? this.discardWarningActive,
    composerRevision:
        composerRevision ??
        (stack != null || composerText != null
            ? this.composerRevision + 1
            : this.composerRevision),
  );

  @override
  List<Object?> get props => [
    data,
    stack,
    composerText,
    newContactInput,
    busy,
    statusMessage,
    errorMessage,
    discardWarningActive,
    composerRevision,
  ];
}

class _AccessibilityStepEntry extends Equatable {
  const _AccessibilityStepEntry({
    required this.kind,
    this.purpose,
    this.conversationId,
    this.recipients = const <AccessibilityContact>[],
    this.draftId,
    this.draftCausalToken,
    this.authoritativeDraftRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
    this.mayHaveBeenSent = false,
    this.savedComposerText = '',
    this.savedRecipientKeys = const <String>[],
  });

  final AccessibilityStepKind kind;
  final AccessibilityFlowPurpose? purpose;
  final String? conversationId;
  final List<AccessibilityContact> recipients;
  final int? draftId;
  final DraftCausalToken? draftCausalToken;
  final Map<ComposerRecipientKey, DraftRecipientData>
  authoritativeDraftRecipients;
  final bool mayHaveBeenSent;
  final String savedComposerText;
  final List<String> savedRecipientKeys;

  bool hasComposerChanges(String composerText) {
    return composerText != savedComposerText ||
        !listEquals(
          recipients
              .map((recipient) => recipient.recipientKey)
              .toList(growable: false),
          savedRecipientKeys,
        );
  }

  _AccessibilityStepEntry copyWith({
    String? conversationId,
    List<AccessibilityContact>? recipients,
    ({int? id, DraftCausalToken? token})? draft,
    Map<ComposerRecipientKey, DraftRecipientData>? authoritativeDraftRecipients,
    bool? mayHaveBeenSent,
    String? savedComposerText,
    List<String>? savedRecipientKeys,
  }) => _AccessibilityStepEntry(
    kind: kind,
    purpose: purpose,
    conversationId: switch (conversationId) {
      final value? => value,
      null => this.conversationId,
    },
    recipients: recipients ?? this.recipients,
    draftId: draft == null ? draftId : draft.id,
    draftCausalToken: draft == null ? draftCausalToken : draft.token,
    authoritativeDraftRecipients:
        authoritativeDraftRecipients ?? this.authoritativeDraftRecipients,
    mayHaveBeenSent: mayHaveBeenSent ?? this.mayHaveBeenSent,
    savedComposerText: savedComposerText ?? this.savedComposerText,
    savedRecipientKeys: savedRecipientKeys ?? this.savedRecipientKeys,
  );

  @override
  List<Object?> get props => [
    kind,
    purpose,
    conversationId,
    recipients,
    draftId,
    draftCausalToken,
    authoritativeDraftRecipients,
    mayHaveBeenSent,
    savedComposerText,
    savedRecipientKeys,
  ];
}
