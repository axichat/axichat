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
    surfacePadding: EdgeInsets.zero,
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
  String? _sentFolder;
  int _limit = HistoryImports.defaultLimit;
  HistorySource? _unavailable;
  late final changes = context.read<ConnectivityCubit>().historyChanges;

  Future<void> _import(
    HistorySource source,
    int limit, {
    String? sentFolder,
    bool chooseSentFolder = false,
    String? alias,
  }) async {
    setState(() {
      _unavailable = null;
      if (chooseSentFolder) _sentFolder = null;
    });
    try {
      await context.read<ConnectivityCubit>().importHistory(
        source,
        limit,
        sentFolder: sentFolder,
        chooseSentFolder: chooseSentFolder,
        confirmAlias: alias,
      );
    } on HistoryImportUnavailable {
      if (mounted) setState(() => _unavailable = source);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<void>(
      stream: changes,
      builder: (context, _) {
        final available = context.watch<ConnectivityCubit>().historySources;
        final sources = {
          ...available,
          if (_selected case final source? when !available.containsKey(source))
            source: false,
        };
        final selected =
            _selected ?? (sources.length == 1 ? sources.keys.single : null);
        final progress = context
            .watch<ConnectivityCubit>()
            .historyProgress
            .where((p) => p.source == selected)
            .firstOrNull;
        final busy = progress?.busy == true;
        final continuing =
            progress != null &&
            progress.source.transport.isEmail &&
            !progress.live &&
            (busy ||
                progress.stage == HistoryStage.paused ||
                progress.stage == HistoryStage.failed ||
                progress.stage == HistoryStage.chooseFolder);
        final displayedLimit = busy || continuing ? progress!.limit : _limit;
        final stage = progress?.stage;
        return AxiSheetScaffold.sections(
          header: AxiSheetHeader(
            title: Text(l10n.historyImportTitle),
            onClose: () => Navigator.of(context).pop(),
          ),
          sections: [
            if (sources.isEmpty)
              AxiSheetSection(child: Text(l10n.historyImportUnavailable))
            else
              AxiSheetSection.edge(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in sources.entries)
                      AxiListButton(
                        selected: entry.key == selected,
                        leading: Icon(
                          entry.key.transport.isEmail
                              ? LucideIcons.mail
                              : LucideIcons.messagesSquare,
                          size: context.sizing.menuItemIconSize,
                        ),
                        onPressed: () => setState(() {
                          _selected = entry.key;
                          _sentFolder = null;
                          _unavailable = null;
                        }),
                        trailing: entry.key == selected
                            ? Icon(
                                LucideIcons.check,
                                size: context.sizing.menuItemIconSize,
                              )
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(entry.key.address),
                            Text(
                              entry.value
                                  ? entry.key.transport.menuLabel(l10n)
                                  : '${entry.key.transport.menuLabel(l10n)} · ${l10n.historyImportUnavailable}',
                              style: context.textTheme.metadata,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (sources.isNotEmpty)
              AxiSheetSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: context.spacing.s,
                  children: [
                    AxiSettingsRow(
                      title: l10n.historyImportLimit,
                      control: AxiDropdown<int>(
                        semanticLabel: l10n.historyImportLimit,
                        enabled: !busy && !continuing,
                        value: displayedLimit,
                        options: [
                          for (final limit in HistoryImports.limits)
                            AxiDropdownOption(value: limit, label: '$limit'),
                        ],
                        onChanged: (value) => setState(() => _limit = value),
                      ),
                    ),
                    if (selected != null)
                      Text(
                        selected.transport.isEmail
                            ? l10n.historyEmailWindow
                            : l10n.linkedXmppLoadOlderConversationsDescription,
                        style: context.textTheme.supporting,
                      ),
                  ],
                ),
              ),
            if (progress != null ||
                (_unavailable != null && _unavailable == selected))
              AxiSheetSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: context.spacing.s,
                  children: [
                    if (progress != null)
                      HistoryProgressText(progress: progress),
                    if (_unavailable != null &&
                        _unavailable == selected &&
                        stage != HistoryStage.failed)
                      AxiErrorText(l10n.historyImportUnavailable),
                    if (stage == HistoryStage.chooseFolder)
                      for (final folder in progress!.folders)
                        AxiListButton(
                          selected: folder == _sentFolder,
                          trailing: folder == _sentFolder
                              ? Icon(
                                  LucideIcons.check,
                                  size: context.sizing.menuItemIconSize,
                                )
                              : null,
                          onPressed: () => setState(() => _sentFolder = folder),
                          child: Text(folder),
                        ),
                    if (selected != null &&
                        selected.transport.isEmail &&
                        !busy) ...[
                      if (stage == HistoryStage.more ||
                          stage == HistoryStage.sentUnavailable)
                        AxiButton.outline(
                          onPressed: () => _import(
                            selected,
                            displayedLimit,
                            chooseSentFolder: true,
                          ),
                          child: Text(
                            stage == HistoryStage.sentUnavailable
                                ? l10n.commonRetry
                                : l10n.historySelectSentFolder,
                          ),
                        ),
                      for (final alias in progress?.aliases ?? const <String>[])
                        AxiButton.outline(
                          onPressed: () =>
                              _import(selected, displayedLimit, alias: alias),
                          child: Text(l10n.historyConfirmAlias(alias)),
                        ),
                    ],
                  ],
                ),
              ),
          ],
          footer: AxiSheetActions(
            children: [
              if (busy &&
                  selected?.transport.isEmail == true &&
                  progress?.live != true)
                AxiButton.outline(
                  onPressed: () =>
                      context.read<ConnectivityCubit>().pauseHistory(selected!),
                  child: Text(l10n.commonPause),
                ),
              AxiButton.primary(
                loading: busy,
                onPressed:
                    busy ||
                        selected == null ||
                        sources[selected] != true ||
                        (stage == HistoryStage.chooseFolder &&
                            !progress!.folders.contains(_sentFolder)) ||
                        stage == HistoryStage.exhausted
                    ? null
                    : () => _import(
                        selected,
                        displayedLimit,
                        sentFolder: stage == HistoryStage.chooseFolder
                            ? _sentFolder
                            : null,
                      ),
                child: Text(switch (stage) {
                  HistoryStage.failed => l10n.commonRetry,
                  HistoryStage.paused => l10n.commonContinue,
                  _ => l10n.emailHistoryImportBannerAction,
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}

class HistoryProgressText extends StatelessWidget {
  const HistoryProgressText({
    super.key,
    required this.progress,
    this.showAccount = false,
  });
  final HistoryProgress progress;
  final bool showAccount;
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stage = switch (progress.stage) {
      HistoryStage.paused => l10n.historyImportPaused,
      HistoryStage.sentUnavailable => l10n.historySentUnavailable,
      HistoryStage.chooseFolder => l10n.historyChooseSentFolder,
      HistoryStage.indexingSent => l10n.historyIndexingSent,
      HistoryStage.importingSent => l10n.historyImportingSent,
      HistoryStage.more when progress.source.transport.isEmail =>
        l10n.historyWindowComplete,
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
        Text(stage, style: context.textTheme.small.strong),
        if (showAccount)
          Text(
            '${progress.source.transport.menuLabel(l10n)} · ${progress.source.address}',
            style: context.textTheme.metadata,
          ),
        if (progress.source.transport.isEmail) ...[
          if (!progress.live)
            Text(
              l10n.historyInboxCount(progress.checked, progress.limit),
              style: context.textTheme.small,
            ),
          if (progress.sentIndex case final index?)
            Text(
              l10n.historySentCount(index.checked, index.total),
              style: context.textTheme.small,
            )
          else if (progress.sentTotal != null)
            Text(
              l10n.historySentCount(progress.sentChecked, progress.sentTotal!),
              style: context.textTheme.small,
            ),
          if (progress.cutoff != null &&
              !progress.live &&
              progress.stage != HistoryStage.chooseFolder &&
              progress.stage != HistoryStage.sentUnavailable)
            Text(
              l10n.historySentSince(
                MaterialLocalizations.of(
                  context,
                ).formatMediumDate(progress.cutoff!.toLocal()),
              ),
              style: context.textTheme.small,
            ),
          Text(
            l10n.historyAddedCount(progress.added),
            style: context.textTheme.small,
          ),
          if (progress.unplaced > 0)
            Text(
              l10n.historyUnplacedCount(progress.unplaced),
              style: context.textTheme.small,
            ),
        ] else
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
