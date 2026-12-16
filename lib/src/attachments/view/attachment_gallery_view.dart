// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/bloc/attachment_gallery_bloc.dart';
import 'package:axichat/src/attachments/view/attachment_file_preview.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/chat/view/composer/attachment_preview.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/file_type_detector.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'attachment_gallery_grid.dart';

String? _resolveMetaText({
  required Chat? chat,
  required bool showChatLabel,
  required String separator,
  required DateTime? timestamp,
  required AppLocalizations l10n,
}) {
  final parts = <String>[];
  if (showChatLabel && chat != null) {
    final label = chat.localizedDisplayName(l10n).trim();
    if (label.isNotEmpty) {
      parts.add(label);
    }
  }
  if (timestamp != null) {
    parts.add(TimeFormatter.formatFriendlyDateTime(l10n, timestamp));
  }
  if (parts.isEmpty) return null;
  return parts.join(separator);
}

String _galleryDisplayFilename(String filename) =>
    sanitizeUnicodeControls(filename).value;

class AttachmentGalleryPanel extends StatelessWidget {
  const AttachmentGalleryPanel({
    super.key,
    required this.title,
    required this.onClose,
    this.chat,
  });

  final String title;
  final VoidCallback onClose;
  final Chat? chat;

  @override
  Widget build(BuildContext context) {
    if (chat == null) {
      return const SizedBox.shrink();
    }
    return BlocProvider(
      create: (context) {
        final settings = context.read<SettingsCubit>().state;
        final emailService = settings.endpointConfig.smtpEnabled
            ? context.read<EmailService>()
            : null;
        return AttachmentGalleryBloc(
          xmppService: context.read<XmppService>(),
          emailService: emailService,
          chatId: chat!.chatId,
          showChatLabel: false,
          autoLoadEmailImages: settings.autoLoadEmailImages,
        );
      },
      child: AxiSheetScaffold(
        header: AxiSheetHeader(
          title: Text(title),
          subtitle: Text(chat!.localizedDisplayName(context.l10n)),
          onClose: onClose,
        ),
        body: AttachmentGalleryView(chatOverride: chat!, showChatLabel: false),
      ),
    );
  }
}

class AttachmentGalleryView extends StatefulWidget {
  const AttachmentGalleryView({
    super.key,
    this.chatOverride,
    required this.showChatLabel,
  });

  final Chat? chatOverride;
  final bool showChatLabel;

  @override
  State<AttachmentGalleryView> createState() => _AttachmentGalleryViewState();
}

class _AttachmentGalleryViewState extends State<AttachmentGalleryView> {
  final AxiCollectionFocusController _collectionFocus =
      AxiCollectionFocusController();
  final ScrollController _galleryScroll = ScrollController();
  late final TextEditingController _searchController = TextEditingController()
    ..addListener(_handleSearchChanged);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _handleSearchChanged();
  }

  void _handleSearchChanged() {
    if (!mounted) return;
    context.read<AttachmentGalleryBloc>().add(
      AttachmentGalleryQueryChanged(
        query: _searchController.text,
        selfTitle: context.l10n.chatSelfTitle,
      ),
    );
  }

  @override
  void dispose() {
    _collectionFocus.dispose();
    _galleryScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return BlocListener<SettingsCubit, SettingsState>(
      listenWhen: (previous, current) =>
          previous.endpointConfig != current.endpointConfig ||
          previous.autoLoadEmailImages != current.autoLoadEmailImages,
      listener: (context, settings) {
        final emailService = settings.endpointConfig.smtpEnabled
            ? context.read<EmailService>()
            : null;
        context.read<AttachmentGalleryBloc>().add(
          AttachmentGalleryEmailSettingsUpdated(
            emailService: emailService,
            autoLoadEmailImages: settings.autoLoadEmailImages,
          ),
        );
      },
      child: BlocBuilder<AttachmentGalleryBloc, AttachmentGalleryState>(
        builder: (context, state) {
          final itemKeys = <Object>[
            for (final entry in state.entries)
              (
                entry.item.message.chatId,
                entry.item.message.stanzaID,
                entry.item.metadata.id,
              ),
          ];
          final showControls =
              state.items.isNotEmpty ||
              state.query.isNotEmpty ||
              state.typeFilter != AttachmentGalleryTypeFilter.all ||
              state.sourceFilter != AttachmentGallerySourceFilter.all ||
              !state.status.isSuccess;
          final includesEmail =
              widget.chatOverride == null ||
              widget.chatOverride!.transport == MessageTransport.email;
          final itemIndexes = <Key, int>{
            for (var index = 0; index < itemKeys.length; index++)
              ValueKey(itemKeys[index]): index,
          };
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isMobilePlatform
                    ? double.infinity
                    : sizing.desktopListMaxWidth + spacing.m * 2,
              ),
              child: FocusTraversalGroup(
                child: CustomScrollView(
                  controller: _galleryScroll,
                  slivers: [
                    if (showControls) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            spacing.m,
                            spacing.s,
                            spacing.m,
                            0,
                          ),
                          child: AttachmentGalleryControls(
                            searchController: _searchController,
                            layout: state.layout,
                            onLayoutChanged: (layout) {
                              context.read<AttachmentGalleryBloc>().add(
                                AttachmentGalleryLayoutChanged(layout: layout),
                              );
                            },
                            showEmailHistoryHint: includesEmail,
                            sortOption: state.sortOption,
                            onSortChanged: (value) {
                              context.read<AttachmentGalleryBloc>().add(
                                AttachmentGallerySortChanged(sortOption: value),
                              );
                            },
                            typeFilter: state.typeFilter,
                            onTypeFilterChanged: (value) {
                              context.read<AttachmentGalleryBloc>().add(
                                AttachmentGalleryTypeFilterChanged(
                                  typeFilter: value,
                                ),
                              );
                            },
                            sourceFilter: state.sourceFilter,
                            onSourceFilterChanged: (value) {
                              context.read<AttachmentGalleryBloc>().add(
                                AttachmentGallerySourceFilterChanged(
                                  sourceFilter: value,
                                ),
                              );
                            },
                            onClearSearch: _searchController.clear,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(child: SizedBox(height: spacing.m)),
                    ],
                    if (!showControls && includesEmail)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: spacing.m),
                          child: const _GalleryEmailHistoryHint(),
                        ),
                      ),
                    AxiCollectionFocus.sliver(
                      controller: _collectionFocus,
                      itemKeys: itemKeys,
                      revealItem: (key) => revealAxiCollectionItem(
                        context: context,
                        itemKey: key,
                        collectionController: _collectionFocus,
                        scrollController: _galleryScroll,
                      ),
                      child: state.entries.isEmpty
                          ? SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child:
                                    state.status.isLoading &&
                                        state.items.isEmpty
                                    ? Semantics(
                                        label: context
                                            .l10n
                                            .accessibilityLoadingLabel,
                                        child: const AxiProgressIndicator(),
                                      )
                                    : Text(
                                        state.status.isFailure &&
                                                state.items.isEmpty
                                            ? context
                                                  .l10n
                                                  .attachmentGalleryErrorMessage
                                            : state.query.trim().isNotEmpty ||
                                                  state.typeFilter !=
                                                      AttachmentGalleryTypeFilter
                                                          .all ||
                                                  state.sourceFilter !=
                                                      AttachmentGallerySourceFilter
                                                          .all
                                            ? context.l10n.chatEmptySearch
                                            : context.l10n.draftNoAttachments,
                                        style: context.textTheme.muted,
                                        textAlign: TextAlign.center,
                                      ),
                              ),
                            )
                          : SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                spacing.m,
                                0,
                                spacing.m,
                                spacing.m,
                              ),
                              sliver: SliverLayoutBuilder(
                                builder: (context, constraints) {
                                  final columns =
                                      state.layout ==
                                          AttachmentGalleryLayout.list
                                      ? 1
                                      : math.max(
                                          1,
                                          (constraints.crossAxisExtent /
                                                  sizing
                                                      .attachmentGalleryTileMaxCrossAxisExtent)
                                              .ceil(),
                                        );
                                  return _AttachmentGalleryGrid(
                                    crossAxisCount: columns,
                                    mainAxisSpacing: spacing.s,
                                    crossAxisSpacing: spacing.s,
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) => AxiCollectionItem(
                                        key: ValueKey(itemKeys[index]),
                                        itemKey: itemKeys[index],
                                        traverseChildren: true,
                                        builder: (context, focusNode) =>
                                            AttachmentPreviewFocus(
                                              focusNode: focusNode,
                                              child: AttachmentGalleryEntry(
                                                entry: state.entries[index],
                                                layout: state.layout,
                                                showChatLabel:
                                                    widget.showChatLabel,
                                                metaSeparator: context
                                                    .l10n
                                                    .attachmentGalleryMetaSeparator,
                                              ),
                                            ),
                                      ),
                                      childCount: state.entries.length,
                                      findChildIndexCallback: (key) =>
                                          itemIndexes[key],
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class AttachmentGalleryControls extends StatelessWidget {
  const AttachmentGalleryControls({
    super.key,
    required this.searchController,
    required this.layout,
    required this.onLayoutChanged,
    required this.showEmailHistoryHint,
    required this.sortOption,
    required this.onSortChanged,
    required this.typeFilter,
    required this.onTypeFilterChanged,
    required this.sourceFilter,
    required this.onSourceFilterChanged,
    required this.onClearSearch,
  });

  final TextEditingController searchController;
  final AttachmentGalleryLayout layout;
  final ValueChanged<AttachmentGalleryLayout> onLayoutChanged;
  final bool showEmailHistoryHint;
  final AttachmentGallerySortOption sortOption;
  final ValueChanged<AttachmentGallerySortOption> onSortChanged;
  final AttachmentGalleryTypeFilter typeFilter;
  final ValueChanged<AttachmentGalleryTypeFilter> onTypeFilterChanged;
  final AttachmentGallerySourceFilter sourceFilter;
  final ValueChanged<AttachmentGallerySourceFilter> onSourceFilterChanged;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchWidth =
            !context.isMobilePlatform &&
                constraints.maxWidth >=
                    sizing.desktopPrimaryPaneMinWidth +
                        sizing.desktopPrimaryPaneMaxWidth
            ? sizing.desktopPrimaryPaneMinWidth
            : constraints.maxWidth;
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.s,
          runSpacing: spacing.s,
          children: [
            SizedBox(
              width: searchWidth,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing.s,
                  children: [
                    Expanded(
                      child: AttachmentGallerySearchRow(
                        searchController: searchController,
                        onClearSearch: onClearSearch,
                      ),
                    ),
                    AspectRatio(
                      aspectRatio: 1,
                      child: _AttachmentGalleryLayoutButton(
                        layout: layout,
                        onChanged: onLayoutChanged,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AttachmentGalleryFilterRow(
              sortOption: sortOption,
              onSortChanged: onSortChanged,
              typeFilter: typeFilter,
              onTypeFilterChanged: onTypeFilterChanged,
              sourceFilter: sourceFilter,
              onSourceFilterChanged: onSourceFilterChanged,
            ),
            if (showEmailHistoryHint)
              const SizedBox(
                width: double.infinity,
                child: _GalleryEmailHistoryHint(),
              ),
          ],
        );
      },
    );
  }
}

class _AttachmentGalleryLayoutButton extends StatelessWidget {
  const _AttachmentGalleryLayoutButton({
    required this.layout,
    required this.onChanged,
  });

  final AttachmentGalleryLayout layout;
  final ValueChanged<AttachmentGalleryLayout> onChanged;

  @override
  Widget build(BuildContext context) {
    final next = switch (layout) {
      AttachmentGalleryLayout.list => AttachmentGalleryLayout.grid,
      AttachmentGalleryLayout.grid => AttachmentGalleryLayout.list,
    };
    final (icon, label) = switch (next) {
      AttachmentGalleryLayout.grid => (
        LucideIcons.grid2x2,
        context.l10n.attachmentGalleryLayoutGridLabel,
      ),
      AttachmentGalleryLayout.list => (
        LucideIcons.list,
        context.l10n.attachmentGalleryLayoutListLabel,
      ),
    };
    return AxiIconButton.secondary(
      iconData: icon,
      tooltip: label,
      semanticLabel: label,
      buttonSize: context.sizing.inputHeight,
      tapTargetSize: context.sizing.inputHeight,
      onPressed: () => onChanged(next),
    );
  }
}

class _GalleryEmailHistoryHint extends StatelessWidget {
  const _GalleryEmailHistoryHint();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final historyLocation =
        '${l10n.settingsButtonLabel} > ${l10n.settingsSectionData}';
    return BlocSelector<
      ConnectivityCubit,
      ConnectivityState,
      EmailHistoryImportPromptStatus
    >(
      selector: (state) => state.emailEnabled
          ? state.emailState.historyImportPromptStatus
          : EmailHistoryImportPromptStatus.hidden,
      builder: (context, status) =>
          status == EmailHistoryImportPromptStatus.visible || status.isFailed
          ? AxiHighlightedSubstringText(
              text: l10n.emailSearchOnDeviceHistoryHint(historyLocation),
              substring: historyLocation,
              style: context.textTheme.muted,
              highlightStyle: context.textTheme.muted.strong,
            )
          : const SizedBox.shrink(),
    );
  }
}

class AttachmentGallerySearchRow extends StatelessWidget {
  const AttachmentGallerySearchRow({
    super.key,
    required this.searchController,
    required this.onClearSearch,
  });

  final TextEditingController searchController;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SearchInputField(
            controller: searchController,
            semanticsLabel: context.l10n.commonSearch,
            placeholder: Text(context.l10n.commonSearch),
            clearTooltip: context.l10n.commonClear,
            onClear: onClearSearch,
          ),
        ),
      ],
    );
  }
}

class AttachmentGalleryFilterRow extends StatelessWidget {
  const AttachmentGalleryFilterRow({
    super.key,
    required this.sortOption,
    required this.onSortChanged,
    required this.typeFilter,
    required this.onTypeFilterChanged,
    required this.sourceFilter,
    required this.onSourceFilterChanged,
  });

  final AttachmentGallerySortOption sortOption;
  final ValueChanged<AttachmentGallerySortOption> onSortChanged;
  final AttachmentGalleryTypeFilter typeFilter;
  final ValueChanged<AttachmentGalleryTypeFilter> onTypeFilterChanged;
  final AttachmentGallerySourceFilter sourceFilter;
  final ValueChanged<AttachmentGallerySourceFilter> onSourceFilterChanged;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final l10n = context.l10n;
    return Wrap(
      spacing: spacing.s,
      runSpacing: context.isMobilePlatform ? spacing.m : spacing.s,
      children: [
        AxiDropdown<AttachmentGallerySortOption>(
          value: sortOption,
          onChanged: onSortChanged,
          selectedBuilder: (context, value) => Text(
            l10n.attachmentGalleryFilterTriggerLabel(
              l10n.attachmentGallerySortFilterLabel,
              value.label(l10n),
            ),
          ),
          options: AttachmentGallerySortOption.values
              .map(
                (value) => AxiDropdownOption<AttachmentGallerySortOption>(
                  value: value,
                  label: value.label(l10n),
                ),
              )
              .toList(growable: false),
        ),
        AxiDropdown<AttachmentGalleryTypeFilter>(
          value: typeFilter,
          onChanged: onTypeFilterChanged,
          selectedBuilder: (context, value) => Text(
            l10n.attachmentGalleryFilterTriggerLabel(
              l10n.attachmentGalleryTypeFilterLabel,
              value.label(l10n),
            ),
          ),
          options: AttachmentGalleryTypeFilter.values
              .map(
                (value) => AxiDropdownOption<AttachmentGalleryTypeFilter>(
                  value: value,
                  label: value.label(l10n),
                ),
              )
              .toList(growable: false),
        ),
        AxiDropdown<AttachmentGallerySourceFilter>(
          value: sourceFilter,
          onChanged: onSourceFilterChanged,
          selectedBuilder: (context, value) => Text(
            l10n.attachmentGalleryFilterTriggerLabel(
              l10n.attachmentGallerySourceFilterLabel,
              value.label(l10n),
            ),
          ),
          options: AttachmentGallerySourceFilter.values
              .map(
                (value) => AxiDropdownOption<AttachmentGallerySourceFilter>(
                  value: value,
                  label: value.label(l10n),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class AttachmentGalleryEntry extends StatelessWidget {
  const AttachmentGalleryEntry({
    super.key,
    required this.showChatLabel,
    required this.entry,
    required this.layout,
    required this.metaSeparator,
  });

  final bool showChatLabel;
  final AttachmentGalleryEntryData entry;
  final AttachmentGalleryLayout layout;
  final String metaSeparator;

  @override
  Widget build(BuildContext context) {
    final message = entry.item.message;
    final metadata = entry.item.metadata;
    final metadataId = metadata.id;
    final locate = context.read;
    final chat = entry.chat;
    final isEmailChat =
        (chat?.defaultTransport.isEmail ?? false) ||
        message.deltaMsgId != null ||
        message.deltaChatId != null;
    final downloadResolution = resolveAttachmentDownloadResolution(
      message: message,
      metadataId: metadataId,
      chat: chat,
      isEmailChat: isEmailChat,
    );
    final blocked = context.select<BlocklistCubit?, bool?>(
      (bloc) => downloadResolution == AttachmentDownloadResolution.attachment
          ? chat != null && bloc?.state.entryForConversation(chat) != null
          : bloc?.state.blocksEmailContent(chat, message),
    );
    final restriction = attachmentDownloadRestriction(
      chat,
      message,
      blocked: blocked,
      l10n: context.l10n,
    );
    final needsPermission =
        downloadResolution.needsEmailImagePermission(metadata) &&
        !entry.allowByTrust &&
        !entry.allowOnce;
    final downloadDelegate = AttachmentDownloadDelegate(() async {
      if (downloadResolution.usesFullEmailDownload) {
        return locate<AttachmentGalleryBloc>().downloadEmailMessage(message);
      }
      return locate<AttachmentGalleryBloc>().downloadInboundAttachment(
        metadataId: metadataId,
        messageId: message.stanzaID,
        chatId: message.chatId,
      );
    });
    final metadataReloadDelegate = AttachmentMetadataReloadDelegate(
      () => locate<AttachmentGalleryBloc>().reloadFileMetadata(metadataId),
      usesLiveAvailability: true,
    );
    final metaText = _resolveMetaText(
      chat: chat,
      showChatLabel: showChatLabel,
      separator: metaSeparator,
      timestamp: context.displayTimeZone.displayOptional(message.timestamp),
      l10n: context.l10n,
    );
    return AttachmentGalleryTile(
      layout: layout,
      metadata: metadata,
      metadataPending: false,
      allowed: restriction == null && !needsPermission,
      downloadDelegate: downloadDelegate,
      metadataReloadDelegate: metadataReloadDelegate,
      onAllowPressed: null,
      restrictionReason: restriction,
      imagePermission: restriction == null && needsPermission
          ? AttachmentImagePermission(
              onShowOnce: () => locate<AttachmentGalleryBloc>().add(
                AttachmentGalleryApprovalGranted(message: message),
              ),
              onAlwaysShow:
                  metadata.canRememberRemoteImagePermission &&
                      chat?.canRememberEmailImagesFor(message) == true
                  ? () => locate<AttachmentGalleryBloc>().allowSenderImages(
                      message,
                    )
                  : null,
            )
          : null,
      metaText: metaText,
    );
  }
}

class AttachmentGalleryTile extends StatefulWidget {
  const AttachmentGalleryTile({
    super.key,
    required this.metadata,
    required this.metadataPending,
    required this.allowed,
    required this.downloadDelegate,
    required this.metadataReloadDelegate,
    required this.onAllowPressed,
    required this.metaText,
    this.layout,
    this.imagePermission,
    this.restrictionReason,
  });

  final FileMetadataData? metadata;
  final bool metadataPending;
  final bool allowed;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate metadataReloadDelegate;
  final VoidCallback? onAllowPressed;
  final String? metaText;
  final AttachmentGalleryLayout? layout;
  final AttachmentImagePermission? imagePermission;
  final String? restrictionReason;

  @override
  State<AttachmentGalleryTile> createState() => _AttachmentGalleryTileState();
}

class _AttachmentGalleryTileState extends State<AttachmentGalleryTile> {
  FileMetadataData? _downloadedMetadata;
  bool _previewFileMissing = false;

  @override
  void didUpdateWidget(covariant AttachmentGalleryTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.metadata;
    final current = widget.metadata;
    if (previous?.id != current?.id || previous?.path != current?.path) {
      _downloadedMetadata = null;
      if (previous?.id != current?.id || current?.path != null) {
        _previewFileMissing = false;
      }
    } else if (!identical(previous, current) &&
        _downloadedMetadata?.path == current?.path) {
      _downloadedMetadata = null;
    }
  }

  void _markPreviewFileMissing() {
    setState(() {
      _previewFileMissing = true;
      _downloadedMetadata = null;
    });
  }

  void _clearPreviewFileMissing() {
    if (_previewFileMissing) setState(() => _previewFileMissing = false);
  }

  void _acceptDownloadedMetadata(FileMetadataData metadata) {
    if (!mounted || widget.metadata?.id != metadata.id) return;
    setState(() {
      _downloadedMetadata = metadata.copyWith();
      _previewFileMissing = false;
    });
  }

  Future<bool> _downloadMedia(AttachmentDownloadDelegate delegate) async {
    final metadataId = widget.metadata?.id;
    final reload = widget.metadataReloadDelegate;
    final downloaded = await delegate.download();
    if (!downloaded || !mounted || widget.metadata?.id != metadataId) {
      return downloaded;
    }
    try {
      final refreshed = await reload.reload();
      if (refreshed != null && refreshed.path?.trim().isNotEmpty == true) {
        _acceptDownloadedMetadata(refreshed);
      }
    } on XmppUnknownException {
      return downloaded;
    }
    return downloaded;
  }

  @override
  Widget build(BuildContext context) {
    const previewMaxWidthFraction = 1.0;
    final metaLabel = widget.metaText;
    final metadata = _downloadedMetadata ?? widget.metadata;
    final layout = widget.layout;
    final metadataPending = widget.metadataPending;
    final reload = widget.metadataReloadDelegate;
    final download = widget.downloadDelegate;
    if (metadata == null) {
      final label = metadataPending
          ? context.l10n.chatAttachmentLoading
          : context.l10n.chatAttachmentUnavailable;
      return AttachmentPreviewTapTarget(
        onTap: null,
        label: label,
        busy: metadataPending,
        child: ExcludeSemantics(
          child: AttachmentGalleryCardContent(
            layout: layout ?? AttachmentGalleryLayout.list,
            preview: Center(
              child: metadataPending
                  ? const AxiProgressIndicator()
                  : const Icon(LucideIcons.fileWarning),
            ),
            caption: Text(label, style: context.textTheme.muted),
          ),
        ),
      );
    }
    if (widget.allowed &&
        metadata.mediaKind == FileMetadataMediaKind.file &&
        !(metadata.path != null &&
            ComposerAttachmentDragScope.enabledOf(context))) {
      return AttachmentGalleryFileTile(
        layout: layout,
        metadata: metadata,
        metadataPending: metadataPending,
        allowed: widget.allowed,
        downloadDelegate: download,
        metadataReloadDelegate: reload,
        onAllowPressed: widget.onAllowPressed,
        previewFileMissing: _previewFileMissing,
        onFileDownloaded: reload.usesLiveAvailability
            ? _acceptDownloadedMetadata
            : null,
        metaText: metaLabel,
      );
    }
    final preview = ChatAttachmentPreview(
      metadata: metadata,
      metadataPending: metadataPending,
      allowed: widget.allowed,
      downloadDelegate: download != null && reload.usesLiveAvailability
          ? AttachmentDownloadDelegate(() => _downloadMedia(download))
          : download,
      metadataReloadDelegate: reload,
      onAllowPressed: widget.onAllowPressed,
      imagePermission: widget.imagePermission,
      restrictionReason: widget.restrictionReason,
      maxWidthFraction: previewMaxWidthFraction,
      galleryTapMode: true,
      galleryLayout: layout,
      galleryPreviewMissing: _previewFileMissing,
      onGalleryPreviewMissing: _markPreviewFileMissing,
      onGalleryFileAvailable: _clearPreviewFileMissing,
      messageDetails: metaLabel == null
          ? const <InlineSpan>[]
          : [TextSpan(text: metaLabel)],
    );
    return ClipRect(
      child: Align(alignment: Alignment.centerLeft, child: preview),
    );
  }
}

class AttachmentGalleryFileTile extends StatefulWidget {
  const AttachmentGalleryFileTile({
    super.key,
    required this.metadata,
    required this.metadataPending,
    required this.allowed,
    required this.downloadDelegate,
    required this.metadataReloadDelegate,
    required this.onAllowPressed,
    required this.metaText,
    this.layout,
    this.previewFileMissing = false,
    this.onFileDownloaded,
  });

  final FileMetadataData metadata;
  final bool metadataPending;
  final bool allowed;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate metadataReloadDelegate;
  final VoidCallback? onAllowPressed;
  final String? metaText;
  final AttachmentGalleryLayout? layout;
  final bool previewFileMissing;
  final ValueChanged<FileMetadataData>? onFileDownloaded;

  @override
  State<AttachmentGalleryFileTile> createState() =>
      _AttachmentGalleryFileTileState();
}

class _AttachmentGalleryFileTileState extends State<AttachmentGalleryFileTile>
    with AutomaticKeepAliveClientMixin<AttachmentGalleryFileTile> {
  final AxiPopoverController _actionsController = AxiPopoverController();
  _FileTileAction? _activeAction;
  String? _downloadedLocalPath;
  String? _missingLocalPath;
  String? _error;

  bool get _busy => _activeAction != null;

  @override
  bool get wantKeepAlive => _busy || _error != null;

  String? get _effectiveLocalPath {
    if (widget.previewFileMissing) return null;
    final metadataPath = widget.metadata.path?.trim();
    if (widget.metadataReloadDelegate.usesLiveAvailability) {
      return metadataPath?.isNotEmpty == true ? metadataPath : null;
    }
    final downloadedPath = _downloadedLocalPath?.trim();
    if (downloadedPath?.isNotEmpty == true &&
        downloadedPath != _missingLocalPath) {
      return downloadedPath;
    }
    if (metadataPath?.isNotEmpty == true && metadataPath != _missingLocalPath) {
      return metadataPath;
    }
    return null;
  }

  @override
  void didUpdateWidget(covariant AttachmentGalleryFileTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metadata.id != widget.metadata.id ||
        oldWidget.metadata.path != widget.metadata.path) {
      _downloadedLocalPath = null;
      _missingLocalPath = null;
    }
  }

  @override
  void dispose() {
    _actionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final metadata = widget.metadata;
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final localPath = _effectiveLocalPath;
    final hasPath = localPath != null;
    final canResolve = hasPath || widget.downloadDelegate != null;
    final layout = widget.layout;
    final galleryNeedsDownload = layout != null && !hasPath;
    final showDownload = !hasPath && widget.allowed && canResolve;
    final saveLabel = hasPath
        ? l10n.chatAttachmentExportConfirm
        : l10n.chatAttachmentDownloadAndSave;
    final shareLabel = hasPath
        ? l10n.chatActionShare
        : l10n.chatAttachmentDownloadAndShare;
    final declaredReport = buildDeclaredFileTypeReport(
      declaredMimeType: metadata.mimeType,
      fileName: metadata.filename,
      path: metadata.path,
    );
    final previewKind = resolveAttachmentPreviewKind(
      report: declaredReport,
      fileName: metadata.filename,
      path: metadata.path,
      declaredMimeType: metadata.mimeType,
    );
    final previewEnabled =
        !galleryNeedsDownload && canResolve && previewKind?.isDocument == true;
    final sendEnabled = metadata.id.trim().isNotEmpty;
    final menuActions = galleryNeedsDownload
        ? const <AxiMenuAction>[]
        : widget.allowed || hasPath
        ? <AxiMenuAction>[
            if (previewEnabled)
              AxiMenuAction(
                key: (metadata.id, 'preview'),
                icon: LucideIcons.eye,
                label: hasPath
                    ? l10n.chatAttachmentPreview
                    : l10n.chatAttachmentDownloadAndPreview,
                enabled: !_busy,
                onPressed: () {
                  _actionsController.hide();
                  _previewAttachment();
                },
              ),
            AxiMenuAction(
              key: (metadata.id, 'save'),
              icon: LucideIcons.save,
              label: saveLabel,
              enabled: canResolve && !_busy,
              onPressed: () {
                _actionsController.hide();
                _saveAttachment();
              },
            ),
            AxiMenuAction(
              key: (metadata.id, 'share'),
              icon: LucideIcons.share2,
              label: shareLabel,
              enabled: canResolve && !_busy,
              onPressed: () {
                _actionsController.hide();
                _shareAttachment();
              },
            ),
            AxiMenuAction(
              key: (metadata.id, 'send'),
              icon: LucideIcons.send,
              label: l10n.commonSend,
              enabled: sendEnabled && !_busy,
              onPressed: () {
                _actionsController.hide();
                _sendAttachment();
              },
            ),
          ]
        : <AxiMenuAction>[
            AxiMenuAction(
              key: (metadata.id, 'load'),
              icon: LucideIcons.download,
              label: l10n.chatAttachmentLoad,
              enabled: !_busy,
              onPressed: widget.onAllowPressed,
            ),
          ];
    final actions = menuActions.isNotEmpty && (widget.allowed || hasPath)
        ? AxiPopover(
            controller: _actionsController,
            scrollableMenu: true,
            closeOnTapOutside: true,
            padding: EdgeInsets.zero,
            decoration: ShadDecoration.none,
            shadows: const <BoxShadow>[],
            popover: (_) => AxiMenu(actions: menuActions),
            child: AxiIconButton.raw(
              variant: layout == null
                  ? AxiIconButtonVariant.ghost
                  : AxiIconButtonVariant.secondary,
              iconData: Icons.more_horiz,
              semanticLabel: l10n.commonMoreOptions,
              tooltip: l10n.commonMoreOptions,
              loading: _busy && _activeAction != _FileTileAction.download,
              iconSize: sizing.inputSuffixIconSize,
              buttonSize: sizing.compactControlSize,
              tapTargetSize: sizing.compactControlTapTarget,
              onPressed: _busy ? null : _actionsController.toggle,
            ),
          )
        : null;
    final filename = Text(
      _galleryDisplayFilename(metadata.filename),
      style: context.textTheme.fieldLabel,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final sizeLabel = _galleryFileTileSizeLabel(
      bytes: metadata.sizeBytes,
      hasPath: hasPath,
      l10n: l10n,
    );
    final error =
        _error ??
        (widget.previewFileMissing ? l10n.chatAttachmentUnavailable : null);
    final loadButton = widget.onAllowPressed != null && !widget.allowed
        ? AxiIconButton.secondary(
            iconData: LucideIcons.download,
            tooltip: l10n.chatAttachmentLoad,
            semanticLabel: l10n.chatAttachmentLoad,
            iconSize: layout == null ? null : sizing.inputSuffixIconSize,
            buttonSize: layout == null ? null : sizing.compactControlSize,
            tapTargetSize: layout == null
                ? null
                : sizing.compactControlTapTarget,
            onPressed: widget.onAllowPressed,
          )
        : null;
    final tile = layout == null
        ? AxiModalSurface(
            padding: EdgeInsets.all(context.spacing.s),
            backgroundColor: colors.card,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: sizing.attachmentPreviewExtent,
              ),
              child: widget.metadataPending
                  ? const Center(child: AxiProgressIndicator())
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: context.spacing.xs,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.file,
                              size: sizing.menuItemIconSize,
                              color: colors.primary,
                            ),
                            const Spacer(),
                            ?(actions ?? loadButton),
                          ],
                        ),
                        filename,
                        Text(sizeLabel, style: context.textTheme.metadata),
                        if (error != null)
                          Semantics(
                            liveRegion: true,
                            child: AxiErrorText(error),
                          ),
                        if (widget.metaText case final meta?)
                          Text(meta, style: context.textTheme.metadata),
                        if (showDownload)
                          Padding(
                            padding: EdgeInsets.only(top: context.spacing.xs),
                            child: AxiButton.secondary(
                              leading: Icon(
                                LucideIcons.download,
                                size: sizing.menuItemIconSize,
                              ),
                              loading:
                                  _activeAction == _FileTileAction.download,
                              onPressed: _busy ? null : _downloadAttachment,
                              child: Text(l10n.commonDownload),
                            ),
                          ),
                      ],
                    ),
            ),
          )
        : AttachmentGalleryCardContent(
            layout: layout,
            filename: metadata.filename,
            preview: Center(
              child: widget.metadataPending
                  ? const AxiProgressIndicator()
                  : AttachmentDocumentIcon(kind: previewKind, layout: layout),
            ),
            caption: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.spacing.xxs,
              children: [
                filename,
                AttachmentCaptionDetails(
                  sizeLabel: sizeLabel,
                  style: context.textTheme.metadata,
                  details: [
                    if (widget.metaText case final meta?) TextSpan(text: meta),
                  ],
                ),
                if (error != null)
                  Semantics(liveRegion: true, child: AxiErrorText(error)),
              ],
            ),
            actions:
                widget.metadataPending ||
                    (actions == null && !showDownload && loadButton == null)
                ? null
                : (
                    width: sizing.compactControlTapTarget,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        ?actions,
                        if (showDownload)
                          AxiIconButton.secondary(
                            iconData: LucideIcons.download,
                            tooltip: l10n.commonDownload,
                            semanticLabel: l10n.commonDownload,
                            iconSize: sizing.inputSuffixIconSize,
                            buttonSize: sizing.compactControlSize,
                            tapTargetSize: sizing.compactControlTapTarget,
                            loading: _activeAction == _FileTileAction.download,
                            onPressed: _busy ? null : _downloadAttachment,
                          )
                        else
                          ?loadButton,
                      ],
                    ),
                  ),
          );

    final tapTarget = AttachmentPreviewTapTarget(
      onTap: widget.metadataPending || _busy
          ? null
          : galleryNeedsDownload
          ? showDownload
                ? _downloadAttachment
                : widget.onAllowPressed
          : _handleTileTap,
      label: galleryNeedsDownload
          ? (showDownload ? l10n.commonDownload : l10n.chatAttachmentLoad)
          : previewEnabled
          ? l10n.chatAttachmentPreview
          : l10n.commonMoreOptions,
      busy: widget.metadataPending || _busy,
      child: tile,
    );
    if (galleryNeedsDownload) return tapTarget;
    return AxiActionContextMenuRegion(
      longPressEnabled: false,
      actions: widget.metadataPending ? const <AxiMenuAction>[] : menuActions,
      child: tapTarget,
    );
  }

  void _handleTileTap() {
    if (_busy) return;
    if (!widget.allowed && _effectiveLocalPath == null) {
      widget.onAllowPressed?.call();
      return;
    }
    final declaredReport = buildDeclaredFileTypeReport(
      declaredMimeType: widget.metadata.mimeType,
      fileName: widget.metadata.filename,
      path: widget.metadata.path,
    );
    final previewKind = resolveAttachmentPreviewKind(
      report: declaredReport,
      fileName: widget.metadata.filename,
      path: widget.metadata.path,
      declaredMimeType: widget.metadata.mimeType,
    );
    if ((_effectiveLocalPath != null || widget.downloadDelegate != null) &&
        previewKind?.isDocument == true) {
      _previewAttachment();
      return;
    }
    _actionsController.toggle();
  }

  void _sendAttachment() {
    if (_busy) return;
    openSingleAttachmentComposeDraft(
      context: context,
      metadata: widget.metadata,
    );
  }

  Future<void> _saveAttachment() async {
    await _withAction(_FileTileAction.save, () async {
      await saveAttachmentToDevice(
        context,
        filename: widget.metadata.filename,
        onFailure: _reportFailure,
        prepareFile: () async {
          final file = await _resolveLocalFile();
          if (!mounted || file == null) return null;
          final report = await _inspectResolvedFile(file);
          if (!mounted) return null;
          final allowed = await confirmExportAllowed(
            context,
            metadata: widget.metadata,
            report: report,
            confirmLabel: context.l10n.chatAttachmentExportConfirm,
          );
          if (!allowed) throw const ExportCancelledException();
          if (!mounted) return null;
          return file;
        },
      );
    });
  }

  Future<void> _downloadAttachment() async {
    await _withAction(_FileTileAction.download, () async {
      await _resolveLocalFile(allowDownload: true);
    });
  }

  Future<void> _shareAttachment() async {
    await _withAction(_FileTileAction.share, () async {
      final file = await _resolveLocalFile();
      if (!mounted || file == null) return;
      final report = await _inspectResolvedFile(file);
      if (!mounted) return;
      final allowed = await confirmExportAllowed(
        context,
        metadata: widget.metadata,
        report: report,
        confirmLabel: context.l10n.chatActionShare,
      );
      if (!mounted || !allowed) return;
      await shareAttachmentFromFile(
        context,
        file: file,
        filename: widget.metadata.filename,
        onFailure: _reportFailure,
      );
    });
  }

  Future<void> _previewAttachment() async {
    await _withAction(_FileTileAction.preview, () async {
      final file = await _resolveLocalFile();
      if (!mounted || file == null) return;
      final report = await _inspectResolvedFile(file);
      if (!mounted) return;
      final allowed = await confirmExportAllowed(
        context,
        metadata: widget.metadata,
        report: report,
        confirmLabel: context.l10n.chatAttachmentPreview,
      );
      if (!mounted || !allowed) return;
      final previewData = await resolveAttachmentPreviewData(
        file: file,
        attachment: attachmentPreviewSourceFromMetadata(
          metadata: widget.metadata,
          file: file,
        ),
        typeReport: report,
      );
      if (!mounted) return;
      if (previewData == null || !previewData.kind.opensDialog) {
        _reportFailure(context.l10n.chatAttachmentUnavailable);
        return;
      }
      await showAttachmentPreviewDialog(
        context: context,
        data: previewData,
        closeTooltip: context.l10n.commonClose,
        actions: localAttachmentPreviewDialogActions(
          ownerContext: context,
          file: file,
          metadata: widget.metadata,
          report: report,
          l10n: context.l10n,
        ),
      );
    });
  }

  Future<FileTypeReport> _inspectResolvedFile(File file) {
    return inspectFileType(
      file: file,
      declaredMimeType: widget.metadata.mimeType,
      fileName: widget.metadata.filename,
    );
  }

  Future<File?> _resolveLocalFile({bool allowDownload = false}) async {
    final path = _effectiveLocalPath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (await file.exists()) return file;
    }
    if (!mounted) return null;
    final l10n = context.l10n;
    if (widget.layout != null && !allowDownload) {
      if (widget.metadataReloadDelegate.usesLiveAvailability) {
        await widget.metadataReloadDelegate.reload();
      } else {
        _missingLocalPath = path;
      }
      _reportFailure(l10n.chatAttachmentUnavailable);
      return null;
    }
    final declaredReport = buildDeclaredFileTypeReport(
      declaredMimeType: widget.metadata.mimeType,
      fileName: widget.metadata.filename,
      path: widget.metadata.path,
    );
    final allowed = await confirmExportAllowed(
      context,
      metadata: widget.metadata,
      report: declaredReport,
      confirmLabel: l10n.chatAttachmentDownload,
    );
    if (!mounted) return null;
    if (!allowed) throw const ExportCancelledException();
    final downloaded = await widget.downloadDelegate?.download() ?? false;
    if (!mounted || !downloaded) {
      if (mounted) {
        _reportFailure(context.l10n.chatAttachmentUnavailable);
      }
      return null;
    }
    final refreshed = await widget.metadataReloadDelegate.reload();
    final refreshedPath = refreshed?.path?.trim();
    if (refreshed == null || refreshedPath == null || refreshedPath.isEmpty) {
      if (mounted) {
        _reportFailure(context.l10n.chatAttachmentUnavailable);
      }
      return null;
    }
    final file = File(refreshedPath);
    if (await file.exists()) {
      if (widget.metadataReloadDelegate.usesLiveAvailability) {
        if (mounted) widget.onFileDownloaded?.call(refreshed);
      } else {
        _downloadedLocalPath = file.path;
        _missingLocalPath = null;
      }
      return file;
    }
    if (mounted) {
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    }
    return null;
  }

  void _reportFailure(String message) {
    if (!mounted) return;
    setState(() => _error = message);
    updateKeepAlive();
  }

  Future<void> _withAction(
    _FileTileAction action,
    Future<void> Function() operation,
  ) async {
    if (_busy) return;
    setState(() {
      _activeAction = action;
      _error = null;
    });
    updateKeepAlive();
    try {
      await operation();
    } on ExportCancelledException {
    } on XmppFileTooBigException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on XmppMessageException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on XmppUnknownException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on EmailServiceException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on PlatformException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on FileSystemException {
      if (!mounted) return;
      _reportFailure(context.l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() {
          _activeAction = null;
        });
        updateKeepAlive();
      }
    }
  }
}

enum _FileTileAction { download, save, share, preview }

String _galleryFileTileSizeLabel({
  required int? bytes,
  required bool hasPath,
  required AppLocalizations l10n,
}) {
  final status = hasPath
      ? l10n.chatAttachmentOnThisDevice
      : l10n.chatAttachmentNotDownloadedYet;
  if (bytes == null || bytes <= 0) {
    return hasPath ? '$status • ${l10n.chatAttachmentUnknownSize}' : status;
  }
  final units = [
    l10n.commonFileSizeUnitBytes,
    l10n.commonFileSizeUnitKilobytes,
    l10n.commonFileSizeUnitMegabytes,
    l10n.commonFileSizeUnitGigabytes,
    l10n.commonFileSizeUnitTerabytes,
  ];
  var size = bytes.toDouble();
  var unit = 0;
  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit += 1;
  }
  final formatted = unit == 0
      ? size.toStringAsFixed(0)
      : size.toStringAsFixed(size >= 10 ? 0 : 1);
  return '$status • $formatted ${units[unit]}';
}
