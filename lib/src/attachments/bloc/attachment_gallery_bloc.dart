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
    required bool showChatLabel,
    required bool autoLoadEmailImages,
  }) : _xmppService = xmppService,
       _emailService = emailService,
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
    on<AttachmentGalleryEmailSettingsUpdated>(_onEmailSettingsUpdated);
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
  final bool _showChatLabel;
  String _searchSelfTitle = ChatLabelExtension.defaultSelfTitle;
  bool _autoLoadEmailImages;
  StreamSubscription<List<AttachmentGalleryItem>>? _itemsSubscription;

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
    try {
      return await _xmppService.refreshGalleryFileMetadata(metadataId);
    } on XmppAbortedException {
      return null;
    }
  }

  bool _isSelfMessage({required Message message, required Chat? chat}) {
    final accountJid = chat?.accountJid;
    return accountJid != null && message.isFromAccount(accountJid);
  }

  Future<bool> allowSenderImages(Message message) =>
      _xmppService.allowEmailImagesFromSender(message);

  Future<bool> downloadEmailMessage(Message message) async {
    final service = _emailService;
    if (service == null) return false;
    return service.requestEmailContentPreparation(
      message,
      priority: EmailContentPreparationPriority.manual,
    );
  }

  void _onItemsUpdated(
    AttachmentGalleryItemsUpdated event,
    Emitter<AttachmentGalleryState> emit,
  ) {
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
      final chat = item.chat;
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
        isSelf ||
            chat.allowsEmailRemoteImages(globalEnabled: _autoLoadEmailImages),
      AttachmentDownloadResolution.attachment => _chatAllowsAutoDownload(
        chat,
        metadata: metadata,
      ),
    };
  }

  @override
  Future<void> close() async {
    await _itemsSubscription?.cancel();
    return super.close();
  }
}
