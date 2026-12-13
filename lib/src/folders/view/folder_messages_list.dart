// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/email/view/email_recipient_search.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class FolderMessagesList extends StatefulWidget {
  const FolderMessagesList({
    super.key,
    required this.emptyLabel,
    this.showChatLabel = false,
    this.showImportantMarker = false,
    this.collapseLongEmails = false,
    this.onPressed,
    this.onRemovePressed,
    this.showRecipientFilter = false,
    this.showRecipientFilterControl = true,
    this.recipientFilter,
    this.senderFilter,
    this.openingItems = const {},
  });

  final String emptyLabel;
  final bool showChatLabel;
  final bool showImportantMarker;
  final bool collapseLongEmails;
  final ValueChanged<FolderMessageItem>? onPressed;
  final Future<bool> Function(FolderMessageItem item)? onRemovePressed;
  final bool showRecipientFilter;
  final bool showRecipientFilterControl;
  final EmailRecipientFilter? recipientFilter;
  final EmailRecipientFilter? senderFilter;
  final Set<(String, String, String, String)> openingItems;

  @override
  State<FolderMessagesList> createState() => _FolderMessagesListState();
}

class _FolderMessagesListState extends State<FolderMessagesList> {
  bool _visible = false;

  bool _isActive() => mounted && _visible;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_visible == visible) return;
    _visible = visible;
    if (visible) context.read<FoldersCubit>().openItems(active: _isActive);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<FoldersCubit, FoldersState>(
      listenWhen: (previous, current) => previous.actionId != current.actionId,
      listener: (context, state) {
        final actionState = state.actionState;
        if (actionState is! FoldersActionFailure ||
            actionState.action != FoldersActionType.removeMembership) {
          return;
        }
        final toaster = ShadToaster.maybeOf(context);
        if (toaster != null) {
          toaster.show(
            FeedbackToast.error(
              message: context.l10n.folderRemoveMessageFailed,
            ),
          );
          return;
        }
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          AxiSnackBar(
            content: Text(context.l10n.folderRemoveMessageFailed),
            duration: context.motion.longSnackBarDuration,
          ),
        );
      },
      child: BlocBuilder<FoldersCubit, FoldersState>(
        builder: (context, state) {
          final items = state.items;
          final list =
              (items == null || (items.isEmpty && state.itemsLoading)) &&
                  !state.itemsFailed
              ? Center(
                  child: AxiProgressIndicator(
                    color: context.colorScheme.foreground,
                  ),
                )
              : AxiCollectionListView(
                  scrollStorageKey: const PageStorageKey(
                    'folder-messages-scroll',
                  ),
                  onLoadMore:
                      _visible &&
                          state.hasMoreItems &&
                          !state.itemsLoading &&
                          !state.itemsFailed &&
                          context.watch<FoldersCubit>().canPageAutomatically
                      ? () => context.read<FoldersCubit>().loadMoreItems(
                          automatic: true,
                          active: _isActive,
                        )
                      : null,
                  emptyLabel: widget.emptyLabel,
                  empty: state.hasMoreItems || state.itemsFailed
                      ? const SizedBox.shrink()
                      : ExcludeSemantics(
                          child: Center(
                            child: Text(
                              widget.emptyLabel,
                              style: context.textTheme.muted,
                            ),
                          ),
                        ),
                  padding: EdgeInsets.only(
                    top: context.spacing.m,
                    bottom: context.spacing.xxl,
                  ),
                  footer:
                      state.itemsFailed ||
                          (!state.hasMoreLocalItems &&
                              (state.itemsLoading ||
                                  (state.hasMoreItems &&
                                      !context
                                          .watch<FoldersCubit>()
                                          .canPageAutomatically) ||
                                  (!state.hasMoreItems &&
                                      state.serverHistoryChecked)))
                      ? _FolderHistoryFooter(
                          loading: state.itemsLoading,
                          failed: state.itemsFailed,
                          exhausted:
                              !state.hasMoreItems && state.serverHistoryChecked,
                          onLoad: state.itemsFailed
                              ? () => context.read<FoldersCubit>().retryItems(
                                  active: _isActive,
                                )
                              : () => context
                                    .read<FoldersCubit>()
                                    .loadMoreItems(active: _isActive),
                        )
                      : null,
                  itemKeys: [
                    for (final item in items ?? const <FolderMessageItem>[])
                      item.itemKey,
                  ],
                  traverseItemChildren: (_) => true,
                  itemBuilder: (context, index, focusNode) {
                    final item = items![index];
                    return _FolderMessageTile(
                      focusNode: focusNode,
                      item: item,
                      showChatLabel: widget.showChatLabel,
                      showImportantMarker: widget.showImportantMarker,
                      collapseLongEmails: widget.collapseLongEmails,
                      timestampLabel: _folderTimestampLabel(
                        context,
                        context.displayTimeZone.display(item.markedAt),
                      ),
                      opening: widget.openingItems.contains(item.itemKey),
                      removing: state.isFolderActionLoading(
                        FoldersActionLoading(
                          action: FoldersActionType.removeMembership,
                          collectionId: item.collectionId,
                          chatId: item.chatId,
                          messageReferenceId: item.messageReferenceId,
                        ),
                      ),
                      onPressed: widget.onPressed == null
                          ? null
                          : () => widget.onPressed!(item),
                      onRemovePressed: item.isContactRuleDerived
                          ? null
                          : widget.onRemovePressed,
                    );
                  },
                );
          if (!widget.showRecipientFilter) return list;
          return EmailRecipientSearch(
            filter: widget.recipientFilter,
            sender: widget.senderFilter,
            showFilterButton: widget.showRecipientFilterControl,
            query: state.query,
            sort: state.sortOrder,
            collectionId: state.collectionId,
            chatId: state.chatId,
            onOpen: (result) {
              final message = result.message;
              final timestamp = message.timestamp;
              if (timestamp == null) return;
              final reference = message.collectionReference(isGroupChat: false);
              if (reference == null) return;
              widget.onPressed?.call(
                FolderMessageItem(
                  collectionId: state.collectionId,
                  chatId: result.chat.chatId,
                  messageReferenceId: reference.value,
                  addedAt: timestamp,
                  active: true,
                  message: message,
                  chat: result.chat,
                ),
              );
            },
            child: list,
          );
        },
      ),
    );
  }
}

bool _folderMessageItemIsEmail(FolderMessageItem item) {
  final message = item.message;
  return message?.deltaChatId != null ||
      message?.deltaMsgId != null ||
      item.chat?.defaultTransport == MessageTransport.email;
}

String _folderMessagePreviewText(
  BuildContext context,
  FolderMessageItem item, {
  required bool isEmailMessage,
  required bool collapseLongEmails,
}) {
  final message = item.message;
  if (message == null) {
    return context.l10n.chatPinnedMissingMessage;
  }
  final body = message.body;
  final subject = message.subject;
  final preview = isEmailMessage
      ? message.emailPreviewText
      : ChatSubjectCodec.previewText(body: body, subject: subject);
  final normalized = preview?.trim();
  if (normalized == null || normalized.isEmpty) {
    return message.fileMetadataID?.isNotEmpty == true
        ? context.l10n.chatAttachmentTooltip
        : context.l10n.chatMessageNoTextPreview;
  }
  if (collapseLongEmails && isEmailMessage) {
    return ChatSubjectCodec.collapsedEmailPreviewText(normalized);
  }
  return normalized;
}

String _folderTimestampLabel(BuildContext context, DateTime timestamp) {
  final material = MaterialLocalizations.of(context);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(timestamp),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${material.formatShortDate(timestamp)} $time';
}

class _FolderHistoryFooter extends StatelessWidget {
  const _FolderHistoryFooter({
    required this.loading,
    required this.failed,
    required this.exhausted,
    required this.onLoad,
  });

  final bool loading;
  final bool failed;
  final bool exhausted;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(context.spacing.s),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (failed)
          Text(
            context.l10n.folderLoadMessagesFailed,
            style: context.textTheme.metadata,
          ),
        if (exhausted && !failed)
          Text(
            context.l10n.historyOlderExhausted,
            style: context.textTheme.metadata,
          )
        else
          AxiButton.ghost(
            loading: loading,
            onPressed: loading ? null : onLoad,
            child: Text(
              loading
                  ? context.l10n.folderLoadingMore
                  : context.l10n.folderLoadMore,
            ),
          ),
      ],
    ),
  );
}

class _FolderMessageTile extends StatelessWidget {
  const _FolderMessageTile({
    required this.item,
    required this.focusNode,
    required this.showChatLabel,
    required this.showImportantMarker,
    required this.collapseLongEmails,
    required this.timestampLabel,
    required this.removing,
    required this.opening,
    this.onPressed,
    this.onRemovePressed,
  });

  final FolderMessageItem item;
  final FocusNode focusNode;
  final bool showChatLabel;
  final bool showImportantMarker;
  final bool collapseLongEmails;
  final String timestampLabel;
  final bool removing;
  final bool opening;
  final VoidCallback? onPressed;
  final Future<bool> Function(FolderMessageItem item)? onRemovePressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final isEmail = _folderMessageItemIsEmail(item);
    final chatLabel = item.chat?.localizedDisplayName(l10n);
    final subject = item.message?.subject?.trim();
    final remove = onRemovePressed;
    final preview = _folderMessagePreviewText(
      context,
      item,
      isEmailMessage: isEmail,
      collapseLongEmails: collapseLongEmails,
    );
    final iconSize = context.sizing.iconButtonIconSize;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: AxiListTile(
        focusNode: focusNode,
        skipTraversal: true,
        paintSurface: false,
        busy: removing || opening,
        onTap: opening ? null : onPressed,
        titleWidget: Row(
          spacing: spacing.s,
          children: [
            if (opening)
              AxiProgressIndicator(iconSize: iconSize)
            else
              Icon(
                showImportantMarker
                    ? LucideIcons.star
                    : isEmail
                    ? LucideIcons.mail
                    : LucideIcons.messageCircle,
                size: iconSize,
              ),
            Expanded(
              child: Text(
                switch (subject) {
                  final String subject when subject.isNotEmpty => subject,
                  _ when showChatLabel && chatLabel?.isNotEmpty == true =>
                    chatLabel!,
                  _ => preview,
                },
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.chatTitle,
              ),
            ),
            Text(timestampLabel, style: context.textTheme.metadata),
          ],
        ),
        subtitleWidget:
            subject?.isNotEmpty == true ||
                (showChatLabel && chatLabel?.isNotEmpty == true)
            ? Padding(
                padding: EdgeInsetsDirectional.only(
                  start: iconSize + spacing.s,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.xxs,
                  children: [
                    if (showChatLabel &&
                        chatLabel != null &&
                        subject?.isNotEmpty == true)
                      Text(
                        chatLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.metadata,
                      ),
                    Text(
                      preview,
                      maxLines: collapseLongEmails && isEmail ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.supporting,
                    ),
                  ],
                ),
              )
            : null,
        actions: [
          if (remove != null)
            AxiIconButton.ghost(
              iconData: LucideIcons.folderMinus,
              semanticLabel: l10n.folderRemoveMessage,
              tooltip: l10n.folderRemoveMessage,
              loading: removing,
              onPressed: removing ? null : () => unawaited(remove(item)),
            ),
        ],
      ),
    );
  }
}
