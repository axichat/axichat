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
            builder: (_, child) => _ChatHistoryFocusScope(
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
  final void Function(String, double) onResize;
  final void Function(String, BuildContext) onUnregister;

  @override
  State<_ChatMessageListRow> createState() => _ChatMessageListRowState();
}

class _ChatMessageListRowState extends State<_ChatMessageListRow> {
  @override
  void initState() {
    super.initState();
    widget.onRegister(widget.item, context);
  }

  @override
  void didUpdateWidget(covariant _ChatMessageListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        final row = context.findRenderObject()! as RenderBox;
        widget.onResize(widget.item.id, row.size.height);
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) => true,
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
        ),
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
  final _resizes = <String, double>{};
  Duration? _resizeFrame;
  final _bounds = <String, ({double start, double height})>{};

  ({SliverMultiBoxAdaptorParentData data, double offset, bool reversed})?
  _movedRow;

  double _readingAdjustment(ScrollMetrics previous, ScrollMetrics current) {
    final moved = _movedRow;
    _movedRow = null;
    if (_resizeFrame != WidgetsBinding.instance.currentFrameTimeStamp) {
      _resizes.clear();
    }
    if (moved != null && moved.data.layoutOffset != null) {
      _resizes.clear();
      final delta = moved.data.layoutOffset! - moved.offset;
      return moved.reversed ? -delta : delta;
    }
    final viewportDelta =
        previous.viewportDimension - current.viewportDimension;
    if (_resizes.isEmpty && viewportDelta == 0) return 0;
    final split = widget.itemIndexById[_destination];
    var adjustment = 0.0;
    for (final MapEntry(key: id, value: row) in _bounds.entries) {
      final height = _resizes[id] ?? row.height;
      final delta = height - row.height;
      final depth =
          row.start + row.height - current.pixels - previous.viewportDimension;
      final index = widget.itemIndexById[id];
      if (split != null && index != null && index <= split) {
        if (depth >= row.height) {
          adjustment -= delta;
        } else if (depth > 0 && row.start <= current.pixels) {
          if (delta >= 0 && height <= current.viewportDimension) continue;
          adjustment += math.max(
            0.0,
            depth - math.max(0.0, height - current.viewportDimension),
          );
        }
      } else if (row.start <= current.pixels) {
        final change = split == null && depth >= 0
            ? delta + viewportDelta
            : delta;
        adjustment += row.start + row.height <= current.pixels
            ? delta
            : math.max(change, row.start - current.pixels);
      }
    }
    _resizes.clear();
    if (viewportDelta != 0) _bounds.clear();
    return adjustment;
  }

  void _rememberRows(ScrollMetrics metrics) {
    _bounds.clear();
    _resizes.clear();
    _movedRow = null;
    if (metrics.extentBefore == 0) {
      if (_destination != null) setState(() => _destination = null);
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
    if (widget.showSearchResults || !_bounds.containsKey(id)) return;
    final frame = WidgetsBinding.instance.currentFrameTimeStamp;
    if (frame != _resizeFrame) {
      _resizes.clear();
      _resizeFrame = frame;
    }
    _resizes[id] = height;
  }

  String? _destination;
  Key? _listKey;
  Object? _navigation;
  final _historyRows = <String, double>{};
  int? _historyIndex;

  RenderBox? _row(String id) {
    final owner = _mountedRows[id]?.owner;
    if (owner == null || !owner.mounted) return null;
    final row = owner.findRenderObject();
    return row is RenderBox && row.attached && row.hasSize ? row : null;
  }

  void _trackMovedRow(_ChatMessageList previous) {
    _movedRow = null;
    if (_bounds.isEmpty ||
        !_scrollController.hasClients ||
        identical(previous.itemIndexById, widget.itemIndexById)) {
      return;
    }
    final position = _scrollController.position;
    final split = previous.itemIndexById[_destination];
    final nextSplit = widget.itemIndexById[_destination];
    for (final MapEntry(key: id, value: row) in _bounds.entries) {
      if (row.start >= position.pixels + position.viewportDimension ||
          row.start + row.height <= position.pixels) {
        continue;
      }
      final index = previous.itemIndexById[id];
      final next = widget.itemIndexById[id];
      if (index == null ||
          next == null ||
          index - (split ?? 0) == next - (nextSplit ?? 0)) {
        continue;
      }
      RenderObject? child = _row(id);
      while (child != null) {
        if (child.parentData case SliverMultiBoxAdaptorParentData data) {
          final offset = data.layoutOffset;
          if (offset == null) break;
          _movedRow = (
            data: data,
            offset: offset,
            reversed: split != null && index <= split,
          );
          return;
        }
        child = child.parent;
      }
    }
  }

  void _saveHistory([_ChatMessageList? previous]) {
    final history = previous ?? widget;
    _historyRows.clear();
    _historyIndex = null;
    if (!_scrollController.hasClients ||
        _scrollController.position.extentBefore == 0) {
      return;
    }
    final viewport = context.findRenderObject()! as RenderBox;
    for (final id in _mountedRows.keys) {
      final index = history.itemIndexById[id];
      if (index == null || !_isKeyboardHistoryItem(history.items[index])) {
        continue;
      }
      final row = _row(id);
      if (row == null) {
        continue;
      }
      final y = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (y < viewport.size.height && y + row.size.height > 0) {
        _historyRows[id] = y;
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
    if (visible.isEmpty) {
      _destination = widget.items[math.min(index, widget.items.length - 1)].id;
    } else {
      _destination = visible.first;
    }
    _listKey = PageStorageKey(Object());
    final seek = _ChatHistoryScope.maybeOf(context)?.duringSeek;
    Future<bool> restore() =>
        _position(_destination!, inset: _historyRows[_destination] ?? 0);
    unawaited(seek == null ? restore() : seek(restore));
  }

  Future<bool> reveal(
    String id, {
    RenderBox? Function()? anchor,
    bool alignTop = true,
  }) async {
    final index = widget.itemIndexById[id];
    if (index == null) return false;
    final row = _row(id);
    if (index == 0 && !widget.showSearchResults) {
      if (_destination != null || row == null) _latest();
    } else if (row == null ||
        _navigation != null ||
        _destination != id &&
            (anchor != null ||
                widget.items[index] is ChatTimelineUnreadDividerItem)) {
      setState(() {
        _destination = id;
        _listKey = PageStorageKey(Object());
      });
    }
    return _position(id, anchor: anchor, alignTop: alignTop);
  }

  Future<bool> _position(
    String id, {
    RenderBox? Function()? anchor,
    bool alignTop = true,
    double inset = 0,
  }) async {
    final request = Object();
    _navigation = request;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || request != _navigation || !_scrollController.hasClients) {
        return false;
      }
      final row = _row(id);
      if (row == null) return false;
      final position = _scrollController.position;
      final before = position.pixels;
      if (_destination == null && inset == 0) {
        await position.ensureVisible(
          anchor?.call() ?? row,
          alignment: alignTop && !widget.showSearchResults ? 1 : 0,
        );
      } else {
        final top = (anchor?.call() ?? row)
            .localToGlobal(Offset.zero, ancestor: context.findRenderObject())
            .dy;
        final y = inset <= -row.size.height
            ? math.min(0.0, position.viewportDimension - row.size.height)
            : inset;
        final offset =
            (position.pixels + (widget.showSearchResults ? top - y : y - top))
                .clamp(position.minScrollExtent, position.maxScrollExtent);
        if (offset != position.pixels || position.isScrollingNotifier.value) {
          position.jumpTo(offset);
        }
      }
      if (before != position.pixels) await WidgetsBinding.instance.endOfFrame;
      return mounted && request == _navigation;
    } finally {
      if (_navigation == request) _navigation = null;
    }
  }

  void cancelNavigation() => _navigation = null;

  void _latest() {
    _navigation = null;
    if (_destination != null) {
      setState(() => _destination = null);
    } else if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.minScrollExtent);
      if (widget.items.isNotEmpty &&
          _row(widget.items.first.id) == null &&
          (_scrollController.initialScrollOffset == 0 ||
              _scrollController.keepScrollOffset)) {
        setState(() => _listKey = UniqueKey());
      }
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

  @override
  void didUpdateWidget(covariant _ChatMessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSearchResults != widget.showSearchResults) {
      _navigation = null;
      _scrollToBottomVisible = false;
      _destination = null;
      if (!widget.showSearchResults) _restoreHistory();
    } else if (oldWidget.isLoadingEarlier || widget.isLoadingEarlier) {
      fadeAppendedPage(
        oldWidget.items.map((item) => item.id),
        widget.items.map((item) => item.id),
      );
    }
    if (!oldWidget.showSearchResults && !widget.showSearchResults) {
      if (_destination != null &&
          !widget.itemIndexById.containsKey(_destination)) {
        _saveHistory(oldWidget);
        _destination = null;
        _restoreHistory();
      } else {
        _trackMovedRow(oldWidget);
      }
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
                    _releaseRowFocus();
                    _latest();
                  },
                ),
              );
    final failed = widget.failed && !_leftAfterFailure;
    final showHistoryFooter =
        widget.isLoadingEarlier || failed || widget.exhausted;
    final destination = _destination;
    final index = itemIndexById[destination];
    final split = index == null
        ? 0
        : widget.showSearchResults
        ? index
        : index + 1;
    const historyKey = ValueKey('older-history');
    int? indexOf(Key key) =>
        key is ValueKey<String> ? itemIndexById[key.value] : null;
    final IndexedWidgetBuilder rowBuilder = (context, index) {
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
    };
    final listKey = widget.showSearchResults
        ? const PageStorageKey('chat-search-results')
        : PageStorageKey(('chat-timeline', history?.chatId));
    final physics = _ReadingPhysics(
      this,
      parent: messageListOptions.scrollPhysics,
    );
    const cache = ScrollCacheExtent.viewport(3);
    final count = items.length + (showHistoryFooter ? 1 : 0);
    final timeline = split == 0
        ? ListView.builder(
            key: listKey,
            controller: _scrollController,
            reverse: !widget.showSearchResults,
            padding: EdgeInsets.zero,
            physics: physics,
            scrollCacheExtent: cache,
            addSemanticIndexes: false,
            findChildIndexCallback: indexOf,
            itemCount: count,
            itemBuilder: rowBuilder,
          )
        : CustomScrollView(
            key: listKey,
            controller: _scrollController,
            reverse: !widget.showSearchResults,
            physics: physics,
            scrollCacheExtent: cache,
            center: historyKey,
            anchor: widget.showSearchResults ? 0 : 1,
            slivers: [
              SliverList.builder(
                addSemanticIndexes: false,
                itemCount: split,
                itemBuilder: (context, i) => rowBuilder(context, split - 1 - i),
                findChildIndexCallback: (key) {
                  final i = indexOf(key);
                  return i != null && i < split ? split - 1 - i : null;
                },
              ),
              SliverList.builder(
                key: historyKey,
                addSemanticIndexes: false,
                itemCount: count - split,
                itemBuilder: (context, i) => rowBuilder(context, split + i),
                findChildIndexCallback: (key) {
                  final i = indexOf(key);
                  return i != null && i >= split ? i - split : null;
                },
              ),
            ],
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
                  onNotification: (notification) =>
                      destination == _destination &&
                      _handleScrollMetrics(notification),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _handleScrollNotification,
                    child:
                        NotificationListener<
                          EmailHtmlEmbeddedScrollIntentNotification
                        >(
                          onNotification: _handleEmailHtmlEmbeddedScrollIntent,
                          child: Listener(
                            onPointerSignal: _handlePointerSignal,
                            child: KeyedSubtree(key: _listKey, child: timeline),
                          ),
                        ),
                  ),
                ),
              ),
              if (messageListOptions.chatFooterBuilder != null)
                messageListOptions.chatFooterBuilder!,
            ],
          ),
          if (widget.typingIndicator != null || jump != null)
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
    if (notification is ScrollEndNotification && !widget.showSearchResults) {
      _rememberRows(notification.metrics);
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
  Object? initialItemKey,
  ValueChanged<String>? onEnterItem,
  bool isLoadingEarlier = false,
  bool failed = false,
  bool readOnly = false,
}) {
  final list = _ChatMessageList(
    key: listKey,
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
