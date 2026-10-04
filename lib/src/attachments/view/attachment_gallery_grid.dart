// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/attachments/view/attachment_gallery_view.dart';

class _AttachmentGalleryGrid extends SliverMultiBoxAdaptorWidget {
  const _AttachmentGalleryGrid({
    required super.delegate,
    required this.crossAxisCount,
    required this.mainAxisSpacing,
    required this.crossAxisSpacing,
  }) : assert(crossAxisCount > 0),
       assert(mainAxisSpacing >= 0),
       assert(crossAxisSpacing >= 0);

  final int crossAxisCount;
  final double mainAxisSpacing;
  final double crossAxisSpacing;

  @override
  SliverMultiBoxAdaptorElement createElement() =>
      SliverMultiBoxAdaptorElement(this, replaceMovedChildren: true);

  @override
  _RenderAttachmentGalleryGrid createRenderObject(BuildContext context) =>
      _RenderAttachmentGalleryGrid(
        childManager: context as SliverMultiBoxAdaptorElement,
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: mainAxisSpacing,
        crossAxisSpacing: crossAxisSpacing,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAttachmentGalleryGrid renderObject,
  ) {
    renderObject.updateLayout(
      crossAxisCount: crossAxisCount,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
    );
  }

  @override
  double? estimateMaxScrollOffset(
    SliverConstraints? constraints,
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) {
    final estimate = super.estimateMaxScrollOffset(
      constraints,
      firstIndex,
      lastIndex,
      leadingScrollOffset,
      trailingScrollOffset,
    );
    if (estimate != null) return estimate;
    final count = delegate.estimatedChildCount;
    if (count == null) return null;
    final rows = (count + crossAxisCount - 1) ~/ crossAxisCount;
    final firstRow = firstIndex ~/ crossAxisCount;
    final lastRow = lastIndex ~/ crossAxisCount;
    final averageExtent =
        (trailingScrollOffset - leadingScrollOffset + mainAxisSpacing) /
        (lastRow - firstRow + 1);
    return trailingScrollOffset + averageExtent * (rows - lastRow - 1);
  }
}

class _RenderAttachmentGalleryGrid extends RenderSliverMultiBoxAdaptor {
  _RenderAttachmentGalleryGrid({
    required super.childManager,
    required int crossAxisCount,
    required double mainAxisSpacing,
    required double crossAxisSpacing,
  }) : _crossAxisCount = crossAxisCount,
       _mainAxisSpacing = mainAxisSpacing,
       _crossAxisSpacing = crossAxisSpacing;

  int _crossAxisCount;
  double _mainAxisSpacing;
  double _crossAxisSpacing;

  void updateLayout({
    required int crossAxisCount,
    required double mainAxisSpacing,
    required double crossAxisSpacing,
  }) {
    if (_crossAxisCount == crossAxisCount &&
        _mainAxisSpacing == mainAxisSpacing &&
        _crossAxisSpacing == crossAxisSpacing) {
      return;
    }
    _crossAxisCount = crossAxisCount;
    _mainAxisSpacing = mainAxisSpacing;
    _crossAxisSpacing = crossAxisSpacing;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! SliverGridParentData) {
      child.parentData = SliverGridParentData();
    }
  }

  @override
  double childCrossAxisPosition(RenderBox child) =>
      (child.parentData! as SliverGridParentData).crossAxisOffset!;

  ({RenderBox first, RenderBox last, double extent}) _layoutRow(
    RenderBox first,
    BoxConstraints childConstraints,
  ) {
    assert(indexOf(first) % _crossAxisCount == 0);
    first.layout(childConstraints, parentUsesSize: true);
    var last = first;
    var extent = paintExtentOf(first);
    final endIndex = indexOf(first) + _crossAxisCount;
    for (var index = indexOf(first) + 1; index < endIndex; index++) {
      var child = childAfter(last);
      if (child == null || indexOf(child) != index) {
        child = insertAndLayoutChild(
          childConstraints,
          after: last,
          parentUsesSize: true,
        );
        if (child == null) break;
      } else {
        child.layout(childConstraints, parentUsesSize: true);
      }
      extent = math.max(extent, paintExtentOf(child));
      last = child;
    }
    return (first: first, last: last, extent: extent);
  }

  void _positionRow(
    ({RenderBox first, RenderBox last, double extent}) row,
    double scrollOffset,
    double crossAxisExtent,
  ) {
    var child = row.first;
    while (true) {
      final parentData = child.parentData! as SliverGridParentData;
      final crossAxisOffset =
          (indexOf(child) % _crossAxisCount) *
          (crossAxisExtent + _crossAxisSpacing);
      parentData
        ..layoutOffset = scrollOffset
        ..crossAxisOffset =
            axisDirectionIsReversed(constraints.crossAxisDirection)
            ? constraints.crossAxisExtent - crossAxisExtent - crossAxisOffset
            : crossAxisOffset;
      if (child == row.last) break;
      child = childAfter(child)!;
    }
  }

  @override
  void performLayout() {
    childManager.didStartLayout();
    childManager.setDidUnderflow(false);
    final scrollOffset = constraints.scrollOffset + constraints.cacheOrigin;
    final targetEnd = scrollOffset + constraints.remainingCacheExtent;
    final crossAxisExtent = math.max(
      0.0,
      (constraints.crossAxisExtent -
              _crossAxisSpacing * (_crossAxisCount - 1)) /
          _crossAxisCount,
    );
    final childConstraints = constraints.asBoxConstraints(
      crossAxisExtent: crossAxisExtent,
    );
    collectGarbage(0, 0);

    var invalidLeadingChildren = 0;
    var anchor = firstChild;
    while (anchor != null && childScrollOffset(anchor) == null) {
      invalidLeadingChildren++;
      anchor = childAfter(anchor);
    }
    collectGarbage(invalidLeadingChildren, 0);
    if (firstChild == null && !addInitialChild()) {
      geometry = SliverGeometry.zero;
      childManager.didFinishLayout();
      return;
    }

    if (scrollOffset == 0 && indexOf(firstChild!) >= _crossAxisCount) {
      collectGarbage(childCount, 0);
      if (!addInitialChild()) {
        geometry = SliverGeometry.zero;
        childManager.didFinishLayout();
        return;
      }
    }

    var rowOffset = childScrollOffset(firstChild!)!;
    final firstRowIndex =
        (indexOf(firstChild!) ~/ _crossAxisCount) * _crossAxisCount;
    while (indexOf(firstChild!) > firstRowIndex) {
      insertAndLayoutLeadingChild(childConstraints, parentUsesSize: true);
    }
    var row = _layoutRow(firstChild!, childConstraints);
    if (indexOf(row.first) == 0) rowOffset = 0;
    _positionRow(row, rowOffset, crossAxisExtent);

    while (rowOffset > scrollOffset && indexOf(row.first) > 0) {
      final precedingRowIndex = indexOf(row.first) - _crossAxisCount;
      while (indexOf(firstChild!) > precedingRowIndex) {
        insertAndLayoutLeadingChild(childConstraints, parentUsesSize: true);
      }
      row = _layoutRow(firstChild!, childConstraints);
      rowOffset -= row.extent + _mainAxisSpacing;
      if (rowOffset < 0) {
        _positionRow(row, 0, crossAxisExtent);
        geometry = SliverGeometry(scrollOffsetCorrection: -rowOffset);
        return;
      }
      _positionRow(row, rowOffset, crossAxisExtent);
      if (rowOffset >= targetEnd) {
        collectGarbage(
          0,
          calculateTrailingGarbage(lastIndex: indexOf(row.last)),
        );
      }
    }
    if (indexOf(row.first) == 0 && rowOffset != 0) {
      _positionRow(row, 0, crossAxisExtent);
      geometry = SliverGeometry(
        scrollOffsetCorrection: -math.min(rowOffset, constraints.scrollOffset),
      );
      return;
    }

    var firstVisibleOffset = rowOffset;
    var endOffset = rowOffset + row.extent;
    var reachedEnd = false;
    while (endOffset < targetEnd || endOffset < scrollOffset) {
      var next = childAfter(row.last);
      if (next == null || indexOf(next) != indexOf(row.last) + 1) {
        next = insertAndLayoutChild(
          childConstraints,
          after: row.last,
          parentUsesSize: true,
        );
      }
      if (next == null) {
        reachedEnd = true;
        break;
      }
      rowOffset = endOffset + _mainAxisSpacing;
      row = _layoutRow(next, childConstraints);
      _positionRow(row, rowOffset, crossAxisExtent);
      if (endOffset < scrollOffset) {
        collectGarbage(
          calculateLeadingGarbage(firstIndex: indexOf(row.first)),
          0,
        );
        firstVisibleOffset = rowOffset;
      }
      endOffset = rowOffset + row.extent;
    }
    collectGarbage(0, calculateTrailingGarbage(lastIndex: indexOf(row.last)));
    assert(debugAssertChildListIsNonEmptyAndContiguous());

    final maxScrollOffset = reachedEnd
        ? endOffset
        : childManager.estimateMaxScrollOffset(
            constraints,
            firstIndex: indexOf(firstChild!),
            lastIndex: indexOf(row.last),
            leadingScrollOffset: firstVisibleOffset,
            trailingScrollOffset: endOffset,
          );
    geometry = SliverGeometry(
      scrollExtent: maxScrollOffset,
      paintExtent: calculatePaintOffset(
        constraints,
        from: firstVisibleOffset,
        to: endOffset,
      ),
      cacheExtent: calculateCacheOffset(
        constraints,
        from: firstVisibleOffset,
        to: endOffset,
      ),
      maxPaintExtent: maxScrollOffset,
      hasVisualOverflow:
          endOffset >
              constraints.scrollOffset + constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0,
    );
    if (maxScrollOffset == endOffset) childManager.setDidUnderflow(true);
    childManager.didFinishLayout();
  }
}
