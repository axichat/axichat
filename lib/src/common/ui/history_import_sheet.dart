// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_dropdown.dart';
import 'package:axichat/src/common/ui/axi_error_text.dart';
import 'package:axichat/src/common/ui/axi_sheet_scaffold.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_disclosure_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_list_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/routes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

export 'package:axichat/src/common/history_import.dart';
export 'package:axichat/src/common/transport.dart' show MessageTransport;

void showHistoryImport(BuildContext context, {HistorySource? source}) {
  final route = HistoryImportRoute(
    transport: source?.transport,
    address: source?.address,
  );
  final router = GoRouter.of(context);
  final current = router.state.matchedLocation;
  if (current == ProfileRoute.path) {
    unawaited(route.push<void>(context));
  } else if (current == const HistoryImportRoute().location &&
      router.routerDelegate.currentConfiguration.last is ImperativeRouteMatch) {
    route.replace(context);
  } else {
    route.go(context);
  }
}

class HistoryImportPage extends Page<void> {
  const HistoryImportPage({required super.key, this.source});

  final HistorySource? source;

  @override
  Route<void> createRoute(BuildContext context) =>
      createAdaptiveSheetRoute<void>(
        context: context,
        navigator: Navigator.of(context),
        settings: this,
        surfacePadding: .zero,
        isScrollControlled: true,
        semanticsLabel: context.l10n.historyImportTitle,
        builder: (context) {
          final page = ModalRoute.settingsOf(context)! as HistoryImportPage;
          return HistoryImportSheet(
            source: page.source,
            onSelected: (source) => showHistoryImport(context, source: source),
          );
        },
      );
}

class HistoryImportSheet extends StatefulWidget {
  const HistoryImportSheet({super.key, required this.onSelected, this.source});
  final HistorySource? source;
  final ValueChanged<HistorySource> onSelected;
  @override
  State<HistoryImportSheet> createState() => _HistoryImportSheetState();
}

class _HistoryImportSheetState extends State<HistoryImportSheet> {
  String? _sentFolder;
  int _limit = HistoryImports.defaultLimit;
  final _unavailableSources = <HistorySource>{};
  final _sentFolderRequests =
      <HistorySource, ({Object token, HistoryProgress? previousProgress})>{};
  late final changes = context.read<ConnectivityCubit>().historyChanges;

  @override
  void didUpdateWidget(HistoryImportSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source) {
      _sentFolder = null;
    }
  }

  bool _sentFolderLookupPending(
    HistorySource? source,
    HistoryProgress? progress,
  ) {
    final request = _sentFolderRequests[source];
    if (request == null) return false;
    if (identical(progress, request.previousProgress)) return true;
    return switch (progress?.stage) {
      HistoryStage.chooseFolder ||
      HistoryStage.sentUnavailable ||
      HistoryStage.failed => false,
      _ => true,
    };
  }

  Future<void> _import(
    HistorySource source,
    int limit, {
    String? sentFolder,
    bool chooseSentFolder = false,
    HistoryProgress? previousProgress,
    String? alias,
  }) async {
    if (chooseSentFolder &&
        _sentFolderLookupPending(source, previousProgress)) {
      return;
    }
    final request = chooseSentFolder
        ? (token: Object(), previousProgress: previousProgress)
        : null;
    bool isCurrentLookup() =>
        request != null &&
        identical(_sentFolderRequests[source]?.token, request.token);
    setState(() {
      _unavailableSources.remove(source);
      if (request != null) {
        _sentFolder = null;
        _sentFolderRequests[source] = request;
      } else {
        _sentFolderRequests.remove(source);
      }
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
      if (mounted && (request == null || isCurrentLookup())) {
        setState(() => _unavailableSources.add(source));
      }
    } finally {
      if (mounted && isCurrentLookup()) {
        setState(() => _sentFolderRequests.remove(source));
      }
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
        final stage = progress?.stage;
        final loadingSentFolders = _sentFolderLookupPending(selected, progress);
        final continuing =
            progress != null &&
            progress.source.transport.isEmail &&
            !progress.live &&
            (busy ||
                progress.stage == HistoryStage.paused ||
                progress.stage == HistoryStage.failed ||
                progress.stage == HistoryStage.chooseFolder);
        final displayedLimit = busy || continuing ? progress!.limit : _limit;
        final showUnavailable =
            _unavailableSources.contains(selected) &&
            stage != HistoryStage.failed;
        final folderChoice =
            _sentFolder == null && stage == HistoryStage.chooseFolder
            ? progress!.sentFolder
            : _sentFolder;
        return AxiSheetScaffold.sections(
          header: AxiSheetHeader(
            title: Text(
              selected?.transport.isEmail == true
                  ? l10n.historyEmailTitle
                  : l10n.historyImportTitle,
            ),
            onClose: () => Navigator.of(context).pop(),
          ),
          sections: [
            if (sources.isEmpty)
              AxiSheetSection(child: Text(l10n.historyImportUnavailable))
            else
              AxiSheetSection(
                child: Column(
                  crossAxisAlignment: .stretch,
                  children: [
                    for (final entry in sources.entries)
                      AxiListButton(
                        radioSelected: entry.key == selected,
                        leading: Icon(
                          entry.key.transport.isEmail
                              ? LucideIcons.mail
                              : LucideIcons.messagesSquare,
                          size: context.sizing.menuItemIconSize,
                        ),
                        onPressed: () => widget.onSelected(entry.key),
                        trailing: Icon(
                          entry.key == selected
                              ? LucideIcons.circleDot
                              : LucideIcons.circle,
                          size: context.sizing.menuItemIconSize,
                        ),
                        child: Column(
                          crossAxisAlignment: .start,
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
                  crossAxisAlignment: .stretch,
                  spacing: context.spacing.s,
                  children: [
                    if (selected != null &&
                        !busy &&
                        available.containsKey(selected))
                      _LocalHistoryCount(
                        key: ValueKey(selected),
                        source: selected,
                      ),
                    AxiDropdown<int>(
                      widthBehavior: AxiButtonWidth.expand,
                      buttonSize: AxiButtonSize.regular,
                      selectedBuilder: (_, value) => Row(
                        children: [
                          Expanded(child: Text(l10n.historyImportLimit)),
                          Text('$value'),
                        ],
                      ),
                      semanticLabel: l10n.historyImportLimit,
                      enabled: !busy && !continuing,
                      value: displayedLimit,
                      options: [
                        for (final limit in HistoryImports.limits)
                          AxiDropdownOption(value: limit, label: '$limit'),
                      ],
                      onChanged: (value) => setState(() => _limit = value),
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
            if (selected?.transport.isEmail == true ||
                progress != null ||
                showUnavailable)
              AxiSheetSection(
                child: Column(
                  crossAxisAlignment: .stretch,
                  spacing: context.spacing.s,
                  children: [
                    if (progress != null)
                      _HistoryProgressText(progress: progress),
                    if (showUnavailable)
                      AxiErrorText(l10n.historyImportUnavailable),
                    if (progress?.sentFolder case final folder?
                        when stage == HistoryStage.chooseFolder &&
                            progress!.folders.contains(folder))
                      Text(
                        l10n.historyCurrentSentFolder(folder),
                        style: context.textTheme.small,
                      ),
                    if (stage == HistoryStage.chooseFolder) ...[
                      for (final folder in progress!.folders)
                        AxiListButton(
                          radioSelected: folder == folderChoice,
                          trailing: Icon(
                            folder == folderChoice
                                ? LucideIcons.circleDot
                                : LucideIcons.circle,
                            size: context.sizing.menuItemIconSize,
                          ),
                          onPressed: () => setState(() => _sentFolder = folder),
                          child: Column(
                            crossAxisAlignment: .start,
                            children: [
                              Text(folder),
                              if (progress.designatedSentFolders.contains(
                                folder,
                              ))
                                Text(
                                  l10n.historyProviderSentFolder,
                                  style: context.textTheme.metadata,
                                ),
                            ],
                          ),
                        ),
                      _HistoryExplanation(
                        label: l10n.historyFolderListHelp,
                        detail: l10n.historyFolderOptions,
                      ),
                    ],
                    if (selected != null && selected.transport.isEmail) ...[
                      if (loadingSentFolders ||
                          (!busy &&
                              sources[selected] == true &&
                              (stage == null ||
                                  stage == HistoryStage.more ||
                                  stage == HistoryStage.exhausted ||
                                  stage == HistoryStage.sentUnavailable)))
                        _SentFolderButton(
                          key: ValueKey(selected),
                          source: selected,
                          progress: loadingSentFolders
                              ? _sentFolderRequests[selected]?.previousProgress
                              : progress,
                          loading: loadingSentFolders,
                          onPressed: () => _import(
                            selected,
                            displayedLimit,
                            chooseSentFolder: true,
                            previousProgress: progress,
                          ),
                        ),
                      if (!busy && !loadingSentFolders)
                        for (final alias
                            in progress?.aliases ?? const <String>[])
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
                  !loadingSentFolders &&
                  selected?.transport.isEmail == true &&
                  progress?.live != true)
                AxiButton.outline(
                  onPressed: () =>
                      context.read<ConnectivityCubit>().pauseHistory(selected!),
                  child: Text(l10n.commonPause),
                ),
              AxiButton.primary(
                loading: busy && !loadingSentFolders,
                onPressed:
                    busy ||
                        loadingSentFolders ||
                        selected == null ||
                        sources[selected] != true ||
                        (stage == HistoryStage.chooseFolder &&
                            !progress!.folders.contains(folderChoice)) ||
                        stage == HistoryStage.exhausted
                    ? null
                    : () => _import(
                        selected,
                        displayedLimit,
                        sentFolder: stage == HistoryStage.chooseFolder
                            ? folderChoice
                            : null,
                      ),
                child: Text(switch (stage) {
                  HistoryStage.chooseFolder => l10n.historyUseFolder,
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

class _SentFolderButton extends StatefulWidget {
  const _SentFolderButton({
    super.key,
    required this.source,
    required this.progress,
    required this.loading,
    required this.onPressed,
  });
  final HistorySource source;
  final HistoryProgress? progress;
  final bool loading;
  final VoidCallback onPressed;

  @override
  State<_SentFolderButton> createState() => _SentFolderButtonState();
}

class _SentFolderButtonState extends State<_SentFolderButton> {
  Future<String?>? _saved;

  @override
  void initState() {
    super.initState();
    if (widget.progress == null) _readFolder();
  }

  @override
  void didUpdateWidget(_SentFolderButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress == null && oldWidget.progress != null) _readFolder();
  }

  void _readFolder() {
    _saved = context.read<ConnectivityCubit>().historySentFolder(widget.source);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: widget.progress == null ? _saved : null,
    builder: (context, snapshot) {
      final progress = widget.progress;
      final folder = progress == null ? snapshot.data : progress.sentFolder;
      return AxiListButton(
        variant: AxiButtonVariant.outline,
        loading: widget.loading,
        onPressed: widget.loading ? null : widget.onPressed,
        trailing: Icon(
          LucideIcons.chevronRight,
          size: context.sizing.menuItemIconSize,
        ),
        child: Text(
          folder == null
              ? context.l10n.historySelectSentFolder
              : context.l10n.historyCurrentSentFolder(folder),
        ),
      );
    },
  );
}

class _LocalHistoryCount extends StatefulWidget {
  const _LocalHistoryCount({super.key, required this.source});
  final HistorySource source;

  @override
  State<_LocalHistoryCount> createState() => _LocalHistoryCountState();
}

class _LocalHistoryCountState extends State<_LocalHistoryCount> {
  late final Stream<int> count;

  @override
  void initState() {
    super.initState();
    count = context.read<ConnectivityCubit>().storedHistoryCount(widget.source);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: count,
    builder: (context, snapshot) => switch (snapshot.data) {
      final count? => Text(
        context.l10n.historyStoredCount(count),
        style: context.textTheme.small.strong,
      ),
      _ => const SizedBox.shrink(),
    },
  );
}

class _HistoryProgressText extends StatelessWidget {
  const _HistoryProgressText({required this.progress});
  final HistoryProgress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Text(progress.stageLabel(l10n), style: context.textTheme.small.strong),
        HistoryImportCounts(progress),
        if (!progress.busy &&
            progress.unplaced == 0 &&
            progress.checked + progress.sentChecked > progress.added)
          _HistoryExplanation(
            label: l10n.historyCountHelp,
            detail: progress.source.transport.isEmail
                ? l10n.historyEmailCheckedHelp
                : l10n.historyXmppCheckedHelp,
          ),
        if (progress.source.transport.isEmail) ...[
          if (progress.cutoff != null &&
              !progress.live &&
              progress.stage != HistoryStage.chooseFolder &&
              progress.stage != HistoryStage.sentUnavailable)
            Text(
              l10n.historySentSince(
                MaterialLocalizations.of(context).formatMediumDate(
                  context.displayTimeZone.display(progress.cutoff!),
                ),
              ),
              style: context.textTheme.small,
            ),
          if (progress.unplaced > 0)
            _HistoryExplanation(
              label: l10n.historyUnplacedCount(progress.unplaced),
              detail: l10n.historySkippedHelp,
            ),
        ],
      ],
    );
  }
}

class _HistoryExplanation extends StatefulWidget {
  const _HistoryExplanation({required this.label, required this.detail});
  final String label;
  final String detail;

  @override
  State<_HistoryExplanation> createState() => _HistoryExplanationState();
}

class _HistoryExplanationState extends State<_HistoryExplanation> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .start,
    children: [
      AxiDisclosureButton(
        label: widget.label,
        expanded: _expanded,
        onPressed: () => setState(() => _expanded = !_expanded),
      ),
      if (_expanded) Text(widget.detail, style: context.textTheme.supporting),
    ],
  );
}

extension HistoryStageLabel on HistoryProgress {
  String checkedLabel(AppLocalizations l10n) => total == null
      ? l10n.historyChecked(checked)
      : l10n.historyCheckedOfTotal(checked, total!);

  bool get hasInboxCount =>
      source.transport.isEmail && !live && (checked > 0 || total != null);

  List<String> mailboxCounts(AppLocalizations l10n) => [
    if (hasInboxCount) '${l10n.historyInboxLabel} · ${checkedLabel(l10n)}',
    if (sentIndex case final index?)
      '${l10n.historyIndexingSent} ${index.checked}/${index.total}'
    else if (sentTotal case final total?
        when total > 0 || stage != HistoryStage.more)
      '${l10n.historySentLabel} $sentChecked/$total',
  ];

  String? activeCountLabel(AppLocalizations l10n) {
    if (source.transport.isEmail && !live) {
      final counts = mailboxCounts(l10n);
      return counts.isEmpty ? null : counts.join(' · ');
    }
    if (sentIndex case final index?) {
      return '${l10n.historySentLabel} ${index.checked}/${index.total}';
    }
    if (sentTotal case final total?) {
      return '${l10n.historySentLabel} $sentChecked/$total';
    }
    if (source.transport.isXmpp) return checkedLabel(l10n);
    if (hasInboxCount) {
      return '${l10n.historyInboxLabel} · ${checkedLabel(l10n)}';
    }
    return null;
  }

  String stageLabel(AppLocalizations l10n) {
    return switch (stage) {
      HistoryStage.paused => l10n.historyImportPaused,
      HistoryStage.sentUnavailable => l10n.historySentUnavailable,
      HistoryStage.chooseFolder => l10n.historyChooseSentFolder,
      HistoryStage.indexingSent => l10n.historyCheckingEmail,
      HistoryStage.importingSent => l10n.historyImportingEmail,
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
    if (progress.source.transport.isEmail && !progress.live) {
      final sentProgress = switch (progress.sentIndex) {
        final index? => l10n.historyCheckedOfTotal(index.checked, index.total),
        _ when progress.sentTotal != null => l10n.historyCheckedOfTotal(
          progress.sentChecked,
          progress.sentTotal!,
        ),
        _ => l10n.historyChecked(progress.sentChecked),
      };
      return Column(
        crossAxisAlignment: .start,
        spacing: context.spacing.xs,
        children: [
          Text(
            l10n.historyImportedTotal(progress.added),
            style: context.textTheme.metadata,
          ),
          Wrap(
            spacing: context.spacing.l,
            runSpacing: context.spacing.s,
            children: [
              _MailboxCoverage(
                title: l10n.historyInboxLabel,
                checked: l10n.historyChecked(progress.checked),
                coverage: progress.inboxCoverage,
              ),
              _MailboxCoverage(
                title: l10n.historySentLabel,
                checked: sentProgress,
                coverage: progress.sentCoverage,
              ),
            ],
          ),
        ],
      );
    }
    final parts = <String>[
      l10n.historyImportedTotal(progress.added),
      if (progress.source.transport.isXmpp)
        progress.checkedLabel(l10n)
      else
        ...progress.mailboxCounts(l10n),
    ];
    return Text(parts.join(' · '), style: context.textTheme.metadata);
  }
}

class _MailboxCoverage extends StatelessWidget {
  const _MailboxCoverage({
    required this.title,
    required this.checked,
    required this.coverage,
  });

  final String title;
  final String checked;
  final HistoryCoverage coverage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      spacing: context.spacing.xxs,
      children: [
        Text(title, style: context.textTheme.small.strong),
        Text(checked, style: context.textTheme.metadata),
        Text(switch (coverage) {
          HistoryCoverage.more => l10n.historyOlderAvailable,
          HistoryCoverage.exhausted => l10n.historyOlderExhausted,
          HistoryCoverage.unknown => l10n.historyOlderUnknown,
        }, style: context.textTheme.metadata),
      ],
    );
  }
}
