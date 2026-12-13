// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_adaptive_layout.dart';
import 'package:material_ui/material_ui.dart';

class CalendarMobileSplitScaffold extends StatelessWidget {
  const CalendarMobileSplitScaffold({
    super.key,
    required this.tabController,
    required this.primaryPane,
    required this.secondaryPane,
    required this.dragOverlay,
    required this.tabBar,
    required this.headerBuilder,
    this.safeAreaTop = false,
    this.safeAreaBottom = false,
  });

  final TabController tabController;
  final Widget primaryPane;
  final Widget secondaryPane;
  final Widget dragOverlay;
  final Widget tabBar;
  final Widget Function(BuildContext context, bool showingPrimaryTab)
  headerBuilder;
  final bool safeAreaTop;
  final bool safeAreaBottom;

  @override
  Widget build(BuildContext context) {
    Widget content = ScaffoldMessenger(
      child: Scaffold(
        primary: false,
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        bottomNavigationBar: tabBar,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _CalendarMobilePane(
                      tabController: tabController,
                      index: 0,
                      header: headerBuilder(context, true),
                      child: primaryPane,
                    ),
                    _CalendarMobilePane(
                      tabController: tabController,
                      index: 1,
                      header: headerBuilder(context, false),
                      child: secondaryPane,
                    ),
                  ],
                ),
              ),
            ),
            dragOverlay,
          ],
        ),
      ),
    );

    if (safeAreaTop || safeAreaBottom) {
      content = SafeArea(
        top: safeAreaTop,
        bottom: safeAreaBottom,
        child: content,
      );
    }

    return content;
  }
}

class _CalendarMobilePane extends StatelessWidget {
  const _CalendarMobilePane({
    required this.tabController,
    required this.index,
    required this.header,
    required this.child,
  });

  final TabController tabController;
  final int index;
  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: tabController.animation!,
        builder: (context, child) {
          final delta = index - tabController.animation!.value;
          return Transform.translate(
            offset: Offset(
              constraints.maxWidth *
                  (Directionality.of(context) == TextDirection.rtl
                      ? -delta
                      : delta),
              0,
            ),
            child: AxiPaneSlot(
              visible: delta.abs() < 1,
              active: tabController.index == index,
              child: child!,
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class CalendarDesktopSplitScaffold extends StatelessWidget {
  const CalendarDesktopSplitScaffold({
    super.key,
    required this.sidebar,
    required this.content,
    this.topHeader,
    this.bodyHeader,
  });

  final Widget sidebar;
  final Widget content;
  final Widget? topHeader;
  final Widget? bodyHeader;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?topHeader,
        Expanded(
          child: Row(
            children: [
              sidebar,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?bodyHeader,
                    Expanded(child: content),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
