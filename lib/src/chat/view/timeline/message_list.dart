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
    if (chatId.isEmpty || !origin.canRequestFocus) return;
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
    if (request == null || _applying == request.token) return;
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
    if (request == null || _applying == request.token) return;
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
    if (chatId == null) return;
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
    this.layout,
    this.chatId,
  });

  final AxiCollectionFocusController controller;
  final Future<bool> Function(Object) revealItem;
  final VoidCallback? onTimelineMetricsChanged;
  final _TimelineLayout? layout;
  final ValueChanged<String> onEnterItem;
  final bool Function() isSeeking;
  final VoidCallback? onWriteRequested;
  final String? chatId;

  static _ChatHistoryScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ChatHistoryScope>();

  @override
  bool updateShouldNotify(_ChatHistoryScope oldWidget) =>
      oldWidget.controller != controller ||
      oldWidget.chatId != chatId ||
      oldWidget.revealItem != revealItem ||
      oldWidget.onTimelineMetricsChanged != onTimelineMetricsChanged ||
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
  final void Function(ChatTimelineItem, Object) onRegister;
  final void Function(String, Object) onUnregister;

  @override
  State<_ChatMessageListRow> createState() => _ChatMessageListRowState();
}

class _ChatMessageListRowState extends State<_ChatMessageListRow> {
  final _owner = Object();

  @override
  void initState() {
    super.initState();
    widget.onRegister(widget.item, _owner);
  }

  @override
  void didUpdateWidget(covariant _ChatMessageListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      oldWidget.onUnregister(oldWidget.item.id, _owner);
    }
    widget.onRegister(widget.item, _owner);
  }

  @override
  void dispose() {
    widget.onUnregister(widget.item.id, _owner);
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

class _TimelineList extends ListView {
  _TimelineList({
    required this.layout,
    required this.items,
    required this.indices,
    required super.key,
    required super.controller,
    required super.reverse,
    required super.padding,
    required super.physics,
    required super.addSemanticIndexes,
    required super.findChildIndexCallback,
    required super.itemCount,
    required super.itemBuilder,
  }) : super.builder(scrollCacheExtent: cache);

  static const cache = ScrollCacheExtent.viewport(3);

  final _TimelineLayout layout;
  final List<ChatTimelineItem> items;
  final Map<String, int> indices;

  @override
  Widget buildChildLayout(BuildContext context) => _TimelineSliver(
    layout: layout,
    history: reverse,
    delegate: childrenDelegate,
    indices: indices,
    items: items,
  );
}

class _TimelineSliver extends SliverList {
  const _TimelineSliver({
    required this.layout,
    required this.history,
    required super.delegate,
    required this.indices,
    required this.items,
  });

  final List<ChatTimelineItem> items;
  final Map<String, int> indices;

  final _TimelineLayout layout;
  final bool history;

  @override
  _RenderTimeline createRenderObject(BuildContext context) => _RenderTimeline(
    childManager: context as SliverMultiBoxAdaptorElement,
    timeline: layout,
    history: history,
    indices: indices,
    items: items,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderTimeline renderObject) {
    renderObject.indices = indices;
    renderObject.items = items;
  }
}

class _TimelineLayout {
  _RenderTimeline? current;
  ({
    _TimelineDestination? target,
    Map<String, _TimelineRowOffset> offsets,
    int? index,
  })?
  savedHistory;
}

class _TimelineRowOffset {
  const _TimelineRowOffset(this.fromBottom, this.fromTop);

  final double fromBottom;
  final double? fromTop;

  double resolve(double height, double viewport) {
    if (fromTop case final readingOffset?) {
      return math.max(0.0, height - viewport - readingOffset);
    }
    if (fromBottom <= -viewport || fromBottom >= height) return 0;
    return fromBottom;
  }
}

class _TimelineDestination {
  _TimelineDestination(
    this.id,
    this.anchor,
    this.hold,
    this.alignTop, {
    this.offsetInRow,
  });

  final _TimelineRowOffset? offsetInRow;

  final String id;
  final RenderBox? Function()? anchor;
  final bool hold;
  final bool alignTop;
  final result = Completer<bool>();

  void finish(bool positioned) {
    if (!result.isCompleted) result.complete(positioned);
  }
}

class _RenderTimeline extends RenderSliverList {
  _RenderTimeline({
    required super.childManager,
    required this.timeline,
    required this.history,
    required this.indices,
    required this.items,
  });

  List<ChatTimelineItem> items;
  Map<String, int> indices;
  final _TimelineLayout timeline;
  final bool history;
  _TimelineDestination? _destination;

  Future<bool> reveal(
    String id, {
    RenderBox? Function()? anchor,
    bool hold = false,
    bool alignTop = true,
  }) {
    release();
    _visible.clear();
    final destination = _TimelineDestination(id, anchor, hold, alignTop);
    _destination = destination;
    markNeedsLayout();
    return destination.result.future;
  }

  void release({String? only}) {
    if (only != null && _destination?.id != only) return;
    if (history && timeline.current == this) timeline.savedHistory = null;
    _destination?.finish(false);
    _destination = null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    timeline.current = this;
    if (history && timeline.savedHistory != null) markNeedsLayout();
  }

  void _saveHistory() {
    final target = _destination;
    final offsets = <String, _TimelineRowOffset>{
      if (_previousScroll > 0)
        for (final row in _visible) row.id: _rowOffset(row.start, row.height),
    };
    timeline.savedHistory = (
      target: target != null && target.hold && target.result.isCompleted
          ? _TimelineDestination(
              target.id,
              target.anchor,
              true,
              target.alignTop,
            )
          : null,
      offsets: offsets,
      index: offsets.isEmpty ? null : indices[offsets.keys.first],
    );
  }

  @override
  void detach() {
    if (timeline.current == this) {
      if (history) _saveHistory();
      timeline.current = null;
    }
    release();
    _visible.clear();
    super.detach();
  }

  RenderBox? _row(int index) {
    for (var row = firstChild; row != null; row = childAfter(row)) {
      if (indexOf(row) == index) return row;
    }
    return null;
  }

  double? _seed(int index, {_TimelineDestination? destination}) {
    final box = constraints.asBoxConstraints();
    if (firstChild != null) collectGarbage(childCount, 0);
    if (!addInitialChild(index: index)) return null;
    firstChild!.layout(box, parentUsesSize: true);
    final alignment = destination == null
        ? 0.0
        : _offsetInRow(firstChild!, destination);
    final leading = math.max(
      0.0,
      constraints.viewportMainAxisExtent * _TimelineList.cache.value -
          alignment,
    );
    var before = 0.0;
    while (indexOf(firstChild!) > 0 && before <= leading) {
      final row = insertAndLayoutLeadingChild(box, parentUsesSize: true);
      if (row == null) break;
      before += row.size.height;
    }
    final first = indexOf(firstChild!);
    var offset = first == index ? 0.0 : first * before / (index - first);
    for (var row = firstChild; row != null; row = childAfter(row)) {
      (row.parentData! as SliverMultiBoxAdaptorParentData).layoutOffset =
          offset;
      offset += row.size.height;
    }
    return childScrollOffset(lastChild!)! + alignment;
  }

  double _offsetInRow(RenderBox row, _TimelineDestination destination) {
    if (!destination.alignTop) {
      return destination.offsetInRow?.resolve(
            row.size.height,
            constraints.viewportMainAxisExtent,
          ) ??
          0.0;
    }
    final anchor = destination.anchor?.call();
    final inset = anchor != null && anchor.hasSize
        ? anchor.localToGlobal(Offset.zero, ancestor: row).dy
        : 0.0;
    return constraints.axisDirection == AxisDirection.up
        ? row.size.height - inset - constraints.viewportMainAxisExtent
        : inset;
  }

  bool _correct(double offset) {
    final delta = math.max(0.0, offset) - constraints.scrollOffset;
    if (delta.abs() <= precisionErrorTolerance) return false;
    geometry = SliverGeometry(scrollOffsetCorrection: delta);
    return true;
  }

  final _visible = <({String id, double start, double height})>[];
  double _previousScroll = 0;
  double _previousExtent = 0;

  _TimelineRowOffset _rowOffset(double start, double height) {
    final fromBottom = _previousScroll - start;
    final fromTop = height - fromBottom - _previousExtent;
    return _TimelineRowOffset(
      fromBottom,
      fromBottom >= 0 && fromTop >= 0 ? fromTop : null,
    );
  }

  void _rememberVisibleRows() {
    _visible.clear();
    if (constraints.axisDirection != AxisDirection.up) return;
    _previousScroll = constraints.scrollOffset;
    _previousExtent = constraints.viewportMainAxisExtent;
    final end = _previousScroll + _previousExtent;
    for (var row = firstChild; row != null; row = childAfter(row)) {
      final start = childScrollOffset(row)!;
      if (start >= end) break;
      final index = indexOf(row);
      if (start + row.size.height <= _previousScroll || index >= items.length) {
        continue;
      }
      final item = items[index];
      if (_isKeyboardHistoryItem(item)) {
        _visible.add((id: item.id, start: start, height: row.size.height));
      }
    }
  }

  double _displacement() {
    if (_visible.isEmpty || constraints.axisDirection != AxisDirection.up) {
      return 0;
    }
    var row = firstChild;
    if (row == null) return 0;
    final firstOffset = childScrollOffset(row);
    if (firstOffset == null) return 0;
    final pixels = constraints.scrollOffset;
    final extent = constraints.viewportMainAxisExtent;
    final box = constraints.asBoxConstraints();
    if (pixels == 0 && _previousScroll == 0) {
      final newest = _visible.first;
      if (indices[newest.id] != 0 || indexOf(row) != 0) return 0;
      row.layout(box, parentUsesSize: true);
      return math.max(0.0, row.size.height - math.max(extent, newest.height));
    }

    var start = firstOffset;
    for (final previous in _visible) {
      final index = indices[previous.id];
      if (index == null ||
          previous.start >= pixels + extent ||
          previous.start + previous.height <= pixels) {
        continue;
      }
      while (row != null && indexOf(row) < index) {
        row.layout(box, parentUsesSize: true);
        start += row.size.height;
        row = childAfter(row);
      }
      if (row == null) return 0;
      if (indexOf(row) != index) continue;
      row.layout(box, parentUsesSize: true);
      if (_visible.length == 1 &&
          (row.size.height != previous.height || extent != _previousExtent)) {
        final offset = _rowOffset(previous.start, previous.height);
        if (offset.fromTop != null) {
          return start +
              offset.resolve(row.size.height, extent) -
              _previousScroll;
        }
      }
      if (row.size.height == previous.height) return start - previous.start;
    }
    return 0;
  }

  @override
  void performLayout() {
    final saved = timeline.savedHistory;
    if (history && saved != null) {
      timeline.savedHistory = null;
      final target = saved.target;
      if (target != null && indices.containsKey(target.id)) {
        _destination = target;
      } else {
        for (final row in saved.offsets.entries) {
          if (!indices.containsKey(row.key)) continue;
          _destination = _TimelineDestination(
            row.key,
            null,
            false,
            false,
            offsetInRow: row.value,
          );
          break;
        }
        final index = saved.index;
        if (_destination == null && index != null && items.isNotEmpty) {
          final offset = _seed(math.min(index, items.length - 1));
          if (offset != null && _correct(offset)) return;
        }
      }
    }
    final destination = _destination;
    if (history &&
        destination == null &&
        constraints.scrollOffset == 0 &&
        _previousScroll > 0) {
      _visible.clear();
      if (firstChild != null && indexOf(firstChild!) > 0) {
        collectGarbage(childCount, 0);
      }
    }
    final index = destination == null ? null : indices[destination.id];
    if (destination != null && index == null) release();
    if (index != null && destination != null && _row(index) == null) {
      final offset = destination.result.isCompleted
          ? null
          : _seed(index, destination: destination);
      if (offset == null) {
        release();
      } else if (_correct(offset)) {
        return;
      }
    }
    final delta = _displacement();
    if (delta.abs() > precisionErrorTolerance &&
        _correct(constraints.scrollOffset + delta)) {
      _visible.clear();
      return;
    }
    super.performLayout();
    if (geometry!.scrollOffsetCorrection != null) return;
    if (index == null || destination == null || _destination != destination) {
      _rememberVisibleRows();
      return;
    }
    final row = _row(index);
    if (row == null) {
      release();
      return;
    }
    final end = geometry!.scrollExtent - constraints.viewportMainAxisExtent;
    final offset = childScrollOffset(row)! + _offsetInRow(row, destination);
    if (_correct(math.min(end, offset))) return;
    _rememberVisibleRows();
    destination.finish(true);
    if (!destination.hold) release();
  }
}

class _ChatMessageListState extends State<_ChatMessageList>
    with SingleTickerProviderStateMixin, AxiPageFade {
  final _localLayout = _TimelineLayout();
  bool _scrollToBottomVisible = false;
  bool _renderedMessagesNotificationScheduled = false;
  bool _renderedMessagesNotificationForced = false;
  bool _leftAfterFailure = false;
  late final ScrollController _scrollController;
  final _mountedRows = <String, ({Object owner, ChatTimelineItem item})>{};
  List<String> _lastHydrationSignatures = const <String>[];

  @override
  void initState() {
    super.initState();
    final controller =
        widget.messageListOptions.scrollController ?? ScrollController();
    _scrollController = controller..addListener(_handleScroll);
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
    } else if (oldWidget.isLoadingEarlier || widget.isLoadingEarlier) {
      fadeAppendedPage(
        oldWidget.items.map((item) => item.id),
        widget.items.map((item) => item.id),
      );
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
    final timeline = history?.layout ?? _localLayout;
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
                    if (!_scrollController.hasClients) return;
                    final position = _scrollController.position;
                    position.jumpTo(position.minScrollExtent);
                  },
                ),
              );
    final failed = widget.failed && !_leftAfterFailure;
    final showHistoryFooter =
        widget.isLoadingEarlier || failed || widget.exhausted;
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
        if (!_scrollController.hasClients) return;
        final position = _scrollController.position;
        final available = direction == position.axisDirection
            ? position.extentAfter
            : position.extentBefore;
        if (available > 0) _releaseRowFocus();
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
                            child: _TimelineList(
                              layout: timeline,
                              items: items,
                              indices: itemIndexById,
                              key: widget.showSearchResults
                                  ? const PageStorageKey('chat-search-results')
                                  : PageStorageKey((
                                      'chat-timeline',
                                      history?.chatId,
                                    )),
                              addSemanticIndexes: false,
                              findChildIndexCallback: (key) {
                                if (key is! ValueKey<String>) return null;
                                return itemIndexById[key.value];
                              },
                              physics: messageListOptions.scrollPhysics,
                              padding: .zero,
                              controller: _scrollController,
                              reverse: !widget.showSearchResults,
                              itemCount:
                                  items.length + (showHistoryFooter ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == items.length) {
                                  if (widget.failed || widget.exhausted) {
                                    return Padding(
                                      padding: .all(context.spacing.m),
                                      child: Column(
                                        children: [
                                          Text(
                                            widget.failed
                                                ? widget.showSearchResults
                                                      ? context
                                                            .l10n
                                                            .chatSearchFailed
                                                      : context
                                                            .l10n
                                                            .folderLoadMessagesFailed
                                                : context
                                                      .l10n
                                                      .historyOlderExhausted,
                                            style: context.textTheme.supporting,
                                          ),
                                          if (widget.failed)
                                            AxiButton.ghost(
                                              onPressed: messageListOptions
                                                  .onLoadEarlier,
                                              child: Text(
                                                widget.showSearchResults
                                                    ? context
                                                          .l10n
                                                          .folderLoadMore
                                                    : context
                                                          .l10n
                                                          .chatHistoryLoadOlder,
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  }
                                  return messageListOptions
                                          .loadEarlierBuilder ??
                                      Padding(
                                        padding: .all(context.spacing.m),
                                        child: const Center(
                                          child: AxiProgressIndicator(),
                                        ),
                                      );
                                }
                                final previousItem = index < items.length - 1
                                    ? items[index + 1]
                                    : null;
                                final nextItem = index > 0
                                    ? items[index - 1]
                                    : null;
                                final visualOrder = widget.showSearchResults
                                    ? index + 1
                                    : items.length - index;
                                final row = FadeTransition(
                                  opacity: pageOpacity(items[index].id),
                                  child: _ChatMessageListRow(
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
                                    onRegister: _registerRow,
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

  void _handleScroll() {
    if (widget.showSearchResults || !_scrollController.hasClients) return;
    _updateScrollToBottom(_scrollController.position);
  }

  bool _handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    if (!widget.showSearchResults) {
      _updateScrollToBottom(notification.metrics);
      _ChatHistoryScope.maybeOf(context)?.onTimelineMetricsChanged?.call();
    }
    return false;
  }

  void _updateScrollToBottom(ScrollMetrics metrics) {
    const scrollToBottomThreshold = 200.0;
    if (metrics.extentBefore > scrollToBottomThreshold) {
      _showScrollToBottom();
    } else {
      _hideScrollToBottom();
    }
  }

  void _releaseRowFocus() {
    final controller = _ChatHistoryScope.maybeOf(context)?.controller;
    if (controller == null || !controller.hasFocus) return;
    unawaited(controller.focusCurrent(reveal: false));
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails == null) {
      final timeline =
          _ChatHistoryScope.maybeOf(context)?.layout ?? _localLayout;
      timeline.current?.release();
    } else if (notification is ScrollStartNotification) {
      _releaseRowFocus();
      widget.onUserScrollIntent();
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      widget.onUserScrollIntent();
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      widget.onUserScrollIntent();
    }
    return false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      _releaseRowFocus();
      widget.onUserScrollIntent();
    }
  }

  bool _handleEmailHtmlEmbeddedScrollIntent(
    EmailHtmlEmbeddedScrollIntentNotification notification,
  ) {
    widget.onUserScrollIntent();
    return false;
  }

  void _registerRow(ChatTimelineItem item, Object owner) {
    final previous = _mountedRows[item.id];
    _mountedRows[item.id] = (owner: owner, item: item);
    if (previous?.owner != owner) widget.onTimelineItemMounted(item.id);
    if (item is ChatTimelineMessageItem ||
        previous?.item is ChatTimelineMessageItem) {
      _scheduleRenderedMessagesChanged();
    }
  }

  void _unregisterRow(String id, Object owner) {
    final row = _mountedRows[id];
    if (row == null || row.owner != owner) return;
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
  return !DateUtils.isSameDay(previousItem.createdAt, item.createdAt) ||
      (messageListOptions.separatorFrequency == SeparatorFrequency.hours &&
          previousItem.createdAt.hour != item.createdAt.hour);
}
