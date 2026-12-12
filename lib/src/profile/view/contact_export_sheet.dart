// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/utils/contact_exporter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ContactExportFormatMenuButton extends StatefulWidget {
  const ContactExportFormatMenuButton({
    super.key,
    required this.iconData,
    required this.label,
    required this.loading,
    this.busy = false,
    required this.onSelected,
  });

  final IconData iconData;
  final String label;
  final bool loading;
  final bool busy;
  final ValueChanged<ContactExportFormat>? onSelected;

  @override
  State<ContactExportFormatMenuButton> createState() =>
      _ContactExportFormatMenuButtonState();
}

class _ContactExportFormatMenuButtonState
    extends State<ContactExportFormatMenuButton> {
  final AxiPopoverController _controller = AxiPopoverController();

  bool get _enabled =>
      !widget.loading && !widget.busy && widget.onSelected != null;

  @override
  void didUpdateWidget(covariant ContactExportFormatMenuButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.isOpen && !_enabled) {
      _controller.hide();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSelected = widget.onSelected;
    return AxiPopover(
      controller: _controller,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (context) => AxiMenu(
        actions: [
          for (final format in ContactExportFormat.values)
            AxiMenuAction(
              key: format,
              label: format.title(context.l10n),
              icon: format.icon,
              enabled: _enabled,
              onPressed: _enabled
                  ? () {
                      _controller.hide();
                      onSelected?.call(format);
                    }
                  : null,
            ),
        ],
      ),
      child: AxiListButton(
        leading: Icon(widget.iconData, size: context.sizing.menuItemIconSize),
        loading: widget.loading,
        busy: widget.busy,
        onPressed: _enabled ? _controller.toggle : null,
        child: Text(widget.label),
      ),
    );
  }
}

extension ContactExportFormatLabels on ContactExportFormat {
  String title(AppLocalizations l10n) => switch (this) {
    ContactExportFormat.csv => l10n.profileExportFormatCsvTitle,
    ContactExportFormat.vcard => l10n.profileExportFormatVcardTitle,
  };

  IconData get icon => switch (this) {
    ContactExportFormat.csv => LucideIcons.fileSpreadsheet,
    ContactExportFormat.vcard => LucideIcons.idCard,
  };
}
