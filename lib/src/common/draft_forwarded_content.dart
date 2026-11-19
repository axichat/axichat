// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/storage/models.dart';

final class DraftForwardedContent {
  const DraftForwardedContent({required this.plainText, this.htmlBody});

  final String plainText;
  final String? htmlBody;

  static DraftForwardedContent compose({
    required String introText,
    required List<DraftForwardedBlock> forwardedBlocks,
    bool quoteEmailOriginals = false,
  }) {
    final trimmedIntro = introText.trim();
    if (!forwardedBlocks.any((block) => block.hasContent)) {
      return DraftForwardedContent(plainText: trimmedIntro);
    }
    final plainParts = <String>[];
    final htmlParts = <String>[];
    if (trimmedIntro.isNotEmpty) {
      plainParts.add(trimmedIntro);
      final introHtml = HtmlContentCodec.fromPlainText(trimmedIntro);
      htmlParts.add(
        quoteEmailOriginals ? '<div dir="auto">$introHtml</div>' : introHtml,
      );
    }
    for (final block in forwardedBlocks) {
      if (block.isConverted) {
        final convertedText = block.convertedText ?? '';
        if (convertedText.trim().isEmpty) {
          continue;
        }
        plainParts.add(convertedText.trim());
        htmlParts.add(HtmlContentCodec.fromPlainText(convertedText));
        continue;
      }
      final plainBlock = plainForwardedBlock(block);
      if (quoteEmailOriginals) {
        plainParts.add(
          composeSyntheticReplyBody(body: '', quotedText: plainBlock),
        );
        htmlParts.add(_quotedEmailBlock(block));
        continue;
      }
      if (plainBlock.isNotEmpty) {
        plainParts.add(plainBlock);
      }
      final htmlHeader = _htmlForwardedHeader(block);
      final normalizedOriginalHtml = HtmlContentCodec.normalizeHtml(
        block.originalHtml,
      );
      final htmlBlock = normalizedOriginalHtml == null
          ? HtmlContentCodec.fromPlainText(plainBlock)
          : '$htmlHeader${_htmlQuotedContext(block)}<br /><br />'
                '${injectSyntheticForwardHtmlMarker(normalizedOriginalHtml)}';
      if (htmlBlock.trim().isNotEmpty) {
        htmlParts.add(htmlBlock);
      }
    }
    final html = htmlParts
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(quoteEmailOriginals ? '<br />' : '<br /><br />');
    return DraftForwardedContent(
      plainText: plainParts
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .join('\n\n'),
      htmlBody: HtmlContentCodec.normalizeHtml(html),
    );
  }

  static String? editableForwardedText(DraftForwardedBlock block) {
    final html = block.originalHtml;
    if (html == null) return plainForwardedBlock(block);
    final text = HtmlContentCodec.toCompletePlainText(html);
    if (text == null) return null;
    return plainForwardedBlock(block.copyWith(originalPlainText: text));
  }

  static String plainForwardedBlock(DraftForwardedBlock block) {
    return [
      ..._plainForwardedHeaderLines(block),
      '',
      if (block.quotedContext != null) _plainQuotedContext(block),
      block.originalPlainText.trim(),
    ].join('\n').trim();
  }

  static String _plainQuotedContext(DraftForwardedBlock block) {
    final context = block.quotedContext;
    if (context == null) return '';
    return [
      'Quoted reply from ${context.senderLabel.trim()}:',
      for (final line in context.plainText.trim().split('\n'))
        '> ${line.trimRight()}',
      '',
    ].join('\n');
  }

  static String _quotedEmailBlock(DraftForwardedBlock block) {
    final header = _plainForwardedHeaderLines(block).join('\n');
    final context = _plainQuotedContext(block);
    final originalHtml = stripSyntheticForwardHtmlMarker(block.originalHtml);
    final content = <String>[
      if (context.isNotEmpty)
        emailQuotedTextHtml(context, quoteStyle: emailQuoteStyle),
      if (originalHtml != null)
        HtmlContentCodec.toHtmlFragment(originalHtml)
      else if (block.originalPlainText.trim().isNotEmpty)
        emailQuotedTextHtml(
          block.originalPlainText,
          quoteStyle: emailQuoteStyle,
        ),
    ].join('<br /><br />');
    if (content.isEmpty) {
      return emailQuoteHtml(quotedHtml: HtmlContentCodec.fromPlainText(header));
    }
    return emailQuoteHtml(attribution: header, quotedHtml: content);
  }

  static List<String> _plainForwardedHeaderLines(DraftForwardedBlock block) {
    return <String>[
      forwardedMessageDivider,
      'From: ${_senderLine(block)}',
      if (block.timestamp != null)
        'Date: ${block.timestamp!.toUtc().toIso8601String()}',
      if (block.originalSubject?.trim().isNotEmpty == true)
        'Subject: ${block.originalSubject!.trim()}',
    ];
  }

  static String _htmlForwardedHeader(DraftForwardedBlock block) {
    return HtmlContentCodec.fromPlainText(
      _plainForwardedHeaderLines(block).join('\n'),
    );
  }

  static String _htmlQuotedContext(DraftForwardedBlock block) {
    final quotedContext = block.quotedContext;
    if (quotedContext == null) {
      return '';
    }
    return '<br /><br />${HtmlContentCodec.fromPlainText('Quoted reply from ${quotedContext.senderLabel.trim()}:\n'
    '${quotedContext.plainText.trim()}')}';
  }

  static String _senderLine(DraftForwardedBlock block) {
    final senderLabel = block.senderLabel.trim();
    final senderJid = block.senderJid.trim();
    if (senderJid.isEmpty || senderLabel == senderJid) {
      return senderLabel;
    }
    if (senderLabel.isEmpty) {
      return senderJid;
    }
    return '$senderLabel <$senderJid>';
  }
}
