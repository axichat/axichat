// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class AxiLink extends StatefulWidget {
  const AxiLink({
    super.key,
    required this.text,
    required this.link,
    this.confirmBeforeOpen = true,
    this.inline = false,
  });

  final String text;
  final String link;
  final bool confirmBeforeOpen;
  final bool inline;

  @override
  State<AxiLink> createState() => _AxiLinkState();
}

class _AxiLinkState extends State<AxiLink> {
  Future<void>? _opening;

  Future<void> _open() {
    final active = _opening;
    if (active != null) return active;
    final opening = openAxiLink(
      context,
      link: widget.link,
      confirmBeforeOpen: widget.confirmBeforeOpen,
    );
    setState(() {
      _opening = opening;
    });
    return opening.whenComplete(() {
      if (mounted && identical(_opening, opening)) {
        setState(() => _opening = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AxiButton.link(
      size: widget.inline ? AxiButtonSize.inline : AxiButtonSize.regular,
      semanticLink: Uri.tryParse(widget.link),
      busy: _opening != null,
      onPressed: _opening == null ? _open : null,
      child: Text(widget.text),
    );
  }
}

Future<void> openAxiLink(
  BuildContext context, {
  required String link,
  bool confirmBeforeOpen = true,
}) async {
  final l10n = context.l10n;
  final report = assessLinkSafety(raw: link, kind: LinkSafetyKind.message);
  if (report == null || !report.isSafe) {
    _showSnackbar(context, l10n.chatInvalidLink(link.trim()));
    return;
  }
  if (!confirmBeforeOpen) {
    await _openLink(context, report);
    return;
  }
  final hostLabel = formatLinkSchemeHostLabel(report);
  final baseMessage = report.needsWarning
      ? l10n.chatOpenLinkWarningMessage(report.displayUri, hostLabel)
      : l10n.chatOpenLinkMessage(report.displayUri, hostLabel);
  final warningBlock = formatLinkWarningText(report.warnings);
  final action = await showLinkActionDialog(
    context,
    title: l10n.chatOpenLinkTitle,
    message: '$baseMessage$warningBlock',
    openLabel: l10n.chatOpenLinkConfirm,
    copyLabel: l10n.chatActionCopy,
    cancelLabel: l10n.commonCancel,
  );
  if (!context.mounted) return;
  if (action == null) return;
  if (action == LinkAction.copy) {
    await Clipboard.setData(ClipboardData(text: report.displayUri));
    return;
  }
  await _openLink(context, report);
}

Future<void> _openLink(BuildContext context, LinkSafetyReport report) async {
  final l10n = context.l10n;
  try {
    final launched = await launchUrl(
      report.uri,
      mode: LaunchMode.externalApplication,
    );
    if (launched || !context.mounted) return;
  } on PlatformException {
    if (!context.mounted) return;
  } on MissingPluginException {
    if (!context.mounted) return;
  }
  if (context.mounted) {
    _showSnackbar(context, l10n.chatUnableToOpenHost(report.displayHost));
  }
}

void _showSnackbar(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      AxiSnackBar(
        content: Text(message),
        duration: context.motion.shortSnackBarDuration,
      ),
    );
}

class AxiLinkDetector extends StatelessWidget {
  const AxiLinkDetector({super.key, required this.onTap, required this.child});

  final void Function()? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AxiButton.link(onPressed: onTap, child: child);
  }
}
