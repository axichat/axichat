// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

export 'package:axichat/src/common/history_import.dart';
export 'package:axichat/src/common/transport.dart' show MessageTransport;

Future<void> showHistoryImport(BuildContext context, {HistorySource? source}) {
  final locate = context.read;
  return showAdaptiveBottomSheet<void>(
    context: context,
    showCloseButton: true,
    isScrollControlled: true,
    semanticsLabel: context.l10n.historyImportTitle,
    builder: (_) => BlocProvider.value(
      value: locate<ConnectivityCubit>(),
      child: _HistoryImportSheet(source: source),
    ),
  );
}

class _HistoryImportSheet extends StatefulWidget {
  const _HistoryImportSheet({this.source});
  final HistorySource? source;
  @override
  State<_HistoryImportSheet> createState() => _HistoryImportSheetState();
}

class _HistoryImportSheetState extends State<_HistoryImportSheet> {
  late HistorySource? _selected = widget.source;
  int _limit = HistoryImports.defaultLimit;
  bool _unavailable = false;
  late final changes = context.read<ConnectivityCubit>().historyChanges;

  Future<void> _import(HistorySource source) async {
    setState(() => _unavailable = false);
    try {
      await context.read<ConnectivityCubit>().importHistory(source, _limit);
    } on HistoryImportUnavailable {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<void>(
      stream: changes,
      builder: (context, _) {
        final sources = context.watch<ConnectivityCubit>().historySources;
        final selected =
            _selected ?? (sources.length == 1 ? sources.keys.single : null);
        final progress = context
            .watch<ConnectivityCubit>()
            .historyProgress
            .where((p) => p.source == selected)
            .firstOrNull;
        final busy = progress?.busy == true;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.historyImportTitle, style: context.textTheme.h3),
              SizedBox(height: context.spacing.s),
              Text(
                l10n.historyImportDescription,
                style: context.textTheme.muted,
              ),
              SizedBox(height: context.spacing.m),
              if (sources.isEmpty) Text(l10n.historyImportUnavailable),
              for (final entry in sources.entries)
                AxiListButton(
                  selected: entry.key == selected,
                  leading: Icon(
                    entry.key.transport.isEmail
                        ? LucideIcons.mail
                        : LucideIcons.messagesSquare,
                  ),
                  onPressed: !entry.value || busy
                      ? null
                      : () => setState(() {
                          _selected = entry.key;
                          _unavailable = false;
                        }),
                  trailing: entry.key == selected
                      ? const Icon(LucideIcons.check)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.key.address),
                      Text(
                        entry.value
                            ? entry.key.transport.menuLabel(l10n)
                            : '${entry.key.transport.menuLabel(l10n)} · ${l10n.historyImportUnavailable}',
                        style: context.textTheme.muted,
                      ),
                    ],
                  ),
                ),
              SizedBox(height: context.spacing.m),
              Text(l10n.historyImportLimit, style: context.textTheme.p),
              Wrap(
                spacing: context.spacing.s,
                children: [
                  for (final limit in HistoryImports.limits)
                    AxiButton.outline(
                      leading: limit == _limit
                          ? const Icon(LucideIcons.check)
                          : null,
                      onPressed: busy
                          ? null
                          : () => setState(() => _limit = limit),
                      child: Text('$limit'),
                    ),
                ],
              ),
              if (progress != null)
                Padding(
                  padding: EdgeInsets.only(top: context.spacing.s),
                  child: HistoryProgressText(progress: progress),
                ),
              if (_unavailable && progress?.stage != HistoryStage.failed)
                Text(
                  l10n.historyImportUnavailable,
                  style: context.textTheme.muted,
                ),
              SizedBox(height: context.spacing.m),
              AxiButton.primary(
                loading: busy,
                onPressed:
                    busy ||
                        selected == null ||
                        sources[selected] != true ||
                        progress?.stage == HistoryStage.exhausted
                    ? null
                    : () => _import(selected),
                child: Text(
                  progress?.stage == HistoryStage.failed
                      ? l10n.commonRetry
                      : l10n.emailHistoryImportBannerAction,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class HistoryProgressText extends StatelessWidget {
  const HistoryProgressText({super.key, required this.progress});
  final HistoryProgress progress;
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stage = switch (progress.stage) {
      HistoryStage.queued => l10n.historyImportQueued,
      HistoryStage.checking => l10n.historyImportChecking,
      HistoryStage.saving => l10n.historyImportSaving,
      HistoryStage.more => l10n.historyImportMore,
      HistoryStage.exhausted when progress.checked == 0 =>
        l10n.historyImportEmpty,
      HistoryStage.exhausted => l10n.historyImportExhausted,
      HistoryStage.failed => l10n.historyImportFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(stage, style: context.textTheme.p),
        Text(
          l10n.historyImportCounts(
            progress.checked,
            progress.limit,
            progress.added,
          ),
          style: context.textTheme.small,
        ),
      ],
    );
  }
}
