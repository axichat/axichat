// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_collection_focus.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

Future<bool> revealAxiCollectionItem({
  required BuildContext context,
  required Object itemKey,
  required AxiCollectionFocusController collectionController,
  ScrollController? scrollController,
}) async {
  if (!context.mounted) return false;
  final scrollable = scrollController == null
      ? Scrollable.maybeOf(context)
      : null;
  while (context.mounted &&
      collectionController.isFocusRequestCurrent(itemKey)) {
    final targetContext = collectionController.itemContext(itemKey);
    final target = targetContext != null && targetContext.mounted
        ? _laidOutItem(targetContext)
        : null;
    if (target != null) {
      target.showOnScreen();
      return context.mounted &&
          collectionController.isFocusRequestCurrent(itemKey);
    }
    final position = scrollController == null
        ? scrollable?.position
        : scrollController.hasClients
        ? scrollController.position
        : null;
    if (position == null ||
        !position.hasContentDimensions ||
        position.viewportDimension <= 0) {
      return false;
    }
    final keys = collectionController.itemKeys;
    final targetIndex = keys.indexOf(itemKey);
    if (targetIndex < 0) return false;

    double nextOffset;
    if (targetIndex == 0) {
      nextOffset = position.minScrollExtent;
    } else if (targetIndex == keys.length - 1) {
      nextOffset = position.maxScrollExtent;
    } else {
      int? nearestIndex;
      double? nearestDistance;
      for (var index = 0; index < keys.length; index += 1) {
        final rowContext = collectionController.itemContext(keys[index]);
        if (rowContext == null || !rowContext.mounted) continue;
        final renderObject = _laidOutItem(rowContext);
        if (renderObject == null) continue;
        final viewport = RenderAbstractViewport.maybeOf(renderObject);
        if (viewport == null) continue;
        final offset = viewport.getOffsetToReveal(renderObject, 0).offset;
        final distance = (offset - position.pixels).abs();
        if (nearestDistance == null || distance < nearestDistance) {
          nearestDistance = distance;
          nearestIndex = index;
        }
      }
      if (nearestIndex == null) return false;
      nextOffset =
          position.pixels +
          (targetIndex > nearestIndex
              ? position.viewportDimension
              : -position.viewportDimension);
    }
    nextOffset = nextOffset.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (nextOffset == position.pixels) return false;
    position.jumpTo(nextOffset);
    await WidgetsBinding.instance.endOfFrame;
  }
  return false;
}

RenderObject? _laidOutItem(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject == null || !renderObject.attached) return null;
  if (renderObject is RenderBox && !renderObject.hasSize) return null;
  for (
    RenderObject? child = renderObject;
    child != null && child is! RenderAbstractViewport;
    child = child.parent
  ) {
    if (child.parentData case final SliverMultiBoxAdaptorParentData data
        when data.keptAlive || data.layoutOffset == null) {
      return null;
    }
  }
  return renderObject;
}

class AxiListInset extends InheritedWidget {
  const AxiListInset({
    super.key,
    required this.horizontal,
    required super.child,
  });

  final double horizontal;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AxiListInset>()?.horizontal ??
      0;

  @override
  bool updateShouldNotify(AxiListInset oldWidget) =>
      horizontal != oldWidget.horizontal;

  static List<Widget> slivers(BuildContext context, List<Widget> children) {
    final inset = context.dependOnInheritedWidgetOfExactType<AxiListInset>();
    if (inset == null) return children;
    return [
      for (final child in children)
        SliverPadding(
          key: child.key,
          padding: EdgeInsets.symmetric(horizontal: inset.horizontal),
          sliver: child,
        ),
    ];
  }
}

mixin AxiPageFade<T extends StatefulWidget> on State<T>, TickerProvider {
  AnimationController? _fade;
  Set<Object> _appended = const {};

  bool fadeAppendedPage(Iterable<Object> previous, Iterable<Object> current) {
    if (previous.isEmpty || current.length <= previous.length) return false;
    final keys = current.iterator;
    for (final key in previous) {
      if (!keys.moveNext() || keys.current != key) return false;
    }
    _fadePage(current.skip(previous.length));
    return true;
  }

  void _fadePage(Iterable<Object> keys) {
    if (context.reduceOrnamentalMotion) return;
    _appended = keys.toSet();
    (_fade ??= AnimationController(
      vsync: this,
      duration: baseAnimationDuration,
    )).forward(from: 0);
  }

  Animation<double> pageOpacity(Object key) {
    final fade = _fade;
    return fade != null && fade.isAnimating && _appended.contains(key)
        ? fade
        : kAlwaysCompleteAnimation;
  }

  @override
  void dispose() {
    _fade?.dispose();
    super.dispose();
  }
}

class AxiCollectionListView extends StatefulWidget {
  const AxiCollectionListView({
    super.key,
    required this.itemKeys,
    required this.itemBuilder,
    this.controller,
    this.header,
    this.footer,
    this.leadingSlivers = const <Widget>[],
    this.empty,
    this.emptyLabel,
    this.padding,
    this.physics,
    this.autofocus = false,
    this.onLoadMore,
    this.loadingMore = false,
    this.traverseItemChildren,
    this.scrollStorageKey,
  });

  final List<Object> itemKeys;
  final Widget Function(BuildContext context, int index, FocusNode focusNode)
  itemBuilder;
  final AxiCollectionFocusController? controller;
  final Widget? header;
  final Widget? footer;
  final List<Widget> leadingSlivers;
  final Widget? empty;
  final String? emptyLabel;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final bool autofocus;
  final VoidCallback? onLoadMore;
  final bool loadingMore;
  final bool Function(int index)? traverseItemChildren;
  final PageStorageKey<String>? scrollStorageKey;

  @override
  State<AxiCollectionListView> createState() => _AxiCollectionListViewState();
}

class _AxiCollectionListViewState extends State<AxiCollectionListView>
    with SingleTickerProviderStateMixin, AxiPageFade {
  final ScrollController _scrollController = ScrollController();
  AxiCollectionFocusController? _internalController;

  AxiCollectionFocusController get _controller =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = AxiCollectionFocusController();
    }
  }

  @override
  void didUpdateWidget(covariant AxiCollectionListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.loadingMore || oldWidget.loadingMore) &&
        oldWidget.itemKeys.isNotEmpty &&
        widget.itemKeys.length > oldWidget.itemKeys.length) {
      final added = widget.itemKeys.toSet()..removeAll(oldWidget.itemKeys);
      if (added.length == widget.itemKeys.length - oldWidget.itemKeys.length) {
        _fadePage(added);
      }
    } else if (widget.onLoadMore != null || oldWidget.onLoadMore != null) {
      fadeAppendedPage(oldWidget.itemKeys, widget.itemKeys);
    }
    if (widget.controller == null) {
      _internalController ??= AxiCollectionFocusController();
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<bool> _revealItem(Object itemKey) => revealAxiCollectionItem(
    context: context,
    itemKey: itemKey,
    collectionController: _controller,
    scrollController: _scrollController,
  );

  @override
  Widget build(BuildContext context) {
    final indexes = <Key, int>{
      for (var index = 0; index < widget.itemKeys.length; index += 1)
        ValueKey(widget.itemKeys[index]): index,
    };
    final list = AxiCollectionFocus.sliver(
      controller: _controller,
      itemKeys: widget.itemKeys,
      autofocus: widget.autofocus,
      revealItem: _revealItem,
      emptyLabel: widget.emptyLabel,
      child: widget.itemKeys.isEmpty
          ? widget.footer == null
                ? SliverFillRemaining(
                    hasScrollBody: false,
                    child: widget.empty ?? const SizedBox.shrink(),
                  )
                : SliverToBoxAdapter(
                    child: widget.empty ?? const SizedBox.shrink(),
                  )
          : SliverList.builder(
              itemCount: widget.itemKeys.length,
              findChildIndexCallback: (key) => indexes[key],
              itemBuilder: (context, index) => AxiCollectionItem(
                key: ValueKey(widget.itemKeys[index]),
                itemKey: widget.itemKeys[index],
                traverseChildren:
                    widget.traverseItemChildren?.call(index) == true,
                builder: (context, focusNode) => FadeTransition(
                  opacity: pageOpacity(widget.itemKeys[index]),
                  child: widget.itemBuilder(context, index, focusNode),
                ),
              ),
            ),
    );
    return AxiPaginationBoundary(
      controller: _scrollController,
      itemCount: widget.itemKeys.length,
      trailingInset:
          widget.padding?.resolve(Directionality.of(context)).bottom ?? 0,
      onLoadMore: widget.onLoadMore,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is UserScrollNotification &&
              notification.direction != ScrollDirection.idle) {
            _controller.cancelPendingReveal();
          }
          return false;
        },
        child: CustomScrollView(
          key: widget.scrollStorageKey,
          controller: _scrollController,
          physics: widget.physics,
          slivers: AxiListInset.slivers(context, [
            ...widget.leadingSlivers,
            if (widget.header != null)
              SliverToBoxAdapter(
                key: const ValueKey('collection-header'),
                child: widget.header,
              ),
            SliverPadding(
              key: const ValueKey('collection-list'),
              padding: widget.padding ?? EdgeInsets.zero,
              sliver: list,
            ),
            if (widget.footer case final footer?)
              SliverToBoxAdapter(child: footer),
          ]),
        ),
      ),
    );
  }
}

class AxiPaginationBoundary extends StatefulWidget {
  const AxiPaginationBoundary({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.onLoadMore,
    required this.child,
    this.trailingInset = 0,
  });

  final ScrollController controller;
  final int itemCount;
  final VoidCallback? onLoadMore;
  final Widget child;
  final double trailingInset;

  @override
  State<AxiPaginationBoundary> createState() => _AxiPaginationBoundaryState();
}

class _AxiPaginationBoundaryState extends State<AxiPaginationBoundary> {
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        AxiRouteVisibility.isCurrentOf(context);
    if (visible && !_visible) _checkLayout();
    _visible = visible;
  }

  @override
  void didUpdateWidget(AxiPaginationBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onLoadMore == null ||
        oldWidget.itemCount != widget.itemCount ||
        oldWidget.trailingInset != widget.trailingInset) {
      _checkLayout();
    }
  }

  Future<void>? _scheduled;

  Future<void> _checkLayout() async {
    if (widget.onLoadMore == null) return;
    final frame = WidgetsBinding.instance.endOfFrame;
    if (_scheduled == frame) return;
    _scheduled = frame;
    await frame;
    if (!mounted || !_visible || !widget.controller.hasClients) return;
    final position = widget.controller.position;
    if (position.hasContentDimensions &&
        position.viewportDimension > 0 &&
        position.extentAfter <=
            widget.trailingInset + precisionErrorTolerance) {
      widget.onLoadMore?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0 && _visible) _checkLayout();
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (notification) {
          if (_visible &&
              notification.depth == 0 &&
              (notification.scrollDelta ?? 0) > 0 &&
              notification.metrics.extentAfter <=
                  widget.trailingInset + precisionErrorTolerance) {
            _checkLayout();
          }
          return false;
        },
        child: widget.child,
      ),
    );
  }
}
