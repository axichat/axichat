// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'attachment_gallery_bloc.dart';

@freezed
abstract class AttachmentGalleryState with _$AttachmentGalleryState {
  const factory AttachmentGalleryState({
    @Default(RequestStatus.none) RequestStatus status,
    @Default(<AttachmentGalleryItem>[]) List<AttachmentGalleryItem> items,
    @Default(<AttachmentGalleryEntryData>[])
    List<AttachmentGalleryEntryData> entries,
    @Default('') String query,
    @Default(AttachmentGallerySortOption.newestFirst)
    AttachmentGallerySortOption sortOption,
    @Default(AttachmentGalleryTypeFilter.all)
    AttachmentGalleryTypeFilter typeFilter,
    @Default(AttachmentGallerySourceFilter.all)
    AttachmentGallerySourceFilter sourceFilter,
    AttachmentGalleryLayout? layoutOverride,
    @Default(<({String chatId, String stanzaId})>{})
    Set<({String chatId, String stanzaId})> allowedOnceMessageKeys,
    @Default(<String, FileMetadataData?>{})
    Map<String, FileMetadataData?> fileMetadataById,
    String? error,
  }) = _AttachmentGalleryState;
}

extension AttachmentGalleryLayoutState on AttachmentGalleryState {
  AttachmentGalleryLayout get layout =>
      layoutOverride ??
      switch (typeFilter) {
        AttachmentGalleryTypeFilter.images ||
        AttachmentGalleryTypeFilter.videos => AttachmentGalleryLayout.grid,
        AttachmentGalleryTypeFilter.all ||
        AttachmentGalleryTypeFilter.files => AttachmentGalleryLayout.list,
      };
}

@freezed
abstract class AttachmentGalleryEntryData with _$AttachmentGalleryEntryData {
  const factory AttachmentGalleryEntryData({
    required AttachmentGalleryItem item,
    required Chat? chat,
    required bool isSelf,
    required bool allowOnce,
    required bool allowByTrust,
  }) = _AttachmentGalleryEntryData;
}
