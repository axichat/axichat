// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SyncedEditScope extends InheritedNotifier<ValueListenable<bool>> {
  const SyncedEditScope({
    super.key,
    required ValueListenable<bool> ready,
    this.chatReady,
    this.rosterReady,
    required super.child,
  }) : super(notifier: ready);
  final bool Function(Chat)? chatReady;
  final bool Function(String)? rosterReady;

  @override
  bool updateShouldNotify(SyncedEditScope oldWidget) =>
      chatReady != oldWidget.chatReady ||
      rosterReady != oldWidget.rosterReady ||
      super.updateShouldNotify(oldWidget);
}

extension SyncedEditFeedback on BuildContext {
  bool get canEditSynced =>
      dependOnInheritedWidgetOfExactType<SyncedEditScope>()?.notifier?.value ==
      true;
  String? chatSettingOfflineReason(Chat chat) {
    final scope = dependOnInheritedWidgetOfExactType<SyncedEditScope>();
    return scope?.notifier?.value == true &&
            scope?.chatReady?.call(chat) == true
        ? null
        : l10n.syncedSettingOffline;
  }

  bool explainDisabledEdit(String? reason) {
    if (reason == null) return false;
    showDisabledActionFeedback(reason: reason);
    return true;
  }

  String? get settingOfflineReason =>
      canEditSynced ? null : l10n.syncedSettingOffline;
  String? get contactOfflineReason =>
      canEditSynced ? null : l10n.syncedContactOffline;

  String? chatContactOfflineReason(Chat chat) =>
      switch (chat.defaultTransport) {
        MessageTransport.email => contactOfflineReason,
        MessageTransport.xmpp => rosterContactOfflineReason(chat.accountJid),
      };

  String? chatRenameOfflineReason(Chat chat) =>
      chat.rosterContact == null ? null : chatContactOfflineReason(chat);

  String? rosterContactOfflineReason(String? accountJid) {
    if (accountJid == null) return l10n.syncedContactOffline;
    final scope = dependOnInheritedWidgetOfExactType<SyncedEditScope>();
    return scope?.rosterReady?.call(accountJid) == true
        ? null
        : l10n.syncedContactOffline;
  }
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
