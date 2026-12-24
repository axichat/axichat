// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/axi_page_route.dart';
import 'package:material_ui/material_ui.dart';

enum _AccountPage { list, providers, form }

class LinkedAccountPages extends StatefulWidget {
  const LinkedAccountPages({
    super.key,
    required this.list,
    this.providers,
    required this.form,
    required this.onBack,
  });

  final Widget list;
  final Widget? providers;
  final Widget? form;
  final VoidCallback onBack;

  @override
  State<LinkedAccountPages> createState() => _LinkedAccountPagesState();
}

class _LinkedAccountPagesState extends State<LinkedAccountPages> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    if (!context.isMobilePlatform) {
      return widget.form ?? widget.providers ?? widget.list;
    }
    final pages = <Page<void>>[
      MaterialPage<void>(
        key: const ValueKey(_AccountPage.list),
        child: widget.list,
      ),
      if (widget.providers case final providers?)
        AxiPage<void>(
          key: const ValueKey(_AccountPage.providers),
          child: providers,
        ),
      if (widget.form case final form?)
        AxiPage<void>(key: const ValueKey(_AccountPage.form), child: form),
    ];
    return NavigatorPopHandler<void>(
      onPopWithResult: (_) => _navigatorKey.currentState?.maybePop(),
      child: Navigator(
        key: _navigatorKey,
        onDidRemovePage: (page) {
          if (mounted && page.key == pages.last.key) widget.onBack();
        },
        pages: pages,
      ),
    );
  }
}
