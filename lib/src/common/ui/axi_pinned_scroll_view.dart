// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

class AxiPinnedScrollView extends StatefulWidget {
  const AxiPinnedScrollView({
    required this.header,
    required this.body,
    this.footer,
    this.physics,
    this.bodyViewportOverlay,
    this.fillViewport = false,
    super.key,
  });

  final Widget header;
  final Widget body;
  final Widget? footer;
  final ScrollPhysics? physics;
  final Widget? bodyViewportOverlay;
  final bool fillViewport;

  @override
  State<AxiPinnedScrollView> createState() => _AxiPinnedScrollViewState();
}

class _AxiPinnedScrollViewState extends State<AxiPinnedScrollView> {
  final ScrollController _outerController = ScrollController();
  final ScrollController _bodyController = ScrollController();
  final GlobalKey _bodyViewportKey = GlobalKey();

  @override
  void dispose() {
    _outerController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ScrollNotificationObserver(
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _outerController,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _outerController,
            physics: widget.physics,
            child: _PinnedScrollLayout(
              viewportHeight: constraints.maxHeight,
              minimumBodyHeight: context.sizing.iconButtonTapTarget,
              fillViewport: widget.fillViewport,
              children: [
                widget.header,
                Scrollbar(
                  controller: _bodyController,
                  thumbVisibility: true,
                  child: LayoutBuilder(
                    builder: (context, bodyConstraints) {
                      final body = SingleChildScrollView(
                        key: _bodyViewportKey,
                        controller: _bodyController,
                        physics: widget.physics,
                        child: widget.fillViewport
                            ? ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: bodyConstraints.minHeight,
                                ),
                                child: widget.body,
                              )
                            : widget.body,
                      );
                      final viewport = bodyConstraints.hasBoundedHeight
                          ? ScrollNotificationObserver(child: body)
                          : body;
                      final overlay = widget.bodyViewportOverlay;
                      if (overlay == null) return viewport;
                      return Stack(
                        fit: StackFit.passthrough,
                        children: [
                          viewport,
                          Positioned.fill(child: overlay),
                        ],
                      );
                    },
                  ),
                ),
                widget.footer ?? const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PinnedScrollLayout extends MultiChildRenderObjectWidget {
  const _PinnedScrollLayout({
    required this.viewportHeight,
    required this.minimumBodyHeight,
    required this.fillViewport,
    required super.children,
  });

  final double viewportHeight;
  final double minimumBodyHeight;
  final bool fillViewport;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPinnedScrollLayout(
        viewportHeight,
        minimumBodyHeight,
        fillViewport,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPinnedScrollLayout renderObject,
  ) {
    renderObject
      ..viewportHeight = viewportHeight
      ..minimumBodyHeight = minimumBodyHeight
      ..fillViewport = fillViewport;
  }
}

class _PinnedScrollParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderPinnedScrollLayout extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _RenderPinnedScrollLayout(
    this._viewportHeight,
    this._minimumBodyHeight,
    this._fillViewport,
  );

  double _viewportHeight;
  set viewportHeight(double value) {
    if (_viewportHeight == value) return;
    _viewportHeight = value;
    markNeedsLayout();
  }

  double _minimumBodyHeight;
  set minimumBodyHeight(double value) {
    if (_minimumBodyHeight == value) return;
    _minimumBodyHeight = value;
    markNeedsLayout();
  }

  bool _fillViewport;
  set fillViewport(bool value) {
    if (_fillViewport == value) return;
    _fillViewport = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PinnedScrollParentData) {
      child.parentData = _PinnedScrollParentData();
    }
  }

  @override
  void performLayout() {
    final RenderBox header = firstChild!;
    final RenderBox body = childAfter(header)!;
    final RenderBox footer = lastChild!;
    final BoxConstraints childConstraints = BoxConstraints.tightFor(
      width: constraints.maxWidth,
    );
    header.layout(childConstraints, parentUsesSize: true);
    footer.layout(childConstraints, parentUsesSize: true);
    final double remainingHeight =
        _viewportHeight - header.size.height - footer.size.height;
    body.layout(
      remainingHeight >= _minimumBodyHeight
          ? childConstraints.copyWith(
              minHeight: _fillViewport ? remainingHeight : 0,
              maxHeight: remainingHeight,
            )
          : childConstraints,
      parentUsesSize: true,
    );
    (header.parentData! as ContainerBoxParentData<RenderBox>).offset =
        Offset.zero;
    (body.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      0,
      header.size.height,
    );
    (footer.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      0,
      header.size.height + body.size.height,
    );
    size = constraints.constrain(
      Size(
        constraints.maxWidth,
        header.size.height + body.size.height + footer.size.height,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
