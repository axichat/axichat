// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/bloc/attachment_gallery_bloc.dart';
import 'package:axichat/src/attachments/view/attachment_file_preview.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/chat/view/composer/attachment_approval_dialog.dart';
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
import 'package:flutter/material.dart';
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
    parts.add(TimeFormatter.formatFriendlyDateTime(l10n, timestamp.toLocal()));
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
          chatOverride: chat!,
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

  Future<bool> _approveAttachment({
    required Message message,
    required String metadataId,
    required String senderJid,
    required Chat? chat,
    required bool isEmailChat,
    required bool isSelf,
  }) async {
    if (!mounted) return false;
    final senderEmail = chat?.emailAddress;
    final displaySender = senderEmail?.trim().isNotEmpty == true
        ? senderEmail!
        : senderJid;
    final canTrustChat = !isSelf && chat != null;
    final inheritedAutoDownloadEnabled = context
        .read<SettingsCubit>()
        .state
        .anyAttachmentAutoDownloadEnabled;
    final decision = await showFadeScaleDialog<AttachmentApprovalDecision>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AttachmentApprovalDialog(
          title: context.l10n.chatAttachmentConfirmTitle,
          message: context.l10n.chatAttachmentConfirmMessage(displaySender),
          confirmLabel: context.l10n.chatAttachmentConfirmButton,
          cancelLabel: context.l10n.commonCancel,
          showAutoTrustToggle: canTrustChat,
          autoDownloadValue: chat?.attachmentAutoDownload,
          inheritedAutoDownloadEnabled: inheritedAutoDownloadEnabled,
          autoTrustLabel: context.l10n.attachmentGalleryChatTrustLabel,
          autoTrustHint: context.l10n.attachmentGalleryChatTrustHint,
        );
      },
    );
    if (!mounted) return false;
    if (decision == null || !decision.approved) return false;

    context.read<AttachmentGalleryBloc>().add(
      AttachmentGalleryApprovalGranted(
        message: message,
        chat: chat,
        metadataId: metadataId,
        autoDownloadValue: decision.autoDownloadValue,
        updateAutoDownloadValue: decision.updateAutoDownloadValue,
        isEmailChat: isEmailChat,
      ),
    );
    return true;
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
          return FocusTraversalGroup(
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
                            child: state.status.isLoading && state.items.isEmpty
                                ? Semantics(
                                    label:
                                        context.l10n.accessibilityLoadingLabel,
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
                              final columns = math.max(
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
                                    builder: (context, focusNode) =>
                                        AttachmentPreviewFocus(
                                          focusNode: focusNode,
                                          child: AttachmentGalleryEntry(
                                            entry: state.entries[index],
                                            showChatLabel: widget.showChatLabel,
                                            onApproveAttachment:
                                                _approveAttachment,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.s,
      children: [
        AttachmentGallerySearchRow(
          searchController: searchController,
          onClearSearch: onClearSearch,
        ),
        AttachmentGalleryFilterRow(
          sortOption: sortOption,
          onSortChanged: onSortChanged,
          typeFilter: typeFilter,
          onTypeFilterChanged: onTypeFilterChanged,
          sourceFilter: sourceFilter,
          onSourceFilterChanged: onSourceFilterChanged,
        ),
        if (showEmailHistoryHint) const _GalleryEmailHistoryHint(),
      ],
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
            semanticsLabel:
                context.l10n.attachmentGalleryOnDeviceSearchPlaceholder,
            placeholder: Text(
              context.l10n.attachmentGalleryOnDeviceSearchPlaceholder,
            ),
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
      runSpacing: spacing.m,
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
    required this.onApproveAttachment,
    required this.metaSeparator,
  });

  final bool showChatLabel;
  final AttachmentGalleryEntryData entry;
  final Future<bool> Function({
    required Message message,
    required String metadataId,
    required String senderJid,
    required Chat? chat,
    required bool isEmailChat,
    required bool isSelf,
  })
  onApproveAttachment;
  final String metaSeparator;

  @override
  Widget build(BuildContext context) {
    final message = entry.item.message;
    final initialMetadata = entry.item.metadata;
    final metadataId = initialMetadata.id;
    return BlocSelector<
      AttachmentGalleryBloc,
      AttachmentGalleryState,
      ({FileMetadataData? metadata, bool metadataPending})
    >(
      selector: (state) => (
        metadata: state.fileMetadataById.containsKey(metadataId)
            ? state.fileMetadataById[metadataId]
            : initialMetadata,
        metadataPending: !state.fileMetadataById.containsKey(metadataId),
      ),
      builder: (context, metadataState) {
        final locate = context.read;
        final metadata = metadataState.metadata;
        final metadataPending = metadataState.metadataPending;
        final chat = entry.chat;
        final isEmailChat =
            (chat?.defaultTransport.isEmail ?? false) ||
            message.deltaMsgId != null ||
            message.deltaChatId != null;
        final downloadResolution = resolveAttachmentDownloadResolution(
          message: message,
          metadataId: initialMetadata.id,
          chat: chat,
          isEmailChat: isEmailChat,
        );
        final allowAttachment = entry.allowByTrust || entry.allowOnce;
        final downloadDelegate = downloadResolution.usesFullEmailDownload
            ? AttachmentDownloadDelegate(() async {
                final approved = await onApproveAttachment(
                  message: message,
                  metadataId: initialMetadata.id,
                  senderJid: message.senderJid,
                  chat: chat,
                  isEmailChat: isEmailChat,
                  isSelf: entry.isSelf,
                );
                if (!approved) return false;
                final completer = Completer<bool>();
                locate<AttachmentGalleryBloc>().add(
                  AttachmentGalleryEmailDownloadRequested(
                    message: message,
                    completer: completer,
                  ),
                );
                return completer.future;
              })
            : AttachmentDownloadDelegate(() async {
                final approved = await onApproveAttachment(
                  message: message,
                  metadataId: initialMetadata.id,
                  senderJid: message.senderJid,
                  chat: chat,
                  isEmailChat: isEmailChat,
                  isSelf: entry.isSelf,
                );
                if (!approved) return false;
                return locate<AttachmentGalleryBloc>()
                    .downloadInboundAttachment(
                      metadataId: initialMetadata.id,
                      messageId: message.stanzaID,
                      chatId: message.chatId,
                    );
              });
        final allowPressed = allowAttachment
            ? null
            : () => onApproveAttachment(
                message: message,
                metadataId: initialMetadata.id,
                senderJid: message.senderJid,
                chat: chat,
                isEmailChat: isEmailChat,
                isSelf: entry.isSelf,
              );
        final metadataReloadDelegate = AttachmentMetadataReloadDelegate(
          () => context.read<AttachmentGalleryBloc>().reloadFileMetadata(
            initialMetadata.id,
          ),
        );
        final metaText = _resolveMetaText(
          chat: chat,
          showChatLabel: showChatLabel,
          separator: metaSeparator,
          timestamp: message.timestamp,
          l10n: context.l10n,
        );
        return AttachmentGalleryTile(
          metadata: metadata,
          metadataPending: metadataPending,
          allowed: allowAttachment,
          downloadDelegate: downloadDelegate,
          metadataReloadDelegate: metadataReloadDelegate,
          onAllowPressed: allowPressed,
          metaText: metaText,
        );
      },
    );
  }
}

class AttachmentGalleryTile extends StatelessWidget {
  const AttachmentGalleryTile({
    super.key,
    required this.metadata,
    required this.metadataPending,
    required this.allowed,
    required this.downloadDelegate,
    required this.metadataReloadDelegate,
    required this.onAllowPressed,
    required this.metaText,
  });

  final FileMetadataData? metadata;
  final bool metadataPending;
  final bool allowed;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate metadataReloadDelegate;
  final VoidCallback? onAllowPressed;
  final String? metaText;

  @override
  Widget build(BuildContext context) {
    const previewMaxWidthFraction = 1.0;
    final metaLabel = metaText;
    final metadata = this.metadata;
    if (metadata == null) {
      return AttachmentPreviewTapTarget(
        onTap: null,
        label: metadataPending
            ? context.l10n.chatAttachmentLoading
            : context.l10n.chatAttachmentUnavailable,
        busy: metadataPending,
        child: ExcludeSemantics(
          child: Text(
            metadataPending
                ? context.l10n.chatAttachmentLoading
                : context.l10n.chatAttachmentUnavailable,
            style: context.textTheme.muted,
          ),
        ),
      );
    }
    if (metadata.mediaKind == FileMetadataMediaKind.file) {
      return AttachmentGalleryFileTile(
        metadata: metadata,
        metadataPending: metadataPending,
        allowed: allowed,
        downloadDelegate: downloadDelegate,
        metadataReloadDelegate: metadataReloadDelegate,
        onAllowPressed: onAllowPressed,
        metaText: metaLabel,
      );
    }
    final preview = ChatAttachmentPreview(
      metadata: metadata,
      metadataPending: metadataPending,
      allowed: allowed,
      downloadDelegate: downloadDelegate,
      metadataReloadDelegate: metadataReloadDelegate,
      onAllowPressed: onAllowPressed,
      maxWidthFraction: previewMaxWidthFraction,
      galleryTapMode: true,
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
  });

  final FileMetadataData metadata;
  final bool metadataPending;
  final bool allowed;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate metadataReloadDelegate;
  final VoidCallback? onAllowPressed;
  final String? metaText;

  @override
  State<AttachmentGalleryFileTile> createState() =>
      _AttachmentGalleryFileTileState();
}

class _AttachmentGalleryFileTileState extends State<AttachmentGalleryFileTile>
    with AutomaticKeepAliveClientMixin<AttachmentGalleryFileTile> {
  final AxiPopoverController _actionsController = AxiPopoverController();
  _FileTileAction? _activeAction;
  String? _downloadedLocalPath;
  String? _error;

  bool get _busy => _activeAction != null;

  @override
  bool get wantKeepAlive => _busy || _error != null;

  String? get _effectiveLocalPath {
    final metadataPath = widget.metadata.path?.trim();
    if (metadataPath?.isNotEmpty == true) {
      return metadataPath;
    }
    final downloadedPath = _downloadedLocalPath?.trim();
    if (downloadedPath?.isNotEmpty == true) {
      return downloadedPath;
    }
    return null;
  }

  @override
  void didUpdateWidget(covariant AttachmentGalleryFileTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metadata.id != widget.metadata.id ||
        oldWidget.metadata.path != widget.metadata.path) {
      _downloadedLocalPath = null;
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
    final spacing = context.spacing;
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final localPath = _effectiveLocalPath;
    final hasPath = localPath != null;
    final canResolve = hasPath || widget.downloadDelegate != null;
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
    final previewEnabled = canResolve && previewKind?.isDocument == true;
    final sendEnabled = metadata.id.trim().isNotEmpty;
    final menuActions = widget.allowed || hasPath
        ? <AxiMenuAction>[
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
    final tile = AxiModalSurface(
      padding: EdgeInsets.all(spacing.s),
      backgroundColor: colors.card,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sizing.attachmentPreviewExtent),
        child: widget.metadataPending
            ? Center(child: AxiProgressIndicator(color: colors.primary))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: spacing.xs,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.file,
                        size: sizing.menuItemIconSize,
                        color: colors.primary,
                      ),
                      const Spacer(),
                      if (widget.allowed || hasPath)
                        AxiPopover(
                          controller: _actionsController,
                          closeOnTapOutside: true,
                          padding: EdgeInsets.zero,
                          decoration: ShadDecoration.none,
                          shadows: const <BoxShadow>[],
                          popover: (context) {
                            return AxiMenu(actions: menuActions);
                          },
                          child: AxiIconButton.ghost(
                            iconData: Icons.more_horiz,
                            semanticLabel: l10n.commonMoreOptions,
                            tooltip: l10n.commonMoreOptions,
                            loading:
                                _busy &&
                                _activeAction != _FileTileAction.download,
                            iconSize: sizing.inputSuffixIconSize,
                            buttonSize: sizing.compactControlSize,
                            tapTargetSize: sizing.compactControlTapTarget,
                            onPressed: _busy ? null : _actionsController.toggle,
                          ),
                        )
                      else
                        AxiIconButton.ghost(
                          iconData: LucideIcons.download,
                          semanticLabel: l10n.chatAttachmentLoad,
                          tooltip: l10n.chatAttachmentLoad,
                          iconSize: sizing.inputSuffixIconSize,
                          buttonSize: sizing.compactControlSize,
                          tapTargetSize: sizing.compactControlTapTarget,
                          onPressed: widget.onAllowPressed,
                        ),
                    ],
                  ),
                  Text(
                    _galleryDisplayFilename(metadata.filename),
                    style: context.designMode.isRefined
                        ? context.textTheme.fieldLabel
                        : context.textTheme.small.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _galleryFileTileSizeLabel(
                      bytes: metadata.sizeBytes,
                      hasPath: hasPath,
                      l10n: l10n,
                    ),
                    style: context.designMode.isRefined
                        ? context.textTheme.metadata
                        : context.textTheme.muted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_error case final error?)
                    Semantics(liveRegion: true, child: AxiErrorText(error)),
                  if (widget.metaText != null)
                    Text(
                      widget.metaText!,
                      style: context.designMode.isRefined
                          ? context.textTheme.metadata
                          : context.textTheme.muted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (!hasPath && widget.allowed && canResolve)
                    Padding(
                      padding: EdgeInsets.only(top: spacing.xs),
                      child: AxiButton.secondary(
                        leading: Icon(
                          LucideIcons.download,
                          size: sizing.menuItemIconSize,
                        ),
                        loading: _activeAction == _FileTileAction.download,
                        onPressed: _busy ? null : _downloadAttachment,
                        child: Text(l10n.commonDownload),
                      ),
                    ),
                ],
              ),
      ),
    );

    final tapTarget = AttachmentPreviewTapTarget(
      onTap: widget.metadataPending || _busy ? null : _handleTileTap,
      label: previewEnabled
          ? l10n.chatAttachmentPreview
          : l10n.commonMoreOptions,
      busy: widget.metadataPending || _busy,
      child: tile,
    );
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
      await _resolveLocalFile();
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

  Future<File?> _resolveLocalFile() async {
    final path = _effectiveLocalPath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (await file.exists()) return file;
    }
    if (!mounted) return null;
    final l10n = context.l10n;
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
    if (refreshedPath == null || refreshedPath.isEmpty) {
      if (mounted) {
        _reportFailure(context.l10n.chatAttachmentUnavailable);
      }
      return null;
    }
    final file = File(refreshedPath);
    if (await file.exists()) {
      _downloadedLocalPath = file.path;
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
