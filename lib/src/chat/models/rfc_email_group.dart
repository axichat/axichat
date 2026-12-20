// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/storage/models.dart';

final class RfcEmailGroup {
  const RfcEmailGroup({
    required this.messages,
    required this.bodySources,
    required this.attachmentIdsByMessageId,
    required this.duplicateBodyMessageIds,
  });

  final List<Message> messages;
  final List<Message> bodySources;
  final Map<String, List<String>> attachmentIdsByMessageId;
  final Set<String> duplicateBodyMessageIds;

  Message get leader =>
      bodySources.where((message) => !hasAttachments(message)).firstOrNull ??
      messages.where((message) => !hasAttachments(message)).firstOrNull ??
      bodySources.firstOrNull ??
      messages.first;

  Message get quoteTarget =>
      bodySources.where(_hasDeltaMessageId).firstOrNull ??
      messages.where(_hasDeltaMessageId).firstOrNull ??
      leader;

  bool contains(Message message) =>
      messages.any((item) => item.stanzaID == message.stanzaID);

  bool isLeader(Message message) => leader.stanzaID == message.stanzaID;

  bool isBodySource(Message message) =>
      bodySources.any((item) => item.stanzaID == message.stanzaID);

  bool isDuplicateBodyMessage(Message message) =>
      duplicateBodyMessageIds.contains(message.stanzaID);

  String plainBody(String? Function(Message) htmlFor) => bodySources
      .map(
        (message) => rfcEmailBodyText(
          message: message,
          resolvedHtmlBody: htmlFor(message),
        ).trim(),
      )
      .where((body) => body.isNotEmpty)
      .join('\n\n');

  String? singleHtmlBody(String? Function(Message) htmlFor) {
    final bodies = bodySources
        .map(htmlFor)
        .map(HtmlContentCodec.normalizeHtml)
        .nonNulls
        .toList();
    return bodies.length == 1 ? bodies.single : null;
  }

  String forwardedPlainBody(String? Function(Message) htmlFor) => bodySources
      .map((part) => forwardedEmailBodyText(part, htmlFor(part)))
      .where((body) => body.isNotEmpty)
      .join('\n\n');

  String? forwardedHtmlBody(String? Function(Message) htmlFor) {
    if (bodySources.length <= 1) return singleHtmlBody(htmlFor);
    final sections = [
      for (final part in bodySources)
        (part: part, html: HtmlContentCodec.normalizeHtml(htmlFor(part))),
    ];
    if (sections.every((section) => section.html == null)) return null;
    return sections
        .map((section) {
          final html = section.html;
          return html == null
              ? HtmlContentCodec.fromPlainText(
                  forwardedEmailBodyText(section.part, null),
                )
              : HtmlContentCodec.toHtmlFragment(html);
        })
        .join('<br /><br />');
  }

  Message replyMessage(String? Function(Message) htmlFor) {
    final body = plainBody(htmlFor);
    return quoteTarget.copyWith(
      body: body.isEmpty ? quoteTarget.body : body,
      htmlBody: singleHtmlBody(htmlFor) ?? quoteTarget.htmlBody,
      fileMetadataID: null,
    );
  }

  bool hasAttachments(Message message) =>
      attachmentIdsByMessageId[message.stanzaID]?.isNotEmpty == true;

  bool get hasAnyAttachments =>
      attachmentIdsByMessageId.values.any((ids) => ids.isNotEmpty);

  bool shouldHideTimelineMessage(Message message) =>
      !isLeader(message) &&
      !hasAttachments(message) &&
      (isBodySource(message) ||
          isDuplicateBodyMessage(message) ||
          message.body?.trim().isNotEmpty == true ||
          message.htmlBody?.trim().isNotEmpty == true);

  bool shouldSuppressTimelineText(Message message) =>
      !isLeader(message) &&
      (hasAttachments(message) || isDuplicateBodyMessage(message));

  static bool _hasDeltaMessageId(Message message) {
    final deltaMsgId = message.deltaMsgId;
    return deltaMsgId != null && deltaMsgId > 0;
  }
}

Map<String, RfcEmailGroup> buildRfcEmailGroupsByMessageId({
  required List<Message> messages,
  required List<String> Function(Message message) attachmentsForMessage,
  required String Function(Message message) bodyTextForMessage,
  bool Function(Message message)? isAuthoritativeBody,
  String? Function(Message message)? htmlForMessage,
  bool requireMeaningfulBody = true,
  String? Function(Message) groupKeyForMessage = rfcEmailGroupKey,
}) {
  final grouped = <String, List<Message>>{};
  for (final message in messages) {
    final groupKey = groupKeyForMessage(message);
    if (groupKey == null) {
      continue;
    }
    grouped.putIfAbsent(groupKey, () => <Message>[]).add(message);
  }
  final byMessageId = <String, RfcEmailGroup>{};
  for (final messagesInGroup in grouped.values) {
    if (messagesInGroup.length < 2) {
      continue;
    }
    final orderedMessages = _messagesInRfcEmailOrder(messagesInGroup);
    if (!haveCompatibleRfcEmailSubjects(orderedMessages)) {
      continue;
    }
    final attachmentIdsByMessageId = <String, List<String>>{};
    for (final message in orderedMessages) {
      final attachmentIds = attachmentsForMessage(message)
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      attachmentIdsByMessageId[message.stanzaID] = attachmentIds;
    }
    final candidates = <_RfcEmailBodyCandidate>[];
    final duplicateBodyMessageIds = <String>{};
    final envelope = mixedEmailBodySource(orderedMessages);
    for (final message in orderedMessages) {
      if (envelope != null && envelope.stanzaID != message.stanzaID) {
        duplicateBodyMessageIds.add(message.stanzaID);
        continue;
      }
      final text = _canonicalRfcEmailBodyText(bodyTextForMessage(message));
      final html = HtmlContentCodec.normalizeHtml(
        htmlForMessage == null ? message.htmlBody : htmlForMessage(message),
      );
      if (text.isEmpty &&
          (html == null ||
              (envelope == null &&
                  !HtmlContentCodec.containsRenderableRemoteImages(html)))) {
        continue;
      }
      candidates.add(
        _RfcEmailBodyCandidate(
          message: message,
          bodyKey: (text, text.isEmpty ? html : null),
          hasHtml: html != null,
          authoritative: isAuthoritativeBody?.call(message) ?? false,
        ),
      );
    }
    final hasAuthoritativeCandidate = candidates.any(
      (candidate) => candidate.authoritative,
    );
    final bodySources = <(String, String?), _RfcEmailBodyCandidate>{};
    for (final candidate in candidates) {
      if (hasAuthoritativeCandidate && !candidate.authoritative) {
        duplicateBodyMessageIds.add(candidate.message.stanzaID);
        continue;
      }
      final existing = bodySources[candidate.bodyKey];
      if (existing == null) {
        bodySources[candidate.bodyKey] = candidate;
      } else if (candidate.hasHtml && !existing.hasHtml) {
        bodySources[candidate.bodyKey] = candidate;
        duplicateBodyMessageIds.add(existing.message.stanzaID);
      } else {
        duplicateBodyMessageIds.add(candidate.message.stanzaID);
      }
    }
    if (requireMeaningfulBody && bodySources.isEmpty) {
      continue;
    }
    final group = RfcEmailGroup(
      messages: List<Message>.unmodifiable(orderedMessages),
      bodySources: List<Message>.unmodifiable(
        bodySources.values.map((candidate) => candidate.message),
      ),
      attachmentIdsByMessageId: Map<String, List<String>>.unmodifiable(
        attachmentIdsByMessageId,
      ),
      duplicateBodyMessageIds: Set<String>.unmodifiable(
        duplicateBodyMessageIds,
      ),
    );
    for (final message in orderedMessages) {
      byMessageId[message.stanzaID] = group;
    }
  }
  return Map<String, RfcEmailGroup>.unmodifiable(byMessageId);
}

String _canonicalRfcEmailBodyText(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  return trimmed.replaceAll(RegExp(r'\s+'), ' ');
}

List<Message> _messagesInRfcEmailOrder(List<Message> messages) {
  final indexedMessages = <({int index, Message message})>[];
  for (var index = 0; index < messages.length; index += 1) {
    indexedMessages.add((index: index, message: messages[index]));
  }
  indexedMessages.sort((a, b) {
    final aTimestamp = a.message.timestamp;
    final bTimestamp = b.message.timestamp;
    if (aTimestamp != null && bTimestamp != null) {
      final timestampOrder = aTimestamp.compareTo(bTimestamp);
      if (timestampOrder != 0) {
        return timestampOrder;
      }
    }
    final aDeltaMsgId = a.message.deltaMsgId;
    final bDeltaMsgId = b.message.deltaMsgId;
    if (aDeltaMsgId != null && bDeltaMsgId != null) {
      final deltaOrder = aDeltaMsgId.compareTo(bDeltaMsgId);
      if (deltaOrder != 0) {
        return deltaOrder;
      }
    }
    if (aTimestamp != null && bTimestamp == null) {
      return -1;
    }
    if (aTimestamp == null && bTimestamp != null) {
      return 1;
    }
    return a.index.compareTo(b.index);
  });
  return [for (final indexedMessage in indexedMessages) indexedMessage.message];
}

String? rfcEmailGroupKey(Message message) {
  return message.emailRfcGroupKey;
}

String? resolvedEmailHtmlBodyForMessage({
  required Message message,
  required Map<int, String> emailFullHtmlByDeltaId,
  bool deriveHtmlIfMissing = true,
}) {
  final deltaMessageId = message.deltaMsgId;
  if (deltaMessageId == null) {
    return message.htmlBody;
  }
  return resolvedEmailHtmlBody(
    stored: message.htmlBody,
    full: emailFullHtmlByDeltaId[deltaMessageId],
    hydrated: message.hasRfc822BodyContent,
    deriveIfMissing: deriveHtmlIfMissing,
  );
}

String? resolvedEmailHtmlBody({
  required String? stored,
  required bool hydrated,
  String? full,
  bool deriveIfMissing = true,
}) {
  if (!hydrated) return full ?? stored;
  return emailHtmlHasVisibleBodyContent(
        stored,
        deriveIfMissing: deriveIfMissing,
      )
      ? stored
      : full;
}

EmailHtmlDerivation? emailHtmlDerivationForBody(
  String? html, {
  bool deriveIfMissing = true,
}) {
  final normalizedHtml = HtmlContentCodec.normalizeHtml(html);
  if (normalizedHtml == null) {
    return null;
  }
  return deriveIfMissing
      ? HtmlContentCodec.emailDerivations(normalizedHtml)
      : HtmlContentCodec.cachedEmailDerivations(normalizedHtml);
}

bool emailHtmlHasVisibleBodyContent(
  String? html, {
  bool deriveIfMissing = true,
}) {
  final derivation = emailHtmlDerivationForBody(
    html,
    deriveIfMissing: deriveIfMissing,
  );
  if (derivation == null) {
    return false;
  }
  return derivation.visibleBodyText.isNotEmpty ||
      derivation.containsRemoteImages;
}

String emailHtmlVisibleBodyText(String? html, {bool deriveIfMissing = true}) {
  final derivation = emailHtmlDerivationForBody(
    html,
    deriveIfMissing: deriveIfMissing,
  );
  if (derivation == null) {
    return '';
  }
  return derivation.visibleBodyText;
}

String rfcEmailBodyText({
  required Message message,
  required String? resolvedHtmlBody,
  bool deriveHtmlIfMissing = true,
}) => deriveRfcEmailBodyText(
  message: message,
  resolvedHtmlBody: resolvedHtmlBody,
  deriveHtmlIfMissing: deriveHtmlIfMissing,
).text;

({String text, bool complete}) deriveRfcEmailBodyText({
  required Message message,
  required String? resolvedHtmlBody,
  bool deriveHtmlIfMissing = true,
  bool compareGeneratedHtml = true,
}) {
  final body = _plainEmailBodyCandidate(message, message.body);
  final html = HtmlContentCodec.normalizeHtml(
    resolvedHtmlBody ?? message.htmlBody,
  );
  if (body.isEmpty ||
      (message.hasRfc822BodyContent &&
          HtmlContentCodec.looksLikeCssBodyText(body))) {
    final derivation = emailHtmlDerivationForBody(
      html,
      deriveIfMissing: deriveHtmlIfMissing,
    );
    return (
      text: derivation?.visibleBodyText ?? '',
      complete:
          html == null || (derivation != null && !derivation.exceededBudget),
    );
  }
  if (!compareGeneratedHtml ||
      html == null ||
      message.emailTextSource == EmailTextSource.plain ||
      message.emailTextSource == EmailTextSource.mixed) {
    return (text: body, complete: true);
  }
  final comparison = _convertGeneratedHtmlBodyText(
    message: message,
    body: body,
    normalizedHtml: html,
  );
  return (text: comparison.text ?? body, complete: comparison.complete);
}

String _plainEmailBodyCandidate(Message message, String? body) {
  final forwardedContent = splitForwardedBodyContent(
    body ?? '',
    decodeQuotedPrintable: false,
  );
  return message.emailBodyDisplayText(
    forwardedContent.body.trim().isEmpty ? body : forwardedContent.body,
  );
}

({String? text, bool complete}) _convertGeneratedHtmlBodyText({
  required Message message,
  required String body,
  required String normalizedHtml,
}) {
  final prepared = HtmlContentCodec.prepareEmailHtmlForFlutterHtmlResult(
    normalizedHtml,
    allowRemoteImages: false,
  );
  if (prepared == null) return (text: null, complete: false);
  final preparationComplete =
      !prepared.exceededBudget && !prepared.inspectionExceededBudget;
  if (!preparationComplete && message.emailTextSource != EmailTextSource.html) {
    return (text: null, complete: false);
  }
  final generatedText = HtmlContentCodec.toCompletePlainText(prepared.html);
  if (generatedText == null) return (text: null, complete: false);
  if (_plainEmailBodyCandidate(message, generatedText) != body) {
    return (text: null, complete: preparationComplete);
  }
  final visibleText = HtmlContentCodec.toCompletePlainText(
    prepared.html,
    includeLinkTargets: false,
  )?.trim();
  if (visibleText == null) return (text: null, complete: false);
  return (
    text: visibleText.isEmpty ? null : visibleText,
    complete: preparationComplete,
  );
}

final class _RfcEmailBodyCandidate {
  const _RfcEmailBodyCandidate({
    required this.message,
    required this.bodyKey,
    required this.hasHtml,
    required this.authoritative,
  });

  final Message message;
  final (String, String?) bodyKey;
  final bool hasHtml;
  final bool authoritative;
}

String forwardedEmailBodyText(Message message, String? html) {
  final quote = message.emailAttachmentQuote;
  if (quote != null) {
    return boundedQuotedEmailPlainText(
          quote,
          caption: message.hasGeneratedEmailAttachmentCaption
              ? null
              : message.body,
        ) ??
        (throw const FormatException('Forwarded email quote is too large.'));
  }
  if (message.hasGeneratedEmailAttachmentCaption) return '';
  final text = message.body?.trim() ?? '';
  if (text.isNotEmpty &&
      !(message.hasRfc822BodyContent &&
          HtmlContentCodec.looksLikeCssBodyText(text))) {
    return text;
  }
  return emailHtmlVisibleBodyText(html);
}

({String? subject, String body, String? htmlBody}) forwardedMessageContent(
  Message message, {
  required String? resolvedHtmlBody,
}) {
  final isEmailMessage =
      message.deltaChatId != null || message.deltaMsgId != null;
  final display = isEmailMessage
      ? ChatSubjectCodec.splitEmailBody(
          body: message.body,
          subject: message.subject,
        )
      : ChatSubjectCodec.splitDisplayBody(
          body: message.body,
          subject: message.subject,
        );
  final renderedText = display.body.trim();
  final originalSubject = display.subject?.trim();
  final originalBody = isEmailMessage
      ? forwardedEmailBodyText(message, resolvedHtmlBody)
      : renderedText.isEmpty
      ? emailHtmlVisibleBodyText(resolvedHtmlBody)
      : renderedText;
  final htmlBody = HtmlContentCodec.normalizeHtml(resolvedHtmlBody);
  final htmlDerivation = htmlBody == null
      ? null
      : HtmlContentCodec.emailDerivations(htmlBody);
  final shouldForwardHtml =
      isEmailMessage &&
      htmlDerivation != null &&
      HtmlContentCodec.shouldRenderRichEmailHtml(
        normalizedHtmlBody: htmlBody,
        normalizedHtmlText: htmlDerivation.visibleBodyText,
        renderedText: renderedText,
        derivation: htmlDerivation,
      );
  return (
    subject: originalSubject == null || originalSubject.isEmpty
        ? null
        : originalSubject,
    body: originalBody,
    htmlBody: shouldForwardHtml ? htmlBody : null,
  );
}

extension EmailForwardContent on EmailMessageView {
  RfcEmailGroup? get actionGroup {
    final stored = storedContent;
    if (stored != null) return stored._actionGroup(useStoredParts: true);
    return _actionGroup(useStoredParts: false);
  }

  List<String> Function(Message) _attachmentLookup() {
    Map<String, List<String>> indexAttachments() {
      final ids = <String, List<String>>{};
      for (final entry in attachmentMessages.entries) {
        ids.putIfAbsent(entry.value.stanzaID, () => <String>[]).add(entry.key);
      }
      return ids;
    }

    late final ids = indexAttachments();
    return (part) => ids[part.stanzaID] ?? const <String>[];
  }

  RfcEmailGroup? _actionGroup({
    required bool useStoredParts,
    bool forwarding = false,
    List<String> Function(Message)? attachmentsForMessage,
  }) => buildRfcEmailGroupsByMessageId(
    messages: parts,
    groupKeyForMessage: useStoredParts
        ? (part) => part.emailPartRoot
        : rfcEmailGroupKey,
    attachmentsForMessage: attachmentsForMessage ?? _attachmentLookup(),
    bodyTextForMessage: (part) => forwarding
        ? forwardedEmailBodyText(part, part.htmlBody)
        : rfcEmailBodyText(message: part, resolvedHtmlBody: part.htmlBody),
    isAuthoritativeBody: (part) => part.hasRfc822BodyContent,
    requireMeaningfulBody: false,
  )[message.stanzaID];

  Future<({DraftForwardedBlock block, List<String> attachments})>
  prepareForward({
    required String blockId,
    Future<List<String>> Function(Message)? loadAttachments,
    bool requireAllParts = false,
  }) async {
    if (!canForwardContent || parts.any((part) => part.retracted)) {
      throw const FormatException('Forwarded email content is unavailable.');
    }
    final attachmentsForMessage = _attachmentLookup();
    final group = _actionGroup(
      useStoredParts: requireAllParts,
      forwarding: true,
      attachmentsForMessage: attachmentsForMessage,
    );
    if (requireAllParts &&
        parts.length > 1 &&
        group?.messages.length != parts.length) {
      throw const FormatException('Cannot identify all forwarded email parts.');
    }
    final message = group == null ? this.message : group.leader;
    final content = forwardedMessageContent(
      message,
      resolvedHtmlBody: message.htmlBody,
    );
    final ids = <String>{};
    for (final part in group?.messages ?? [message]) {
      ids.addAll(
        loadAttachments == null
            ? attachmentsForMessage(part)
            : await loadAttachments(part),
      );
    }
    return (
      block: DraftForwardedBlock(
        blockId: blockId,
        sourceMessageId: message.stanzaID,
        sourceAccount: chat.accountJid,
        senderJid: message.senderJid,
        senderLabel:
            message.resolveForwardedOriginalSenderLabel() ?? message.senderJid,
        timestamp: message.timestamp,
        originalSubject: content.subject,
        originalPlainText: group == null
            ? content.body
            : group.forwardedPlainBody((part) => part.htmlBody),
        originalHtml: group == null
            ? content.htmlBody
            : group.forwardedHtmlBody((part) => part.htmlBody),
      ),
      attachments: ids.toList(growable: false),
    );
  }
}
