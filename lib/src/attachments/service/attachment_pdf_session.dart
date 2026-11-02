// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/url_safety.dart';
import 'package:pdfrx/pdfrx.dart';

class AttachmentPdfSession {
  AttachmentPdfSession({
    required String path,
    required PdfPasswordProvider passwordProvider,
    Future<PdfDocument> Function(
      String path,
      PdfPasswordProvider passwordProvider,
    )?
    openDocument,
  }) {
    _documentRef = PdfDocumentRefByLoader(
      (_) => openDocument == null
          ? PdfDocument.openFile(path, passwordProvider: passwordProvider)
          : openDocument(path, passwordProvider),
      key: PdfDocumentRefKey(path, [identity]),
    );
    _document = _documentRef.resolveListenable();
    _release = _document.addListener(_documentChanged);
  }

  static const int _maximumTextCharacters = 128000;
  static const int _maximumPageLinks = 512;

  final Object identity = Object();
  late final PdfDocumentRef _documentRef;
  late final PdfDocumentListenable _document;
  void Function()? _release;

  PdfDocumentRef get documentRef => _documentRef;

  void _documentChanged() {}

  Future<int> open() async {
    final count = await _document.useDocument(
      (document) => document.pages.length,
    );
    if (count != null) return count;
    final error = _document.error;
    if (error != null) {
      Error.throwWithStackTrace(
        error,
        _document.stackTrace ?? StackTrace.current,
      );
    }
    throw const PdfException('Document did not load');
  }

  Future<AttachmentPdfPage> readPage(int pageNumber) async {
    final result = await _document.useDocument((document) async {
      RangeError.checkValueInInterval(pageNumber, 1, document.pages.length);
      final page = document.pages[pageNumber - 1];
      final text = await page.loadStructuredText();
      final links = await page.loadLinks(
        compact: true,
        enableAutoLinkDetection: false,
      );
      final pageLinks = <AttachmentPdfPageLink>[];
      for (
        var index = 0;
        index < links.length && index < _maximumPageLinks;
        index++
      ) {
        final link = links[index];
        final url = link.url;
        final destination = link.dest;
        if (url != null && destination == null) {
          final report = assessLinkSafety(
            raw: url.toString(),
            kind: LinkSafetyKind.message,
          );
          if (report != null && report.isSafe) {
            pageLinks.add(AttachmentPdfPageLink.external(index, report.uri));
          }
        } else if (destination != null &&
            url == null &&
            destination.pageNumber >= 1 &&
            destination.pageNumber <= document.pages.length) {
          pageLinks.add(
            AttachmentPdfPageLink.internal(index, destination.pageNumber),
          );
        }
      }
      return AttachmentPdfPage(
        text: text.fullText.length > _maximumTextCharacters
            ? text.fullText.substring(0, _maximumTextCharacters)
            : text.fullText,
        links: List.unmodifiable(pageLinks),
        truncated:
            text.fullText.length > _maximumTextCharacters ||
            links.length > _maximumPageLinks,
      );
    });
    if (result != null) return result;
    throw const PdfException('Document unavailable during page read');
  }

  void close() {
    _release?.call();
    _release = null;
  }
}

class AttachmentPdfPage {
  const AttachmentPdfPage({
    required this.text,
    required this.links,
    required this.truncated,
  });
  final String text;
  final List<AttachmentPdfPageLink> links;
  final bool truncated;
}

class AttachmentPdfPageLink {
  const AttachmentPdfPageLink.external(this.sourceIndex, Uri this.uri)
    : destinationPage = null;
  const AttachmentPdfPageLink.internal(this.sourceIndex, int page)
    : uri = null,
      destinationPage = page;
  final int sourceIndex;
  final Uri? uri;
  final int? destinationPage;
}
