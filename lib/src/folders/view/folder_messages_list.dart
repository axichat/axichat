// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/email/view/email_recipient_search.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chat/view/timeline/message/bubble_surface.dart';
import 'package:axichat/src/common/bool_tool.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class FolderMessagesList extends StatelessWidget {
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
          final list = Column(
            children: [
              Expanded(
                child: items == null && !state.itemsFailed
                    ? Center(
                        child: AxiProgressIndicator(
                          color: context.colorScheme.foreground,
                        ),
                      )
                    : AxiCollectionListView(
                        scrollStorageKey: const PageStorageKey(
                          'folder-messages-scroll',
                        ),
                        loadMoreOnLayout: false,
                        onLoadMore:
                            state.hasMoreItems &&
                                !state.itemsLoading &&
                                !state.itemsFailed
                            ? () => context.read<FoldersCubit>().loadMoreItems()
                            : null,
                        emptyLabel: emptyLabel,
                        empty: ExcludeSemantics(
                          child: Center(
                            child: Text(
                              emptyLabel,
                              style: context.textTheme.muted,
                            ),
                          ),
                        ),
                        padding: EdgeInsets.only(
                          top: context.spacing.m,
                          bottom: context.spacing.xxl,
                        ),
                        itemKeys: [
                          for (final item
                              in items ?? const <FolderMessageItem>[])
                            item.itemKey,
                        ],
                        itemBuilder: (context, index, focusNode) {
                          final item = items![index];
                          return _FolderMessageTile(
                            focusNode: focusNode,
                            item: item,
                            showChatLabel: showChatLabel,
                            showImportantMarker: showImportantMarker,
                            collapseLongEmails: collapseLongEmails,
                            timestampLabel: _folderTimestampLabel(
                              context,
                              item.markedAt.toLocal(),
                            ),
                            removing: state.isFolderActionLoading(
                              FoldersActionLoading(
                                action: FoldersActionType.removeMembership,
                                collectionId: item.collectionId.trim(),
                                chatId: item.chatId.trim(),
                                messageReferenceId: item.messageReferenceId
                                    .trim(),
                              ),
                            ),
                            onPressed: onPressed == null
                                ? null
                                : () => onPressed!(item),
                            onRemovePressed: item.isContactRuleDerived
                                ? null
                                : onRemovePressed,
                          );
                        },
                      ),
              ),
              if (state.hasMoreItems &&
                  !state.itemsLoading &&
                  !state.itemsFailed)
                AxiButton.outline(
                  onPressed: () => context.read<FoldersCubit>().loadMoreItems(),
                  child: Text(context.l10n.folderLoadMore),
                ),
              if (state.itemsFailed || items != null && state.itemsLoading)
                Padding(
                  padding: EdgeInsets.all(context.spacing.m),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.itemsFailed) ...[
                        Text(
                          context.l10n.folderLoadMessagesFailed,
                          style: context.textTheme.muted,
                        ),
                        SizedBox(height: context.spacing.s),
                        AxiButton.outline(
                          onPressed: state.itemsLoading
                              ? null
                              : () => context.read<FoldersCubit>().retryItems(),
                          child: Text(context.l10n.commonRetry),
                        ),
                      ] else
                        const AxiProgressIndicator(),
                    ],
                  ),
                ),
            ],
          );
          if (!showRecipientFilter) return list;
          return EmailRecipientSearch(
            filter: recipientFilter,
            sender: senderFilter,
            showFilterButton: showRecipientFilterControl,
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
              onPressed?.call(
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
    return context.l10n.chatPinnedMissingMessage;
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

class _FolderMessageTile extends StatefulWidget {
  const _FolderMessageTile({
    required this.item,
    required this.focusNode,
    required this.showChatLabel,
    required this.showImportantMarker,
    required this.collapseLongEmails,
    required this.timestampLabel,
    required this.removing,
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
  final VoidCallback? onPressed;
  final Future<bool> Function(FolderMessageItem item)? onRemovePressed;

  @override
  State<_FolderMessageTile> createState() => _FolderMessageTileState();
}

class _FolderMessageTileState extends State<_FolderMessageTile> {
  static const int _collapsedEmailPreviewMaxLines = 2;
  static const int _expandedPreviewMaxLines = 5;

  var _hovered = false;
  var _focused = false;

  void _remove() {
    final onRemovePressed = widget.onRemovePressed;
    if (onRemovePressed == null || widget.removing) {
      return;
    }
    unawaited(onRemovePressed(widget.item));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final chatTheme = context.chatTheme;
    final enabled = widget.onPressed != null && !widget.removing;
    final highlighted = _hovered || _focused;
    final isEmailMessage = _folderMessageItemIsEmail(widget.item);
    final preview = _folderMessagePreviewText(
      context,
      widget.item,
      isEmailMessage: isEmailMessage,
      collapseLongEmails: widget.collapseLongEmails,
    );
    final message = widget.item.message;
    final trusted = message?.trusted;
    final chatLabel = switch (widget.item.chat?.localizedDisplayName(
      context.l10n,
    )) {
      final name? when name.isNotEmpty => name,
      _ => widget.item.chatId,
    };
    final previewStyle = context.textTheme.small.copyWith(
      color: message == null ? colors.mutedForeground : colors.foreground,
    );
    final detailStyle = context.textTheme.muted.copyWith(
      color: colors.mutedForeground,
    );
    final transportIconData = isEmailMessage
        ? LucideIcons.mail
        : LucideIcons.messageCircle;
    TextSpan iconDetailSpan(IconData icon, Color color) => TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: detailStyle.copyWith(
        color: color,
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
      ),
    );
    final detailSpans = <InlineSpan>[
      TextSpan(text: widget.timestampLabel, style: detailStyle),
      iconDetailSpan(transportIconData, colors.mutedForeground),
      if (widget.showImportantMarker)
        iconDetailSpan(Icons.star_rounded, colors.primary),
      if (trusted != null)
        iconDetailSpan(
          trusted.toShieldIcon,
          trusted ? axiGreen : colors.destructive,
        ),
    ];

    final previewText = Text(
      preview,
      style: previewStyle,
      maxLines: widget.collapseLongEmails && isEmailMessage
          ? _collapsedEmailPreviewMaxLines
          : _expandedPreviewMaxLines,
      overflow: TextOverflow.ellipsis,
    );
    final body = widget.onRemovePressed == null
        ? previewText
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: previewText),
              SizedBox(width: spacing.s),
              AxiIconButton.ghost(
                iconData: LucideIcons.folderMinus,
                tooltip: context.l10n.folderRemoveMessage,
                semanticLabel: context.l10n.folderRemoveMessage,
                iconSize: sizing.menuItemIconSize,
                buttonSize: sizing.iconButtonSize,
                tapTargetSize: sizing.iconButtonTapTarget,
                loading: widget.removing,
                onPressed: widget.removing ? null : _remove,
              ),
            ],
          );
    final bubble = ChatBubbleSurface(
      alignRight: false,
      backgroundColor: highlighted ? colors.secondary : colors.card,
      borderColor: highlighted ? colors.primary : chatTheme.recvEdge,
      borderRadius: context.radius,
      body: Padding(
        padding: EdgeInsets.all(spacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            body,
            SizedBox(height: spacing.s),
            ChatInlineDetails(details: detailSpans),
          ],
        ),
      ),
    );

    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.m,
        vertical: spacing.xs,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sizing.dialogMaxWidth),
          child: AxiButtonInteraction(
            focusNode: widget.focusNode,
            skipTraversal: true,
            enabled: enabled,
            busy: widget.removing,
            onPressed: widget.onPressed,
            onFocusChange: (value) => setState(() => _focused = value),
            child: ShadGestureDetector(
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.forbidden,
              hoverStrategies: ShadTheme.of(context).hoverStrategies,
              onHoverChange: (value) => setState(() => _hovered = value),
              onTap: enabled
                  ? widget.onPressed
                  : () => context.showDisabledActionFeedback(
                      busy: widget.removing,
                    ),
              child: AxiTapBounce(
                enabled: enabled,
                child: Material(
                  color: Colors.transparent,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: context.radius,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.showChatLabel)
                        Padding(
                          padding: EdgeInsets.only(
                            left: spacing.m,
                            right: spacing.m,
                            bottom: spacing.xs,
                          ),
                          child: Text(
                            chatLabel,
                            style: context.textTheme.small.copyWith(
                              color: colors.mutedForeground,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      bubble,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.onRemovePressed == null) return content;
    return AxiActionContextMenuRegion(
      longPressEnabled: false,
      actions: [
        AxiMenuAction(
          key: (
            widget.item.collectionId,
            widget.item.chatId,
            widget.item.messageReferenceId,
            'remove',
          ),
          icon: LucideIcons.folderMinus,
          label: context.l10n.folderRemoveMessage,
          enabled: !widget.removing,
          onPressed: _remove,
        ),
      ],
      child: content,
    );
  }
}
