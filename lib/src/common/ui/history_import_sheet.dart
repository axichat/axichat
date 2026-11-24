// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

export 'package:axichat/src/common/history_import.dart';
export 'package:axichat/src/common/transport.dart' show MessageTransport;

Future<void> showHistoryImport(BuildContext context, {HistorySource? source}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final existing = _HistoryImportSheet.open[navigator];
  if (existing != null) {
    if (source != null) existing.selection.value = source;
    return existing.closed;
  }
  final locate = context.read;
  final selection = ValueNotifier(source);
  final closed =
      showAdaptiveBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        surfacePadding: EdgeInsets.zero,
        isScrollControlled: true,
        semanticsLabel: context.l10n.historyImportTitle,
        builder: (_) => BlocProvider.value(
          value: locate<ConnectivityCubit>(),
          child: ValueListenableBuilder<HistorySource?>(
            valueListenable: selection,
            builder: (_, source, _) => _HistoryImportSheet(
              source: source,
              onSelect: (value) => selection.value = value,
            ),
          ),
        ),
      ).whenComplete(() {
        _HistoryImportSheet.open[navigator] = null;
        selection.dispose();
      });
  _HistoryImportSheet.open[navigator] = (selection: selection, closed: closed);
  return closed;
}

class _HistoryImportSheet extends StatefulWidget {
  const _HistoryImportSheet({required this.source, required this.onSelect});
  static final open =
      Expando<
        ({ValueNotifier<HistorySource?> selection, Future<void> closed})
      >();
  final HistorySource? source;
  final ValueChanged<HistorySource> onSelect;
  @override
  State<_HistoryImportSheet> createState() => _HistoryImportSheetState();
}

class _HistoryImportSheetState extends State<_HistoryImportSheet> {
  @override
  void didUpdateWidget(_HistoryImportSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _sentFolder = null;
      _unavailable = null;
    }
  }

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
          if (widget.source case final source?
              when !available.containsKey(source))
            source: false,
        };
        final selected =
            widget.source ?? (sources.length == 1 ? sources.keys.single : null);
        final progress =
            context
                .watch<ConnectivityCubit>()
                .historyProgress
                .where((p) => p.source == selected)
                .firstOrNull ??
            (selected == null
                ? null
                : context.watch<ConnectivityCubit>().dismissedHistoryProgress(
                    selected,
                  ));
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
              AxiSheetSection(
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
                        onPressed: () => widget.onSelect(entry.key),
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
                      _HistoryProgressText(progress: progress),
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
                  HistoryStage.failed => l10n.historyRetry,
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

class _HistoryProgressText extends StatelessWidget {
  const _HistoryProgressText({required this.progress});
  final HistoryProgress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(progress.stageLabel(l10n), style: context.textTheme.small.strong),
        HistoryImportCounts(progress),
        if (progress.source.transport.isEmail) ...[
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
          if (progress.unplaced > 0)
            Text(
              l10n.historyUnplacedCount(progress.unplaced),
              style: context.textTheme.small,
            ),
        ],
      ],
    );
  }
}

extension HistoryStageLabel on HistoryProgress {
  String checkedLabel(AppLocalizations l10n) => total == null
      ? l10n.historyChecked(checked)
      : l10n.historyCheckedOfTotal(checked, total!);

  bool get hasInboxCount =>
      source.transport.isEmail && !live && (checked > 0 || total != null);

  String? activeCountLabel(AppLocalizations l10n) {
    if (sentIndex case final index?) {
      return '${l10n.historySentLabel} ${index.checked}/${index.total}';
    }
    if (sentTotal case final total?) {
      return '${l10n.historySentLabel} $sentChecked/$total';
    }
    if (source.transport.isXmpp) return checkedLabel(l10n);
    if (hasInboxCount)
      return '${l10n.historyInboxLabel} · ${checkedLabel(l10n)}';
    return null;
  }

  String stageLabel(AppLocalizations l10n) {
    return switch (stage) {
      HistoryStage.paused => l10n.historyImportPaused,
      HistoryStage.sentUnavailable => l10n.historySentUnavailable,
      HistoryStage.chooseFolder => l10n.historyChooseSentFolder,
      HistoryStage.indexingSent => l10n.historyIndexingSent,
      HistoryStage.importingSent => l10n.historyImportingSent,
      HistoryStage.more when source.transport.isEmail =>
        l10n.historyWindowComplete,
      HistoryStage.queued => l10n.historyImportQueued,
      HistoryStage.checking => l10n.historyImportChecking,
      HistoryStage.saving => l10n.historyImportSaving,
      HistoryStage.more => l10n.historyImportMore,
      HistoryStage.exhausted when checked == 0 => l10n.historyImportEmpty,
      HistoryStage.exhausted => l10n.historyImportExhausted,
      HistoryStage.failed => l10n.historyImportFailed,
    };
  }
}

class HistoryImportCounts extends StatelessWidget {
  const HistoryImportCounts(this.progress, {super.key});

  final HistoryProgress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final parts = <String>[
      if (progress.source.transport.isXmpp)
        progress.checkedLabel(l10n)
      else if (progress.hasInboxCount)
        '${l10n.historyInboxLabel} · ${progress.checkedLabel(l10n)}',
      if (progress.sentIndex case final index?)
        '${l10n.historyIndexingSent} ${index.checked}/${index.total}'
      else if (progress.sentTotal case final total?)
        '${l10n.historySentLabel} ${progress.sentChecked}/$total',
      l10n.historyImportedTotal(progress.added),
    ];
    return Text(parts.join(' · '), style: context.textTheme.metadata);
  }
}
