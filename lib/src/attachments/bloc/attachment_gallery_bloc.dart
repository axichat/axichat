// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'attachment_gallery_bloc.freezed.dart';
part 'attachment_gallery_event.dart';
part 'attachment_gallery_state.dart';

extension AttachmentGallerySortLocalization on AttachmentGallerySortOption {
  String label(AppLocalizations l10n) {
    return switch (this) {
      AttachmentGallerySortOption.newestFirst => l10n.chatSearchSortNewestFirst,
      AttachmentGallerySortOption.oldestFirst => l10n.chatSearchSortOldestFirst,
      AttachmentGallerySortOption.nameAscending =>
        l10n.attachmentGallerySortNameAscLabel,
      AttachmentGallerySortOption.nameDescending =>
        l10n.attachmentGallerySortNameDescLabel,
      AttachmentGallerySortOption.sizeAscending =>
        l10n.attachmentGallerySortSizeAscLabel,
      AttachmentGallerySortOption.sizeDescending =>
        l10n.attachmentGallerySortSizeDescLabel,
    };
  }
}

extension AttachmentGalleryTypeFilterLocalization
    on AttachmentGalleryTypeFilter {
  String label(AppLocalizations l10n) {
    return switch (this) {
      AttachmentGalleryTypeFilter.all => l10n.attachmentGalleryAllLabel,
      AttachmentGalleryTypeFilter.images => l10n.attachmentGalleryImagesLabel,
      AttachmentGalleryTypeFilter.videos => l10n.attachmentGalleryVideosLabel,
      AttachmentGalleryTypeFilter.files => l10n.attachmentGalleryFilesLabel,
    };
  }
}

extension AttachmentGallerySourceFilterLocalization
    on AttachmentGallerySourceFilter {
  String label(AppLocalizations l10n) {
    return switch (this) {
      AttachmentGallerySourceFilter.all => l10n.attachmentGalleryAllLabel,
      AttachmentGallerySourceFilter.sent => l10n.attachmentGallerySentLabel,
      AttachmentGallerySourceFilter.received =>
        l10n.attachmentGalleryReceivedLabel,
    };
  }
}

enum AttachmentGallerySortOption {
  newestFirst,
  oldestFirst,
  nameAscending,
  nameDescending,
  sizeAscending,
  sizeDescending;

  int compare(AttachmentGalleryItem a, AttachmentGalleryItem b) {
    const fallbackEpochMs = 0;
    const sortBefore = -1;
    const sortAfter = 1;
    final fallbackTimestamp = DateTime.fromMillisecondsSinceEpoch(
      fallbackEpochMs,
    );
    int compareByTimestamp({required bool descending}) {
      final aTimestamp = a.message.timestamp ?? fallbackTimestamp;
      final bTimestamp = b.message.timestamp ?? fallbackTimestamp;
      final result = aTimestamp.compareTo(bTimestamp);
      if (result == 0) return 0;
      return descending ? -result : result;
    }

    int compareByName({required bool descending}) {
      final result = a.metadata.normalizedFilename.compareTo(
        b.metadata.normalizedFilename,
      );
      if (result != 0) {
        return descending ? -result : result;
      }
      return compareByTimestamp(descending: true);
    }

    int compareBySize({required bool descending}) {
      final aSize = a.metadata.sizeBytes;
      final bSize = b.metadata.sizeBytes;
      if (aSize == null && bSize == null) {
        return compareByTimestamp(descending: true);
      }
      if (aSize == null) return sortAfter;
      if (bSize == null) return sortBefore;
      final result = aSize.compareTo(bSize);
      if (result != 0) {
        return descending ? -result : result;
      }
      return compareByTimestamp(descending: true);
    }

    return switch (this) {
      AttachmentGallerySortOption.newestFirst => compareByTimestamp(
        descending: true,
      ),
      AttachmentGallerySortOption.oldestFirst => compareByTimestamp(
        descending: false,
      ),
      AttachmentGallerySortOption.nameAscending => compareByName(
        descending: false,
      ),
      AttachmentGallerySortOption.nameDescending => compareByName(
        descending: true,
      ),
      AttachmentGallerySortOption.sizeAscending => compareBySize(
        descending: false,
      ),
      AttachmentGallerySortOption.sizeDescending => compareBySize(
        descending: true,
      ),
    };
  }
}

enum AttachmentGalleryTypeFilter {
  all,
  images,
  videos,
  files;

  bool matches(FileMetadataData metadata) {
    return switch (this) {
      AttachmentGalleryTypeFilter.all => true,
      AttachmentGalleryTypeFilter.images => metadata.isImage,
      AttachmentGalleryTypeFilter.videos => metadata.isVideo,
      AttachmentGalleryTypeFilter.files =>
        metadata.mediaKind == FileMetadataMediaKind.file,
    };
  }
}

enum AttachmentGallerySourceFilter {
  all,
  sent,
  received;

  bool matches({required bool isSelf}) {
    return switch (this) {
      AttachmentGallerySourceFilter.all => true,
      AttachmentGallerySourceFilter.sent => isSelf,
      AttachmentGallerySourceFilter.received => !isSelf,
    };
  }
}

enum AttachmentGalleryLayout { grid, list }

class AttachmentGalleryBloc
    extends Bloc<AttachmentGalleryEvent, AttachmentGalleryState> {
  AttachmentGalleryBloc({
    required XmppService xmppService,
    EmailService? emailService,
    String? chatId,
    Chat? chatOverride,
    required bool showChatLabel,
    required bool autoLoadEmailImages,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       _chatOverride = chatOverride,
       _showChatLabel = showChatLabel,
       _autoLoadEmailImages = autoLoadEmailImages,
       super(const AttachmentGalleryState(status: RequestStatus.loading)) {
    on<AttachmentGalleryItemsUpdated>(_onItemsUpdated);
    on<AttachmentGalleryLoadFailed>(_onLoadFailed);
    on<AttachmentGalleryQueryChanged>(_onQueryChanged);
    on<AttachmentGallerySortChanged>(_onSortChanged);
    on<AttachmentGalleryTypeFilterChanged>(_onTypeFilterChanged);
    on<AttachmentGallerySourceFilterChanged>(_onSourceFilterChanged);
    on<AttachmentGalleryLayoutChanged>(_onLayoutChanged);
    on<AttachmentGalleryApprovalGranted>(_onApprovalGranted);
    on<AttachmentGalleryEmailDownloadRequested>(_onEmailDownloadRequested);
    on<AttachmentGalleryEmailSettingsUpdated>(_onEmailSettingsUpdated);
    on<AttachmentGalleryFileMetadataBatchUpdated>(_onFileMetadataBatchUpdated);
    _itemsSubscription = _xmppService
        .attachmentGalleryStream(chatId: chatId)
        .listen(
          (items) => add(AttachmentGalleryItemsUpdated(items: items)),
          onError: (Object error, StackTrace stackTrace) =>
              add(AttachmentGalleryLoadFailed(error: error.toString())),
        );
  }

  final XmppService _xmppService;
  EmailService? _emailService;
  final Chat? _chatOverride;
  final bool _showChatLabel;
  String _searchSelfTitle = ChatLabelExtension.defaultSelfTitle;
  bool _autoLoadEmailImages;
  StreamSubscription<List<AttachmentGalleryItem>>? _itemsSubscription;
  StreamSubscription<Map<String, FileMetadataData?>>? _fileMetadataSubscription;
  Set<String> _trackedFileMetadataIds = const <String>{};
  var _fileMetadataRetryAttempts = 0;
  var _fileMetadataSubscriptionCancelling = false;

  Future<bool> downloadInboundAttachment({
    required String chatId,
    required String metadataId,
    required String messageId,
  }) async {
    final downloadedPath = await _xmppService.downloadInboundAttachment(
      metadataId: metadataId,
      messageKey: (chatId: chatId, stanzaId: messageId),
    );
    return downloadedPath?.trim().isNotEmpty == true;
  }

  Future<FileMetadataData?> reloadFileMetadata(String metadataId) async {
    return _xmppService.loadFileMetadata(metadataId);
  }

  bool _isSelfMessage({required Message message, required Chat? chat}) {
    final accountJid = chat?.accountJid;
    return accountJid != null && message.isFromAccount(accountJid);
  }

  Future<bool> downloadEmailMessage(Message message) async {
    final service = _emailService;
    if (service == null) return false;
    return service.requestEmailContentPreparation(
      message,
      priority: EmailContentPreparationPriority.manual,
    );
  }

  Future<void> _onItemsUpdated(
    AttachmentGalleryItemsUpdated event,
    Emitter<AttachmentGalleryState> emit,
  ) async {
    await _syncFileMetadataSubscriptions(event.items);
    final nextMetadataById = _pruneFileMetadataById(
      items: event.items,
      existing: state.fileMetadataById,
    );
    emit(
      state.copyWith(
        status: RequestStatus.success,
        items: event.items,
        entries: _resolveEntries(
          items: event.items,
          query: state.query,
          sortOption: state.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
        fileMetadataById: nextMetadataById,
        error: null,
      ),
    );
  }

  void _onLoadFailed(
    AttachmentGalleryLoadFailed event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    emit(state.copyWith(status: RequestStatus.failure, error: event.error));
  }

  void _onFileMetadataBatchUpdated(
    AttachmentGalleryFileMetadataBatchUpdated event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    _fileMetadataRetryAttempts = 0;
    final nextMetadataById = _pruneFileMetadataById(
      items: state.items,
      existing: event.metadataById,
    );
    if (nextMetadataById.length == state.fileMetadataById.length &&
        nextMetadataById.entries.every(
          (entry) => state.fileMetadataById[entry.key] == entry.value,
        )) {
      return;
    }
    emit(state.copyWith(fileMetadataById: nextMetadataById));
  }

  void _onQueryChanged(
    AttachmentGalleryQueryChanged event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    final normalizedQuery = event.query.trim().toLowerCase();
    if (normalizedQuery == state.query && event.selfTitle == _searchSelfTitle) {
      return;
    }
    _searchSelfTitle = event.selfTitle;
    emit(
      state.copyWith(
        query: normalizedQuery,
        entries: _resolveEntries(
          items: state.items,
          query: normalizedQuery,
          sortOption: state.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
      ),
    );
  }

  void _onSortChanged(
    AttachmentGallerySortChanged event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    emit(
      state.copyWith(
        sortOption: event.sortOption,
        entries: _resolveEntries(
          items: state.items,
          query: state.query,
          sortOption: event.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
      ),
    );
  }

  void _onTypeFilterChanged(
    AttachmentGalleryTypeFilterChanged event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    emit(
      state.copyWith(
        typeFilter: event.typeFilter,
        entries: _resolveEntries(
          items: state.items,
          query: state.query,
          sortOption: state.sortOption,
          typeFilter: event.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
      ),
    );
  }

  void _onSourceFilterChanged(
    AttachmentGallerySourceFilterChanged event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    emit(
      state.copyWith(
        sourceFilter: event.sourceFilter,
        entries: _resolveEntries(
          items: state.items,
          query: state.query,
          sortOption: state.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: event.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
      ),
    );
  }

  void _onLayoutChanged(
    AttachmentGalleryLayoutChanged event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    emit(state.copyWith(layoutOverride: event.layout));
  }

  Future<void> _onApprovalGranted(
    AttachmentGalleryApprovalGranted event,
    Emitter<AttachmentGalleryState> emit,
  ) async {
    final nextAllowedOnce = {
      ...state.allowedOnceMessageKeys,
      (chatId: event.message.chatId, stanzaId: event.message.stanzaID),
    };
    emit(
      state.copyWith(
        allowedOnceMessageKeys: nextAllowedOnce,
        entries: _resolveEntries(
          items: state.items,
          query: state.query,
          sortOption: state.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: nextAllowedOnce,
        ),
      ),
    );
    if (event.updateAutoDownloadValue && event.chat != null) {
      await _xmppService.toggleChatAttachmentAutoDownload(
        jid: event.chat!.chatId,
        value: event.autoDownloadValue,
      );
    }
    final downloadResolution = resolveAttachmentDownloadResolution(
      message: event.message,
      metadataId: event.metadataId,
      chat: event.chat,
      isEmailChat: event.isEmailChat,
    );
    if (downloadResolution.usesFullEmailDownload) {
      await downloadEmailMessage(event.message);
    }
  }

  Future<void> _onEmailDownloadRequested(
    AttachmentGalleryEmailDownloadRequested event,
    Emitter<AttachmentGalleryState> emit,
  ) async {
    if (event.completer.isCompleted) return;
    try {
      final downloaded = await downloadEmailMessage(event.message);
      if (event.completer.isCompleted) return;
      event.completer.complete(downloaded);
    } catch (error, stackTrace) {
      if (event.completer.isCompleted) return;
      event.completer.completeError(error, stackTrace);
    }
  }

  void _onEmailSettingsUpdated(
    AttachmentGalleryEmailSettingsUpdated event,
    Emitter<AttachmentGalleryState> emit,
  ) {
    final emailService = event.emailService;
    if (identical(_emailService, emailService) &&
        _autoLoadEmailImages == event.autoLoadEmailImages) {
      return;
    }
    _emailService = emailService;
    _autoLoadEmailImages = event.autoLoadEmailImages;
    emit(
      state.copyWith(
        entries: _resolveEntries(
          items: state.items,
          query: state.query,
          sortOption: state.sortOption,
          typeFilter: state.typeFilter,
          sourceFilter: state.sourceFilter,
          allowedOnceMessageKeys: state.allowedOnceMessageKeys,
        ),
      ),
    );
  }

  List<AttachmentGalleryEntryData> _resolveEntries({
    required List<AttachmentGalleryItem> items,
    required String query,
    required AttachmentGallerySortOption sortOption,
    required AttachmentGalleryTypeFilter typeFilter,
    required AttachmentGallerySourceFilter sourceFilter,
    required Set<({String chatId, String stanzaId})> allowedOnceMessageKeys,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    final filtered = <AttachmentGalleryEntryData>[];
    for (final item in items) {
      if (!typeFilter.matches(item.metadata)) {
        continue;
      }
      final chat = _chatOverride ?? item.chat;
      final isSelf = _isSelfMessage(message: item.message, chat: chat);
      if (!sourceFilter.matches(isSelf: isSelf)) {
        continue;
      }
      if (normalizedQuery.isNotEmpty) {
        if (!item.metadata.normalizedFilename.contains(normalizedQuery)) {
          if (!_showChatLabel) {
            continue;
          }
          final chatLabel =
              chat
                  ?.displayNameWithSelfTitle(_searchSelfTitle)
                  .trim()
                  .toLowerCase() ??
              '';
          if (chatLabel.isEmpty || !chatLabel.contains(normalizedQuery)) {
            continue;
          }
        }
      }
      filtered.add(
        AttachmentGalleryEntryData(
          item: item,
          chat: chat,
          isSelf: isSelf,
          allowOnce: allowedOnceMessageKeys.contains((
            chatId: item.message.chatId,
            stanzaId: item.message.stanzaID,
          )),
          allowByTrust:
              isSelf ||
              _chatAllowsAttachmentByPolicy(
                chat: chat,
                message: item.message,
                metadata: item.metadata,
                isSelf: isSelf,
              ),
        ),
      );
    }
    filtered.sort((a, b) => sortOption.compare(a.item, b.item));
    return List.unmodifiable(filtered);
  }

  String _metadataIdForItem(AttachmentGalleryItem item) {
    return item.metadata.id.trim();
  }

  bool _chatAllowsAutoDownload(
    Chat? chat, {
    required FileMetadataData metadata,
  }) {
    if (chat == null) return false;
    return allowsAttachmentAutoDownload(
      chat: chat,
      metadata: metadata,
      imagesEnabled: _xmppService.autoDownloadImages,
      videosEnabled: _xmppService.autoDownloadVideos,
      documentsEnabled: _xmppService.autoDownloadDocuments,
      archivesEnabled: _xmppService.autoDownloadArchives,
      chatBlocked: false,
      requireKnownSize: false,
      maxBytes: maxAttachmentAutoDownloadBytes,
    );
  }

  bool _chatAllowsAttachmentByPolicy({
    required Chat? chat,
    required Message message,
    required FileMetadataData metadata,
    required bool isSelf,
  }) {
    if (chat == null) return false;
    final downloadResolution = resolveAttachmentDownloadResolution(
      message: message,
      metadataId: metadata.id,
      chat: chat,
    );
    return switch (downloadResolution) {
      AttachmentDownloadResolution.emailAttachment => true,
      AttachmentDownloadResolution.emailLinkMedia =>
        isSelf || (chat.emailRemoteImagesEnabled ?? _autoLoadEmailImages),
      AttachmentDownloadResolution.attachment => _chatAllowsAutoDownload(
        chat,
        metadata: metadata,
      ),
    };
  }

  Map<String, FileMetadataData?> _pruneFileMetadataById({
    required List<AttachmentGalleryItem> items,
    required Map<String, FileMetadataData?> existing,
  }) {
    if (items.isEmpty) {
      return const <String, FileMetadataData?>{};
    }
    final nextMetadataById = <String, FileMetadataData?>{};
    for (final item in items) {
      final metadataId = _metadataIdForItem(item);
      if (metadataId.isEmpty) {
        continue;
      }
      nextMetadataById[metadataId] = existing.containsKey(metadataId)
          ? existing[metadataId]
          : item.metadata;
    }
    return nextMetadataById;
  }

  Future<void> _syncFileMetadataSubscriptions(
    List<AttachmentGalleryItem> items,
  ) async {
    final requiredIds = <String>{
      for (final item in items)
        if (_metadataIdForItem(item).isNotEmpty) _metadataIdForItem(item),
    };
    final sameIds =
        requiredIds.length == _trackedFileMetadataIds.length &&
        requiredIds.containsAll(_trackedFileMetadataIds);
    if (sameIds && _fileMetadataSubscription != null) {
      return;
    }
    if (!sameIds) {
      _fileMetadataRetryAttempts = 0;
    }
    _trackedFileMetadataIds = requiredIds;
    final previous = _fileMetadataSubscription;
    _fileMetadataSubscription = null;
    if (previous != null) {
      _fileMetadataSubscriptionCancelling = true;
      try {
        await previous.cancel();
      } finally {
        _fileMetadataSubscriptionCancelling = false;
      }
    }
    if (requiredIds.isEmpty) {
      return;
    }
    _fileMetadataSubscription = _xmppService
        .fileMetadataByIdsStream(requiredIds)
        .listen(
          (metadataById) => add(
            AttachmentGalleryFileMetadataBatchUpdated(
              metadataById: metadataById,
            ),
          ),
          onError: (Object error, StackTrace stackTrace) {
            _fileMetadataSubscription = null;
            _retryFileMetadataSubscription();
          },
          onDone: () {
            _fileMetadataSubscription = null;
            _retryFileMetadataSubscription();
          },
        );
  }

  void _retryFileMetadataSubscription() {
    if (_fileMetadataSubscriptionCancelling ||
        _trackedFileMetadataIds.isEmpty) {
      return;
    }
    if (_fileMetadataRetryAttempts >= 3) {
      return;
    }
    _fileMetadataRetryAttempts += 1;
    unawaited(_syncFileMetadataSubscriptions(state.items));
  }

  @override
  Future<void> close() async {
    await _itemsSubscription?.cancel();
    final metadataSubscription = _fileMetadataSubscription;
    _fileMetadataSubscription = null;
    _trackedFileMetadataIds = const <String>{};
    _fileMetadataRetryAttempts = 0;
    _fileMetadataSubscriptionCancelling = true;
    try {
      await metadataSubscription?.cancel();
    } finally {
      _fileMetadataSubscriptionCancelling = false;
    }
    return super.close();
  }
}
