// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_collection_focus.dart';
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
    if (targetContext != null &&
        targetContext.mounted &&
        _laidOutItem(targetContext) != null) {
      await Scrollable.ensureVisible(targetContext);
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
    this.loadMoreOnLayout = true,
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
  final bool loadMoreOnLayout;
  final bool Function(int index)? traverseItemChildren;
  final PageStorageKey<String>? scrollStorageKey;

  @override
  State<AxiCollectionListView> createState() => _AxiCollectionListViewState();
}

class _AxiCollectionListViewState extends State<AxiCollectionListView> {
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
    if (widget.controller == null) {
      _internalController ??= AxiCollectionFocusController();
    }
    if (widget.loadMoreOnLayout &&
        widget.onLoadMore != null &&
        (oldWidget.onLoadMore == null ||
            oldWidget.itemKeys.length != widget.itemKeys.length)) {
      _checkVisibleEnd();
    }
  }

  Future<void> _checkVisibleEnd() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients || !widget.loadMoreOnLayout) {
      return;
    }
    final position = _scrollController.position;
    if (position.hasContentDimensions) {
      _loadMoreIfNeeded(position, layout: true);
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

  void _loadMoreIfNeeded(ScrollMetrics metrics, {bool layout = false}) {
    if (metrics.viewportDimension > 0 &&
        metrics.extentAfter <=
            (layout
                ? (widget.padding?.vertical ?? 0)
                : metrics.viewportDimension)) {
      widget.onLoadMore?.call();
    }
  }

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
          ? context.designMode.isRefined && widget.footer == null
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
                builder: (context, focusNode) =>
                    widget.itemBuilder(context, index, focusNode),
              ),
            ),
    );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (widget.loadMoreOnLayout && notification.depth == 0) {
          _loadMoreIfNeeded(notification.metrics, layout: true);
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is UserScrollNotification &&
              notification.direction != ScrollDirection.idle) {
            _controller.cancelPendingReveal();
          }
          if (notification.depth == 0 &&
              ((notification is ScrollUpdateNotification &&
                      (notification.scrollDelta ?? 0) > 0) ||
                  (notification is OverscrollNotification &&
                      notification.overscroll > 0))) {
            _loadMoreIfNeeded(notification.metrics);
          }
          return false;
        },
        child: CustomScrollView(
          key: widget.scrollStorageKey,
          controller: _scrollController,
          physics: widget.physics,
          slivers: [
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
          ],
        ),
      ),
    );
  }
}
