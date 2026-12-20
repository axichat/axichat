// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

const _reactionQuickChoices = ['👍', '❤️', '😂', '😮', '😢', '🙏', '🔥', '👏'];
const _typingIndicatorMaxAvatars = 7;

class _SizeReportingWidget extends SingleChildRenderObjectWidget {
  const _SizeReportingWidget({
    required this.onSizeChange,
    required super.child,
  });

  final ValueChanged<Size> onSizeChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _SizeReportingRenderObject(onSizeChange);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _SizeReportingRenderObject renderObject,
  ) {
    renderObject.onSizeChange = onSizeChange;
  }
}

class _SizeReportingRenderObject extends RenderProxyBox {
  _SizeReportingRenderObject(this.onSizeChange);

  ValueChanged<Size> onSizeChange;
  Size? _lastSize;

  @override
  void performLayout() {
    super.performLayout();
    final newSize = size;
    if (_lastSize == newSize) {
      return;
    }
    _lastSize = newSize;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onSizeChange(newSize);
    });
  }
}

class _InviteAttachmentText extends StatelessWidget {
  const _InviteAttachmentText({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.overflow,
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    final sanitized = sanitizeUnicodeControls(text);
    final candidate = sanitized.value.trim();
    final resolved = candidate.isNotEmpty ? candidate : text;
    return Text(resolved, maxLines: maxLines, overflow: overflow, style: style);
  }
}

class _RoomInviteDialog extends StatefulWidget {
  const _RoomInviteDialog({
    required this.roomName,
    required Future<bool> Function() onJoin,
  }) : onSubmit = onJoin,
       revoking = false,
       invitee = null;

  const _RoomInviteDialog.revoke({
    required this.roomName,
    required this.invitee,
    required Future<bool> Function() onRevoke,
  }) : assert(invitee != null),
       onSubmit = onRevoke,
       revoking = true;

  final String roomName;
  final Future<bool> Function() onSubmit;
  final bool revoking;
  final String? invitee;

  @override
  State<_RoomInviteDialog> createState() => _RoomInviteDialogState();
}

class _RoomInviteDialogState extends State<_RoomInviteDialog> {
  Future<bool>? _submission;
  bool _failed = false;

  Future<void> _submit() async {
    if (_submission != null) return;
    final submission = widget.onSubmit();
    setState(() {
      _submission = submission;
      _failed = false;
    });
    try {
      final succeeded = await submission;
      if (!mounted) return;
      if (succeeded) {
        if (ModalRoute.of(context)?.isCurrent != true) return;
        Navigator.of(context).pop(true);
      } else {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && identical(_submission, submission)) {
        setState(() => _submission = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiInputDialog(
      primaryButtonWidth: context.isMobilePlatform
          ? AxiButtonWidth.expand
          : AxiButtonWidth.fit,
      title: Text(
        widget.revoking ? l10n.chatActionRevoke : l10n.chatInviteConfirmTitle,
      ),
      canPop: _submission == null,
      autofocusCancel: widget.revoking,
      content: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        spacing: context.spacing.s,
        children: [
          if (widget.revoking) ...[
            Text(widget.roomName),
            Text(widget.invitee!),
            Text(l10n.commonAreYouSure),
          ] else
            Text(l10n.chatInviteConfirmMessage(widget.roomName)),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                widget.revoking
                    ? l10n.chatInviteRevokeFailed
                    : l10n.chatInviteJoinFailed,
                style: context.textTheme.small.copyWith(
                  color: context.colorScheme.destructive,
                ),
              ),
            ),
        ],
      ),
      callbackText: l10n.chatInviteConfirmLabel,
      cancelLabel: widget.revoking ? l10n.commonGoBack : l10n.commonCancel,
      loading: _submission != null,
      callback: _submit,
      showPrimaryButton: !widget.revoking,
      destructiveAction: widget.revoking
          ? AxiButton.destructive(
              onPressed: _submission == null ? _submit : null,
              loading: _submission != null,
              child: Text(l10n.chatActionRevoke),
            )
          : null,
    );
  }
}

class _InviteAttachmentCard extends StatelessWidget {
  const _InviteAttachmentCard({
    required this.invite,
    required this.shape,
    required this.onPressed,
  });

  final ChatTimelineMessageItem invite;
  final OutlinedBorder shape;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final padding = EdgeInsets.all(spacing.m);
    final contentSpacing = spacing.s;
    final headerSpacing = spacing.xs;
    final accentWidth = spacing.xxs;
    final leadingInset = sizing.menuItemIconSize + headerSpacing;
    final statusResolved = invite.inviteAccepted || invite.inviteRevoked;
    final roomName = invite.inviteRoomName?.trim() ?? '';
    final room = invite.inviteRoom?.trim() ?? '';
    final roomLabel = roomName.isNotEmpty ? roomName : room;
    final label = statusResolved || roomLabel.isEmpty
        ? invite.inviteLabel
        : roomLabel;
    final detailLabel = statusResolved
        ? roomLabel
        : room.isNotEmpty
        ? room
        : invite.inviteLabel.trim();
    final enabled = invite.inviteJoinActionEnabled;
    final accentColor = enabled || statusResolved
        ? colors.primary
        : colors.muted;
    final labelColor = enabled || statusResolved
        ? colors.foreground
        : colors.mutedForeground;
    final iconColor = enabled || statusResolved
        ? colors.primary
        : colors.mutedForeground;
    final icon = invite.inviteAccepted
        ? LucideIcons.check
        : invite.inviteRevoked
        ? LucideIcons.ban
        : LucideIcons.userPlus;
    final showDetailLabel =
        detailLabel.isNotEmpty && detailLabel != label.trim();
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.card,
          shape: shape.copyWith(
            side: BorderSide(
              color: colors.border,
              width: context.borders.width,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: .start,
          children: [
            SizedBox(
              width: accentWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(color: accentColor),
              ),
            ),
            Expanded(
              child: Padding(
                padding: padding,
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  spacing: contentSpacing,
                  children: [
                    Row(
                      crossAxisAlignment: .start,
                      children: [
                        Icon(
                          icon,
                          size: sizing.menuItemIconSize,
                          color: iconColor,
                        ),
                        SizedBox(width: headerSpacing),
                        Expanded(
                          child: _InviteAttachmentText(
                            text: label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.small.copyWith(
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showDetailLabel)
                      Padding(
                        padding: .only(left: leadingInset),
                        child: _InviteAttachmentText(
                          text: detailLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.small.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    if (enabled)
                      Padding(
                        padding: .only(left: leadingInset),
                        child: SizedBox(
                          width: double.infinity,
                          child: AxiButton.outline(
                            onPressed: onPressed,
                            child: Text(
                              invite.inviteActionLabel.trim().isNotEmpty
                                  ? invite.inviteActionLabel
                                  : context.l10n.chatInviteActionFallbackLabel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: .center,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineAttachment extends StatelessWidget {
  const _TimelineAttachment({
    required this.bubbleContentKey,
    required this.attachmentId,
    required this.message,
    required this.chat,
    required this.metadata,
    required this.metadataPending,
    required this.isEmailChat,
    required this.attachmentsBlockedForChat,
    required this.imagesAllowed,
    required this.onShowImages,
    required this.shape,
    required this.details,
    required this.detailOpticalOffsetFactors,
    required this.meetingSourceText,
    required this.actionsEnabled,
  });

  final Object bubbleContentKey;
  final String attachmentId;
  final Message message;
  final chat_models.Chat? chat;
  final FileMetadataData? metadata;
  final bool metadataPending;
  final bool isEmailChat;
  final bool attachmentsBlockedForChat;
  final bool imagesAllowed;
  final ValueChanged<String> onShowImages;
  final OutlinedBorder shape;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final String? meetingSourceText;
  final bool actionsEnabled;

  @override
  Widget build(BuildContext context) {
    final resolution = resolveAttachmentDownloadResolution(
      message: message,
      metadataId: attachmentId,
      chat: chat,
      isEmailChat: isEmailChat,
    );
    final restriction = attachmentDownloadRestriction(
      chat,
      message,
      blocked: resolution == AttachmentDownloadResolution.attachment
          ? attachmentsBlockedForChat
          : context.select<BlocklistCubit?, bool?>(
              (bloc) => bloc?.state.blocksEmailContent(chat, message),
            ),
      l10n: context.l10n,
    );
    final needsPermission =
        resolution.needsEmailImagePermission(metadata) && !imagesAllowed;
    final locate = context.read;
    final preview = ChatAttachmentPreview(
      key: ValueKey<String>(
        '$bubbleContentKey-attachment-preview-$attachmentId',
      ),
      metadata: metadata,
      metadataPending: metadataPending,
      allowed: restriction == null && !needsPermission,
      downloadDelegate: AttachmentDownloadDelegate(() async {
        if (locate<ChatBloc>().state.chat?.chatId != message.chatId) {
          return false;
        }
        if (resolution.usesFullEmailDownload) {
          return locate<ChatBloc>().downloadFullEmailMessage(message);
        }
        return locate<ChatBloc>().downloadInboundAttachment(
          metadataId: attachmentId,
          messageId: message.stanzaID,
          chatId: message.chatId,
        );
      }),
      metadataReloadDelegate: AttachmentMetadataReloadDelegate(
        () => locate<ChatBloc>().reloadFileMetadata(attachmentId),
      ),
      restrictionReason: restriction,
      imagePermission: restriction == null && needsPermission
          ? AttachmentImagePermission(
              onShowOnce: () => onShowImages(message.stanzaID),
              onAlwaysShow:
                  metadata?.canRememberRemoteImagePermission == true &&
                      chat?.canRememberEmailImagesFor(message) == true
                  ? () => locate<ChatBloc>().allowSenderImages(message)
                  : null,
            )
          : null,
      surfaceShape: shape,
      messageDetails: details,
      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
    );
    final sourceText = meetingSourceText;
    final accountId = message.deltaAccountId;
    if (sourceText == null ||
        accountId == null ||
        metadata?.hasDeclaredMimeType('text/calendar') != true) {
      return preview;
    }
    return MeetingSourceMessageCard(
      chatId: message.chatId,
      deltaAccountId: accountId,
      sourceMessageId: message.stanzaID,
      attachmentId: attachmentId,
      actionsEnabled: actionsEnabled,
      sourceText: sourceText,
      onOpen: (meeting) => showMeetingDetailsPage(
        context,
        meeting: meeting,
        openedFromChat: true,
      ),
      fallback: preview,
      messageFooter: details.isEmpty
          ? null
          : ChatInlineDetails(
              details: details,
              detailOpticalOffsetFactors: detailOpticalOffsetFactors,
            ),
    );
  }
}

class _MessageExtraGap extends StatelessWidget {
  const _MessageExtraGap({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(height: height);
}

class _MessageExtraItem extends StatelessWidget {
  const _MessageExtraItem({
    super.key,
    required this.child,
    required this.shape,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
  });

  final Widget child;
  final ShapeBorder shape;
  final VoidCallback? onTap;
  final GestureLongPressCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;

  _MessageExtraItem withTapFallback(VoidCallback? fallback) {
    if (onTap != null || fallback == null) {
      return this;
    }
    return _MessageExtraItem(
      key: key,
      shape: shape,
      onTap: fallback,
      onLongPress: onLongPress,
      onSecondaryTapUp: onSecondaryTapUp,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final clippedChild = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (onTap == null && onLongPress == null && onSecondaryTapUp == null) {
      return clippedChild;
    }
    final gestureChild = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTapUp: onSecondaryTapUp,
      child: clippedChild,
    );
    if (onTap == null) {
      return gestureChild;
    }
    return MouseRegion(cursor: SystemMouseCursors.click, child: gestureChild);
  }
}

class _MessageExtraShadow extends StatelessWidget {
  const _MessageExtraShadow({
    super.key,
    required this.child,
    required this.shape,
    required this.shadows,
  });

  final Widget child;
  final ShapeBorder shape;
  final List<BoxShadow> shadows;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _ChatHistoryFocusScope.highlightedOf(context)
          ? _MessageExtraFocusPainter(
              shape: shape,
              borderSide: context.borderSide.copyWith(
                color: context.colorScheme.ring,
              ),
              backingColor: context.colorScheme.background,
              textDirection: Directionality.of(context),
            )
          : null,
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: shape, shadows: shadows),
        child: child,
      ),
    );
  }
}

class _MessageExtraFocusPainter extends CustomPainter {
  const _MessageExtraFocusPainter({
    required this.shape,
    required this.borderSide,
    required this.backingColor,
    required this.textDirection,
  });

  final ShapeBorder shape;
  final BorderSide borderSide;
  final Color backingColor;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getOuterPath(
      Offset.zero & size,
      textDirection: textDirection,
    );
    canvas
      ..save()
      ..clipPath(path)
      ..drawPath(
        path,
        borderSide.copyWith(color: backingColor).scale(4).toPaint(),
      )
      ..drawPath(path, borderSide.scale(2).toPaint())
      ..restore();
  }

  @override
  bool shouldRepaint(_MessageExtraFocusPainter oldDelegate) =>
      shape != oldDelegate.shape ||
      borderSide != oldDelegate.borderSide ||
      backingColor != oldDelegate.backingColor ||
      textDirection != oldDelegate.textDirection;
}

class _MessageExtrasColumn extends StatelessWidget {
  const _MessageExtrasColumn({
    required this.children,
    required this.shadowValue,
    required this.shadows,
    required this.crossAxisAlignment,
    this.onItemTap,
  });

  final List<Widget> children;
  final double shadowValue;
  final List<BoxShadow> shadows;
  final CrossAxisAlignment crossAxisAlignment;
  final VoidCallback? onItemTap;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    final resolvedShadows = shadowValue > 0
        ? _scaleShadows(shadows, shadowValue)
        : const <BoxShadow>[];
    final decoratedChildren = children.map((child) {
      if (child is _MessageExtraGap) {
        return child;
      }
      if (child is _MessageExtraItem) {
        final extraItem = child.withTapFallback(onItemTap);
        return _MessageExtraShadow(
          key: extraItem.key,
          shape: extraItem.shape,
          shadows: resolvedShadows,
          child: extraItem,
        );
      }
      return child;
    }).toList();
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: crossAxisAlignment,
      textDirection:
          context.watch<SettingsCubit>().state.messageAlignment ==
              MessageAlignment.left
          ? TextDirection.ltr
          : null,
      children: decoratedChildren,
    );
  }
}

class _BubbleRegionRegistry {
  final regions = <String, RenderBox>{};

  RenderBox? renderBoxFor(String messageId) {
    final renderBox = regions[messageId];
    if (renderBox == null || !renderBox.attached) {
      return null;
    }
    return renderBox;
  }

  Iterable<({String messageId, Rect rect})> attachedRegions() sync* {
    for (final entry in regions.entries.toList(growable: false)) {
      final renderBox = entry.value;
      if (!renderBox.attached) {
        continue;
      }
      final origin = renderBox.localToGlobal(Offset.zero);
      yield (messageId: entry.key, rect: origin & renderBox.size);
    }
  }

  Rect? rectFor(String messageId) {
    final renderBox = renderBoxFor(messageId);
    if (renderBox == null) {
      return null;
    }
    final origin = renderBox.localToGlobal(Offset.zero);
    return origin & renderBox.size;
  }

  void register(String messageId, RenderBox renderBox) {
    regions[messageId] = renderBox;
  }

  void unregister(String messageId, RenderBox renderBox) {
    final current = regions[messageId];
    if (identical(current, renderBox)) {
      regions.remove(messageId);
    }
  }

  void clear() {
    regions.clear();
  }
}

class _MessageBubbleRegion extends SingleChildRenderObjectWidget {
  const _MessageBubbleRegion({
    required this.messageId,
    required this.registry,
    required super.child,
  });

  final String messageId;
  final _BubbleRegionRegistry registry;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMessageBubbleRegion(messageId: messageId, registry: registry);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMessageBubbleRegion renderObject,
  ) {
    renderObject
      ..messageId = messageId
      ..registry = registry;
  }
}

class _MessageBubbleTopAnchor extends SingleChildRenderObjectWidget {
  const _MessageBubbleTopAnchor({
    required this.messageId,
    required this.registry,
  }) : super(child: const SizedBox.shrink());

  final String messageId;
  final _BubbleRegionRegistry registry;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMessageBubbleRegion(messageId: messageId, registry: registry);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMessageBubbleRegion renderObject,
  ) {
    renderObject
      ..messageId = messageId
      ..registry = registry;
  }
}

class _MessageActionWrapBottomAnchor extends SingleChildRenderObjectWidget {
  const _MessageActionWrapBottomAnchor({
    required this.messageId,
    required this.registry,
    required this.actionWrapHeight,
  }) : super(child: const SizedBox.shrink());

  final String messageId;
  final _BubbleRegionRegistry registry;
  final double actionWrapHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMessageActionWrapBottomAnchor(
        messageId: _messageActionWrapBottomAnchorId(messageId),
        registry: registry,
        actionWrapHeight: actionWrapHeight,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMessageActionWrapBottomAnchor renderObject,
  ) {
    renderObject
      ..messageId = _messageActionWrapBottomAnchorId(messageId)
      ..registry = registry
      ..actionWrapHeight = actionWrapHeight;
  }
}

class _RenderMessageBubbleRegion extends RenderProxyBox {
  _RenderMessageBubbleRegion({
    required String messageId,
    required _BubbleRegionRegistry registry,
  }) : messageId0 = messageId,
       registry0 = registry;

  String messageId0;

  set messageId(String value) {
    if (value == messageId0) return;
    registry0.unregister(messageId0, this);
    messageId0 = value;
    registry0.register(messageId0, this);
  }

  _BubbleRegionRegistry registry0;

  set registry(_BubbleRegionRegistry value) {
    if (identical(value, registry0)) return;
    registry0.unregister(messageId0, this);
    registry0 = value;
    registry0.register(messageId0, this);
  }

  void register() {
    registry0.register(messageId0, this);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    register();
  }

  @override
  void detach() {
    registry0.unregister(messageId0, this);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    register();
  }
}

class _RenderMessageActionWrapBottomAnchor extends _RenderMessageBubbleRegion {
  _RenderMessageActionWrapBottomAnchor({
    required super.messageId,
    required super.registry,
    required double actionWrapHeight,
  }) : actionWrapHeight0 = actionWrapHeight;

  double actionWrapHeight0;

  double get actionWrapHeight => actionWrapHeight0;

  set actionWrapHeight(double value) {
    if (value == actionWrapHeight0) return;
    actionWrapHeight0 = value;
  }
}

class _CutoutLayoutResult<T> {
  const _CutoutLayoutResult({
    required this.items,
    required this.overflowed,
    required this.totalWidth,
  });

  final List<T> items;
  final bool overflowed;
  final double totalWidth;
}

@visibleForTesting
({List<ReactionPreview> items, bool overflowed, double totalWidth})
layoutReactionStrip({
  required BuildContext context,
  required List<ReactionPreview> reactions,
  required double maxContentWidth,
}) {
  final layout = _layoutReactionStrip(
    context: context,
    reactions: reactions,
    maxContentWidth: maxContentWidth,
  );
  return (
    items: layout.items,
    overflowed: layout.overflowed,
    totalWidth: layout.totalWidth,
  );
}

@visibleForTesting
double minimumReactionStripContentWidth({
  required BuildContext context,
  required List<ReactionPreview> reactions,
}) {
  if (reactions.isEmpty) return 0.0;
  final textDirection = Directionality.of(context);
  final textScaler =
      MediaQuery.maybeOf(context)?.textScaler ?? TextScaler.noScaling;
  final measurementSlack = context.borderSide.width;
  final firstWidth = measureReactionChipWidth(
    context: context,
    reaction: reactions.first,
    textDirection: textDirection,
    textScaler: textScaler,
  );
  if (reactions.length == 1) {
    return firstWidth + measurementSlack;
  }
  final glyphWidth = measureReactionOverflowGlyphWidth(
    context: context,
    textDirection: textDirection,
    textScaler: textScaler,
  );
  return firstWidth + glyphWidth + measurementSlack;
}

@visibleForTesting
double minimumReactionCutoutBubbleWidth({
  required BuildContext context,
  required List<ReactionPreview> reactions,
  required EdgeInsets padding,
  required double minThickness,
  required double cornerClearance,
}) {
  if (reactions.isEmpty) return 0.0;
  final requiredContentWidth = minimumReactionStripContentWidth(
    context: context,
    reactions: reactions,
  );
  final requiredThickness = math.max(
    minThickness,
    requiredContentWidth + padding.horizontal,
  );
  return requiredThickness + (cornerClearance * 2);
}

_CutoutLayoutResult<ReactionPreview> _layoutReactionStrip({
  required BuildContext context,
  required List<ReactionPreview> reactions,
  required double maxContentWidth,
}) {
  final spacing = context.spacing;
  final reactionChipSpacing = 0.0;
  final reactionOverflowSpacing = spacing.xs;
  if (reactions.isEmpty || maxContentWidth <= 0) {
    return const _CutoutLayoutResult(
      items: <ReactionPreview>[],
      overflowed: false,
      totalWidth: 0,
    );
  }

  final textDirection = Directionality.of(context);
  final mediaQuery = MediaQuery.maybeOf(context);
  final textScaler = mediaQuery == null
      ? TextScaler.noScaling
      : mediaQuery.textScaler;
  final measurementSlack = context.borderSide.width;
  final reactionOverflowGlyphWidth = measureReactionOverflowGlyphWidth(
    context: context,
    textDirection: textDirection,
    textScaler: textScaler,
  );
  final reactionWidths = [
    for (final reaction in reactions)
      measureReactionChipWidth(
        context: context,
        reaction: reaction,
        textDirection: textDirection,
        textScaler: textScaler,
      ),
  ];

  final visible = <ReactionPreview>[];
  double used = 0;

  final limit = maxContentWidth.isFinite
      ? math.max(0.0, maxContentWidth - measurementSlack)
      : maxContentWidth;

  for (var i = 0; i < reactions.length; i++) {
    final reaction = reactions[i];
    final reactionWidth = reactionWidths[i];
    final spacing = visible.isEmpty ? 0 : reactionChipSpacing;
    final addition = spacing + reactionWidth;
    final hasMoreAfter = i < reactions.length - 1;
    final overflowReservation = hasMoreAfter
        ? reactionOverflowGlyphWidth +
              ((visible.length + 1) > 1 ? reactionOverflowSpacing : 0.0)
        : 0.0;
    if (limit.isFinite && used + addition + overflowReservation > limit) {
      break;
    }
    visible.add(reaction);
    used += addition;
  }

  final truncated = visible.length < reactions.length;
  if (visible.isEmpty) {
    final firstWidth = reactionWidths.first;
    final canShowOverflow =
        reactions.length > 1 &&
        (!limit.isFinite || firstWidth + reactionOverflowGlyphWidth <= limit);
    final totalWidth = canShowOverflow
        ? firstWidth + reactionOverflowGlyphWidth
        : firstWidth;
    return _CutoutLayoutResult(
      items: <ReactionPreview>[reactions.first],
      overflowed: canShowOverflow,
      totalWidth: math.min(maxContentWidth, totalWidth),
    );
  }

  return _CutoutLayoutResult(
    items: visible,
    overflowed: truncated,
    totalWidth: math.min(
      maxContentWidth,
      truncated
          ? used +
                (visible.length > 1 ? reactionOverflowSpacing : 0.0) +
                reactionOverflowGlyphWidth
          : used,
    ),
  );
}

double measureReactionChipWidth({
  required BuildContext context,
  required ReactionPreview reaction,
  required TextDirection textDirection,
  required TextScaler textScaler,
}) {
  final spacing = context.spacing;
  final reactionChipPadding = EdgeInsets.symmetric(
    horizontal: 0.0,
    vertical: spacing.xxs,
  );
  final reactionSubscriptPadding = spacing.xs;
  final highlighted = reaction.reactedBySelf;
  final emojiPainter = TextPainter(
    text: TextSpan(
      text: reaction.emoji,
      style: reactionEmojiTextStyle(context, highlighted: highlighted),
    ),
    maxLines: 1,
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout();

  var width = emojiPainter.width + reactionChipPadding.horizontal;

  if (reaction.count > 1) {
    final countPainter = TextPainter(
      text: TextSpan(
        text: reaction.count.toString(),
        style: reactionCountTextStyle(context, highlighted: highlighted),
      ),
      maxLines: 1,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout();
    width =
        emojiPainter.width +
        reactionSubscriptPadding +
        countPainter.width +
        reactionChipPadding.horizontal;
  }

  return width;
}

double measureReactionOverflowGlyphWidth({
  required BuildContext context,
  required TextDirection textDirection,
  required TextScaler textScaler,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: context.l10n.commonEllipsis,
      style: reactionOverflowTextStyle(context),
    ),
    maxLines: 1,
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout();
  return painter.width;
}

_CutoutLayoutResult<chat_models.Chat> _layoutRecipientStrip({
  required BuildContext context,
  required List<chat_models.Chat> recipients,
  required double maxContentWidth,
}) {
  if (recipients.isEmpty || maxContentWidth <= 0) {
    return const _CutoutLayoutResult(
      items: <chat_models.Chat>[],
      overflowed: false,
      totalWidth: 0,
    );
  }

  final spacing = context.spacing;
  final recipientAvatarSize = spacing.l;
  final recipientAvatarOverlap = spacing.s;
  final visible = <chat_models.Chat>[];
  final additions = <double>[];
  double used = 0;

  for (final recipient in recipients) {
    final addition = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    if (used + addition > maxContentWidth) {
      break;
    }
    visible.add(recipient);
    additions.add(addition);
    used += addition;
  }

  final truncated = visible.length < recipients.length;
  double totalWidth = used;

  if (truncated) {
    var ellipsisWidth = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    while (visible.isNotEmpty && totalWidth + ellipsisWidth > maxContentWidth) {
      totalWidth -= additions.removeLast();
      visible.removeLast();
      ellipsisWidth = visible.isEmpty
          ? recipientAvatarSize
          : recipientAvatarSize - recipientAvatarOverlap;
    }
    if (visible.isEmpty) {
      totalWidth = math.min(ellipsisWidth, maxContentWidth);
    } else {
      totalWidth = math.min(maxContentWidth, totalWidth + ellipsisWidth);
    }
  }

  return _CutoutLayoutResult(
    items: visible,
    overflowed: truncated,
    totalWidth: totalWidth,
  );
}

_CutoutLayoutResult<String> _layoutTypingStrip({
  required BuildContext context,
  required List<String> participants,
  required double maxContentWidth,
}) {
  if (participants.isEmpty || maxContentWidth <= 0) {
    return const _CutoutLayoutResult(
      items: <String>[],
      overflowed: false,
      totalWidth: 0,
    );
  }
  final spacing = context.spacing;
  final recipientAvatarSize = spacing.l;
  final recipientAvatarOverlap = spacing.s;
  final capped = participants
      .take(_typingIndicatorMaxAvatars + 1)
      .toList(growable: false);
  final visible = <String>[];
  final additions = <double>[];
  double used = 0;

  for (final participant in capped) {
    if (visible.length >= _typingIndicatorMaxAvatars) break;
    final addition = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    if (used + addition > maxContentWidth) {
      break;
    }
    visible.add(participant);
    additions.add(addition);
    used += addition;
  }

  final truncated = visible.length < participants.length;
  double totalWidth = used;

  if (truncated) {
    var ellipsisWidth = visible.isEmpty
        ? recipientAvatarSize
        : recipientAvatarSize - recipientAvatarOverlap;
    while (visible.isNotEmpty && totalWidth + ellipsisWidth > maxContentWidth) {
      totalWidth -= additions.removeLast();
      visible.removeLast();
      ellipsisWidth = visible.isEmpty
          ? recipientAvatarSize
          : recipientAvatarSize - recipientAvatarOverlap;
    }
    if (visible.isEmpty) {
      totalWidth = math.min(ellipsisWidth, maxContentWidth);
    } else {
      totalWidth = math.min(maxContentWidth, totalWidth + ellipsisWidth);
    }
  }

  return _CutoutLayoutResult(
    items: visible,
    overflowed: truncated,
    totalWidth: totalWidth,
  );
}

class _MessageAvatar extends StatelessWidget {
  const _MessageAvatar({
    required this.jid,
    required this.size,
    this.avatarPath,
  });

  final String jid;
  final double size;
  final String? avatarPath;

  @override
  Widget build(BuildContext context) {
    return HydratedAxiAvatar(
      avatar: AvatarPresentation.avatar(
        label: jid,
        colorSeed: jid,
        avatar: Avatar.tryParse(path: avatarPath, hash: null),
        loading: false,
      ),
      size: size,
    );
  }
}

class _ReactionStrip extends StatelessWidget {
  const _ReactionStrip({required this.reactions, this.onReactionTap});

  final List<ReactionPreview> reactions;
  final void Function(String emoji)? onReactionTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = context.spacing;
        final chipSpacing = 0.0;
        final overflowSpacing = spacing.xs;
        final maxWidth =
            constraints.hasBoundedWidth &&
                constraints.maxWidth.isFinite &&
                constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;
        final layout = layoutReactionStrip(
          context: context,
          reactions: reactions,
          maxContentWidth: maxWidth,
        );
        final items = layout.items;
        final children = <Widget>[];
        for (var i = 0; i < items.length; i++) {
          if (i != 0) {
            children.add(SizedBox(width: chipSpacing));
          }
          children.add(
            _ReactionChip(
              data: items[i],
              onTap: onReactionTap == null
                  ? null
                  : () => onReactionTap!(items[i].emoji),
            ),
          );
        }
        if (layout.overflowed) {
          if (children.isNotEmpty) {
            children.add(
              SizedBox(width: items.length > 1 ? overflowSpacing : 0.0),
            );
          }
          children.add(const _ReactionOverflowGlyph());
        }
        return Row(mainAxisSize: .min, children: children);
      },
    );
  }
}

class _ReactionOverflowGlyph extends StatelessWidget {
  const _ReactionOverflowGlyph();

  @override
  Widget build(BuildContext context) {
    return Text(
      context.l10n.commonEllipsis,
      style: reactionOverflowTextStyle(context),
    );
  }
}

TextStyle reactionOverflowTextStyle(BuildContext context) {
  final colors = context.colorScheme;
  return context.textTheme.small
      .copyWith(
        fontWeight: FontWeight.w600,
        color: colors.mutedForeground,
        height: 1,
      )
      .apply(leadingDistribution: TextLeadingDistribution.even);
}

class _RecipientCutoutStrip extends StatelessWidget {
  const _RecipientCutoutStrip({required this.recipients});

  final List<chat_models.Chat> recipients;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = context.spacing;
        final recipientAvatarSize = spacing.l;
        final recipientAvatarOverlap = spacing.s;
        final recipientOverflowGap = spacing.s;
        final maxWidth =
            constraints.hasBoundedWidth &&
                constraints.maxWidth.isFinite &&
                constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;
        final layout = _layoutRecipientStrip(
          context: context,
          recipients: recipients,
          maxContentWidth: maxWidth,
        );
        final visible = layout.items;
        final overflowed = layout.overflowed;
        final children = <Widget>[];
        for (var i = 0; i < visible.length; i++) {
          final offset = i * (recipientAvatarSize - recipientAvatarOverlap);
          children.add(
            Positioned(
              left: offset,
              child: _RecipientAvatarBadge(chat: visible[i]),
            ),
          );
        }
        if (overflowed) {
          final offset = visible.isEmpty
              ? 0.0
              : visible.length *
                        (recipientAvatarSize - recipientAvatarOverlap) +
                    recipientOverflowGap;
          children.add(
            Positioned(left: offset, child: const _RecipientOverflowAvatar()),
          );
        }
        final baseWidth = layout.totalWidth;
        final totalWidth = overflowed
            ? baseWidth + recipientOverflowGap + recipientAvatarSize
            : math.max(baseWidth, recipientAvatarSize);
        return SizedBox(
          width: totalWidth,
          height: recipientAvatarSize,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }
}

class _RecipientAvatarBadge extends StatelessWidget {
  const _RecipientAvatarBadge({required this.chat});

  final chat_models.Chat chat;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final borderWidth = context.borderSide.width;
    final spacing = context.spacing;
    final recipientAvatarSize = spacing.l;
    final shape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, recipientAvatarSize),
    );
    final avatarPath = (chat.avatarPath ?? chat.contactAvatarPath)?.trim();
    final avatarImagePath = avatarPath?.isNotEmpty == true ? avatarPath : null;
    return SizedBox(
      width: recipientAvatarSize,
      height: recipientAvatarSize,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: colors.card, shape: shape),
        child: Padding(
          padding: .all(borderWidth),
          child: HydratedAxiAvatar(
            avatar: AvatarPresentation.avatar(
              label: chat.avatarLabel,
              colorSeed: chat.avatarColorSeed,
              avatar: Avatar.tryParse(path: avatarImagePath, hash: null),
              loading: false,
            ),
            size: recipientAvatarSize - (borderWidth * 2),
          ),
        ),
      ),
    );
  }
}

class _RecipientOverflowAvatar extends StatelessWidget {
  const _RecipientOverflowAvatar();

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final recipientAvatarSize = spacing.l;
    return SizedBox(
      width: recipientAvatarSize,
      height: recipientAvatarSize,
      child: Center(
        child: Text(
          l10n.commonEllipsis,
          style: context.textTheme.small
              .copyWith(
                fontWeight: FontWeight.w700,
                color: colors.mutedForeground,
                height: 1,
              )
              .apply(leadingDistribution: TextLeadingDistribution.even),
        ),
      ),
    );
  }
}

class _TypingIndicatorPill extends StatelessWidget {
  const _TypingIndicatorPill({
    required this.participants,
    required this.avatarPaths,
  });

  final List<String> participants;
  final Map<String, String> avatarPaths;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colorScheme.card,
        borderRadius: BorderRadius.circular(context.radii.pill),
        border: Border.fromBorderSide(context.borderSide),
      ),
      child: Padding(
        padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
        child: Row(
          mainAxisSize: .min,
          children: [
            if (participants.isNotEmpty) ...[
              Flexible(
                child: _TypingAvatarStrip(
                  participants: participants,
                  avatarPaths: avatarPaths,
                ),
              ),
              SizedBox(width: spacing.xs),
            ],
            const TypingIndicator(),
          ],
        ),
      ),
    );
  }
}

class _TypingAvatarStrip extends StatelessWidget {
  const _TypingAvatarStrip({
    required this.participants,
    required this.avatarPaths,
  });

  final List<String> participants;
  final Map<String, String> avatarPaths;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = context.spacing;
        final recipientAvatarSize = spacing.l;
        final recipientAvatarOverlap = spacing.s;
        final recipientOverflowGap = spacing.s;
        final maxWidth =
            constraints.hasBoundedWidth &&
                constraints.maxWidth.isFinite &&
                constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;
        final layout = _layoutTypingStrip(
          context: context,
          participants: participants,
          maxContentWidth: maxWidth,
        );
        final visible = layout.items;
        final overflowed = layout.overflowed;
        final children = <Widget>[];
        for (var i = 0; i < visible.length; i++) {
          final offset = i * (recipientAvatarSize - recipientAvatarOverlap);
          children.add(
            Positioned(
              left: offset,
              child: _TypingAvatar(
                jid: visible[i],
                avatarPath: avatarPaths[visible[i]],
              ),
            ),
          );
        }
        if (overflowed) {
          final offset = visible.isEmpty
              ? 0.0
              : visible.length *
                        (recipientAvatarSize - recipientAvatarOverlap) +
                    recipientOverflowGap;
          children.add(
            Positioned(left: offset, child: const _RecipientOverflowAvatar()),
          );
        }
        final baseWidth = layout.totalWidth;
        final totalWidth = overflowed
            ? baseWidth + recipientOverflowGap + recipientAvatarSize
            : math.max(baseWidth, recipientAvatarSize);
        return SizedBox(
          width: totalWidth,
          height: recipientAvatarSize,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }
}

class _TypingAvatar extends StatelessWidget {
  const _TypingAvatar({required this.jid, this.avatarPath});

  final String jid;
  final String? avatarPath;

  @override
  Widget build(BuildContext context) {
    final borderColor = context.colorScheme.card;
    final borderWidth = context.borderSide.width;
    final spacing = context.spacing;
    final recipientAvatarSize = spacing.l;
    final shape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, recipientAvatarSize),
    );
    return Container(
      width: recipientAvatarSize,
      height: recipientAvatarSize,
      padding: .all(borderWidth),
      decoration: ShapeDecoration(color: borderColor, shape: shape),
      child: HydratedAxiAvatar(
        avatar: AvatarPresentation.avatar(
          label: jid,
          colorSeed: jid,
          avatar: Avatar.tryParse(path: avatarPath, hash: null),
          loading: false,
        ),
        size: recipientAvatarSize - (borderWidth * 2),
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.data, this.onTap});

  final ReactionPreview data;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highlighted = data.reactedBySelf;
    final spacing = context.spacing;
    final chipPadding = EdgeInsets.symmetric(
      horizontal: 0.0,
      vertical: spacing.xxs,
    );
    final subscriptPadding = spacing.xs;
    final emojiStyle = reactionEmojiTextStyle(
      context,
      highlighted: highlighted,
    );
    final countStyle = reactionCountTextStyle(
      context,
      highlighted: highlighted,
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      child: Padding(
        padding: chipPadding,
        child: Row(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(data.emoji, style: emojiStyle),
            if (data.count > 1)
              Padding(
                padding: .only(left: subscriptPadding, top: spacing.xxs),
                child: Text(data.count.toString(), style: countStyle),
              ),
          ],
        ),
      ),
    );
  }
}

TextStyle reactionEmojiTextStyle(
  BuildContext context, {
  required bool highlighted,
}) {
  return context.textTheme.large.copyWith(
    fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
  );
}

TextStyle reactionCountTextStyle(
  BuildContext context, {
  required bool highlighted,
}) {
  final colors = context.colorScheme;
  return context.textTheme.small.copyWith(
    fontSize: (context.textTheme.small.fontSize ?? 10) * 0.9,
    color: highlighted ? colors.primary : colors.foreground,
    fontWeight: FontWeight.w600,
  );
}

class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final borderSide = context.borderSide;
    final line = Expanded(
      child: Container(height: borderSide.width, color: colors.destructive),
    );
    return Padding(
      padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
      child: Row(
        children: [
          line,
          SizedBox(width: spacing.s),
          Text(
            label,
            style: textTheme.muted.copyWith(color: colors.destructive),
          ),
          SizedBox(width: spacing.s),
          line,
        ],
      ),
    );
  }
}

class ChatReactionManager extends StatefulWidget {
  const ChatReactionManager({
    super.key,
    required this.reactions,
    required this.onToggle,
    required this.onAddCustom,
    this.disabled = false,
    this.disabledLoading = false,
    this.disabledMessage,
  });

  final List<ReactionPreview> reactions;
  final ValueChanged<String> onToggle;
  final VoidCallback onAddCustom;
  final bool disabled;
  final bool disabledLoading;
  final String? disabledMessage;

  @override
  State<ChatReactionManager> createState() => _ReactionManagerState();
}

class _ReactionManagerState extends State<ChatReactionManager> {
  late List<ReactionPreview> _sorted;
  int _signature = 0;

  @override
  void initState() {
    super.initState();
    _refreshSorted();
  }

  @override
  void didUpdateWidget(covariant ChatReactionManager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSignature = _reactionsSignature(widget.reactions);
    if (_signature != nextSignature) {
      _refreshSorted(signature: nextSignature);
    }
  }

  void _refreshSorted({int? signature}) {
    final nextSignature = signature ?? _reactionsSignature(widget.reactions);
    _signature = nextSignature;
    _sorted = widget.reactions.toList()
      ..sort((a, b) => b.count.compareTo(a.count));
  }

  int _reactionsSignature(List<ReactionPreview> reactions) {
    var hash = reactions.length;
    for (final reaction in reactions) {
      hash = Object.hash(
        hash,
        reaction.emoji,
        reaction.count,
        reaction.reactedBySelf,
      );
    }
    return hash;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final sorted = _sorted;
    final hasReactions = sorted.isNotEmpty;
    return AxiModalSurface(
      padding: .all(spacing.m),
      child: Column(
        crossAxisAlignment: .start,
        spacing: spacing.s,
        children: [
          if (widget.disabled)
            Row(
              children: [
                if (widget.disabledLoading) ...[
                  AxiProgressIndicator(color: colors.mutedForeground),
                  SizedBox(width: spacing.s),
                ],
                Expanded(
                  child: Text(
                    widget.disabledMessage ??
                        (widget.disabledLoading
                            ? context.l10n.chatMucReferencePending
                            : context.l10n.chatMucReferenceUnavailable),
                    style: textTheme.muted,
                  ),
                ),
              ],
            ),
          if (hasReactions)
            Wrap(
              spacing: spacing.s,
              runSpacing: spacing.s,
              children: [
                for (final reaction in sorted)
                  _ReactionManagerChip(
                    key: ValueKey(reaction.emoji),
                    data: reaction,
                    onToggle: widget.disabled
                        ? null
                        : () => widget.onToggle(reaction.emoji),
                  ),
              ],
            )
          else
            Text(
              context.l10n.chatReactionsNone,
              style: textTheme.small.copyWith(color: colors.mutedForeground),
            ),
          if (!widget.disabled)
            Text(
              hasReactions
                  ? context.l10n.chatReactionsPrompt
                  : context.l10n.chatReactionsPick,
              style: textTheme.muted,
            ),
          Wrap(
            spacing: spacing.s,
            runSpacing: spacing.s,
            children: [
              for (final emoji in _reactionQuickChoices)
                _ReactionQuickButton(
                  emoji: emoji,
                  onPressed: widget.disabled
                      ? null
                      : () => widget.onToggle(emoji),
                ),
              _ReactionAddButton(
                onPressed: widget.disabled ? null : widget.onAddCustom,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReactionManagerChip extends StatelessWidget {
  const _ReactionManagerChip({
    super.key,
    required this.data,
    required this.onToggle,
  });

  final ReactionPreview data;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return AxiTapBounce(
      child: Semantics(
        value: data.count.toString(),
        child: AxiButton.secondary(
          size: AxiButtonSize.sm,
          selected: data.reactedBySelf,
          semanticLabel: context.l10n.notificationReactionLabel(data.emoji),
          onPressed: onToggle,
          child: Row(
            mainAxisSize: .min,
            spacing: context.spacing.xs,
            children: [
              Text(data.emoji, style: context.textTheme.p),
              Text(data.count.toString(), style: context.textTheme.small),
              if (data.reactedBySelf)
                Icon(LucideIcons.minus, size: context.sizing.menuItemIconSize),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionQuickButton extends StatelessWidget {
  const _ReactionQuickButton({required this.emoji, required this.onPressed});

  final String emoji;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton.secondary(onPressed: onPressed, child: Text(emoji));
  }
}

class _ReactionAddButton extends StatelessWidget {
  const _ReactionAddButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton.outline(
      onPressed: onPressed,
      leading: Icon(LucideIcons.plus, size: context.sizing.menuItemIconSize),
      child: Text(context.l10n.chatReactionMore),
    );
  }
}

class _QuotedMessagePreview extends StatelessWidget {
  const _QuotedMessagePreview({
    super.key,
    required this.message,
    required this.attachmentPreviewText,
    required this.senderLabel,
    required this.alignRight,
    this.allowExpansion = false,
  });

  final Message message;
  final String? attachmentPreviewText;
  final String? senderLabel;
  final bool alignRight;
  final bool allowExpansion;

  @override
  Widget build(BuildContext context) {
    final senderLabelTrimmed = senderLabel?.trim();
    return Builder(
      builder: (context) {
        final text = previewTextForMessage(message);
        final previewText =
            text ??
            previewTextForMessage(
              message,
              attachmentPreviewFallback: attachmentPreviewText,
            ) ??
            context.l10n.chatQuotedNoContent;
        return ReplyingToPreviewText(
          senderLabel: senderLabelTrimmed,
          quoteText: previewText,
          alignRight: alignRight,
          expandable: allowExpansion && !message.isEmailBacked && text != null,
          textAlign:
              context.watch<SettingsCubit>().state.messageAlignment ==
                  MessageAlignment.left
              ? TextAlign.left
              : alignRight
              ? TextAlign.end
              : TextAlign.start,
        );
      },
    );
  }
}

class _ForwardedPreviewText extends StatelessWidget {
  const _ForwardedPreviewText({
    required this.senderLabel,
    required this.alignRight,
  });

  final String senderLabel;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final textAlign =
        context.watch<SettingsCubit>().state.messageAlignment ==
            MessageAlignment.left
        ? TextAlign.left
        : alignRight
        ? TextAlign.end
        : TextAlign.start;
    final colors = context.colorScheme;
    final baseStyle = context.textTheme.small;
    final prefixStyle = context.textTheme.sectionLabelM;
    final senderStyle = baseStyle.copyWith(
      color: colors.mutedForeground,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: context.l10n.chatForwardPrefix, style: prefixStyle),
          const TextSpan(text: ' '),
          TextSpan(text: senderLabel, style: senderStyle),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
    );
  }
}

class _ReplyPreviewBubbleColumn extends MultiChildRenderObjectWidget {
  const _ReplyPreviewBubbleColumn({
    required this.forwardedPreview,
    required this.quotedPreview,
    required this.senderLabel,
    required this.bubble,
    required this.previewMaxWidth,
    required this.spacing,
    required this.previewSpacing,
    required this.alignRight,
  });

  final Widget? forwardedPreview;
  final Widget? quotedPreview;
  final Widget? senderLabel;
  final Widget bubble;
  final double previewMaxWidth;
  final double spacing;
  final double previewSpacing;
  final bool alignRight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReplyPreviewBubbleColumn(
        previewMaxWidth: previewMaxWidth,
        spacing: spacing,
        previewSpacing: previewSpacing,
        hasForwardedPreview: forwardedPreview != null,
        hasQuotedPreview: quotedPreview != null,
        hasSenderLabel: senderLabel != null,
        alignRight: alignRight,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReplyPreviewBubbleColumn renderObject,
  ) {
    renderObject
      ..previewMaxWidth = previewMaxWidth
      ..spacing = spacing
      ..previewSpacing = previewSpacing
      ..hasForwardedPreview = forwardedPreview != null
      ..hasQuotedPreview = quotedPreview != null
      ..hasSenderLabel = senderLabel != null
      ..alignRight = alignRight;
  }

  @override
  List<Widget> get children => <Widget>[
    ?senderLabel,
    ?forwardedPreview,
    ?quotedPreview,
    bubble,
  ];
}

class _ReplyPreviewBubbleParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderReplyPreviewBubbleColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ReplyPreviewBubbleParentData>,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          _ReplyPreviewBubbleParentData
        > {
  _RenderReplyPreviewBubbleColumn({
    required double previewMaxWidth,
    required double spacing,
    required double previewSpacing,
    required bool hasForwardedPreview,
    required bool hasQuotedPreview,
    required bool hasSenderLabel,
    required bool alignRight,
  }) : _previewMaxWidth = previewMaxWidth,
       _spacing = spacing,
       _previewSpacing = previewSpacing,
       _hasForwardedPreview = hasForwardedPreview,
       _hasQuotedPreview = hasQuotedPreview,
       _hasSenderLabel = hasSenderLabel,
       _alignRight = alignRight;

  double _previewMaxWidth;
  double _spacing;
  double _previewSpacing;
  bool _hasForwardedPreview;
  bool _hasQuotedPreview;
  bool _hasSenderLabel;
  bool _alignRight;

  double get previewMaxWidth => _previewMaxWidth;

  set previewMaxWidth(double value) {
    if (_previewMaxWidth == value) return;
    _previewMaxWidth = value;
    markNeedsLayout();
  }

  double get spacing => _spacing;

  set spacing(double value) {
    if (_spacing == value) return;
    _spacing = value;
    markNeedsLayout();
  }

  double get previewSpacing => _previewSpacing;

  set previewSpacing(double value) {
    if (_previewSpacing == value) return;
    _previewSpacing = value;
    markNeedsLayout();
  }

  bool get hasForwardedPreview => _hasForwardedPreview;

  set hasForwardedPreview(bool value) {
    if (_hasForwardedPreview == value) return;
    _hasForwardedPreview = value;
    markNeedsLayout();
  }

  bool get hasQuotedPreview => _hasQuotedPreview;

  set hasQuotedPreview(bool value) {
    if (_hasQuotedPreview == value) return;
    _hasQuotedPreview = value;
    markNeedsLayout();
  }

  bool get hasSenderLabel => _hasSenderLabel;

  set hasSenderLabel(bool value) {
    if (_hasSenderLabel == value) return;
    _hasSenderLabel = value;
    markNeedsLayout();
  }

  bool get alignRight => _alignRight;

  set alignRight(bool value) {
    if (_alignRight == value) return;
    _alignRight = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ReplyPreviewBubbleParentData) {
      child.parentData = _ReplyPreviewBubbleParentData();
    }
  }

  @override
  void performLayout() {
    final senderLabelChild = hasSenderLabel ? firstChild : null;
    final forwardedPreviewChild = hasForwardedPreview
        ? (hasSenderLabel ? childAfter(senderLabelChild!) : firstChild)
        : null;
    final quotedPreviewChild = hasQuotedPreview
        ? (hasForwardedPreview
              ? childAfter(forwardedPreviewChild!)
              : (hasSenderLabel ? childAfter(senderLabelChild!) : firstChild))
        : null;
    final bubbleChild = lastChild;
    if (bubbleChild == null) {
      size = constraints.smallest;
      return;
    }
    bubbleChild.layout(constraints.loosen(), parentUsesSize: true);
    final bubbleSize = bubbleChild.size;
    final bubbleWidth = bubbleSize.width;
    var forwardedPreviewHeight = 0.0;
    var forwardedPreviewWidth = 0.0;
    var quotedPreviewHeight = 0.0;
    var quotedPreviewWidth = 0.0;
    var senderLabelHeight = 0.0;
    var senderLabelWidth = 0.0;
    if (senderLabelChild != null) {
      senderLabelChild.layout(constraints.loosen(), parentUsesSize: true);
      senderLabelHeight = senderLabelChild.size.height;
      senderLabelWidth = senderLabelChild.size.width;
    }
    var layoutWidth = bubbleWidth;
    final effectivePreviewMaxWidth = constraints.hasBoundedWidth
        ? math.min(previewMaxWidth, constraints.maxWidth)
        : previewMaxWidth;
    if (forwardedPreviewChild != null) {
      forwardedPreviewChild.layout(
        BoxConstraints(maxWidth: effectivePreviewMaxWidth),
        parentUsesSize: true,
      );
      forwardedPreviewWidth = forwardedPreviewChild.size.width;
      forwardedPreviewHeight = forwardedPreviewChild.size.height;
      layoutWidth = math.max(layoutWidth, forwardedPreviewWidth);
    }
    if (quotedPreviewChild != null) {
      quotedPreviewChild.layout(
        BoxConstraints(maxWidth: effectivePreviewMaxWidth),
        parentUsesSize: true,
      );
      quotedPreviewWidth = quotedPreviewChild.size.width;
      quotedPreviewHeight = quotedPreviewChild.size.height;
      layoutWidth = math.max(layoutWidth, quotedPreviewWidth);
    }
    final bubbleOffsetX = alignRight ? layoutWidth - bubbleWidth : 0.0;
    if (senderLabelChild != null) {
      final senderLabelParentData =
          senderLabelChild.parentData as _ReplyPreviewBubbleParentData;
      senderLabelParentData.offset = Offset(
        alignRight ? bubbleOffsetX + bubbleWidth - senderLabelWidth : 0,
        0,
      );
    }
    var currentY = senderLabelHeight;
    if (forwardedPreviewChild != null) {
      final forwardedPreviewParentData =
          forwardedPreviewChild.parentData as _ReplyPreviewBubbleParentData;
      forwardedPreviewParentData.offset = Offset(
        alignRight ? layoutWidth - forwardedPreviewWidth : 0,
        currentY,
      );
      currentY += forwardedPreviewHeight;
      currentY += quotedPreviewChild != null ? previewSpacing : spacing;
    }
    if (quotedPreviewChild != null) {
      final quotedPreviewParentData =
          quotedPreviewChild.parentData as _ReplyPreviewBubbleParentData;
      quotedPreviewParentData.offset = Offset(
        alignRight ? layoutWidth - quotedPreviewWidth : 0,
        currentY,
      );
      currentY += quotedPreviewHeight + spacing;
    }
    final bubbleParentData =
        bubbleChild.parentData as _ReplyPreviewBubbleParentData;
    bubbleParentData.offset = Offset(bubbleOffsetX, currentY);
    size = constraints.constrain(
      Size(layoutWidth, bubbleSize.height + currentY),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _MessageArrivalAnimator extends StatefulWidget {
  const _MessageArrivalAnimator({
    super.key,
    required this.messageId,
    required this.takeMessageArrival,
    required this.alignRight,
    required this.child,
  });

  final String messageId;
  final bool Function(String messageId) takeMessageArrival;
  final bool alignRight;
  final Widget child;

  @override
  State<_MessageArrivalAnimator> createState() =>
      _MessageArrivalAnimatorState();
}

class _MessageArrivalAnimatorState extends State<_MessageArrivalAnimator>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _controller;
    if (controller != null) {
      if (controller.isAnimating &&
          (context.reduceOrnamentalMotion ||
              !TickerMode.valuesOf(context).enabled)) {
        controller.value = controller.upperBound;
      }
      return;
    }
    if (widget.takeMessageArrival(widget.messageId) &&
        !context.reduceOrnamentalMotion &&
        TickerMode.valuesOf(context).enabled) {
      _controller = AnimationController(
        vsync: this,
        duration: baseAnimationDuration,
      )..forward();
    }
  }

  @override
  void didUpdateWidget(_MessageArrivalAnimator oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (controller != null && widget.alignRight != oldWidget.alignRight) {
      controller.value = controller.upperBound;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;

    final progress = controller.drive(CurveTween(curve: Curves.easeOutCubic));
    final offset = context.motion.messageArrivalSlideOffset;
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: widget.alignRight ? offset : -offset,
          end: Offset.zero,
        ).animate(progress),
        child: widget.child,
      ),
    );
  }
}
