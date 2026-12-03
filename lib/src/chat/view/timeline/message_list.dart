// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

class ChatReadingEntryScope extends StatefulWidget {
  const ChatReadingEntryScope({super.key, required this.child});

  final Widget child;

  static void request(
    BuildContext context, {
    required String chatId,
    required FocusNode origin,
  }) {
    context
        .getInheritedWidgetOfExactType<_ChatReadingEntryRegistry>()
        ?.state
        .request(chatId, origin);
  }

  @override
  State<ChatReadingEntryScope> createState() => _ChatReadingEntryScopeState();
}

class _ChatReadingEntryScopeState extends State<ChatReadingEntryScope> {
  final _targets =
      <String, ({Object owner, AxiCollectionFocusController controller})>{};
  ({String chatId, Object token, FocusNode origin})? _pending;
  Object? _applying;

  void request(String chatId, FocusNode origin) {
    if (chatId.isEmpty || !origin.canRequestFocus) return;
    _clearPending();
    origin.requestFocus();
    _pending = (chatId: chatId, token: Object(), origin: origin);
    origin.addListener(_originFocusChanged);
    unawaited(_fulfill());
  }

  void _clearPending() {
    _pending?.origin.removeListener(_originFocusChanged);
    _pending = null;
  }

  void _originFocusChanged() {
    final request = _pending;
    if (request == null || _applying == request.token) return;
    if (request.origin.focusedControlInTree != request.origin) _clearPending();
  }

  void register(
    String chatId,
    Object owner,
    AxiCollectionFocusController controller,
  ) {
    _targets[chatId] = (owner: owner, controller: controller);
    unawaited(_fulfill());
  }

  void unregister(String chatId, Object owner) {
    if (_targets[chatId]?.owner == owner) _targets.remove(chatId);
  }

  Future<void> _fulfill() async {
    final request = _pending;
    if (request == null || _applying == request.token) return;
    final target = _targets[request.chatId];
    if (target == null || !target.controller.isAttached) return;
    if (request.origin.context == null ||
        request.origin.focusedControlInTree != request.origin) {
      _clearPending();
      return;
    }
    _applying = request.token;
    try {
      await target.controller.focusCurrent();
    } finally {
      if (_pending?.token == request.token) _clearPending();
      if (_applying == request.token) _applying = null;
    }
  }

  @override
  void dispose() {
    _clearPending();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ChatReadingEntryRegistry(state: this, child: widget.child);
}

class _ChatReadingEntryRegistry extends InheritedWidget {
  const _ChatReadingEntryRegistry({required this.state, required super.child});

  final _ChatReadingEntryScopeState state;

  @override
  bool updateShouldNotify(_ChatReadingEntryRegistry oldWidget) =>
      state != oldWidget.state;
}

class _ChatReadingTarget extends StatefulWidget {
  const _ChatReadingTarget({
    required this.chatId,
    required this.controller,
    required this.child,
  });

  final String? chatId;
  final AxiCollectionFocusController controller;
  final Widget child;

  @override
  State<_ChatReadingTarget> createState() => _ChatReadingTargetState();
}

class _ChatReadingTargetState extends State<_ChatReadingTarget> {
  final Object _owner = Object();
  _ChatReadingEntryScopeState? _scope;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_register);
  }

  void _register() {
    final chatId = widget.chatId;
    if (chatId != null) _scope?.register(chatId, _owner, widget.controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final previous = _scope;
    _scope = context
        .dependOnInheritedWidgetOfExactType<_ChatReadingEntryRegistry>()
        ?.state;
    final chatId = widget.chatId;
    if (chatId != null && previous != _scope) {
      previous?.unregister(chatId, _owner);
    }
    _register();
  }

  @override
  void didUpdateWidget(covariant _ChatReadingTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatId != widget.chatId && oldWidget.chatId != null) {
      _scope?.unregister(oldWidget.chatId!, _owner);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_register);
      widget.controller.addListener(_register);
    }
    _register();
  }

  @override
  void deactivate() {
    final chatId = widget.chatId;
    if (chatId != null) _scope?.unregister(chatId, _owner);
    super.deactivate();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_register);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ChatHistoryScope extends InheritedWidget {
  const _ChatHistoryScope({
    required this.controller,
    required this.revealItem,
    required this.onEnterItem,
    required this.isSeeking,
    required this.onWriteRequested,
    required super.child,
    this.chatId,
    this.onTimelineScrollSettled,
  });

  final AxiCollectionFocusController controller;
  final Future<bool> Function(Object) revealItem;
  final ValueChanged<String> onEnterItem;
  final bool Function() isSeeking;
  final VoidCallback? onWriteRequested;
  final VoidCallback? onTimelineScrollSettled;
  final String? chatId;

  static _ChatHistoryScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ChatHistoryScope>();

  @override
  bool updateShouldNotify(_ChatHistoryScope oldWidget) =>
      oldWidget.controller != controller ||
      oldWidget.chatId != chatId ||
      oldWidget.revealItem != revealItem ||
      oldWidget.onEnterItem != onEnterItem ||
      oldWidget.isSeeking != isSeeking ||
      oldWidget.onWriteRequested != onWriteRequested ||
      oldWidget.onTimelineScrollSettled != onTimelineScrollSettled;
}

bool _isKeyboardHistoryItem(ChatTimelineItem item) =>
    item is ChatTimelineMessageItem || item is ChatTimelineRelatedHistoryItem;

class _ChatHistoryFocusScope extends InheritedWidget {
  const _ChatHistoryFocusScope({
    required this.highlighted,
    required super.child,
  });

  final bool highlighted;

  static bool highlightedOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ChatHistoryFocusScope>()
          ?.highlighted ??
      false;

  @override
  bool updateShouldNotify(_ChatHistoryFocusScope oldWidget) =>
      highlighted != oldWidget.highlighted;
}

class _ChatHistoryRow extends StatefulWidget {
  const _ChatHistoryRow({
    required this.item,
    required this.visualOrder,
    required this.child,
  });

  final ChatTimelineItem item;
  final int visualOrder;
  final Widget child;

  @override
  State<_ChatHistoryRow> createState() => _ChatHistoryRowState();
}

class _ChatHistoryRowState extends State<_ChatHistoryRow> {
  bool _readingContent = false;
  final _contentFocusNode = FocusNode(
    debugLabel: 'Readable message content',
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _contentFocusNode.addListener(_contentFocusChanged);
    FocusManager.instance.addHighlightModeListener(_highlightModeChanged);
  }

  void _highlightModeChanged(FocusHighlightMode mode) => setState(() {});

  void _contentFocusChanged() => setState(() {
    if (!_contentFocusNode.hasFocus) _readingContent = false;
  });

  void _enterContent() {
    _ChatHistoryScope.maybeOf(context)?.onEnterItem(widget.item.id);
    setState(() => _readingContent = true);
    _contentFocusNode.requestFocus();
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlightModeChanged);
    _contentFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: OrdinalSortKey(widget.visualOrder.toDouble()),
      child: AxiCollectionItem(
        itemKey: widget.item.id,
        traverseChildren: _contentFocusNode.hasFocus,
        builder: (context, rowNode) => Focus(
          focusNode: rowNode,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            if (node.hasPrimaryFocus &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
              _enterContent();
              return KeyEventResult.handled;
            }
            if (!node.hasPrimaryFocus &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              node.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: AnimatedBuilder(
            animation: rowNode,
            builder: (context, child) => _ChatHistoryFocusScope(
              highlighted:
                  rowNode.hasPrimaryFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional,
              child: child!,
            ),
            child: Semantics(
              onTap: _enterContent,
              hint: context.l10n.chatHistoryEnterMessage,
              child: Focus(
                focusNode: _contentFocusNode,
                includeSemantics: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    widget.child,
                    if (_readingContent && _contentFocusNode.hasFocus)
                      AxiButton.ghost(
                        size: AxiButtonSize.sm,
                        onPressed: rowNode.requestFocus,
                        child: Text(context.l10n.chatHistoryReturnToMessage),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatMessageList extends StatefulWidget {
  const _ChatMessageList({
    required this.items,
    required this.itemBuilder,
    required this.messageListOptions,
    required this.scrollToBottomOptions,
    required this.onRenderedMessagesChanged,
    required this.renderedMessagesHydrationKey,
    required this.onTimelineItemMounted,
    required this.onTimelineItemUnmounted,
    required this.onUserScrollIntent,
    required this.isLoadingEarlier,
    this.initialItemKey,
    this.readOnly = false,
    this.showSearchResults = false,
  });

  final List<ChatTimelineItem> items;
  final Widget Function(
    ChatTimelineItem item,
    ChatTimelineItem? previous,
    ChatTimelineItem? next,
    int visualOrder,
  )
  itemBuilder;
  final MessageListOptions messageListOptions;
  final ScrollToBottomOptions scrollToBottomOptions;
  final ValueChanged<List<Message>> onRenderedMessagesChanged;
  final Object? renderedMessagesHydrationKey;
  final ValueChanged<String> onTimelineItemMounted;
  final ValueChanged<String> onTimelineItemUnmounted;
  final VoidCallback onUserScrollIntent;
  final bool isLoadingEarlier;
  final Object? initialItemKey;
  final bool readOnly;
  final bool showSearchResults;

  @override
  State<_ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListRow extends StatefulWidget {
  const _ChatMessageListRow({
    required this.item,
    required this.previousItem,
    required this.nextItem,
    required this.visualOrder,
    required this.itemBuilder,
    required this.messageListOptions,
    required this.onTimelineItemMounted,
    required this.onTimelineItemUnmounted,
    required this.onMessageRowMounted,
    required this.onMessageRowUnmounted,
  });

  final ChatTimelineItem item;
  final ChatTimelineItem? previousItem;
  final ChatTimelineItem? nextItem;
  final int visualOrder;
  final Widget Function(
    ChatTimelineItem item,
    ChatTimelineItem? previous,
    ChatTimelineItem? next,
    int visualOrder,
  )
  itemBuilder;
  final MessageListOptions messageListOptions;
  final ValueChanged<String> onTimelineItemMounted;
  final ValueChanged<String> onTimelineItemUnmounted;
  final ValueChanged<ChatTimelineMessageItem> onMessageRowMounted;
  final ValueChanged<ChatTimelineMessageItem> onMessageRowUnmounted;

  @override
  State<_ChatMessageListRow> createState() => _ChatMessageListRowState();
}

class _ChatMessageListRowState extends State<_ChatMessageListRow> {
  ChatTimelineMessageItem? get _messageItem {
    final item = widget.item;
    return item is ChatTimelineMessageItem ? item : null;
  }

  @override
  void initState() {
    super.initState();
    widget.onTimelineItemMounted(widget.item.id);
    final item = _messageItem;
    if (item != null) {
      widget.onMessageRowMounted(item);
    }
  }

  @override
  void didUpdateWidget(covariant _ChatMessageListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItem = oldWidget.item;
    if (oldItem.id != widget.item.id) {
      oldWidget.onTimelineItemUnmounted(oldItem.id);
      widget.onTimelineItemMounted(widget.item.id);
    }
    final oldMessageItem = oldItem is ChatTimelineMessageItem ? oldItem : null;
    final oldMessage = oldMessageItem?.messageModel;
    final messageItem = _messageItem;
    final message = messageItem?.messageModel;
    final oldMessageKey = oldMessage == null
        ? null
        : _renderedMessageKey(oldMessage);
    final messageKey = message == null ? null : _renderedMessageKey(message);
    if (oldMessageKey == messageKey) {
      if (messageItem != null) {
        widget.onMessageRowMounted(messageItem);
      }
      return;
    }
    if (oldMessageItem != null) {
      oldWidget.onMessageRowUnmounted(oldMessageItem);
    }
    if (messageItem != null) {
      widget.onMessageRowMounted(messageItem);
    }
  }

  @override
  void dispose() {
    widget.onTimelineItemUnmounted(widget.item.id);
    final item = _messageItem;
    if (item != null) {
      widget.onMessageRowUnmounted(item);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAfterDateSeparator = _shouldShowChatTimelineDateSeparator(
      widget.previousItem,
      widget.item,
      widget.messageListOptions,
    );
    return Column(
      children: [
        if (isAfterDateSeparator)
          widget.messageListOptions.dateSeparatorBuilder != null
              ? widget.messageListOptions.dateSeparatorBuilder!(
                  widget.item.createdAt,
                )
              : DefaultDateSeparator(
                  date: widget.item.createdAt,
                  messageListOptions: widget.messageListOptions,
                ),
        widget.itemBuilder(
          widget.item,
          widget.previousItem,
          widget.nextItem,
          widget.visualOrder,
        ),
      ],
    );
  }
}

class _ChatMessageListState extends State<_ChatMessageList> {
  bool _scrollToBottomVisible = false;
  bool _userScrolled = false;
  bool _renderedMessagesNotificationScheduled = false;
  bool _renderedMessagesNotificationForced = false;
  int? _viewportFillLoadEarlierStartingCount;
  bool _viewportFillLoadEarlierScheduled = false;
  bool _loadEarlierEdgePinScheduled = false;
  late final ScrollController _scrollController;
  final Map<String, ChatTimelineMessageItem> _renderedMessagesById = {};
  List<String> _lastRenderedMessageIds = const <String>[];

  @override
  void initState() {
    super.initState();
    final controller =
        widget.messageListOptions.scrollController ?? ScrollController();
    _scrollController = controller..addListener(_handleScroll);
    _scheduleViewportFillLoadEarlier();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    if (widget.messageListOptions.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ChatMessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSearchResults != widget.showSearchResults) {
      _scrollToBottomVisible = false;
      _userScrolled = false;
    }
    if (oldWidget.renderedMessagesHydrationKey !=
        widget.renderedMessagesHydrationKey) {
      _scheduleRenderedMessagesChanged(force: true);
    }
    if (oldWidget.items.length != widget.items.length) {
      _viewportFillLoadEarlierStartingCount = null;
      _scheduleViewportFillLoadEarlier();
    } else if (oldWidget.messageListOptions.onLoadEarlier !=
        widget.messageListOptions.onLoadEarlier) {
      _scheduleViewportFillLoadEarlier();
    }
    if (!oldWidget.isLoadingEarlier &&
        widget.isLoadingEarlier &&
        _scrollController.hasClients &&
        _isAtLoadEarlierEdge(_scrollController.position)) {
      _scheduleLoadEarlierEdgePin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final itemBuilder = widget.itemBuilder;
    final messageListOptions = widget.messageListOptions;
    final scrollToBottomOptions = widget.scrollToBottomOptions;
    final shouldShowLoadEarlierSpinner = widget.isLoadingEarlier;
    final history = _ChatHistoryScope.maybeOf(context);
    final collection = AxiCollectionFocus(
      controller: history?.controller,
      itemKeys: [
        for (final item in widget.showSearchResults ? items : items.reversed)
          if (_isKeyboardHistoryItem(item)) item.id,
      ],
      initialItemKey: widget.initialItemKey,
      revealItem: history?.revealItem,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: _handleScrollMetrics,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _handleScrollNotification,
                    child:
                        NotificationListener<
                          EmailHtmlEmbeddedScrollIntentNotification
                        >(
                          onNotification: _handleEmailHtmlEmbeddedScrollIntent,
                          child: Listener(
                            onPointerSignal: _handlePointerSignal,
                            child: ListView.builder(
                              key: widget.showSearchResults
                                  ? const PageStorageKey('chat-search-results')
                                  : PageStorageKey((
                                      'chat-timeline',
                                      history?.chatId,
                                    )),
                              addSemanticIndexes: false,
                              findChildIndexCallback: (key) {
                                if (key is! ValueKey<String>) return null;
                                final index = items.indexWhere(
                                  (item) => item.id == key.value,
                                );
                                return index < 0 ? null : index;
                              },
                              scrollCacheExtent:
                                  const ScrollCacheExtent.viewport(3),
                              physics: messageListOptions.scrollPhysics,
                              padding: EdgeInsets.zero,
                              controller: _scrollController,
                              reverse: !widget.showSearchResults,
                              itemCount:
                                  items.length +
                                  (shouldShowLoadEarlierSpinner ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == items.length) {
                                  return messageListOptions
                                          .loadEarlierBuilder ??
                                      Padding(
                                        padding: EdgeInsets.all(
                                          context.spacing.m,
                                        ),
                                        child: const Center(
                                          child: AxiProgressIndicator(),
                                        ),
                                      );
                                }
                                final ChatTimelineItem? previousItem =
                                    index < items.length - 1
                                    ? items[index + 1]
                                    : null;
                                final ChatTimelineItem? nextItem = index > 0
                                    ? items[index - 1]
                                    : null;
                                final visualOrder = widget.showSearchResults
                                    ? index + 1
                                    : items.length - index;
                                final row = _ChatMessageListRow(
                                  item: items[index],
                                  previousItem: widget.showSearchResults
                                      ? nextItem
                                      : previousItem,
                                  nextItem: widget.showSearchResults
                                      ? previousItem
                                      : nextItem,
                                  visualOrder: visualOrder,
                                  itemBuilder: itemBuilder,
                                  messageListOptions: messageListOptions,
                                  onTimelineItemMounted:
                                      widget.onTimelineItemMounted,
                                  onTimelineItemUnmounted:
                                      widget.onTimelineItemUnmounted,
                                  onMessageRowMounted: _handleMessageRowMounted,
                                  onMessageRowUnmounted:
                                      _handleMessageRowUnmounted,
                                );
                                return RepaintBoundary(
                                  key: ValueKey<String>(items[index].id),
                                  child: _isKeyboardHistoryItem(items[index])
                                      ? _ChatHistoryRow(
                                          item: items[index],
                                          visualOrder: visualOrder,
                                          child: row,
                                        )
                                      : Semantics(
                                          container: true,
                                          sortKey: OrdinalSortKey(
                                            visualOrder.toDouble(),
                                          ),
                                          child: row,
                                        ),
                                );
                              },
                            ),
                          ),
                        ),
                  ),
                ),
              ),
              if (messageListOptions.chatFooterBuilder != null)
                messageListOptions.chatFooterBuilder!,
            ],
          ),
          if (!widget.showSearchResults &&
              !scrollToBottomOptions.disabled &&
              _scrollToBottomVisible)
            scrollToBottomOptions.scrollToBottomBuilder != null
                ? scrollToBottomOptions.scrollToBottomBuilder!(
                    _scrollController,
                  )
                : DefaultScrollToBottom(
                    scrollController: _scrollController,
                    onScrollToBottomPress: () {
                      _userScrolled = true;
                      widget.onUserScrollIntent();
                    },
                    readOnly: widget.readOnly,
                    backgroundColor: context.colorScheme.background,
                    textColor: context.colorScheme.primary,
                    left: null,
                    right: null,
                  ),
        ],
      ),
    );
    return history == null
        ? collection
        : _ChatReadingTarget(
            chatId: history.chatId,
            controller: history.controller,
            child: collection,
          );
  }

  void _handleScroll() {
    if (widget.showSearchResults || !_scrollController.hasClients) return;
    _loadEarlierIfNeeded(fillViewport: false);
    _updateScrollToBottom(_scrollController.position);
  }

  bool _handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0 && !widget.showSearchResults) {
      _updateScrollToBottom(notification.metrics);
    }
    return false;
  }

  void _updateScrollToBottom(ScrollMetrics metrics) {
    const double scrollToBottomThreshold = 200.0;
    if (metrics.extentBefore > scrollToBottomThreshold) {
      _showScrollToBottom();
    } else {
      _hideScrollToBottom();
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      widget.onUserScrollIntent();
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      widget.onUserScrollIntent();
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      widget.onUserScrollIntent();
    }
    if (notification.depth == 0 && !widget.showSearchResults) {
      if (notification is UserScrollNotification &&
          notification.direction != ScrollDirection.idle) {
        _userScrolled = true;
      } else if (notification is ScrollEndNotification) {
        if (_userScrolled) {
          _ChatHistoryScope.maybeOf(context)?.onTimelineScrollSettled?.call();
        }
        _userScrolled = false;
      }
    }
    if (notification is ScrollUpdateNotification ||
        notification is OverscrollNotification ||
        notification is ScrollEndNotification) {
      if (_isAtLoadEarlierEdge(notification.metrics)) {
        _loadEarlierIfNeeded(
          fillViewport: false,
          metrics: notification.metrics,
        );
      }
    }
    return false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      widget.onUserScrollIntent();
    }
  }

  bool _handleEmailHtmlEmbeddedScrollIntent(
    EmailHtmlEmbeddedScrollIntentNotification notification,
  ) {
    widget.onUserScrollIntent();
    return false;
  }

  void _scheduleViewportFillLoadEarlier() {
    if (_viewportFillLoadEarlierScheduled) {
      return;
    }
    _viewportFillLoadEarlierScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewportFillLoadEarlierScheduled = false;
      if (!mounted) {
        return;
      }
      _loadEarlierIfNeeded(fillViewport: true);
    });
  }

  void _scheduleLoadEarlierEdgePin() {
    if (_loadEarlierEdgePinScheduled) {
      return;
    }
    _loadEarlierEdgePinScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadEarlierEdgePinScheduled = false;
      if (!mounted ||
          !widget.isLoadingEarlier ||
          !_scrollController.hasClients) {
        return;
      }
      final position = _scrollController.position;
      final maxScrollExtent = position.maxScrollExtent;
      if ((maxScrollExtent - position.pixels).abs() <=
          precisionErrorTolerance) {
        return;
      }
      _scrollController.jumpTo(maxScrollExtent);
    });
  }

  bool _isAtLoadEarlierEdge(ScrollMetrics metrics) {
    return metrics.extentAfter <= precisionErrorTolerance;
  }

  bool _loadEarlierIfNeeded({
    required bool fillViewport,
    ScrollMetrics? metrics,
  }) {
    if (_ChatHistoryScope.maybeOf(context)?.isSeeking() == true ||
        !_scrollController.hasClients ||
        widget.messageListOptions.onLoadEarlier == null ||
        widget.isLoadingEarlier) {
      return false;
    }
    final position = _scrollController.position;
    final effectiveMetrics = metrics ?? position;
    if (fillViewport) {
      if (position.outOfRange) {
        return false;
      }
      if (position.maxScrollExtent > 0) {
        return false;
      }
      if (_viewportFillLoadEarlierStartingCount == widget.items.length) {
        return false;
      }
      _viewportFillLoadEarlierStartingCount = widget.items.length;
    } else if (!_isAtLoadEarlierEdge(effectiveMetrics)) {
      return false;
    }
    unawaited(widget.messageListOptions.onLoadEarlier!());
    return true;
  }

  void _handleMessageRowMounted(ChatTimelineMessageItem item) {
    _renderedMessagesById[_renderedMessageKey(item.messageModel)] = item;
    _scheduleRenderedMessagesChanged();
  }

  void _handleMessageRowUnmounted(ChatTimelineMessageItem item) {
    _renderedMessagesById.remove(_renderedMessageKey(item.messageModel));
    _scheduleRenderedMessagesChanged();
  }

  void _scheduleRenderedMessagesChanged({bool force = false}) {
    if (force) {
      _renderedMessagesNotificationForced = true;
    }
    if (_renderedMessagesNotificationScheduled) {
      return;
    }
    _renderedMessagesNotificationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final forced = _renderedMessagesNotificationForced;
      _renderedMessagesNotificationScheduled = false;
      _renderedMessagesNotificationForced = false;
      if (!mounted) {
        return;
      }
      final renderedEntries = _renderedMessagesById.entries.toList(
        growable: false,
      )..sort((left, right) => left.key.compareTo(right.key));
      final messageIds = renderedEntries
          .map((entry) => _renderedMessageHydrationSignature(entry.value))
          .toList(growable: false);
      if (!forced && listEquals(messageIds, _lastRenderedMessageIds)) {
        return;
      }
      _lastRenderedMessageIds = messageIds;
      widget.onRenderedMessagesChanged(
        List<Message>.unmodifiable(
          renderedEntries.expand((entry) {
            final meetingEmail = entry.value.meetingEmail;
            return meetingEmail == null
                ? [entry.value.messageModel]
                : meetingEmail.messages;
          }),
        ),
      );
    });
  }

  void _showScrollToBottom() {
    if (_scrollToBottomVisible) return;
    setState(() {
      _scrollToBottomVisible = true;
    });
  }

  void _hideScrollToBottom() {
    if (!_scrollToBottomVisible) return;
    setState(() {
      _scrollToBottomVisible = false;
    });
  }
}

String _renderedMessageKey(Message message) {
  return '${message.chatId}\n${message.stanzaID}';
}

String _renderedMessageHydrationSignature(ChatTimelineMessageItem item) {
  final message = item.messageModel;
  return [
    _renderedMessageKey(message),
    message.deltaMsgId ?? '',
    message.displayed ? 1 : 0,
    message.rfc822BodyStatus.index,
    message.body?.hashCode ?? '',
    message.htmlBody?.hashCode ?? '',
    message.subject?.hashCode ?? '',
    message.fileMetadataID ?? '',
    item.attachmentIds.join('\u0000'),
  ].join('\n');
}

@visibleForTesting
Widget debugChatMessageListForTesting({
  required List<ChatTimelineItem> items,
  required Widget Function(
    ChatTimelineItem item,
    ChatTimelineItem? previous,
    ChatTimelineItem? next,
  )
  itemBuilder,
  required MessageListOptions messageListOptions,
  required ScrollToBottomOptions scrollToBottomOptions,
  required ValueChanged<List<Message>> onRenderedMessagesChanged,
  Object? renderedMessagesHydrationKey,
  AxiCollectionFocusController? historyController,
  String? chatId,
  Object? initialItemKey,
  ValueChanged<String>? onEnterItem,
  bool isLoadingEarlier = false,
  bool readOnly = false,
}) {
  final list = _ChatMessageList(
    items: items,
    initialItemKey: initialItemKey,
    itemBuilder: (item, previous, next, _) => itemBuilder(item, previous, next),
    messageListOptions: messageListOptions,
    scrollToBottomOptions: scrollToBottomOptions,
    onRenderedMessagesChanged: onRenderedMessagesChanged,
    renderedMessagesHydrationKey: renderedMessagesHydrationKey,
    onTimelineItemMounted: (_) {},
    onTimelineItemUnmounted: (_) {},
    onUserScrollIntent: () {},
    isLoadingEarlier: isLoadingEarlier,
    readOnly: readOnly,
  );
  if (historyController == null) return list;
  return _ChatHistoryScope(
    chatId: chatId,
    controller: historyController,
    revealItem: (key) async {
      final itemContext = historyController.itemContext(key);
      if (itemContext == null || !itemContext.mounted) return false;
      await Scrollable.ensureVisible(itemContext);
      return true;
    },
    onEnterItem: onEnterItem ?? (_) {},
    isSeeking: () => false,
    onWriteRequested: null,
    child: list,
  );
}

bool _shouldShowChatTimelineDateSeparator(
  ChatTimelineItem? previousItem,
  ChatTimelineItem item,
  MessageListOptions messageListOptions,
) {
  if (!messageListOptions.showDateSeparator) {
    return false;
  }
  if (previousItem == null) {
    return true;
  }
  switch (messageListOptions.separatorFrequency) {
    case SeparatorFrequency.days:
      final previousDate = DateTime(
        previousItem.createdAt.year,
        previousItem.createdAt.month,
        previousItem.createdAt.day,
      );
      final messageDate = DateTime(
        item.createdAt.year,
        item.createdAt.month,
        item.createdAt.day,
      );
      return previousDate.difference(messageDate).inDays.abs() > 0;
    case SeparatorFrequency.hours:
      final previousDate = DateTime(
        previousItem.createdAt.year,
        previousItem.createdAt.month,
        previousItem.createdAt.day,
        previousItem.createdAt.hour,
      );
      final messageDate = DateTime(
        item.createdAt.year,
        item.createdAt.month,
        item.createdAt.day,
        item.createdAt.hour,
      );
      return previousDate.difference(messageDate).inHours.abs() > 0;
  }
}
