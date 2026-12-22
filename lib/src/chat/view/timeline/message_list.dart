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
      <
        String,
        ({Object owner, AxiCollectionFocusController controller, bool visible})
      >{};
  ({String chatId, Object token, FocusNode origin, bool preserveViewport})?
  _pending;
  Object? _applying;

  void _leaveHistory(PointerEvent event) {
    if (defaultTargetPlatform.isMobile) return;
    _clearPending();
    for (final target in _targets.values) {
      final history = target.controller;
      history.cancelPendingReveal();
      if (history.hasFocus && history.hasPrimaryFocus) {
        FocusManager.instance.primaryFocus?.unfocus();
      }
    }
  }

  void request(String chatId, FocusNode origin) {
    if (chatId.isEmpty || !origin.canRequestFocus) {
      return;
    }
    _clearPending();
    origin.requestFocus();
    _pending = (
      chatId: chatId,
      token: Object(),
      origin: origin,
      preserveViewport: _targets[chatId]?.visible == false,
    );
    origin.addListener(_originFocusChanged);
    unawaited(_fulfill());
  }

  void _clearPending() {
    _pending?.origin.removeListener(_originFocusChanged);
    _pending = null;
  }

  void _originFocusChanged() {
    final request = _pending;
    if (request == null || _applying == request.token) {
      return;
    }
    if (request.origin.focusedControlInTree != request.origin) _clearPending();
  }

  void register(
    String chatId,
    Object owner,
    AxiCollectionFocusController controller, {
    required bool visible,
  }) {
    _targets[chatId] = (owner: owner, controller: controller, visible: visible);
    unawaited(_fulfill());
  }

  void unregister(String chatId, Object owner) {
    if (_targets[chatId]?.owner == owner) _targets.remove(chatId);
  }

  Future<void> _fulfill() async {
    final request = _pending;
    if (request == null || _applying == request.token) {
      return;
    }
    final target = _targets[request.chatId];
    if (target == null || !target.visible || !target.controller.isAttached) {
      return;
    }
    if (request.origin.context == null ||
        request.origin.focusedControlInTree != request.origin) {
      _clearPending();
      return;
    }
    _applying = request.token;
    try {
      await target.controller.focusCurrent(reveal: !request.preserveViewport);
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
  Widget build(BuildContext context) => Listener(
    onPointerDown: _leaveHistory,
    onPointerSignal: _leaveHistory,
    onPointerPanZoomStart: _leaveHistory,
    child: _ChatReadingEntryRegistry(state: this, child: widget.child),
  );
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
  bool _routeCurrent = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_register);
  }

  void _register() {
    final chatId = widget.chatId;
    if (chatId == null) {
      return;
    }
    _scope?.register(chatId, _owner, widget.controller, visible: _routeCurrent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final previous = _scope;
    _scope = context
        .dependOnInheritedWidgetOfExactType<_ChatReadingEntryRegistry>()
        ?.state;
    _routeCurrent = AxiRouteVisibility.isCurrentOf(context);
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
    this.onTimelineMetricsChanged,
    this.duringSeek,
    this.timelineKey,
    this.preparing = false,
    this.chatId,
  });

  final AxiCollectionFocusController controller;
  final Future<bool> Function(Object) revealItem;
  final VoidCallback? onTimelineMetricsChanged;
  final Future<bool> Function(Future<bool> Function())? duringSeek;
  final GlobalKey<_ChatMessageListState>? timelineKey;
  final bool preparing;
  bool get preparingLayout => preparing || isSeeking();
  final ValueChanged<String> onEnterItem;
  final bool Function() isSeeking;
  final VoidCallback? onWriteRequested;
  final String? chatId;

  static _ChatHistoryScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ChatHistoryScope>();

  @override
  bool updateShouldNotify(_ChatHistoryScope oldWidget) =>
      oldWidget.preparing != preparing ||
      oldWidget.controller != controller ||
      oldWidget.chatId != chatId ||
      oldWidget.revealItem != revealItem ||
      oldWidget.onTimelineMetricsChanged != onTimelineMetricsChanged ||
      oldWidget.duringSeek != duringSeek ||
      oldWidget.onEnterItem != onEnterItem ||
      oldWidget.isSeeking != isSeeking ||
      oldWidget.onWriteRequested != onWriteRequested;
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
  }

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
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              if (node.hasPrimaryFocus) {
                node.unfocus();
              } else {
                context.restoreKeyboardHighlight();
                node.requestFocus();
              }
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: AnimatedBuilder(
            animation: rowNode,
            builder: (_, child) => _ChatHistoryFocusScope(
              highlighted: rowNode.hasPrimaryFocus && context.showKeyboardFocus,
              child: child!,
            ),
            child: Semantics(
              onTap: _enterContent,
              hint: context.l10n.chatHistoryEnterMessage,
              child: Focus(
                focusNode: _contentFocusNode,
                includeSemantics: false,
                child: Column(
                  mainAxisSize: .min,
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
    super.key,
    required this.items,
    required this.itemIndexById,
    required this.itemBuilder,
    required this.messageListOptions,
    required this.scrollToBottomOptions,
    required this.onRenderedMessagesChanged,
    required this.renderedMessagesHydrationKey,
    required this.onTimelineItemMounted,
    required this.onTimelineItemUnmounted,
    required this.onUserScrollIntent,
    required this.isLoadingEarlier,
    this.typingIndicator,
    this.initialItemKey,
    this.readOnly = false,
    this.failed = false,
    this.exhausted = false,
    this.selectedMessageId,
    this.showSearchResults = false,
  });

  final Widget? typingIndicator;
  final List<ChatTimelineItem> items;
  final Map<String, int> itemIndexById;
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
  final bool failed;
  final bool exhausted;
  final String? selectedMessageId;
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
    required this.onRegister,
    required this.selected,
    required this.onResize,
    required this.onUnregister,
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
  final void Function(ChatTimelineItem, BuildContext) onRegister;
  final bool selected;
  final void Function(String, double) onResize;
  final void Function(String, BuildContext) onUnregister;

  @override
  State<_ChatMessageListRow> createState() => _ChatMessageListRowState();
}

class _ChatMessageListRowState extends State<_ChatMessageListRow> {
  Duration? _selectionTransitionUntil;

  @override
  void initState() {
    super.initState();
    widget.onRegister(widget.item, context);
  }

  @override
  void didUpdateWidget(covariant _ChatMessageListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _selectionTransitionUntil =
          WidgetsBinding.instance.currentFrameTimeStamp +
          _bubbleMotionDuration(context);
    }
    if (oldWidget.item.id != widget.item.id) {
      oldWidget.onUnregister(oldWidget.item.id, context);
    }
    widget.onRegister(widget.item, context);
  }

  @override
  void dispose() {
    widget.onUnregister(widget.item.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAfterDateSeparator = _shouldShowChatTimelineDateSeparator(
      widget.previousItem,
      widget.item,
      widget.messageListOptions,
    );
    return _SizeReportingWidget(
      duringLayout: true,
      onSizeChange: (size) {
        final transitionUntil = _selectionTransitionUntil;
        if (transitionUntil != null &&
            WidgetsBinding.instance.currentFrameTimeStamp <= transitionUntil) {
          return;
        }
        widget.onResize(widget.item.id, size.height);
      },
      child: Column(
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
      ),
    );
  }
}

enum _TimelineOverlay { typing, jump }

class _TimelineOverlayLayout extends MultiChildLayoutDelegate {
  _TimelineOverlayLayout(this.jumpHeight);
  final double jumpHeight;

  @override
  void performLayout(Size size) {
    var available = size.height;
    if (hasChild(_TimelineOverlay.typing)) {
      final pill = layoutChild(
        _TimelineOverlay.typing,
        BoxConstraints(maxWidth: size.width),
      );
      if (pill.height + jumpHeight <= available) available -= pill.height;
      positionChild(
        _TimelineOverlay.typing,
        Offset((size.width - pill.width) / 2, available),
      );
    }
    if (hasChild(_TimelineOverlay.jump)) {
      layoutChild(
        _TimelineOverlay.jump,
        BoxConstraints.tightFor(width: size.width, height: available),
      );
      positionChild(_TimelineOverlay.jump, Offset.zero);
    }
  }

  @override
  bool shouldRelayout(_TimelineOverlayLayout oldDelegate) =>
      jumpHeight != oldDelegate.jumpHeight;
}

class _ReadingPhysics extends ScrollPhysics {
  const _ReadingPhysics(this.list, {super.parent});
  final _ChatMessageListState list;

  @override
  _ReadingPhysics applyTo(ScrollPhysics? ancestor) =>
      _ReadingPhysics(list, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final delta = list._readingAdjustment(oldPosition, newPosition);
    if (delta != 0 && newPosition.extentBefore > 0 && !oldPosition.outOfRange) {
      return (newPosition.pixels + delta).clamp(
        newPosition.minScrollExtent,
        newPosition.maxScrollExtent,
      );
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _ChatMessageListState extends State<_ChatMessageList>
    with SingleTickerProviderStateMixin, AxiPageFade {
  String? _alignedRow;
  final _addedWhileReading = <String>{};
  final _resizes = <String, double>{};
  Duration? _resizeFrame;
  final _bounds = <String, ({double start, double height})>{};

  double _readingAdjustment(ScrollMetrics previous, ScrollMetrics current) {
    if (_resizeFrame != WidgetsBinding.instance.currentFrameTimeStamp) {
      _resizes.clear();
    }
    final viewportDelta =
        previous.viewportDimension - current.viewportDimension;
    if (_resizes.isEmpty && viewportDelta == 0) return 0;
    final aligned = _bounds[_alignedRow];
    var adjustment = aligned == null ? 0.0 : viewportDelta;
    for (final MapEntry(key: id, value: row) in _bounds.entries) {
      if (row.start > (aligned?.start ?? current.pixels)) continue;
      final delta = (_resizes[id] ?? row.height) - row.height;
      final top = row.start + row.height;
      if (aligned != null || top <= current.pixels) {
        adjustment += delta;
      } else {
        adjustment += math.max(
          top >= current.pixels + previous.viewportDimension
              ? delta + viewportDelta
              : delta,
          row.start - current.pixels,
        );
      }
    }
    _resizes.clear();
    if (viewportDelta != 0 || adjustment != 0) _bounds.clear();
    return adjustment;
  }

  void _rememberRows(ScrollMetrics metrics) {
    _bounds.clear();
    _resizes.clear();
    if (metrics.extentBefore == 0) {
      _addedWhileReading.clear();
      return;
    }
    final viewport = context.findRenderObject();
    for (final id in _mountedRows.keys) {
      final row = _row(id);
      if (row == null) {
        continue;
      }
      final bottom = row
          .localToGlobal(Offset(0, row.size.height), ancestor: viewport)
          .dy;
      if (bottom.isFinite) {
        _bounds[id] = (
          start: metrics.pixels + metrics.viewportDimension - bottom,
          height: row.size.height,
        );
      }
    }
  }

  void _resized(String id, double height) {
    final previous = _bounds[id];
    if (previous == null) return;
    if (previous.height == 0 || height == 0) {
      _scrollController.position.correctBy(0);
    }
    final frame = WidgetsBinding.instance.currentFrameTimeStamp;
    if (frame != _resizeFrame) {
      _resizes.clear();
      _resizeFrame = frame;
    }
    _resizes[id] = height;
  }

  Key? _listKey;
  Object? _navigation;
  ScrollPosition? _navigationPosition;
  bool _loadingHistory = false;
  final _historyRows = <String, double>{};
  int? _historyIndex;

  RenderBox? _row(String id) {
    final owner = _mountedRows[id]?.owner;
    if (owner == null || !owner.mounted) return null;
    final row = owner.findRenderObject();
    return row is RenderBox && row.attached && row.hasSize ? row : null;
  }

  void _saveHistory() {
    _historyRows.clear();
    _historyIndex = null;
    if (!_scrollController.hasClients ||
        _scrollController.position.extentBefore == 0) {
      return;
    }
    final position = _scrollController.position;
    _rememberRows(position);
    for (final MapEntry(key: id, value: row) in _bounds.entries) {
      final index = widget.itemIndexById[id];
      if (index == null || !_isKeyboardHistoryItem(widget.items[index])) {
        continue;
      }
      final top =
          position.viewportDimension + position.pixels - row.start - row.height;
      if (top < position.viewportDimension && top + row.height > 0) {
        _historyRows[id] = top;
        _historyIndex ??= index;
      }
    }
  }

  void _restoreHistory() {
    final index = _historyIndex;
    if (index == null || widget.items.isEmpty) {
      return;
    }
    final visible =
        _historyRows.keys.where(widget.itemIndexById.containsKey).toList()
          ..sort(
            (a, b) => _historyRows[a]!.abs().compareTo(_historyRows[b]!.abs()),
          );
    final id = visible.isEmpty
        ? widget.items[math.min(index, widget.items.length - 1)].id
        : visible.first;
    final seek = _ChatHistoryScope.maybeOf(context)?.duringSeek;
    Future<bool> restore() => reveal(id, restoreInset: _historyRows[id] ?? 0);
    unawaited(seek == null ? restore() : seek(restore));
  }

  Future<bool> reveal(
    String id, {
    RenderBox? Function()? anchor,
    bool alignTop = true,
    double? restoreInset,
  }) async {
    if (!widget.itemIndexById.containsKey(id)) return false;
    final request = Object();
    _navigation = request;
    _alignedRow = null;
    final reduced = context.reduceOrnamentalMotion;
    final preparing = _ChatHistoryScope.maybeOf(context)?.preparing == true;
    if (restoreInset == null &&
        _scrollController.hasClients &&
        _scrollController.position.isScrollingNotifier.value) {
      _scrollController.position.hold(() {}).cancel();
    }
    if (restoreInset != null) {
      _loadingHistory = true;
    } else if (_row(id) == null) {
      setState(() => _loadingHistory = true);
      if (widget.items.first.id == id && !widget.showSearchResults) {
        _seekUncachedLatest();
      }
    }
    try {
      var distance = widget.items.length;
      while (true) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted ||
            request != _navigation ||
            !_scrollController.hasClients) {
          return false;
        }
        final index = widget.itemIndexById[id];
        if (index == null) return false;
        final position = _scrollController.position;
        final row = _row(id);
        if (row == null) {
          if (!_loadingHistory) {
            setState(() => _loadingHistory = true);
            continue;
          }
          int? edge;
          for (final key in _mountedRows.keys) {
            final i = widget.itemIndexById[key];
            if (i == null || (index - i).abs() >= distance) continue;
            distance = (index - i).abs();
            edge = i;
          }
          if (edge == null) return false;
          final next = _row(widget.items[edge].id);
          if (next == null) return false;
          await position.ensureVisible(next, alignment: index > edge ? 1 : 0);
          continue;
        }
        final before = position.pixels;
        if (restoreInset == null || restoreInset == 0) {
          final target = anchor?.call() ?? row;
          final top = target
              .localToGlobal(Offset.zero, ancestor: context.findRenderObject())
              .dy;
          final bottom = top + target.size.height;
          final viewport = position.viewportDimension;
          if (alignTop ||
              top < 0 ||
              bottom > viewport ||
              restoreInset != null) {
            final atTop =
                alignTop || (!_loadingHistory && top < 0 && index != 0);
            final movement = position.ensureVisible(
              target,
              alignment: atTop == widget.showSearchResults ? 0 : 1,
              duration: reduced || preparing || _loadingHistory
                  ? Duration.zero
                  : (atTop ? top : bottom - viewport).abs() > viewport
                  ? messageBubbleAnimationDuration
                  : baseAnimationDuration,
              curve: _bubbleFocusCurve,
            );
            if (position.isScrollingNotifier.value) {
              _navigationPosition = position;
            }
            await movement;
          }
        } else {
          final top = row
              .localToGlobal(Offset.zero, ancestor: context.findRenderObject())
              .dy;
          final y = restoreInset <= -row.size.height
              ? math.min(0.0, position.viewportDimension - row.size.height)
              : restoreInset;
          position.jumpTo(
            (before + y - top).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
          );
        }
        if (before != position.pixels) {
          await WidgetsBinding.instance.endOfFrame;
        }
        if (!mounted || request != _navigation) return false;
        if (alignTop && !widget.showSearchResults) _alignedRow = id;
        return true;
      }
    } finally {
      if (_navigation == request && mounted) cancelNavigation();
    }
  }

  void cancelNavigation() {
    _navigation = null;
    final position = _navigationPosition;
    _navigationPosition = null;
    if (position != null &&
        _scrollController.positions.contains(position) &&
        position.isScrollingNotifier.value) {
      position.hold(() {}).cancel();
    }
    if (_loadingHistory) {
      setState(() => _loadingHistory = false);
      _scheduleRenderedMessagesChanged();
    }
  }

  void _seekUncachedLatest() {
    if (!_scrollController.hasClients) return;
    _alignedRow = null;
    _scrollController.jumpTo(_scrollController.position.minScrollExtent);
    if (widget.items.isNotEmpty &&
        _row(widget.items.first.id) == null &&
        _scrollController.initialScrollOffset == 0) {
      setState(() => _listKey = UniqueKey());
    }
  }

  bool _scrollToBottomVisible = false;
  bool _renderedMessagesNotificationScheduled = false;
  bool _renderedMessagesNotificationForced = false;
  bool _leftAfterFailure = false;
  late final ScrollController _scrollController;
  final _mountedRows =
      <String, ({BuildContext owner, ChatTimelineItem item})>{};
  List<String> _lastHydrationSignatures = const <String>[];

  @override
  void initState() {
    super.initState();
    _scrollController =
        widget.messageListOptions.scrollController ?? ScrollController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      _leftAfterFailure = widget.failed || widget.isLoadingEarlier;
    }
  }

  @override
  void dispose() {
    if (widget.messageListOptions.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  void _trackHistoryChanges(_ChatMessageList previous) {
    _addedWhileReading.removeWhere((id) {
      if (widget.itemIndexById.containsKey(id)) return false;
      _resized(id, 0);
      return true;
    });
    if (previous.items.isEmpty ||
        widget.items.isEmpty ||
        previous.itemIndexById.containsKey(widget.items.first.id)) {
      return;
    }
    final count = widget.itemIndexById[previous.items.first.id];
    if (count == null || count == 0) return;
    var first = previous.items.length;
    for (final id in _bounds.keys) {
      final index = previous.itemIndexById[id];
      if (index != null && index < first) first = index;
    }
    for (final item in widget.items.skip(first).take(count)) {
      _bounds[item.id] = (start: 0, height: 0);
      if (!previous.itemIndexById.containsKey(item.id)) {
        _addedWhileReading.add(item.id);
      }
    }
  }

  @override
  void didUpdateWidget(covariant _ChatMessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMessageId != widget.selectedMessageId) {
      _alignedRow = null;
    }
    if (oldWidget.showSearchResults != widget.showSearchResults) {
      cancelNavigation();
      _scrollToBottomVisible = false;
      _bounds.clear();
      _addedWhileReading.clear();
      _alignedRow = null;
      if (!widget.showSearchResults) _restoreHistory();
    } else if (oldWidget.isLoadingEarlier || widget.isLoadingEarlier) {
      fadeAppendedPage(
        oldWidget.items.map((item) => item.id),
        widget.items.map((item) => item.id),
      );
    }
    if (_bounds.isNotEmpty && !identical(oldWidget.items, widget.items)) {
      _trackHistoryChanges(oldWidget);
    }
    if (oldWidget.renderedMessagesHydrationKey !=
        widget.renderedMessagesHydrationKey) {
      _scheduleRenderedMessagesChanged(force: true);
    }
    if (!widget.failed && !widget.isLoadingEarlier) _leftAfterFailure = false;
    if (widget.isLoadingEarlier && !oldWidget.isLoadingEarlier) {
      _leftAfterFailure = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final itemIndexById = widget.itemIndexById;
    final itemBuilder = widget.itemBuilder;
    final messageListOptions = widget.messageListOptions;
    final scrollToBottomOptions = widget.scrollToBottomOptions;
    final history = _ChatHistoryScope.maybeOf(context);
    final covered = _loadingHistory || history?.preparing == true;

    final jumpInset =
        context.spacing.xs +
        (widget.readOnly ? MediaQuery.paddingOf(context).bottom : 0);
    final jump =
        widget.showSearchResults ||
            scrollToBottomOptions.disabled ||
            !_scrollToBottomVisible
        ? null
        : scrollToBottomOptions.scrollToBottomBuilder?.call(
                _scrollController,
              ) ??
              Positioned(
                bottom: jumpInset,
                child: AxiIconButton.raw(
                  key: const ValueKey('chat-jump-to-latest'),
                  variant: AxiIconButtonVariant.frosted,
                  iconData: LucideIcons.arrowDown,
                  semanticLabel: context.l10n.chatHistoryLatest,
                  tooltip: context.l10n.chatHistoryLatest,
                  onPressed: () {
                    widget.onUserScrollIntent();
                    cancelNavigation();
                    _releaseRowFocus();
                    if (items.isNotEmpty) {
                      final seek = history?.duringSeek;
                      Future<bool> latest() =>
                          reveal(items.first.id, alignTop: false);
                      unawaited(seek == null ? latest() : seek(latest));
                    }
                  },
                ),
              );
    final failed = widget.failed && !_leftAfterFailure;
    final showHistoryFooter =
        widget.isLoadingEarlier || failed || widget.exhausted;
    int? indexOf(Key key) =>
        key is ValueKey<String> ? itemIndexById[key.value] : null;
    Widget rowBuilder(BuildContext context, int index) {
      if (index == items.length) {
        if (widget.failed || widget.exhausted) {
          return Padding(
            padding: .all(context.spacing.m),
            child: Column(
              children: [
                Text(
                  widget.failed
                      ? widget.showSearchResults
                            ? context.l10n.chatSearchFailed
                            : context.l10n.folderLoadMessagesFailed
                      : context.l10n.historyOlderExhausted,
                  style: context.textTheme.supporting,
                ),
                if (widget.failed)
                  AxiButton.ghost(
                    onPressed: messageListOptions.onLoadEarlier,
                    child: Text(
                      widget.showSearchResults
                          ? context.l10n.folderLoadMore
                          : context.l10n.chatHistoryLoadOlder,
                    ),
                  ),
              ],
            ),
          );
        }
        return messageListOptions.loadEarlierBuilder ??
            Padding(
              padding: .all(context.spacing.m),
              child: const Center(child: AxiProgressIndicator()),
            );
      }
      final previousItem = index < items.length - 1 ? items[index + 1] : null;
      final nextItem = index > 0 ? items[index - 1] : null;
      final visualOrder = widget.showSearchResults
          ? index + 1
          : items.length - index;
      final selected = switch (items[index]) {
        ChatTimelineMessageItem(:final messageModel) =>
          messageModel.stanzaID == widget.selectedMessageId,
        _ => false,
      };
      final row = FadeTransition(
        opacity: pageOpacity(items[index].id),
        child: _ChatMessageListRow(
          item: items[index],
          previousItem: widget.showSearchResults ? nextItem : previousItem,
          nextItem: widget.showSearchResults ? previousItem : nextItem,
          visualOrder: visualOrder,
          itemBuilder: itemBuilder,
          messageListOptions: messageListOptions,
          onRegister: _registerRow,
          selected: selected,
          onResize: _resized,
          onUnregister: _unregisterRow,
        ),
      );
      return Align(
        key: ValueKey<String>(items[index].id),
        alignment: widget.showSearchResults
            ? Alignment.topCenter
            : Alignment.bottomCenter,
        heightFactor:
            showHistoryFooter &&
                (widget.exhausted || failed) &&
                index == items.length - 1
            ? AxiSizing.listEndItemHeightFactor
            : null,
        child: _isKeyboardHistoryItem(items[index])
            ? _ChatHistoryRow(
                item: items[index],
                visualOrder: visualOrder,
                child: row,
              )
            : Semantics(
                container: true,
                sortKey: OrdinalSortKey(visualOrder.toDouble()),
                child: row,
              ),
      );
    }

    final listKey = widget.showSearchResults
        ? const PageStorageKey('chat-search-results')
        : PageStorageKey(('chat-timeline', history?.chatId));
    final timeline = ListView.builder(
      key: listKey,
      controller: _scrollController,
      reverse: !widget.showSearchResults,
      padding: EdgeInsets.zero,
      physics: _ReadingPhysics(this, parent: messageListOptions.scrollPhysics),
      scrollCacheExtent: const ScrollCacheExtent.viewport(3),
      addSemanticIndexes: false,
      itemCount: items.length + (showHistoryFooter ? 1 : 0),
      itemBuilder: rowBuilder,
      findChildIndexCallback: indexOf,
    );
    final rows = AxiCollectionFocus(
      controller: history?.controller,
      itemKeys: [
        for (final item in widget.showSearchResults ? items : items.reversed)
          if (_isKeyboardHistoryItem(item)) item.id,
      ],
      initialItemKey: widget.initialItemKey,
      revealItem: history?.revealItem,
      onUserScrollIntent: widget.onUserScrollIntent,
      onPageScroll: (direction) {
        if (!_scrollController.hasClients) {
          return;
        }
        final position = _scrollController.position;
        final available = direction == position.axisDirection
            ? position.extentAfter
            : position.extentBefore;
        if (available > 0) {
          _releaseRowFocus();
        }
      },
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Column(
            crossAxisAlignment: .start,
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
                            child: AnimatedOpacity(
                              opacity: covered
                                  ? context.motion.hiddenOpacity
                                  : 1,
                              duration:
                                  context.reduceOrnamentalMotion || covered
                                  ? Duration.zero
                                  : baseAnimationDuration,
                              curve: _bubbleFocusCurve,
                              child: KeyedSubtree(
                                key: _listKey,
                                child: timeline,
                              ),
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
          if (_loadingHistory && history?.preparing != true)
            _ChatTimelineLoadingOverlay(
              phase: _ChatTimelineLoadingPhase.waitingForInitialReadiness,
              backgroundColor: context.colorScheme.background,
            )
          else if (widget.typingIndicator != null || jump != null)
            Positioned.fill(
              child: ClipRect(
                child: CustomMultiChildLayout(
                  delegate: _TimelineOverlayLayout(
                    jump == null
                        ? 0
                        : context.sizing.iconButtonTapTarget + jumpInset,
                  ),
                  children: [
                    if (jump != null)
                      LayoutId(
                        id: _TimelineOverlay.jump,
                        child: Stack(
                          alignment: Alignment.topCenter,
                          fit: StackFit.expand,
                          children: [jump],
                        ),
                      ),
                    if (widget.typingIndicator != null)
                      LayoutId(
                        id: _TimelineOverlay.typing,
                        child: IgnorePointer(
                          child: Padding(
                            padding: .all(context.spacing.s),
                            child: widget.typingIndicator,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    final load = messageListOptions.onLoadEarlier;
    final collection = AxiPaginationBoundary(
      controller: _scrollController,
      itemCount: items.length,
      onLoadMore:
          load == null || widget.isLoadingEarlier || failed || widget.exhausted
          ? null
          : () {
              if (history?.isSeeking() != true) unawaited(load());
            },
      child: rows,
    );
    return history == null
        ? collection
        : _ChatReadingTarget(
            chatId: history.chatId,
            controller: history.controller,
            child: PrimaryScrollController(
              controller: _scrollController,
              automaticallyInheritForPlatforms: const {},
              child: collection,
            ),
          );
  }

  void _releaseOffscreenFocus() {
    final history = _ChatHistoryScope.maybeOf(context)?.controller;
    if (history?.hasPendingReveal == true) return;
    final id = history?.currentItemKey;
    if (id is! String || history?.itemFocusNode(id)?.hasFocus != true) {
      return;
    }
    final row = _row(id);
    if (row == null) return;
    final top = row
        .localToGlobal(Offset.zero, ancestor: context.findRenderObject())
        .dy;
    if (!top.isFinite ||
        top + row.size.height <= 0 ||
        top >= _scrollController.position.viewportDimension) {
      _releaseRowFocus();
    }
  }

  bool _handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) {
      return false;
    }
    _releaseOffscreenFocus();
    if (!widget.showSearchResults) {
      _rememberRows(notification.metrics);
      _updateScrollToBottom(notification.metrics);
      _ChatHistoryScope.maybeOf(context)?.onTimelineMetricsChanged?.call();
    }
    return false;
  }

  void _updateScrollToBottom(ScrollMetrics metrics) {
    const scrollToBottomThreshold = 200.0;
    final visible = metrics.extentBefore > scrollToBottomThreshold;
    if (_scrollToBottomVisible != visible) {
      setState(() => _scrollToBottomVisible = visible);
    }
  }

  void _releaseRowFocus() {
    final controller = _ChatHistoryScope.maybeOf(context)?.controller;
    if (controller == null || !controller.hasFocus) {
      return;
    }
    unawaited(controller.focusCurrent(reveal: false));
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _alignedRow = null;
      _addedWhileReading.clear();
    }
    if (notification is ScrollEndNotification) {
      _navigationPosition = null;
      if (!widget.showSearchResults) _rememberRows(notification.metrics);
    }
    if (notification
        case ScrollStartNotification(dragDetails: != null) ||
            ScrollUpdateNotification(dragDetails: != null) ||
            OverscrollNotification(dragDetails: != null)) {
      widget.onUserScrollIntent();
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

  void _registerRow(ChatTimelineItem item, BuildContext owner) {
    final previous = _mountedRows[item.id];
    _mountedRows[item.id] = (owner: owner, item: item);
    if (previous?.owner != owner) widget.onTimelineItemMounted(item.id);
    if (item is ChatTimelineMessageItem ||
        previous?.item is ChatTimelineMessageItem) {
      _scheduleRenderedMessagesChanged();
    }
  }

  void _unregisterRow(String id, BuildContext owner) {
    final row = _mountedRows[id];
    if (row == null || row.owner != owner) {
      return;
    }
    _mountedRows.remove(id);
    widget.onTimelineItemUnmounted(id);
    if (row.item is ChatTimelineMessageItem) _scheduleRenderedMessagesChanged();
  }

  void _scheduleRenderedMessagesChanged({bool force = false}) {
    if (force) {
      _renderedMessagesNotificationForced = true;
    }
    if (_loadingHistory || _renderedMessagesNotificationScheduled) return;
    _renderedMessagesNotificationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _renderedMessagesNotificationScheduled = false;
      if (!mounted || _loadingHistory) return;
      final forced = _renderedMessagesNotificationForced;
      _renderedMessagesNotificationForced = false;
      _releaseOffscreenFocus();
      final renderedEntries =
          _mountedRows.values
              .map((row) => row.item)
              .whereType<ChatTimelineMessageItem>()
              .toList(growable: false)
            ..sort((left, right) => left.id.compareTo(right.id));
      final messages = <Message>[];
      final signatures = <String>[];
      for (final entry in renderedEntries) {
        final parts = entry.meetingEmail?.messages ?? [entry.messageModel];
        signatures.add(entry.attachmentIds.join('\u0000'));
        for (final message in parts) {
          messages.add(message);
          signatures.add(_renderedMessageHydrationSignature(message));
        }
      }
      if (!forced && listEquals(signatures, _lastHydrationSignatures)) {
        return;
      }
      _lastHydrationSignatures = signatures;
      widget.onRenderedMessagesChanged(List<Message>.unmodifiable(messages));
    });
  }
}

String _renderedMessageKey(Message message) {
  return '${message.chatId}\n${message.stanzaID}';
}

String _renderedMessageHydrationSignature(Message message) {
  return [
    _renderedMessageKey(message),
    message.deltaMsgId ?? '',
    message.displayed ? 1 : 0,
    message.rfc822BodyStatus.index,
    message.body?.hashCode ?? '',
    message.htmlBody?.hashCode ?? '',
    message.subject?.hashCode ?? '',
    message.fileMetadataID ?? '',
  ].join('\n');
}

Map<String, int> _indexTimelineItems(List<ChatTimelineItem> items) => {
  for (var index = 0; index < items.length; index += 1) items[index].id: index,
};

@visibleForTesting
Widget debugChatMessageListForTesting({
  GlobalKey? listKey,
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
  Widget? typingIndicator,
  Object? renderedMessagesHydrationKey,
  AxiCollectionFocusController? historyController,
  String? chatId,
  String? selectedMessageId,
  Object? initialItemKey,
  ValueChanged<String>? onEnterItem,
  bool isLoadingEarlier = false,
  bool failed = false,
  bool readOnly = false,
}) {
  final list = _ChatMessageList(
    key: listKey,
    selectedMessageId: selectedMessageId,
    typingIndicator: typingIndicator,
    items: items,
    itemIndexById: _indexTimelineItems(items),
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
    failed: failed,
    readOnly: readOnly,
  );
  if (historyController == null) return list;
  return _ChatHistoryScope(
    chatId: chatId,
    controller: historyController,
    revealItem: (key) async {
      final itemContext = historyController.itemContext(key);
      if (itemContext == null || !itemContext.mounted) {
        return false;
      }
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
  return !DateUtils.isSameDay(previousItem.createdAt, item.createdAt) ||
      (messageListOptions.separatorFrequency == SeparatorFrequency.hours &&
          previousItem.createdAt.hour != item.createdAt.hour);
}
