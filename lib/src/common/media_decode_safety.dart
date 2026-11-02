// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

enum ImageDecodeResult { valid, invalid, exceedsLimits }

class ImageDecodeLimits {
  const ImageDecodeLimits({
    required this.maxBytes,
    required this.maxPixels,
    required this.maxFrames,
    required this.minDimension,
    required this.decodeTimeout,
    this.minBytes = _defaultMinBytes,
    this.minFrames = _defaultMinFrames,
  });

  static const int _defaultMinBytes = 1;
  static const int _defaultMinFrames = 1;

  final int maxBytes;
  final int maxPixels;
  final int maxFrames;
  final int minDimension;
  final Duration decodeTimeout;
  final int minBytes;
  final int minFrames;
}

int? resolveImageCacheDimension({
  required double? logicalExtent,
  required double devicePixelRatio,
}) {
  if (logicalExtent == null ||
      !logicalExtent.isFinite ||
      logicalExtent <= 0 ||
      !devicePixelRatio.isFinite ||
      devicePixelRatio <= 0) {
    return null;
  }
  return (logicalExtent * devicePixelRatio).ceil().clamp(1, 1 << 30).toInt();
}

ImageProvider<Object> resizeImageProviderToFit({
  required ImageProvider<Object> provider,
  required int? width,
  required int? height,
}) {
  if (width == null && height == null) {
    return provider;
  }
  return ResizeImage(
    provider,
    width: width,
    height: height,
    policy: ResizeImagePolicy.fit,
  );
}

Future<ui.Size?> readEncodedImageSize(
  File file, {
  required int maxBytes,
  required Duration timeout,
}) async {
  try {
    return await _readEncodedImageSize(
      file,
      maxBytes: maxBytes,
    ).timeout(timeout);
  } on Exception {
    return null;
  }
}

Future<ui.Size?> _readEncodedImageSize(
  File file, {
  required int maxBytes,
}) async {
  if (!await file.exists()) {
    return null;
  }
  final length = await file.length();
  if (length <= 0 || length > maxBytes) {
    return null;
  }
  final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
  try {
    if (buffer.length <= 0 || buffer.length > maxBytes) {
      return null;
    }
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width <= 0 || descriptor.height <= 0) {
        return null;
      }
      return ui.Size(descriptor.width.toDouble(), descriptor.height.toDouble());
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

const int _maxDecodeFailureCount = 3;
const int _maxDecodeFailureEntries = 256;
const Duration _decodeFailureCooldown = Duration(minutes: 10);

class MediaDecodeGuard {
  MediaDecodeGuard._();

  static final MediaDecodeGuard instance = MediaDecodeGuard._();

  final Map<String, _DecodeFailure> _failures = <String, _DecodeFailure>{};

  bool allowAttempt(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return true;
    final entry = _failures[trimmed];
    if (entry == null) return true;
    if (_isExpired(entry)) {
      _failures.remove(trimmed);
      return true;
    }
    return entry.count < _maxDecodeFailureCount;
  }

  void registerFailure(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return;
    final now = DateTime.now();
    final entry = _failures[trimmed];
    if (entry == null || _isExpired(entry)) {
      _failures[trimmed] = _DecodeFailure(count: 1, lastFailure: now);
    } else {
      _failures[trimmed] = entry.increment(now);
    }
    _evictIfNeeded();
  }

  void registerSuccess(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return;
    _failures.remove(trimmed);
  }

  bool _isExpired(_DecodeFailure entry) =>
      DateTime.now().difference(entry.lastFailure) > _decodeFailureCooldown;

  void _evictIfNeeded() {
    if (_failures.length <= _maxDecodeFailureEntries) return;
    var oldestKey = '';
    DateTime? oldestTime;
    for (final entry in _failures.entries) {
      if (oldestTime == null || entry.value.lastFailure.isBefore(oldestTime)) {
        oldestTime = entry.value.lastFailure;
        oldestKey = entry.key;
      }
    }
    if (oldestKey.isNotEmpty) {
      _failures.remove(oldestKey);
    }
  }
}

class _DecodeFailure {
  const _DecodeFailure({required this.count, required this.lastFailure});

  final int count;
  final DateTime lastFailure;

  _DecodeFailure increment(DateTime timestamp) =>
      _DecodeFailure(count: count + 1, lastFailure: timestamp);
}

Future<bool> isSafeImageFile(File file, ImageDecodeLimits limits) async {
  try {
    return await _isSafeImageFile(file, limits).timeout(limits.decodeTimeout);
  } on Exception {
    return false;
  }
}

Future<bool> _isSafeImageFile(File file, ImageDecodeLimits limits) async {
  if (!await file.exists()) {
    return false;
  }
  final length = await file.length();
  if (!_isLengthSafe(length, limits)) {
    return false;
  }
  final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
  try {
    if (!_isLengthSafe(buffer.length, limits)) {
      return false;
    }
    return await _inspectImageBuffer(buffer, limits) == ImageDecodeResult.valid;
  } finally {
    buffer.dispose();
  }
}

Future<bool> isSafeImageBytes(Uint8List bytes, ImageDecodeLimits limits) async {
  return await inspectImageBytes(bytes, limits) == ImageDecodeResult.valid;
}

Future<ImageDecodeResult> inspectImageBytes(
  Uint8List bytes,
  ImageDecodeLimits limits,
) async {
  if (bytes.length < limits.minBytes) return ImageDecodeResult.invalid;
  if (bytes.length > limits.maxBytes) return ImageDecodeResult.exceedsLimits;
  try {
    return await _inspectImageBytes(
      bytes,
      limits,
    ).timeout(limits.decodeTimeout);
  } on Exception {
    return ImageDecodeResult.invalid;
  }
}

Future<ImageDecodeResult> _inspectImageBytes(
  Uint8List bytes,
  ImageDecodeLimits limits,
) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    return await _inspectImageBuffer(buffer, limits);
  } finally {
    buffer.dispose();
  }
}

Future<ImageDecodeResult> _inspectImageBuffer(
  ui.ImmutableBuffer buffer,
  ImageDecodeLimits limits,
) async {
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  try {
    final width = descriptor.width;
    final height = descriptor.height;
    if (width < limits.minDimension || height < limits.minDimension) {
      return ImageDecodeResult.invalid;
    }
    final pixelCount = width * height;
    if (pixelCount > limits.maxPixels) {
      return ImageDecodeResult.exceedsLimits;
    }
    final codec = await descriptor.instantiateCodec(
      targetWidth: 1,
      targetHeight: 1,
    );
    try {
      final frameCount = codec.frameCount;
      if (frameCount < limits.minFrames) return ImageDecodeResult.invalid;
      if (frameCount > limits.maxFrames) return ImageDecodeResult.exceedsLimits;
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    return ImageDecodeResult.valid;
  } finally {
    descriptor.dispose();
  }
}

bool _isLengthSafe(int length, ImageDecodeLimits limits) {
  if (length < limits.minBytes) {
    return false;
  }
  if (length > limits.maxBytes) {
    return false;
  }
  return true;
}
