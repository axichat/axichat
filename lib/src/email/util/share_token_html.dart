// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/email/service/share_token_codec.dart';

class ShareTokenHtmlCodec {
  static const String _tokenDataAttribute = 'data-axichat-share-token';
  static const String _tokenRoleAttribute = 'data-axichat-share-token-role';
  static const String _tokenRolePrefix = 'prefix';
  static const String _tokenRoleFooter = 'footer';
  static const String _tokenHiddenStyle = 'display:none';
  static const String _tokenStyleAttribute = 'style';
  static const String _tokenTagName = 'span';
  static const String _tokenFooterSeparator = '<br /><br />';
  static const String _emptyBody = '';
  static const String _space = ' ';
  static const String _tokenElementPatternSource =
      '<$_tokenTagName\\b[^>]*$_tokenDataAttribute="[^"]+"[^>]*>.*?</$_tokenTagName>';
  static const String _tokenFooterSeparatorPatternSuffix = r'\s*$';

  static final RegExp _tokenAttributePattern = RegExp(
    '''$_tokenDataAttribute\\s*=\\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  static final RegExp _tokenElementPattern = RegExp(
    _tokenElementPatternSource,
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _tokenFooterSeparatorPattern = RegExp(
    '${RegExp.escape(_tokenFooterSeparator)}$_tokenFooterSeparatorPatternSuffix',
    caseSensitive: false,
  );
  static final RegExp _visibleTokenHintPattern = RegExp(
    r'\[s:[A-Z0-9]{16,64}\]',
    caseSensitive: false,
  );

  static String? injectToken({
    required String? html,
    required String token,
    bool asSignature = false,
    String? footerLabel,
  }) {
    final normalized = HtmlContentCodec.normalizeHtml(html);
    if (normalized == null) return null;

    final trimmed = _tokenElementPattern.hasMatch(normalized)
        ? stripInjectedToken(normalized)!
        : normalized;
    final plain = HtmlContentCodec.toPlainText(trimmed);
    if (ShareTokenCodec.stripToken(plain) != null) {
      return trimmed;
    }

    final tokenText = asSignature
        ? ShareTokenCodec.injectToken(
            token: token,
            body: _emptyBody,
            asSignature: true,
            footerLabel: footerLabel,
          )
        : ShareTokenCodec.decorateToken(token);
    final role = asSignature ? _tokenRoleFooter : _tokenRolePrefix;
    final tokenElement = _buildTokenElement(
      token: token,
      text: tokenText,
      role: role,
    );

    if (asSignature) {
      return '$tokenElement$trimmed';
    }
    return '$tokenElement$_space$trimmed';
  }

  static String? stripInjectedToken(String? html) {
    final normalized = HtmlContentCodec.normalizeHtml(html);
    if (normalized == null) return null;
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

  static ShareTokenParseResult? parseToken({
    required String? plainText,
    required String? html,
  }) {
    final direct = ShareTokenCodec.stripToken(plainText);
    if (direct != null) {
      return direct;
    }
    final normalized = HtmlContentCodec.normalizeHtml(html);
    if (normalized == null) return null;
    final attributeMatch = _tokenAttributePattern.firstMatch(normalized);
    if (attributeMatch != null) {
      final token = _validatedToken(attributeMatch.group(1));
      if (token == null) {
        return null;
      }
      final cleanedBody = plainText?.trim();
      if (cleanedBody != null) {
        return ShareTokenParseResult(token: token, cleanedBody: cleanedBody);
      }
      final plain = HtmlContentCodec.toPlainText(
        stripInjectedToken(normalized) ?? normalized,
      );
      return ShareTokenParseResult(token: token, cleanedBody: plain.trim());
    }
    if (!_visibleTokenHintPattern.hasMatch(normalized)) {
      return null;
    }
    final plain = HtmlContentCodec.toPlainText(normalized);
    return ShareTokenCodec.stripToken(plain);
  }

  static String? _validatedToken(String? token) {
    final normalized = token?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return ShareTokenCodec.stripToken(
      ShareTokenCodec.decorateToken(normalized),
    )?.token;
  }

  static String _buildTokenElement({
    required String token,
    required String text,
    required String role,
  }) {
    final encodedText = HtmlContentCodec.fromPlainText(text);
    return '<$_tokenTagName '
        '$_tokenDataAttribute="$token" '
        '$_tokenRoleAttribute="$role" '
        '$_tokenStyleAttribute="$_tokenHiddenStyle">'
        '$encodedText'
        '</$_tokenTagName>';
  }
}
