// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart' show XmppException;
import 'package:axichat/src/email/service/email_service.dart'
    show EmailServiceException;
import 'package:axichat/src/common/media_decode_safety.dart';
import 'package:axichat/src/common/network_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/email_html_structure_extension.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:mime/mime.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

const Duration _emailImageDownloadTimeout = Duration(seconds: 15);
const Duration _emailImageDecodeTimeout = Duration(seconds: 2);
const int _emailImageMaxBytes = 4 * 1024 * 1024;
const int _emailImageMaxPixels = 16 * 1024 * 1024;
const int _emailImageMaxFrames = 60;
const int _emailImageMinDimension = 1;
const int _emailImageMaxRedirects = 3;
const String _emailImageMimePrefix = 'image/';
const String _emailImageMimeDetectPlaceholder = 'email-image';
const String _emailImageHttpsScheme = 'https';
const String _emailImageDataScheme = 'data';
const Set<String> _emailImageAllowedSchemes = <String>{_emailImageHttpsScheme};
const ImageDecodeLimits _emailImageDecodeLimits = ImageDecodeLimits(
  maxBytes: _emailImageMaxBytes,
  maxPixels: _emailImageMaxPixels,
  maxFrames: _emailImageMaxFrames,
  minDimension: _emailImageMinDimension,
  decodeTimeout: _emailImageDecodeTimeout,
);
final _cachedEmailImageBytes = _EmailImageByteCache();
final _pendingEmailImageDownloads = <String, Future<Uint8List?>>{};

@visibleForTesting
void clearEmailImageByteCacheForTesting() {
  _cachedEmailImageBytes.clear();
}

@visibleForTesting
void cacheEmailImageBytesForTesting(String key, Uint8List bytes) {
  _cachedEmailImageBytes.put(key, bytes);
}

@visibleForTesting
Uint8List? cachedEmailImageBytesForTesting(String key) {
  return _cachedEmailImageBytes.get(key);
}

@visibleForTesting
bool emailImageByteCacheContainsForTesting(String key) {
  return _cachedEmailImageBytes.containsKey(key);
}

@visibleForTesting
int emailImageByteCacheEntryCountForTesting() {
  return _cachedEmailImageBytes.entryCount;
}

@visibleForTesting
int emailImageByteCacheSizeBytesForTesting() {
  return _cachedEmailImageBytes.sizeBytes;
}

class _EmailImageByteCache {
  static const int _maxEntries = 64;
  static const int _maxSizeBytes = 24 * 1024 * 1024;

  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _sizeBytes = 0;

  int get entryCount => _entries.length;

  int get sizeBytes => _sizeBytes;

  Uint8List? get(String key) {
    final bytes = _entries.remove(key);
    if (bytes == null) return null;
    _entries[key] = bytes;
    return bytes;
  }

  void put(String key, Uint8List bytes) {
    if (key.trim().isEmpty || bytes.isEmpty) return;
    final previous = _entries.remove(key);
    if (previous != null) {
      _sizeBytes -= previous.length;
    }
    _entries[key] = bytes;
    _sizeBytes += bytes.length;
    _evictIfNeeded();
  }

  bool containsKey(String key) {
    return _entries.containsKey(key);
  }

  void clear() {
    _entries.clear();
    _sizeBytes = 0;
  }

  void _evictIfNeeded() {
    while (_entries.length > _maxEntries || _sizeBytes > _maxSizeBytes) {
      final oldestKey = _entries.keys.first;
      final oldestBytes = _entries.remove(oldestKey);
      if (oldestBytes == null) continue;
      _sizeBytes -= oldestBytes.length;
    }
  }
}

TagExtension createEmailImageExtension({required bool shouldLoad}) {
  return TagExtension(
    tagsToExtend: {'img'},
    builder: (extensionContext) {
      final src = extensionContext.attributes['src'];
      if (src == null || src.trim().isEmpty) {
        return const SizedBox.shrink();
      }
      return _EmailHtmlImage(
        src: src,
        shouldLoad: shouldLoad,
        layout: _emailImageLayoutFromAttributes(extensionContext.attributes),
      );
    },
  );
}

List<HtmlExtension> createEmailHtmlExtensions({
  required bool shouldLoadImages,
  bool collapseQuotes = false,
  Color? quoteForegroundColor,
}) {
  return <HtmlExtension>[
    if (collapseQuotes) _EmailQuoteExtension(quoteForegroundColor),
    const EmailHtmlStructureExtension(),
    createEmailImageExtension(shouldLoad: shouldLoadImages),
  ];
}

void deferEmailQuote(dom.Element quote) {
  final placeholder = _EmailQuotePlaceholder();
  quote.replaceWith(placeholder);
  placeholder.content.append(quote);
}

class _EmailQuotePlaceholder extends dom.Element {
  _EmailQuotePlaceholder() : super.tag('blockquote');

  final content = dom.Element.tag('body');
}

class _EmailQuoteExtension extends HtmlExtension {
  const _EmailQuoteExtension(this.foregroundColor);

  final Color? foregroundColor;

  @override
  Set<String> get supportedTags => const {'blockquote'};

  @override
  bool matches(ExtensionContext context) =>
      context.node is _EmailQuotePlaceholder;

  @override
  StyledElement prepare(
    ExtensionContext context,
    List<StyledElement> children,
  ) => super.prepare(context, children)..style = Style(display: Display.block);

  @override
  InlineSpan build(ExtensionContext context) {
    final placeholder = context.node as _EmailQuotePlaceholder;
    final parser = context.parser;
    final inherited = context.style!;
    return WidgetSpan(
      child: _EmailQuotedBlock(
        key: ObjectKey(placeholder),
        foregroundColor: foregroundColor,
        child: Builder(
          builder: (_) => Html.fromElement(
            documentElement: placeholder.content,
            shrinkWrap: parser.shrinkWrap,
            extensions: parser.extensions,
            style: {
              ...parser.style,
              'body': inherited.copyOnlyInherited(
                parser.style['body'] ?? Style(),
              ),
            },
            onLinkTap: parser.onLinkTap,
            onAnchorTap: parser.onAnchorTap,
          ),
        ),
      ),
    );
  }
}

enum _QuoteDisplay { collapsed, loading, expanded }

class _EmailQuotedBlock extends StatefulWidget {
  const _EmailQuotedBlock({
    super.key,
    required this.child,
    this.foregroundColor,
  });

  final Widget child;
  final Color? foregroundColor;

  @override
  State<_EmailQuotedBlock> createState() => _EmailQuotedBlockState();
}

class _EmailQuotedBlockState extends State<_EmailQuotedBlock>
    with SingleTickerProviderStateMixin {
  AnimationController? _spinner;
  _QuoteDisplay _display = _QuoteDisplay.collapsed;

  @override
  void dispose() {
    _spinner?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    switch (_display) {
      case _QuoteDisplay.loading:
        return;
      case _QuoteDisplay.expanded:
        setState(() => _display = _QuoteDisplay.collapsed);
      case _QuoteDisplay.collapsed:
        _spinner ??= AnimationController(
          vsync: this,
          value:
              baseAnimationDuration.inMicroseconds /
              CircularProgressIndicator.defaultAnimationDuration.inMicroseconds,
        );
        setState(() => _display = _QuoteDisplay.loading);
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) setState(() => _display = _QuoteDisplay.expanded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.xs,
      children: [
        ProgressIndicatorTheme(
          data: ProgressIndicatorTheme.of(
            context,
          ).copyWith(controller: _spinner),
          child: EmailQuotedHistoryToggle(
            expanded: _display == _QuoteDisplay.expanded,
            loading: _display == _QuoteDisplay.loading,
            foregroundColor: widget.foregroundColor,
            onPressed: _toggle,
          ),
        ),
        if (_display == _QuoteDisplay.expanded)
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth <= context.sizing.menuMinWidth
                ? widget.child
                : DecoratedBox(
                    decoration: BoxDecoration(
                      border: BorderDirectional(start: context.borderSide),
                    ),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: context.spacing.s,
                      ),
                      child: widget.child,
                    ),
                  ),
          ),
      ],
    );
  }
}

Map<String, Style> createEmailHtmlStyles({
  required double fallbackFontSize,
  Color? textColor,
  Color? linkColor,
}) {
  final baseFontSize = FontSize(fallbackFontSize);

  Style inlineStyle({
    Color? color,
    FontSize? fontSize,
    TextDecoration? textDecoration,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
  }) => Style(
    color: color,
    fontSize: fontSize,
    textDecoration: textDecoration,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    verticalAlign: VerticalAlign.bottom,
  );

  Style rootStyle() => Style(
    margin: Margins.zero,
    padding: HtmlPaddings.zero,
    color: textColor,
    fontSize: baseFontSize,
  );

  final quoteStyle = Style(color: textColor, fontSize: baseFontSize).copyWith(
    border: Border.fromBorderSide(BorderSide.none),
    margin: Margins.zero,
    padding: HtmlPaddings.zero,
  );

  return <String, Style>{
    'html': rootStyle(),
    'body': rootStyle(),
    'span': inlineStyle(color: textColor, fontSize: baseFontSize),
    'blockquote': quoteStyle,
    'axi-email-text': Style(display: Display.block),
    'hr': Style(
      display: Display.none,
      margin: Margins.zero,
      padding: HtmlPaddings.zero,
    ),
    'strong': inlineStyle(
      color: textColor,
      fontSize: baseFontSize,
      fontWeight: FontWeight.w700,
    ),
    'em': inlineStyle(
      color: textColor,
      fontSize: baseFontSize,
      fontStyle: FontStyle.italic,
    ),
    'b': inlineStyle(
      color: textColor,
      fontSize: baseFontSize,
      fontWeight: FontWeight.w700,
    ),
    'i': inlineStyle(
      color: textColor,
      fontSize: baseFontSize,
      fontStyle: FontStyle.italic,
    ),
    'u': inlineStyle(
      color: textColor,
      fontSize: baseFontSize,
      textDecoration: TextDecoration.underline,
    ),
    'img': inlineStyle(),
    'a': inlineStyle(
      color: linkColor,
      fontSize: baseFontSize,
      textDecoration: TextDecoration.underline,
    ),
  };
}

class _EmailHtmlImage extends StatelessWidget {
  const _EmailHtmlImage({
    required this.src,
    required this.shouldLoad,
    required this.layout,
  });

  final String src;
  final bool shouldLoad;
  final _EmailImageLayoutSpec layout;

  @override
  Widget build(BuildContext context) {
    if (src == HtmlContentCodec.blockedRemoteEmailImagePlaceholderDataUri) {
      return _EmailHtmlImageFrame(
        layout: layout,
        builder: (_, _, _, _) => const EmailImagePlaceholder(),
      );
    }
    final embeddedBytes = _embeddedEmailImageBytes(src);
    if (embeddedBytes != null) {
      return _EmailEmbeddedImage(bytes: embeddedBytes, layout: layout);
    }
    final uri = _safeEmailImageUri(src);
    if (uri == null) {
      return const SizedBox.shrink();
    }
    if (!shouldLoad) {
      return const SizedBox.shrink();
    }
    return _EmailImageLoader(uri: uri, layout: layout);
  }
}

class _EmailImageLoader extends StatefulWidget {
  const _EmailImageLoader({required this.uri, required this.layout});

  final Uri uri;
  final _EmailImageLayoutSpec layout;

  @override
  State<_EmailImageLoader> createState() => _EmailImageLoaderState();
}

class _EmailImageLoaderState extends State<_EmailImageLoader> {
  late Future<Uint8List?> _future = _loadEmailImageBytes(widget.uri);

  @override
  void didUpdateWidget(covariant _EmailImageLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri) {
      _future = _loadEmailImageBytes(widget.uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AxiProgressIndicator();
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return const EmailImagePlaceholder(isError: true);
        }
        return _EmailHtmlImageFrame(
          layout: widget.layout,
          builder: (width, height, decodeWidth, decodeHeight) => Image(
            image: resizeImageProviderToFit(
              provider: MemoryImage(bytes),
              width: resolveImageCacheDimension(
                logicalExtent: decodeWidth,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
              height: resolveImageCacheDimension(
                logicalExtent: decodeHeight,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
            ),
            width: width,
            height: height,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) {
              return const EmailImagePlaceholder(isError: true);
            },
          ),
        );
      },
    );
  }
}

class _EmailEmbeddedImage extends StatefulWidget {
  const _EmailEmbeddedImage({required this.bytes, required this.layout});

  final Uint8List bytes;
  final _EmailImageLayoutSpec layout;

  @override
  State<_EmailEmbeddedImage> createState() => _EmailEmbeddedImageState();
}

class _EmailEmbeddedImageState extends State<_EmailEmbeddedImage> {
  late Future<Uint8List?> _future = _validateEmbeddedEmailImageBytes(
    widget.bytes,
  );

  @override
  void didUpdateWidget(covariant _EmailEmbeddedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bytes != widget.bytes) {
      _future = _validateEmbeddedEmailImageBytes(widget.bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AxiProgressIndicator();
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return const EmailImagePlaceholder(isError: true);
        }
        return _EmailHtmlImageFrame(
          layout: widget.layout,
          builder: (width, height, decodeWidth, decodeHeight) => Image(
            image: resizeImageProviderToFit(
              provider: MemoryImage(bytes),
              width: resolveImageCacheDimension(
                logicalExtent: decodeWidth,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
              height: resolveImageCacheDimension(
                logicalExtent: decodeHeight,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              ),
            ),
            width: width,
            height: height,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) {
              return const EmailImagePlaceholder(isError: true);
            },
          ),
        );
      },
    );
  }
}

class _EmailImageLayoutSpec {
  const _EmailImageLayoutSpec({
    this.widthPx,
    this.widthPercent,
    this.heightPx,
    this.heightPercent,
    this.maxWidthPx,
    this.maxWidthPercent,
  });

  final double? widthPx;
  final double? widthPercent;
  final double? heightPx;
  final double? heightPercent;
  final double? maxWidthPx;
  final double? maxWidthPercent;
}

class _EmailHtmlImageFrame extends StatelessWidget {
  const _EmailHtmlImageFrame({required this.layout, required this.builder});

  final _EmailImageLayoutSpec layout;
  final Widget Function(
    double? width,
    double? height,
    double? decodeWidth,
    double? decodeHeight,
  )
  builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fallbackWidth = MediaQuery.sizeOf(context).width;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : fallbackWidth;
        final maxWidth =
            _resolveImageLength(
              pixels: layout.maxWidthPx,
              percent: layout.maxWidthPercent,
              availableWidth: availableWidth,
            ) ??
            availableWidth;
        final resolvedMaxWidth = math.min(availableWidth, maxWidth);
        final width = _resolveImageLength(
          pixels: layout.widthPx,
          percent: layout.widthPercent,
          availableWidth: availableWidth,
        );
        final height = _resolveImageLength(
          pixels: layout.heightPx,
          percent: layout.heightPercent,
          availableWidth: availableWidth,
        );
        final resolvedWidth = width == null
            ? null
            : math.min(width, resolvedMaxWidth);
        final decodeWidth =
            resolvedWidth ?? (height == null ? resolvedMaxWidth : null);
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
          child: builder(resolvedWidth, height, decodeWidth, height),
        );
      },
    );
  }
}

Uri? _safeEmailImageUri(String src) {
  final trimmed = src.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  final scheme = uri.scheme.trim().toLowerCase();
  if (!_emailImageAllowedSchemes.contains(scheme)) return null;
  if (uri.userInfo.trim().isNotEmpty) return null;
  if (uri.host.trim().isEmpty) return null;
  return uri;
}

Uint8List? _embeddedEmailImageBytes(String src) {
  final trimmed = src.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme.trim().toLowerCase() != _emailImageDataScheme) {
    return null;
  }
  UriData? data;
  try {
    data = uri.data;
  } on FormatException {
    return null;
  }
  final mimeType = data?.mimeType.trim().toLowerCase() ?? '';
  if (!mimeType.startsWith(_emailImageMimePrefix)) {
    return null;
  }
  final bytes = data?.contentAsBytes();
  if (bytes == null || bytes.isEmpty || bytes.length > _emailImageMaxBytes) {
    return null;
  }
  return Uint8List.fromList(bytes);
}

Future<Uint8List?> _validateEmbeddedEmailImageBytes(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > _emailImageMaxBytes) {
    return null;
  }
  final detectedMime = lookupMimeType(
    _emailImageMimeDetectPlaceholder,
    headerBytes: bytes,
  );
  if (detectedMime == null || !detectedMime.startsWith(_emailImageMimePrefix)) {
    return null;
  }
  final allowed = await isSafeImageBytes(bytes, _emailImageDecodeLimits);
  if (!allowed) {
    return null;
  }
  return bytes;
}

Future<Uint8List?> _loadEmailImageBytes(Uri uri) async {
  final cacheKey = uri.toString();
  final cached = _cachedEmailImageBytes.get(cacheKey);
  if (cached != null) {
    return cached;
  }
  final pending = _pendingEmailImageDownloads.putIfAbsent(
    cacheKey,
    () => _downloadEmailImageBytes(uri),
  );
  try {
    final bytes = await pending;
    if (bytes != null && bytes.isNotEmpty) {
      _cachedEmailImageBytes.put(cacheKey, bytes);
    }
    return bytes;
  } finally {
    _pendingEmailImageDownloads.remove(cacheKey);
  }
}

Future<Uint8List?> _downloadEmailImageBytes(Uri uri) async {
  final safeHost = await isSafeHostForRemoteConnection(
    uri.host,
  ).timeout(_emailImageDownloadTimeout);
  if (!safeHost) return null;

  final client = HttpClient()..connectionTimeout = _emailImageDownloadTimeout;
  try {
    var redirects = 0;
    var current = uri;
    while (true) {
      final request =
          await client.getUrl(current).timeout(_emailImageDownloadTimeout)
            ..followRedirects = false
            ..maxRedirects = 0
            ..headers.removeAll(HttpHeaders.cookieHeader);
      final response = await request.close().timeout(
        _emailImageDownloadTimeout,
      );
      final statusCode = response.statusCode;

      if (_isRedirectStatusCode(statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.listen((_) {}).cancel();
        if (location == null || location.trim().isEmpty) {
          return null;
        }
        if (redirects >= _emailImageMaxRedirects) {
          return null;
        }
        final redirected = current.resolve(location.trim());
        final redirectedScheme = redirected.scheme.toLowerCase();
        if (!_emailImageAllowedSchemes.contains(redirectedScheme)) {
          return null;
        }
        final safeRedirect = await isSafeHostForRemoteConnection(
          redirected.host,
        ).timeout(_emailImageDownloadTimeout);
        if (!safeRedirect) {
          return null;
        }
        current = redirected;
        redirects += 1;
        continue;
      }

      final success = statusCode >= 200 && statusCode < 300;
      if (!success) {
        return null;
      }

      final responseLength = response.contentLength;
      if (responseLength != -1 && responseLength > _emailImageMaxBytes) {
        return null;
      }
      final bytes = await _readResponseBytes(response);
      if (bytes == null) return null;
      final detectedMime = lookupMimeType(
        _emailImageMimeDetectPlaceholder,
        headerBytes: bytes,
      );
      if (detectedMime == null ||
          !detectedMime.startsWith(_emailImageMimePrefix)) {
        return null;
      }
      final allowed = await isSafeImageBytes(bytes, _emailImageDecodeLimits);
      if (!allowed) {
        return null;
      }
      return bytes;
    }
  } finally {
    client.close(force: true);
  }
}

Future<Uint8List?> _readResponseBytes(HttpClientResponse response) async {
  final sink = BytesBuilder(copy: false);
  var received = 0;
  await for (final chunk in response.timeout(_emailImageDownloadTimeout)) {
    received += chunk.length;
    if (received > _emailImageMaxBytes) {
      return null;
    }
    sink.add(chunk);
  }
  return sink.takeBytes();
}

_EmailImageLayoutSpec _emailImageLayoutFromAttributes(
  Map<String, String> attributes,
) {
  final styles = _parseInlineStyleMap(attributes['style']);
  final widthValue = styles['width'] ?? attributes['width'];
  final heightValue = styles['height'] ?? attributes['height'];
  final maxWidthValue = styles['max-width'];
  return _EmailImageLayoutSpec(
    widthPx: _parsePixelLength(widthValue),
    widthPercent: _parsePercentLength(widthValue),
    heightPx: _parsePixelLength(heightValue),
    heightPercent: _parsePercentLength(heightValue),
    maxWidthPx: _parsePixelLength(maxWidthValue),
    maxWidthPercent: _parsePercentLength(maxWidthValue),
  );
}

Map<String, String> _parseInlineStyleMap(String? style) {
  final trimmed = style?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return const <String, String>{};
  }
  final map = <String, String>{};
  for (final declaration in trimmed.split(';')) {
    final separatorIndex = declaration.indexOf(':');
    if (separatorIndex <= 0) {
      continue;
    }
    final property = declaration
        .substring(0, separatorIndex)
        .trim()
        .toLowerCase();
    final value = declaration.substring(separatorIndex + 1).trim();
    if (property.isEmpty || value.isEmpty) {
      continue;
    }
    map[property] = value;
  }
  return map;
}

double? _parsePixelLength(String? value) {
  final trimmed = value?.trim().toLowerCase();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  final normalized = trimmed.endsWith('px')
      ? trimmed.substring(0, trimmed.length - 2).trim()
      : trimmed;
  return double.tryParse(normalized);
}

double? _parsePercentLength(String? value) {
  final trimmed = value?.trim().toLowerCase();
  if (trimmed == null || trimmed.isEmpty || !trimmed.endsWith('%')) {
    return null;
  }
  return double.tryParse(trimmed.substring(0, trimmed.length - 1).trim());
}

double? _resolveImageLength({
  required double? pixels,
  required double? percent,
  required double availableWidth,
}) {
  if (pixels != null && pixels > 0) {
    return pixels;
  }
  if (percent != null && percent > 0) {
    return availableWidth * (percent / 100);
  }
  return null;
}

bool _isRedirectStatusCode(int statusCode) => switch (statusCode) {
  HttpStatus.movedPermanently ||
  HttpStatus.found ||
  HttpStatus.seeOther ||
  HttpStatus.temporaryRedirect ||
  HttpStatus.permanentRedirect => true,
  _ => false,
};

class EmailImagePlaceholder extends StatefulWidget {
  const EmailImagePlaceholder({super.key, this.onTap, this.isError = false});

  final VoidCallback? onTap;
  final bool isError;

  @override
  State<EmailImagePlaceholder> createState() => _EmailImagePlaceholderState();
}

class _EmailImagePlaceholderState extends State<EmailImagePlaceholder> {
  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    if (onTap != null && !widget.isError) {
      return EmailLoadImagesButton(onTap: onTap);
    }
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final label = widget.isError
        ? context.l10n.chatEmailImageFailedLabel
        : context.l10n.chatEmailImageBlockedLabel;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(context.radii.squircle),
      side: context.borderSide,
    );
    final content = DecoratedBox(
      decoration: ShapeDecoration(color: colors.card, shape: shape),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.s,
          vertical: spacing.xs,
        ),
        child: Wrap(
          spacing: spacing.s,
          runSpacing: spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.isError
                      ? Icons.broken_image_outlined
                      : Icons.image_outlined,
                  size: sizing.menuItemIconSize,
                  color: colors.mutedForeground,
                ),
                SizedBox(width: spacing.xs),
                Text(
                  label,
                  style: context.textTheme.small.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ),
            if (widget.onTap != null)
              AxiButton.outline(
                size: AxiButtonSize.sm,
                onPressed: widget.onTap,
                child: Text(context.l10n.chatAttachmentConfirmButton),
              ),
          ],
        ),
      ),
    );
    return content;
  }
}

class EmailImagePermissionActions extends StatefulWidget {
  const EmailImagePermissionActions({
    super.key,
    required this.onShowOnce,
    this.onAlwaysShow,
    this.download,
    this.attachmentBuilder,
    this.displayAction,
    this.actionDetails,
  });
  final VoidCallback? onShowOnce;
  final Future<bool> Function()? onAlwaysShow;
  final Future<bool?> Function()? download;
  final Widget? displayAction;
  final Widget? actionDetails;
  final Widget Function(BuildContext, Widget?, {required bool showControls})?
  attachmentBuilder;

  @override
  State<EmailImagePermissionActions> createState() =>
      _EmailImagePermissionActionsState();
}

class _EmailImagePermissionActionsState
    extends State<EmailImagePermissionActions> {
  bool _downloading = false;
  bool _saving = false;
  bool _approvalFailed = false;
  bool _downloadFailed = false;

  bool get _busy => _downloading || _saving;

  Future<bool?> _attempt(Future<bool?> Function() action) async {
    try {
      return await action();
    } on XmppException {
      return false;
    } on EmailServiceException {
      return false;
    } on IOException {
      return false;
    }
  }

  Future<void> _show({required bool remember}) async {
    if (_busy) return;
    final onAlwaysShow = remember ? widget.onAlwaysShow : null;
    if (remember && onAlwaysShow == null) return;
    final download = widget.download;
    if (!remember && download == null) {
      widget.onShowOnce?.call();
      return;
    }
    setState(() {
      _saving = onAlwaysShow != null;
      _downloading = download != null;
      if (remember) _approvalFailed = false;
      _downloadFailed = false;
    });
    await Future.wait<void>([
      if (onAlwaysShow != null) _saveSenderPreference(onAlwaysShow),
      if (download != null) _downloadImages(download, showOnce: !remember),
    ]);
  }

  Future<void> _saveSenderPreference(Future<bool> Function() save) async {
    try {
      final result = await _attempt(save);
      if (mounted) _approvalFailed = result == false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadImages(
    Future<bool?> Function() download, {
    required bool showOnce,
  }) async {
    try {
      final result = await _attempt(download);
      if (mounted) {
        _downloadFailed = result == false;
        if (showOnce && result == true) widget.onShowOnce?.call();
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.attachmentBuilder;
    final l10n = context.l10n;
    final loadImagesPending =
        _downloading && (!_saving || widget.onAlwaysShow == null);
    final showSaveProgressBelowPreview =
        builder != null && _saving && !_downloading;
    final senderPreferenceAction =
        widget.onAlwaysShow != null || showSaveProgressBelowPreview
        ? AxiButton.ghost(
            size: AxiButtonSize.toolbar,
            loading: _saving,
            disabledReason: context.settingOfflineReason,
            onPressed: _busy || !context.canEditSynced
                ? null
                : () => _show(remember: true),
            child: Text(l10n.emailAlwaysShowSenderImages),
          )
        : null;
    final actions =
        widget.onShowOnce == null &&
            (senderPreferenceAction == null || showSaveProgressBelowPreview) &&
            widget.displayAction == null &&
            !loadImagesPending &&
            !_downloadFailed
        ? null
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.spacing.xs,
            children: [
              if (widget.onShowOnce != null)
                Text(
                  l10n.emailExternalImagesHidden,
                  style: context.textTheme.small,
                ),
              if (_downloadFailed)
                Semantics(
                  liveRegion: true,
                  child: AxiErrorText(l10n.chatEmailImageFailedLabel),
                ),
              Wrap(
                spacing: context.spacing.s,
                runSpacing: context.spacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (widget.onShowOnce != null ||
                      _downloadFailed ||
                      loadImagesPending)
                    AxiButton.outline(
                      size: AxiButtonSize.toolbar,
                      loading: loadImagesPending,
                      onPressed: _busy ? null : () => _show(remember: false),
                      child: Text(
                        widget.onShowOnce != null
                            ? l10n.chatEmailLoadImagesButton
                            : l10n.chatAttachmentDownload,
                      ),
                    ),
                  ?widget.displayAction,
                  if (!showSaveProgressBelowPreview) ?senderPreferenceAction,
                  ?widget.actionDetails,
                ],
              ),
            ],
          );
    final content = builder == null
        ? actions
        : builder(context, actions, showControls: _downloading);
    if (!showSaveProgressBelowPreview && !_approvalFailed) {
      return content ?? const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.xs,
      children: [
        if (content != null) Flexible(child: content),
        if (showSaveProgressBelowPreview) senderPreferenceAction!,
        if (_approvalFailed)
          Semantics(
            liveRegion: true,
            child: AxiErrorText(l10n.emailSenderImagePreferenceSaveFailed),
          ),
      ],
    );
  }
}

class EmailLoadImagesButton extends StatelessWidget {
  const EmailLoadImagesButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AxiButton.outline(
      size: AxiButtonSize.toolbar,
      onPressed: onTap,
      child: Text(context.l10n.chatEmailLoadImagesButton),
    );
  }
}

enum EmailOriginalContentAction {
  hidden,
  available,
  active;

  bool get isVisible => this != hidden;

  bool get isAvailable => this == available;

  bool get isActive => this == active;
}

class EmailQuotedHistoryToggle extends StatelessWidget {
  const EmailQuotedHistoryToggle({
    super.key,
    required this.expanded,
    this.loading = false,
    required this.onPressed,
    this.foregroundColor,
    this.details = const [],
    this.detailOpticalOffsetFactors = const {},
  });

  final bool expanded;
  final bool loading;
  final VoidCallback onPressed;
  final Color? foregroundColor;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.xs,
      children: [
        ChatInlineAction(
          leading: Icon(
            expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
            size: context.sizing.menuItemIconSize,
          ),
          loading: loading,
          label: expanded
              ? context.l10n.chatEmailCollapseQuoted
              : context.l10n.chatEmailExpandQuoted,
          foregroundColor: foregroundColor,
          size: AxiButtonSize.sm,
          onPressed: onPressed,
        ),
        if (details.isNotEmpty)
          ChatInlineDetails(
            details: details,
            detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          ),
      ],
    );
  }
}

class EmailActionButtonRow extends StatelessWidget {
  const EmailActionButtonRow({
    super.key,
    this.onLoadImages,
    this.onAlwaysLoadImages,
    this.originalContentAction = EmailOriginalContentAction.hidden,
    this.onViewOriginal,
  });

  final VoidCallback? onLoadImages;
  final Future<bool> Function()? onAlwaysLoadImages;
  final EmailOriginalContentAction originalContentAction;
  final Future<void> Function()? onViewOriginal;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: EmailImagePermissionActions(
        onShowOnce: onLoadImages,
        onAlwaysShow: onAlwaysLoadImages,
        displayAction: originalContentAction.isVisible
            ? EmailOriginalContentButton(
                action: originalContentAction,
                onTap: onViewOriginal,
              )
            : null,
      ),
    );
  }
}

class EmailOriginalContentButton extends StatefulWidget {
  const EmailOriginalContentButton({
    super.key,
    this.action = EmailOriginalContentAction.available,
    required this.onTap,
  });

  final EmailOriginalContentAction action;
  final Future<void> Function()? onTap;

  @override
  State<EmailOriginalContentButton> createState() =>
      _EmailOriginalContentButtonState();
}

class _EmailOriginalContentButtonState
    extends State<EmailOriginalContentButton> {
  var _pending = false;

  Future<void> _handleTap() async {
    final onTap = widget.onTap;
    if (_pending || onTap == null) {
      return;
    }
    setState(() {
      _pending = true;
    });
    try {
      await onTap();
    } finally {
      if (mounted) {
        setState(() {
          _pending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.action.isActive) {
      return AxiButton.outline(
        size: AxiButtonSize.toolbar,
        selected: widget.onTap == null,
        onPressed: widget.onTap == null || _pending
            ? null
            : () => unawaited(_handleTap()),
        child: Text(
          widget.onTap == null
              ? context.l10n.chatEmailViewingOriginalButton
              : '${context.l10n.chatEmailViewingOriginalButton} · ${context.l10n.commonUndo}',
        ),
      );
    }
    return AxiButton.outline(
      size: AxiButtonSize.toolbar,
      onPressed: widget.onTap == null || _pending
          ? null
          : () => unawaited(_handleTap()),
      child: Text(context.l10n.chatEmailViewOriginalButton),
    );
  }
}
