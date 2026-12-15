// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/email/view/email_recipient_search.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart'
    show XmppException, XmppDisconnectedException;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class FolderPullToRefresh extends StatelessWidget {
  const FolderPullToRefresh({
    super.key,
    this.overview = false,
    required this.child,
  });

  final bool overview;
  final Widget child;

  @override
  Widget build(BuildContext context) => AxiPullToRefresh(
    enabled:
        overview ||
        context.select(
          (FoldersCubit cubit) =>
              cubit.state.chatId == null || cubit.state.canRefreshItems,
        ),
    onRefresh: () => _refresh(context),
    child: child,
  );

  Future<void> _refresh(BuildContext context) async {
    try {
      if (overview) {
        await context.read<FoldersCubit>().refreshFolders();
      } else {
        await context.read<FoldersCubit>().refreshItems();
      }
    } on XmppException catch (error) {
      if (!context.mounted) return;
      final l10n = context.l10n;
      final message = error is XmppDisconnectedException
          ? l10n.connectivityStatusNotConnected
          : l10n.chatsRefreshFailed;
      final feedback = '${l10n.homeTabFolders} · $message';
      final toaster = ShadToaster.maybeOf(context);
      if (toaster != null) {
        toaster.show(FeedbackToast.error(message: feedback));
        return;
      }
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        AxiSnackBar(
          content: Text(feedback),
          duration: context.motion.longSnackBarDuration,
        ),
      );
    }
  }
}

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
      child: BlocConsumer<FoldersCubit, FoldersState>(
        listenWhen: (previous, current) =>
            !previous.canRefreshItems &&
            current.canRefreshItems &&
            !current.itemsFailed,
        listener: (context, state) {
          if (_isActive()) {
            context.read<FoldersCubit>().openItems(active: _isActive);
          }
        },
        builder: (context, state) {
          final items = state.items;
          final restoring =
              state.importStatus.isLoading || state.importStatus.isFailure;
          final failed = state.itemsFailed || state.importStatus.isFailure;
          final canPage = context.watch<FoldersCubit>().canPageAutomatically;
          final manualPage =
              state.hasMoreItems && !canPage && !state.itemsFailed;
          final list =
              (items == null || (items.isEmpty && state.itemsLoading)) &&
                  !state.itemsFailed
              ? Center(
                  child: AxiProgressIndicator(
                    color: context.colorScheme.foreground,
                  ),
                )
              : AxiCollectionListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  scrollStorageKey: const PageStorageKey(
                    'folder-messages-scroll',
                  ),
                  onLoadMore:
                      _visible &&
                          state.hasMoreItems &&
                          !state.itemsLoading &&
                          canPage
                      ? () => context.read<FoldersCubit>().loadMoreItems(
                          automatic: true,
                          active: _isActive,
                        )
                      : null,
                  emptyLabel: widget.emptyLabel,
                  empty: restoring || state.hasMoreItems || state.itemsFailed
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
                      restoring ||
                          state.itemsFailed ||
                          manualPage ||
                          (!state.hasMoreLocalItems && state.itemsLoading) ||
                          (!state.hasMoreItems && state.serverHistoryChecked)
                      ? _FolderHistoryFooter(
                          loading: state.itemsLoading,
                          importing: state.importStatus.isLoading,
                          failed: failed,
                          onSearch: manualPage
                              ? () => context
                                    .read<FoldersCubit>()
                                    .loadMoreItems(active: _isActive)
                              : null,
                          exhausted:
                              !restoring &&
                              !state.hasMoreItems &&
                              state.serverHistoryChecked,
                          onLoad: () => context.read<FoldersCubit>().retryItems(
                            active: _isActive,
                          ),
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
          final messages = FolderPullToRefresh(child: list);
          if (!widget.showRecipientFilter) return messages;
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
            child: messages,
          );
        },
      ),
    );
  }
}

({String? subject, String? body}) _folderMessagePreview(
  BuildContext context,
  FolderMessageItem item, {
  required bool isEmail,
  required bool collapseLongEmails,
}) {
  final message = item.message;
  if (message == null) {
    return (subject: null, body: context.l10n.chatHistoryTargetUnavailable);
  }
  if (message.retracted) {
    return (subject: null, body: context.l10n.chatMessageRetracted);
  }
  final parts = message.readableParts;
  final text =
      (isEmail
              ? message.emailBodyDisplayText(parts.body)
              : ChatSubjectCodec.previewBodyText(parts.body))
          .trim();
  final String? body;
  if (text.isNotEmpty) {
    body = isEmail && collapseLongEmails
        ? ChatSubjectCodec.collapsedEmailPreviewText(text)
        : text;
  } else if (message.fileMetadataID?.isNotEmpty == true) {
    body = context.l10n.chatAttachmentTooltip;
  } else {
    body = parts.subject == null ? context.l10n.chatMessageNoTextPreview : null;
  }
  return (subject: parts.subject, body: body);
}

class _FolderHistoryFooter extends StatelessWidget {
  const _FolderHistoryFooter({
    required this.loading,
    required this.failed,
    required this.onSearch,
    required this.importing,
    required this.exhausted,
    required this.onLoad,
  });

  final bool loading;
  final bool failed;
  final VoidCallback? onSearch;
  final bool importing;
  bool get loadingMore =>
      (loading && onSearch == null) || (importing && !failed);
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
          ),
        if (onSearch != null)
          AxiButton.ghost(
            loading: loading,
            onPressed: loading ? null : onSearch,
            child: Text(
              loading
                  ? context.l10n.folderLoadingMore
                  : context.l10n.folderSearchOlder,
            ),
          ),
        if (failed || loadingMore)
          AxiButton.ghost(
            loading: loadingMore,
            onPressed: loading || loadingMore ? null : onLoad,
            child: Text(
              loadingMore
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
  final bool removing;
  final bool opening;
  final VoidCallback? onPressed;
  final Future<bool> Function(FolderMessageItem item)? onRemovePressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final isEmail =
        item.message?.isEmailBacked == true ||
        item.chat?.defaultTransport == MessageTransport.email;
    final chatLabel = switch (showChatLabel
        ? item.chat?.localizedDisplayName(l10n)
        : null) {
      final String label when label.isNotEmpty => label,
      _ => null,
    };
    final remove = onRemovePressed;
    final (subject: subject, body: preview) = _folderMessagePreview(
      context,
      item,
      isEmail: isEmail,
      collapseLongEmails: collapseLongEmails,
    );
    final sizing = context.sizing;
    final leading = opening
        ? AxiProgressIndicator(iconSize: sizing.iconButtonIconSize)
        : Icon(
            context.actionIcon(
              showImportantMarker
                  ? LucideIcons.star
                  : isEmail
                  ? LucideIcons.mail
                  : LucideIcons.messageCircle,
            ),
            size: sizing.iconButtonIconSize,
          );
    final timestamp = AxiTooltip(
      builder: (context) => Text(context.formatTimestamp(item.markedAt)),
      child: Text(
        context.compactTimestamp(item.markedAt),
        style: context.textTheme.metadata,
      ),
    );
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final tile = LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            chatLabel != null &&
            (!isEmail || collapseLongEmails) &&
            constraints.maxWidth >=
                MediaQuery.textScalerOf(context).scale(
                  sizing.desktopPrimaryPaneMinWidth +
                      sizing.desktopSecondaryPaneMinWidth,
                );
        final details = [
          if (!wide && chatLabel != null && subject != null)
            Text(
              chatLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.metadata,
            ),
          if (!wide &&
              preview != null &&
              (subject != null || chatLabel != null))
            Text(
              preview,
              maxLines: collapseLongEmails && isEmail ? 2 : 3,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.supporting,
            ),
        ];
        return AxiListTile(
          focusNode: focusNode,
          skipTraversal: true,
          paintSurface: desktop,
          busy: removing || opening,
          onTap: opening ? null : onPressed,
          contentPadding: wide
              ? EdgeInsets.symmetric(
                  horizontal: spacing.m,
                  vertical: desktop ? spacing.xs : 0,
                )
              : null,
          titleWidget: Row(
            spacing: spacing.s,
            children: [
              leading,
              Expanded(
                child: Text(
                  wide ? chatLabel : subject ?? chatLabel ?? preview!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: wide
                      ? context.textTheme.small.strong
                      : context.textTheme.chatTitle,
                ),
              ),
              if (wide)
                Expanded(
                  flex: 3,
                  child: Row(
                    spacing: spacing.s,
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (subject != null)
                                TextSpan(
                                  text: subject,
                                  style: context.textTheme.small.strong,
                                ),
                              if (subject != null && preview != null)
                                WidgetSpan(child: SizedBox(width: spacing.s)),
                              if (preview != null)
                                TextSpan(
                                  text: preview,
                                  style: context.textTheme.supporting,
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      timestamp,
                    ],
                  ),
                )
              else
                timestamp,
            ],
          ),
          subtitleWidget: details.isEmpty
              ? null
              : Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: sizing.iconButtonIconSize + spacing.s,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: spacing.xs,
                    children: details,
                  ),
                ),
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
        );
      },
    );
    if (desktop) {
      return ListItemPadding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.s,
          vertical: spacing.xs,
        ),
        child: tile,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: tile,
    );
  }
}
