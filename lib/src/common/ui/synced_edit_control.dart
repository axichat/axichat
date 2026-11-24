// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SyncedEditScope extends InheritedNotifier<ValueListenable<bool>> {
  const SyncedEditScope({
    super.key,
    required ValueListenable<bool> ready,
    required super.child,
  }) : super(notifier: ready);
}

extension SyncedEditFeedback on BuildContext {
  bool get canEditSynced =>
      dependOnInheritedWidgetOfExactType<SyncedEditScope>()?.notifier?.value ==
      true;
  String? get settingOfflineReason =>
      canEditSynced ? null : l10n.syncedSettingOffline;
  String? get contactOfflineReason =>
      canEditSynced ? null : l10n.syncedContactOffline;
}

class SyncedEditControl extends StatelessWidget {
  const SyncedEditControl({
    super.key,
    required this.reason,
    required this.child,
  });
  final String? reason;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reason == null) return child;
    return AxiButtonInteraction(
      enabled: false,
      busy: false,
      disabledReason: reason,
      child: ExcludeFocus(
        child: IgnorePointer(
          child: Opacity(
            opacity: ShadTheme.of(context).disabledOpacity,
            child: child,
          ),
        ),
      ),
    );
  }
}
