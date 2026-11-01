// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';

import 'package:axichat/src/localization/app_localizations.dart';
import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_handler/share_handler.dart';

part 'share_intent_state.dart';

enum ShareIntentFailure implements Exception {
  textTooLong,
  invalidText,
  tooManyAttachments,
  attachmentUnavailable,
  conversationUnavailable,
  preparationFailed;

  String resolve(AppLocalizations l10n) => switch (this) {
    textTooLong => l10n.shareIntentTextTooLong,
    invalidText => l10n.shareIntentInvalidText,
    tooManyAttachments => l10n.shareIntentTooManyAttachments(
      ShareAttachmentPayload.maxCount,
    ),
    attachmentUnavailable => l10n.shareIntentAttachmentUnavailable,
    conversationUnavailable => l10n.conversationAccountUnavailable,
    preparationFailed => l10n.shareIntentPreparationFailed,
  };
}

class ShareAttachmentPayload {
  static const int maxCount = 32;
  static const int _maxPathLength = 4096;

  const ShareAttachmentPayload({required this.path, required this.type});

  final String path;
  final SharedAttachmentType type;

  static void validateCount(int count) {
    if (count > maxCount) {
      throw ShareIntentFailure.tooManyAttachments;
    }
  }

  void validatePath() {
    if (path.trim().isEmpty ||
        path.length > _maxPathLength ||
        path.contains('\u0000')) {
      throw ShareIntentFailure.attachmentUnavailable;
    }
  }
}

extension SharedAttachmentTypeExtensions on SharedAttachmentType {
  bool get isImage => this == SharedAttachmentType.image;

  bool get isVideo => this == SharedAttachmentType.video;

  bool get isAudio => this == SharedAttachmentType.audio;

  bool get isFile => this == SharedAttachmentType.file;

  String get mimeTypeFallback => switch (this) {
    SharedAttachmentType.image => 'image/*',
    SharedAttachmentType.video => 'video/*',
    SharedAttachmentType.audio => 'audio/*',
    SharedAttachmentType.file => 'application/octet-stream',
  };
}

class SharePayload {
  const SharePayload({
    this.text,
    this.conversationIdentifier,
    this.attachments = const <ShareAttachmentPayload>[],
  });

  final String? text;
  final String? conversationIdentifier;
  final List<ShareAttachmentPayload> attachments;

  bool get hasText => text != null && text!.isNotEmpty;

  bool get hasAttachments => attachments.isNotEmpty;
}

class ShareIntentCubit extends Cubit<ShareIntentState> {
  static const int _maxSharedTextLength = 32 * 1024;

  ShareIntentCubit({ShareHandlerPlatform? handler})
    : _handler = handler ?? ShareHandlerPlatform.instance,
      super(const ShareIntentState.idle());

  final ShareHandlerPlatform _handler;
  final Queue<ShareIntentState> _pending = Queue<ShareIntentState>();
  StreamSubscription<SharedMedia>? _subscription;
  Future<SharedMedia?>? _initialRequest;

  Future<void> initialize() async {
    if (!_isSupportedPlatform) {
      return;
    }
    if (_subscription != null) {
      return;
    }
    List<List<int>>? startupDeliveries = <List<int>>[];
    _subscription = _handler.sharedMediaStream.listen(
      (media) {
        startupDeliveries?.add(_encodeMedia(media));
        _handleMedia(media);
      },
      onDone: () {
        _subscription = null;
      },
    );
    Future<SharedMedia?>? request;
    try {
      request = _handler.getInitialSharedMedia();
      _initialRequest = request;
      final SharedMedia? initial = await request;
      if (!identical(_initialRequest, request)) {
        return;
      }
      if (initial != null) {
        final encoding = _encodeMedia(initial);
        if (startupDeliveries.any(
          (delivery) => listEquals(delivery, encoding),
        )) {
          return;
        }
        _handleMedia(initial);
      }
    } on PlatformException {
      return;
    } finally {
      startupDeliveries = null;
      if (identical(_initialRequest, request)) {
        _initialRequest = null;
      }
    }
  }

  static List<int> _encodeMedia(SharedMedia media) {
    final encoded = ShareHandlerApi.codec.encodeMessage(media)!;
    return encoded.buffer.asUint8List(
      encoded.offsetInBytes,
      encoded.lengthInBytes,
    );
  }

  Future<void> discardAll() async {
    _initialRequest = null;
    _pending.clear();
    if (state.hasPending) {
      emit(const ShareIntentState.idle());
    }
    await _resetInitialSharedMedia();
  }

  Future<void> consumeIfCurrent(SharePayload payload) async {
    if (!isCurrent(payload)) {
      return;
    }
    await _consumeFirst();
  }

  bool isCurrent(SharePayload payload) =>
      state.failure == null && identical(state.payload, payload);

  void rejectIfCurrent(SharePayload payload, ShareIntentFailure failure) {
    if (!isCurrent(payload)) {
      return;
    }
    final source = _pending.removeFirst().source!;
    final rejected = ShareIntentState.rejected(source, failure);
    _pending.addFirst(rejected);
    emit(rejected);
  }

  Future<void> acknowledgeIfCurrent(ShareIntentState rejected) async {
    if (!identical(state, rejected) || rejected.failure == null) {
      return;
    }
    await _consumeFirst();
  }

  Future<void> _consumeFirst() async {
    _pending.removeFirst();
    if (_pending.isNotEmpty) {
      emit(_pending.first);
      return;
    }
    emit(const ShareIntentState.idle());
    await _resetInitialSharedMedia();
  }

  Future<void> _resetInitialSharedMedia() async {
    if (!_isSupportedPlatform) {
      return;
    }
    try {
      await _handler.resetInitialSharedMedia();
    } on PlatformException {
      // Share handler reset not available; ignore.
    }
  }

  void _handleMedia(SharedMedia media) {
    late final ShareIntentState incoming;
    try {
      final payload = _validatedPayload(media);
      if (payload == null) {
        return;
      }
      incoming = ShareIntentState.ready(media, payload);
    } on ShareIntentFailure catch (failure) {
      incoming = ShareIntentState.rejected(media, failure);
    }
    _pending.addLast(incoming);
    if (_pending.length != 1) {
      return;
    }
    emit(incoming);
  }

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  SharePayload? _validatedPayload(SharedMedia media) {
    final String? text = _validatedSharedText(media.content);
    final String? conversationIdentifier = _validatedConversationIdentifier(
      media.conversationIdentifier,
    );
    final List<ShareAttachmentPayload> attachments =
        _validatedSharedAttachments(media.attachments);
    if (text == null && conversationIdentifier == null && attachments.isEmpty) {
      return null;
    }
    return SharePayload(
      text: text,
      conversationIdentifier: conversationIdentifier,
      attachments: attachments,
    );
  }

  String? _validatedSharedText(String? text) {
    if (text == null) {
      return null;
    }
    if (text.length > _maxSharedTextLength) {
      throw ShareIntentFailure.textTooLong;
    }
    if (text.contains('\u0000')) {
      throw ShareIntentFailure.invalidText;
    }
    return text.isEmpty ? null : text;
  }

  String? _validatedConversationIdentifier(String? value) {
    if (value == null) {
      return null;
    }
    if (value.trim().isEmpty || value.contains('\u0000')) {
      throw ShareIntentFailure.conversationUnavailable;
    }
    return value;
  }

  List<ShareAttachmentPayload> _validatedSharedAttachments(
    List<SharedAttachment?>? attachments,
  ) {
    if (attachments == null || attachments.isEmpty) {
      return const <ShareAttachmentPayload>[];
    }
    ShareAttachmentPayload.validateCount(attachments.length);
    final List<ShareAttachmentPayload> validated = <ShareAttachmentPayload>[];
    for (final attachment in attachments) {
      if (attachment == null) {
        throw ShareIntentFailure.attachmentUnavailable;
      }
      validated.add(
        ShareAttachmentPayload(path: attachment.path, type: attachment.type)
          ..validatePath(),
      );
    }
    return List.unmodifiable(validated);
  }

  @override
  Future<void> close() async {
    _initialRequest = null;
    await _subscription?.cancel();
    _subscription = null;
    return super.close();
  }
}
