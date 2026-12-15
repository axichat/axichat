// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

const String _chatPinnedPanelKeyPrefix = 'chat-pins-';

class _ChatPinnedMessagesPanel extends StatefulWidget {
  const _ChatPinnedMessagesPanel({
    super.key,
    required this.chat,
    required this.visible,
    required this.maxHeight,
    required this.accountJid,
    required this.pinnedMessages,
    required this.pinnedMessagesStatus,
    required this.onClose,
    required this.canTogglePins,
    required this.roomState,
    required this.metadataFor,
  });

  final chat_models.Chat? chat;
  final bool visible;
  final double maxHeight;
  final String? accountJid;
  final List<PinnedMessageItem> pinnedMessages;
  final ChatPinnedMessagesStatus pinnedMessagesStatus;
  final VoidCallback onClose;
  final bool canTogglePins;
  final RoomState? roomState;
  final FileMetadataData? Function(String) metadataFor;

  @override
  State<_ChatPinnedMessagesPanel> createState() =>
      _ChatPinnedMessagesPanelState();
}

class _ChatPinnedMessagesPanelState extends State<_ChatPinnedMessagesPanel> {
  @override
  void initState() {
    super.initState();
    _onPanelOpened();
  }

  @override
  void didUpdateWidget(covariant _ChatPinnedMessagesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) _onPanelOpened();
  }

  void _onPanelOpened() {
    if (widget.visible &&
        (widget.pinnedMessagesStatus.canAutoLoadOnOpen ||
            widget.pinnedMessagesStatus.hasSnapshot)) {
      context.read<ChatBloc>().add(const ChatPinnedMessagesOpened());
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentChat = widget.chat;
    if (currentChat == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final showPanel = widget.visible && widget.maxHeight > 0.0;
    final showLoading =
        showPanel && widget.pinnedMessagesStatus.showsPanelLoading;
    final panelBody = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 0) {
          return const SizedBox.shrink();
        }
        if (showLoading) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [AxiProgressIndicator(color: colors.mutedForeground)],
          );
        }
        if (widget.pinnedMessagesStatus.canRetry) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.chatPinnedLoadFailure,
                textAlign: TextAlign.center,
                style: context.textTheme.muted.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
              SizedBox(height: spacing.s),
              AxiButton.secondary(
                onPressed: () => context.read<ChatBloc>().add(
                  const ChatPinnedMessagesRetryRequested(),
                ),
                child: Text(l10n.commonRetry),
              ),
            ],
          );
        }
        final visiblePinnedMessages = widget.pinnedMessages
            .where(
              (item) =>
                  item.message?.pseudoMessageType !=
                  PseudoMessageType.mucInviteAccepted,
            )
            .toList(growable: false);
        if (visiblePinnedMessages.isEmpty) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  l10n.chatPinnedEmptyState,
                  textAlign: TextAlign.center,
                  style: context.textTheme.muted.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ],
          );
        }
        return ListView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          primary: false,
          physics: const ClampingScrollPhysics(),
          itemCount: visiblePinnedMessages.length,
          itemBuilder: (context, index) {
            final item = visiblePinnedMessages[index];
            return PinnedMessageTile(
              key: ValueKey((item.chatId, item.messageStanzaId, 'pin')),
              item: item,
              chat: currentChat,
              roomState: widget.roomState,
              canTogglePins: widget.canTogglePins,
              isHydrating: widget.pinnedMessagesStatus.isHydrating,
              accountJid: widget.accountJid,
              metadataFor: widget.metadataFor,
            );
          },
        );
      },
    );
    final panel = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.card,
          border: Border(bottom: context.borderSide),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ChatIndexedHeader(
              title: l10n.chatPinnedMessagesTitle,
              onClose: widget.onClose,
            ),
            if (parseJid(widget.accountJid)?.domain == 'axi.im' &&
                (currentChat.type != ChatType.groupChat ||
                    parseJid(currentChat.peerJid)?.domain ==
                        'conference.axi.im'))
              Padding(
                padding: EdgeInsets.fromLTRB(
                  spacing.m,
                  spacing.xs,
                  spacing.m,
                  0,
                ),
                child: Text(
                  l10n.chatPinRetention,
                  style: context.textTheme.metadata,
                ),
              ),
            Flexible(
              fit: FlexFit.loose,
              child: Padding(
                padding: EdgeInsets.all(spacing.m),
                child: panelBody,
              ),
            ),
          ],
        ),
      ),
    );
    return _ChatTopPanelVisibility(visible: showPanel, child: panel);
  }
}

class PinnedMessageTile extends StatelessWidget {
  const PinnedMessageTile({
    super.key,
    required this.item,
    required this.chat,
    required this.roomState,
    required this.canTogglePins,
    required this.isHydrating,
    required this.accountJid,
    required this.metadataFor,
  });

  final PinnedMessageItem item;
  final chat_models.Chat chat;
  final RoomState? roomState;
  final bool canTogglePins;
  final bool isHydrating;
  final String? accountJid;
  final FileMetadataData? Function(String) metadataFor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final message = item.message;
    final isGroupChat = chat.type == ChatType.groupChat;
    final canOpen =
        item.chatId == chat.chatId &&
        item.messageStanzaId.trim().isNotEmpty &&
        (message != null || !isHydrating);
    final missing = message == null;
    final pending = context.select<ChatBloc, bool>(
      (bloc) => bloc.state.pendingPins.contains((
        chatId: item.chatId,
        reference: item.messageStanzaId,
      )),
    );
    final sender = switch (message) {
      null => chat.localizedDisplayName(l10n),
      final message
          when message.isFromAccount(accountJid) ||
              (isGroupChat &&
                  isMucSelfMessage(
                    message: message,
                    roomState: roomState,
                    selfJid: accountJid,
                  )) =>
        l10n.chatSenderYou,
      final message when isGroupChat =>
        roomState?.senderNick(message.senderJid) ??
            addressResourcePart(message.senderJid) ??
            message.senderJid,
      _ => chat.localizedDisplayName(l10n),
    };
    final timestamp = context.displayTimeZone.display(
      (message?.timestamp ?? item.pinnedAt),
    );
    final attachmentNames = [
      for (final id in item.attachmentMetadataIds)
        if (metadataFor(id) case final metadata?) metadata.filename,
    ];
    final subjectAndBody = ChatSubjectCodec.previewText(
      body: message?.body,
      subject: message?.subject,
    );
    final preview = switch (subjectAndBody?.trim()) {
      _ when missing => l10n.chatPinnedMissingMessage,
      final String text when text.isNotEmpty => text,
      _ when attachmentNames.isNotEmpty => attachmentNames.join(', '),
      _ when item.hasAttachments => l10n.chatAttachmentTooltip,
      _ => l10n.chatMessageNoTextPreview,
    };
    final mayUnpin =
        canTogglePins &&
        item.chatId == chat.chatId &&
        (message == null
            ? item.pinnedBySelf
            : (item.pinnedBySelf || roomState?.canManagePins == true) &&
                  canTogglePinForMessage(
                    chat: chat,
                    message: message,
                    roomState: roomState,
                    selfJid: accountJid,
                  ));
    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing.xxs),
      child: AxiListTile(
        leading: missing && isHydrating
            ? AxiProgressIndicator(iconSize: IconTheme.of(context).size)
            : const Icon(LucideIcons.pin),
        onTap: canOpen
            ? () => context.read<ChatBloc>().add(
                ChatPinnedMessageSelected(item.messageStanzaId),
              )
            : null,
        busy: missing && isHydrating,
        titleWidget: Row(
          spacing: spacing.s,
          children: [
            Expanded(
              child: Text(
                sanitizeUnicodeControls(sender).value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.chatTitle,
              ),
            ),
            Text(
              MaterialLocalizations.of(context).formatShortDate(timestamp),
              style: context.textTheme.metadata,
            ),
          ],
        ),
        subtitleWidget: Text(
          preview,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.supporting,
        ),
        actions: [
          if (mayUnpin)
            AxiIconButton.ghost(
              iconData: LucideIcons.pinOff,
              semanticLabel: l10n.chatUnpinMessage,
              tooltip: l10n.chatUnpinMessage,
              loading: pending,
              onPressed: message == null
                  ? () => context.read<ChatBloc>().add(
                      ChatMessagePinRequested.unpinMissing(
                        missingReference: item.messageStanzaId,
                        chat: chat,
                        roomState: roomState,
                      ),
                    )
                  : message.awaitsMucReference(
                      isGroupChat: isGroupChat,
                      isEmailBacked: message.isEmailBacked,
                    )
                  ? null
                  : () => context.read<ChatBloc>().add(
                      ChatMessagePinRequested(
                        message: message,
                        pin: false,
                        chat: chat,
                        roomState: roomState,
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}
