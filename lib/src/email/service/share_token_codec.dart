// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/storage/models.dart';

class LegacyShareMarker {
  static const int _minCapabilityLength = 16;
  static const int _maxCapabilityLength = 64;
  static final RegExp _pattern = RegExp(
    '^\\s*\\[s:([A-Z0-9]{$_minCapabilityLength,$_maxCapabilityLength})\\]\\s*',
    caseSensitive: false,
  );
  static const _footerLabel =
      r'(?:Please do not remove:|Bitte nicht entfernen:|Por favor no lo elimines:|Merci de ne pas supprimer :|请勿删除：|請勿移除：)';
  static final RegExp _footerPattern = RegExp(
    '(?:^|\\r?\\n)'
    '[ \\t]*(?:$_footerLabel[ \\t]+)?\\[s:'
    '([A-Z0-9]{$_minCapabilityLength,$_maxCapabilityLength})\\]'
    '[ \\t]*(?:\\r?\\n)*\$',
    caseSensitive: false,
  );
  static final RegExp _signatureSeparatorPattern = RegExp(
    r'(?:^|\r?\n)--[ \t]*$',
  );
  static const _quotedBlocks = r'(>[^\r\n]*(?:(?:\r?\n){1,2}>[^\r\n]*)*)';
  static final RegExp _replyFooterPattern = RegExp(
    '(?:^|\\r?\\n)[ \\t]*(?:$_footerLabel[ \\t]+)?\\[s:'
    '([A-Z0-9]{$_minCapabilityLength,$_maxCapabilityLength})\\]'
    '[ \\t]*(?:\\r?\\n){2}$_quotedBlocks'
    '(?:\\r?\\n)*\$',
    caseSensitive: false,
  );
  static final RegExp _tokenElementPattern = RegExp(
    r'''<span\b[^>]*?\sdata-axichat-share-token\s*=\s*(["'])([a-z0-9]+)\1[^>]*>\s*'''
    '(?:$_footerLabel\\s+)?'
    r'\[s:\2\]\s*</span>',
    caseSensitive: false,
  );
  static final RegExp _tokenFooterSeparatorPattern = RegExp(r'<br />\s*$');
  static final RegExp _visibleTokenHintPattern = RegExp(
    r'\[s:[A-Z0-9]{16,64}\]',
    caseSensitive: false,
  );

  static String? _stripPlainText(String? text) {
    if (text == null || text.isEmpty) return null;
    final match = _pattern.firstMatch(text);
    if (match != null) {
      final cleaned = text.substring(match.end);
      return cleaned.trimLeft();
    }
    final replyFooter = _replyFooterPattern.firstMatch(text);
    if (replyFooter != null) {
      final authored = text.substring(0, replyFooter.start).trimRight();
      final quoted = replyFooter.group(2)!;
      return authored.isEmpty ? quoted : '$authored\n\n$quoted';
    }
    final footerMatch = _footerPattern.firstMatch(text);
    if (footerMatch != null) {
      final cleaned = text
          .substring(0, footerMatch.start)
          .replaceFirst(_signatureSeparatorPattern, '');
      return cleaned.trimRight();
    }
    return null;
  }

  static String? stripInjectedToken(String? html) {
    final normalized = HtmlContentCodec.normalizeHtml(html);
    if (normalized == null) return null;
    if (!_tokenElementPattern.hasMatch(normalized)) return normalized;
    final trailingToken = _tokenElementPattern
        .allMatches(normalized)
        .lastOrNull;
    final withoutToken = normalized.replaceAll(_tokenElementPattern, '');
    final trimmed = withoutToken.trim();
    if (trailingToken != null &&
        normalized.substring(trailingToken.end).trim().isEmpty) {
      return trimmed.replaceAll(_tokenFooterSeparatorPattern, '').trim();
    }
    return trimmed;
  }

  static String? cleanedBody({
    required String? plainText,
    required String? html,
  }) {
    final direct = _stripPlainText(plainText);
    if (direct != null) return direct;
    final normalized = HtmlContentCodec.normalizeHtml(html);
    if (normalized == null) return null;
    if (_tokenElementPattern.hasMatch(normalized)) {
      return plainText?.trim() ??
          HtmlContentCodec.toPlainText(stripInjectedToken(normalized)!).trim();
    }
    if (!_visibleTokenHintPattern.hasMatch(normalized)) return null;
    return _stripPlainText(HtmlContentCodec.toPlainText(normalized));
  }

  static Message withCleanedProjection(
    Message message, {
    required String? rawBody,
    required String? cleanedBody,
  }) {
    final sections = message.emailTextSections;
    final data = message.pseudoMessageData;
    final stripPlainMarker = _stripPlainText(rawBody) != null;
    return message.copyWith(
      body: cleanedBody,
      htmlBody: stripInjectedToken(message.htmlBody),
      pseudoMessageData:
          message.emailTextSource == EmailTextSource.mixed && sections != null
          ? {
              ...?data,
              'emailTextSections': [
                if (rawBody == cleanedBody || cleanedBody?.isNotEmpty == true)
                  for (final section in sections)
                    switch (section) {
                      {'htmlBody': final String html}
                          when _tokenElementPattern.hasMatch(html) =>
                        {'htmlBody': stripInjectedToken(html)},
                      {'plainText': final String text} when stripPlainMarker =>
                        {'plainText': _stripPlainText(text) ?? text},
                      _ => section,
                    },
              ],
            }
          : data,
    );
  }
}
