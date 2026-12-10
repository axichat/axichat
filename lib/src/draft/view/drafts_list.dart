// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/draft/view/draft_sync_status.dart';
import 'package:axichat/src/draft/view/draft_modified_time.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DraftsList extends StatefulWidget {
  const DraftsList({super.key, this.accountJid, this.physics});

  final String? accountJid;
  final ScrollPhysics? physics;

  @override
  State<DraftsList> createState() => _DraftsListState();
}

enum _OlderDraftsStatus { idle, loading, checked, exhausted }

class _DraftsListState extends State<DraftsList> {
  final Set<int> _openingDraftIds = <int>{};
  final Set<int> _deletingDraftIds = <int>{};
  final Set<int> _duplicatingDraftIds = <int>{};

  _OlderDraftsStatus? _olderStatus;

  Future<void> _loadOlder({
    required bool search,
    required _OlderDraftsStatus previousStatus,
  }) async {
    if (_olderStatus == _OlderDraftsStatus.loading) return;
    setState(() => _olderStatus = _OlderDraftsStatus.loading);
    var status = previousStatus;
    try {
      final result = await context.read<DraftCubit>().loadOlderDrafts(
        search: search,
        active: () => mounted,
      );
      status = switch (result) {
        DraftHistoryLoadResult.checked => _OlderDraftsStatus.checked,
        DraftHistoryLoadResult.exhausted => _OlderDraftsStatus.exhausted,
        DraftHistoryLoadResult.failed => previousStatus,
      };
      if (mounted && result == DraftHistoryLoadResult.failed) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.draftHistoryLoadFailed),
        );
      }
    } finally {
      if (mounted) setState(() => _olderStatus = status);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSearchSnapshot(context.read<HomeBloc>().state);
  }

  @override
  void didUpdateWidget(DraftsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountJid != widget.accountJid) {
      _syncSearchSnapshot(context.read<HomeBloc>().state);
    }
  }

  void _syncSearchSnapshot(HomeState state) => context
      .read<DraftCubit>()
      .updateSearchSnapshot(state.draftSearchSnapshot(widget.accountJid));

  Future<void> _retryDraftSync(DraftSyncIssueEntry issue) async {
    try {
      if (await context.read<DraftCubit>().retryDraftReplicaSync(issue)) return;
    } on DraftSyncEditorOpenException {
      if (mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.info(message: context.l10n.draftSyncCloseBeforeRetry),
        );
      }
      return;
    } on XmppException {
    }
    if (mounted) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.draftSyncRetryFailed));
    }
  }

  Future<void> _openDraft(int draftId) async {
    if (_openingDraftIds.contains(draftId) ||
        context.read<DraftCubit>().isDraftSending(draftId)) {
      return;
    }
    if (context.read<ComposeWindowCubit>().showOpenDraft(draftId) != null) {
      return;
    }
    setState(() => _openingDraftIds.add(draftId));
    try {
      final result = await prepareResolvedDraftForEditing(context, draftId);
      if (!mounted) {
        return;
      }
      if (result is! DraftReadyForEditing) {
        if (result != DraftNotOpened.cancelled) _showDraftUnavailable();
        return;
      }
      final composeDraft = result.draft;
      openComposeDraft(
        context,
        seed: ComposeDraftSeed.fromResolvedDraft(
          composeDraft,
          causalToken: composeDraft.draft.causalToken,
        ),
      );
    } on XmppException {
      if (mounted) {
        _showDraftUnavailable();
      }
    } finally {
      if (mounted) {
        setState(() => _openingDraftIds.remove(draftId));
      }
    }
  }

  void _showDraftUnavailable() {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.chatDraftUnavailable));
  }

  Future<void> _deleteDraft(int draftId) async {
    if (_openingDraftIds.contains(draftId) ||
        _deletingDraftIds.contains(draftId) ||
        context.read<DraftCubit>().isDraftSending(draftId)) {
      return;
    }
    if (await confirm(
              context,
              text: context.l10n.draftsDeleteConfirm,
              confirmLabel: context.l10n.commonDelete,
            ) !=
            true ||
        !mounted ||
        context.read<DraftCubit>().isDraftSending(draftId)) {
      return;
    }
    setState(() => _deletingDraftIds.add(draftId));
    try {
      await context.read<DraftCubit>().deleteDraft(id: draftId);
    } on DraftMutationException {
      return;
    } on XmppException {
      if (mounted) {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: context.l10n.draftDiscardFailed));
      }
    } finally {
      if (mounted) {
        setState(() => _deletingDraftIds.remove(draftId));
      }
    }
  }

  Future<void> _duplicateDraft(Draft draft) async {
    final draftId = draft.id;
    if (_openingDraftIds.contains(draftId) ||
        _deletingDraftIds.contains(draftId) ||
        _duplicatingDraftIds.contains(draftId) ||
        context.read<DraftCubit>().isDraftSending(draftId)) {
      return;
    }
    final causalToken = draft.causalToken;
    if (draft.hasConflict || causalToken == null) {
      return;
    }
    setState(() => _duplicatingDraftIds.add(draftId));
    try {
      final duplicated = await context.read<DraftCubit>().duplicateDraft(
        id: draftId,
        causalToken: causalToken,
      );
      if (!mounted) {
        return;
      }
      ShadToaster.maybeOf(context)?.show(
        duplicated == null
            ? FeedbackToast.error(message: context.l10n.draftDuplicateFailed)
            : FeedbackToast.success(title: context.l10n.draftDuplicated),
      );
    } on DraftMutationException {
      return;
    } on XmppException {
      if (mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.draftDuplicateFailed),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _duplicatingDraftIds.remove(draftId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<HomeBloc, HomeState>(
          listener: (context, searchState) => _syncSearchSnapshot(searchState),
        ),
      ],
      child: BlocBuilder<DraftCubit, DraftState>(
        buildWhen: (previous, current) =>
            previous.items != current.items ||
            previous.visibleItems != current.visibleItems ||
            previous.syncIssues != current.syncIssues ||
            previous.sendingDraftIds != current.sendingDraftIds ||
            previous.retryingSyncItems != current.retryingSyncItems,
        builder: (context, state) {
          final cachedItems =
              context.watch<DraftCubit>()[DraftCubit.itemsCacheKey]
                  as List<Draft>?;
          final cachedVisibleItems =
              context.watch<DraftCubit>()[DraftCubit.visibleItemsCacheKey]
                  as List<Draft>?;
          final List<Draft>? items =
              state.items ?? cachedItems ?? cachedVisibleItems;

          if (items == null) {
            return Center(
              child: AxiProgressIndicator(
                color: context.colorScheme.foreground,
              ),
            );
          }

          final snapshot = context.select(
            (HomeBloc bloc) =>
                bloc.state.draftSearchSnapshot(widget.accountJid),
          );
          final searching = snapshot.query.isNotEmpty;
          final ready = context.canEditSynced;
          final canLoadHistory = context
              .watch<DraftCubit>()
              .canLoadDraftHistory;
          final status =
              _olderStatus ??
              (canLoadHistory && !context.watch<DraftCubit>().hasOlderDrafts
                  ? _OlderDraftsStatus.exhausted
                  : _OlderDraftsStatus.idle);
          final historyUnavailable = switch (_olderStatus) {
            null || _OlderDraftsStatus.loading => null,
            _ when !ready => context.l10n.draftHistoryReconnect,
            _ when !canLoadHistory => context.l10n.draftHistoryUnavailable,
            _ => null,
          };
          return _DraftsListBody(
            search: snapshot,
            olderStatus: status,
            historyUnavailable: historyUnavailable,
            physics: widget.physics,
            onOlder: ready && canLoadHistory
                ? () => _loadOlder(search: searching, previousStatus: status)
                : null,
            items: state.visibleItems ?? cachedVisibleItems ?? items,
            openingDraftIds: _openingDraftIds,
            deletingDraftIds: _deletingDraftIds,
            duplicatingDraftIds: _duplicatingDraftIds,
            sendingDraftIds: state.sendingDraftIds,
            syncIssues: state.syncIssues,
            retryingSyncItems: state.retryingSyncItems,
            onOpenDraft: _openDraft,
            onDeleteDraft: _deleteDraft,
            onDuplicateDraft: _duplicateDraft,
            onRetryDraftSync: _retryDraftSync,
          );
        },
      ),
    );
  }
}

extension on HomeState {
  DraftSearchSnapshot draftSearchSnapshot(String? accountJid) {
    final tabState = stateFor(HomeTab.drafts);
    return DraftSearchSnapshot(
      query: active ? tabState.query.trim().toLowerCase() : '',
      filterAttachmentsOnly: tabState.filterId == SearchFilterId.attachments,
      accountJid: accountJid,
      sortOrder: switch (tabState.sort) {
        SearchSortOrder.oldestFirst => DraftSortOrder.oldestFirst,
        _ => DraftSortOrder.newestFirst,
      },
    );
  }
}

class _DraftsListBody extends StatelessWidget {
  const _DraftsListBody({
    required this.search,
    required this.olderStatus,
    required this.historyUnavailable,
    required this.physics,
    required this.onOlder,
    required this.items,
    required this.openingDraftIds,
    required this.deletingDraftIds,
    required this.duplicatingDraftIds,
    required this.sendingDraftIds,
    required this.syncIssues,
    required this.retryingSyncItems,
    required this.onOpenDraft,
    required this.onDeleteDraft,
    required this.onDuplicateDraft,
    required this.onRetryDraftSync,
  });

  final DraftSearchSnapshot search;
  final _OlderDraftsStatus olderStatus;
  final String? historyUnavailable;
  final ScrollPhysics? physics;
  final VoidCallback? onOlder;
  final List<Draft> items;
  final Set<int> openingDraftIds;
  final Set<int> deletingDraftIds;
  final Set<int> duplicatingDraftIds;
  final Set<int> sendingDraftIds;
  final List<DraftSyncIssueEntry> syncIssues;
  final Set<(String, int)> retryingSyncItems;
  final ValueChanged<int> onOpenDraft;
  final Future<void> Function(int) onDeleteDraft;
  final Future<void> Function(Draft) onDuplicateDraft;
  final Future<void> Function(DraftSyncIssueEntry) onRetryDraftSync;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final emptyLabel = search.query.isNotEmpty
        ? l10n.searchNoMatches
        : search.filterAttachmentsOnly
        ? l10n.draftsEmptyWithAttachments
        : l10n.draftsEmpty;
    final horizontalPadding = EnvScope.of(context).isDesktopPlatform
        ? spacing.xs
        : spacing.s;
    final showFooter =
        onOlder != null ||
        historyUnavailable != null ||
        olderStatus != _OlderDraftsStatus.idle;
    final listIssues = <DraftSyncIssueEntry>[];
    final issuesByDraftId = <int, DraftSyncIssueEntry>{};
    for (final issue in syncIssues) {
      if (issue.editableDraftId case final draftId?) {
        issuesByDraftId[draftId] = issue;
      } else {
        listIssues.add(issue);
      }
    }
    return ColoredBox(
      color: context.colorScheme.background,
      child: AxiCollectionListView(
        scrollStorageKey: const PageStorageKey('drafts-scroll'),
        physics: physics,
        footer: !showFooter
            ? null
            : Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: spacing.s,
                ),
                child: _OlderDraftsFooter(
                  status: olderStatus,
                  searching: search.query.isNotEmpty,
                  onLoad: onOlder,
                  unavailable: historyUnavailable,
                ),
              ),
        padding: EdgeInsets.only(
          top: spacing.m,
          bottom: !showFooter
              ? context.sizing.buttonHeightRegular + spacing.xl
              : 0,
        ),
        itemKeys: [
          for (final issue in listIssues) issue.revision,
          for (final item in items) item.id,
        ],
        traverseItemChildren: (_) => true,
        emptyLabel: emptyLabel,
        empty: ExcludeSemantics(
          child: Center(
            child: Text(emptyLabel, style: context.textTheme.supporting),
          ),
        ),
        itemBuilder: (context, index, focusNode) {
          final draft = index < listIssues.length
              ? null
              : items[index - listIssues.length];
          final issue = draft == null
              ? listIssues[index]
              : issuesByDraftId[draft.id];
          final retrying =
              issue != null && retryingSyncItems.contains(issue.revision);
          final busy =
              draft != null &&
              (openingDraftIds.contains(draft.id) ||
                  deletingDraftIds.contains(draft.id) ||
                  duplicatingDraftIds.contains(draft.id) ||
                  sendingDraftIds.contains(draft.id));
          return ListItemPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              spacing.xs,
              horizontalPadding,
              spacing.xs,
            ),
            child: _DraftListTile(
              draft: draft,
              issue: issue,
              focusNode: focusNode,
              busy: busy,
              retrying: retrying,
              onTap: busy || retrying || draft == null
                  ? null
                  : () => onOpenDraft(draft.id),
              actions: [
                if (draft != null) ...[
                  AxiMenuAction(
                    key: (draft.id, 'duplicate'),
                    label: l10n.draftDuplicate,
                    icon: LucideIcons.copy,
                    enabled:
                        !busy &&
                        !retrying &&
                        !draft.hasConflict &&
                        draft.causalToken != null,
                    onPressed: () => unawaited(onDuplicateDraft(draft)),
                  ),
                  AxiMenuAction(
                    key: (draft.id, 'delete'),
                    label: l10n.commonDelete,
                    icon: LucideIcons.trash2,
                    destructive: true,
                    enabled: !busy && !retrying,
                    onPressed: () => unawaited(onDeleteDraft(draft.id)),
                  ),
                ],
                if (issue != null && (issue.issue.canRetry || retrying))
                  AxiMenuAction(
                    key: issue.revision,
                    label: l10n.commonRetry,
                    icon: LucideIcons.refreshCw,
                    enabled: !busy && !retrying && context.canEditSynced,
                    loading: retrying,
                    onPressed: () => unawaited(onRetryDraftSync(issue)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _OlderDraftsFooter extends StatelessWidget {
  const _OlderDraftsFooter({
    required this.status,
    required this.searching,
    required this.onLoad,
    required this.unavailable,
  });

  final _OlderDraftsStatus status;
  final bool searching;
  final VoidCallback? onLoad;
  final String? unavailable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(
        bottom: context.sizing.buttonHeightRegular + context.spacing.xl,
      ),
      child: Column(
        children: [
          if (onLoad != null ||
              unavailable != null ||
              status == _OlderDraftsStatus.loading)
            AxiButton.ghost(
              loading: status == _OlderDraftsStatus.loading,
              onPressed: status == _OlderDraftsStatus.loading ? null : onLoad,
              child: Text(switch (status) {
                _OlderDraftsStatus.loading => l10n.draftHistoryLoading,
                _OlderDraftsStatus.checked =>
                  searching ? l10n.draftSearchOlder : l10n.draftHistoryLoadMore,
                _OlderDraftsStatus.exhausted => l10n.draftHistoryCheckAgain,
                _ => searching ? l10n.draftSearchOlder : l10n.draftLoadOlder,
              }),
            ),
          if (unavailable case final message?)
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.textTheme.metadata,
            ),
        ],
      ),
    );
  }
}

class _DraftListTile extends StatefulWidget {
  const _DraftListTile({
    required this.draft,
    required this.issue,
    required this.focusNode,
    required this.busy,
    required this.retrying,
    required this.onTap,
    required this.actions,
  }) : assert(draft != null || issue != null);

  final Draft? draft;
  final DraftSyncIssueEntry? issue;
  final FocusNode focusNode;
  final bool busy;
  final bool retrying;
  final VoidCallback? onTap;
  final List<AxiMenuAction> actions;

  @override
  State<_DraftListTile> createState() => _DraftListTileState();
}

class _DraftListTileState extends State<_DraftListTile> {
  final AxiPopoverController _actionsController = AxiPopoverController();
  bool _actionsExpanded = false;

  @override
  void dispose() {
    _actionsController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _DraftListTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && _actionsController.isOpen) {
      _actionsController.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final colors = context.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final draft = widget.draft;
    final issue = widget.issue;
    final String title;
    if (draft == null) {
      title = switch (issue!.value.kind) {
        DraftReplicaKind.content => switch (issue.value.document?.subject
            ?.trim()) {
          final subject? when subject.isNotEmpty => subject,
          _ => context.l10n.draftNoSubject,
        },
        DraftReplicaKind.sent => context.l10n.draftConflictSentVersion,
        DraftReplicaKind.discarded =>
          context.l10n.draftConflictDiscardedVersion,
      };
    } else if (draft.recipients.jids.isNotEmpty) {
      title = draft.recipients.jids.join(', ');
    } else if (draft.subject?.trim().isNotEmpty == true ||
        draft.body?.trim().isNotEmpty == true ||
        draft.quoteTarget != null ||
        draft.forwardedBlocks.any((block) => block.hasContent) ||
        draft.hasAttachments ||
        draft.hasCalendarTaskIcs ||
        draft.hasConflict) {
      title = context.l10n.draftNoRecipients;
    } else {
      title = context.l10n.draftEmptyTitle;
    }
    final timestamp =
        (draft == null ? issue!.value.createdAt : draft.draftUpdatedAt)
            .toLocal();
    final now = DateTime.now();
    final material = MaterialLocalizations.of(context);
    final timestampLabel = DateUtils.isSameDay(timestamp, now)
        ? material.formatTimeOfDay(
            TimeOfDay.fromDateTime(timestamp),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          )
        : timestamp.year == now.year
        ? material.formatShortMonthDay(timestamp)
        : material.formatShortDate(timestamp);
    final iconCutoutDepth = sizing.iconButtonSize / 2 + spacing.xxs;
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final direction = Directionality.of(context);
    final isLtr = direction == TextDirection.ltr;
    final actionLabel = _actionsExpanded && !desktop
        ? context.l10n.commonClose
        : context.l10n.commonMoreOptions;
    final more = AxiIconButton(
      iconData: _actionsExpanded && !desktop
          ? LucideIcons.x
          : LucideIcons.ellipsisVertical,
      semanticLabel: actionLabel,
      tooltip: actionLabel,
      loading: widget.retrying,
      onPressed: widget.busy || widget.retrying
          ? null
          : desktop
          ? _actionsController.toggle
          : () => setState(() => _actionsExpanded = !_actionsExpanded),
      iconSize: sizing.iconButtonIconSize,
      buttonSize: sizing.iconButtonSize,
      tapTargetSize: sizing.iconButtonSize,
      color: colors.mutedForeground,
      backgroundColor: colors.card,
      pressedBackgroundColor: colors.card,
      borderColor: colors.border,
      borderWidth: context.borderSide.width,
      cornerRadius: context.radii.squircle,
    );
    final trailingInset = widget.actions.isEmpty
        ? spacing.s
        : spacing.s + textScaler.scale(iconCutoutDepth);
    return AxiActionContextMenuRegion(
      actions: widget.actions,
      longPressEnabled: false,
      child: CutoutSurface(
        backgroundColor: colors.card,
        borderColor: context.borderSide.color,
        shape: SquircleBorder(
          cornerRadius: context.radii.squircle,
          side: context.borderSide,
        ),
        cutouts: [
          if (widget.actions.isNotEmpty)
            CutoutSpec(
              edge: isLtr ? CutoutEdge.right : CutoutEdge.left,
              alignment: AlignmentDirectional.centerEnd.resolve(direction),
              depth: iconCutoutDepth,
              thickness: sizing.iconButtonSize + spacing.xxs * 2,
              cornerRadius: context.radii.squircle,
              child: desktop
                  ? AxiPopover(
                      controller: _actionsController,
                      closeOnTapOutside: true,
                      padding: EdgeInsets.zero,
                      decoration: ShadDecoration.none,
                      shadows: const <BoxShadow>[],
                      popover: (context) => AxiMenu(
                        actions: [
                          for (final action in widget.actions)
                            AxiMenuAction(
                              key: action.key,
                              label: action.label,
                              icon: action.icon,
                              enabled: action.enabled,
                              destructive: action.destructive,
                              loading: action.loading,
                              onPressed: () {
                                _actionsController.hide();
                                action.onPressed?.call();
                              },
                            ),
                        ],
                      ),
                      child: more,
                    )
                  : Semantics(expanded: _actionsExpanded, child: more),
            ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AxiListTile(
              key: draft == null
                  ? ValueKey(issue!.revision)
                  : Key(draft.id.toString()),
              focusNode: widget.focusNode,
              skipTraversal: true,
              busy: widget.busy,
              onTap: widget.onTap,
              paintSurface: false,
              tapBounce: false,
              contentPadding: EdgeInsetsDirectional.only(
                start: spacing.s,
                end: trailingInset,
                top: spacing.s,
                bottom: spacing.s,
              ),
              titleWidget: _DraftHeading(
                title: title,
                date: timestampLabel,
                modifiedAt: timestamp,
              ),
              minTileHeight: sizing.chatTileMinHeight,
              minVerticalPadding: spacing.xs,
              subtitleWidget: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (draft != null) _DraftPreview(draft: draft),
                  if (issue != null) DraftSyncStatus(entry: issue),
                ],
              ),
            ),
            AxiAnimatedSize(
              duration: context.reduceOrnamentalMotion
                  ? Duration.zero
                  : baseAnimationDuration,
              curve: Curves.easeInOutCubic,
              alignment: AlignmentDirectional.topStart,
              child: _actionsExpanded && !desktop && widget.actions.isNotEmpty
                  ? Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: spacing.s,
                        end: trailingInset,
                        bottom: spacing.s,
                      ),
                      child: AxiMenu.inline(actions: widget.actions),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ).withTapBounce(),
    );
  }
}

class _DraftHeading extends StatelessWidget {
  const _DraftHeading({
    required this.title,
    required this.date,
    required this.modifiedAt,
  });

  final String title;
  final String date;
  final DateTime modifiedAt;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final titleText = Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.chatTitle,
      );
      final dateText = DraftModifiedTime(
        timestamp: modifiedAt,
        compactLabel: date,
      );
      final datePainter = TextPainter(
        text: TextSpan(text: date, style: context.textTheme.metadata),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final dateFits = datePainter.width <= constraints.maxWidth / 3;
      datePainter.dispose();
      if (!dateFits) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [titleText, dateText],
        );
      }
      return Row(
        spacing: context.spacing.s,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: titleText),
          dateText,
        ],
      );
    },
  );
}

class _DraftPreview extends StatelessWidget {
  const _DraftPreview({required this.draft});

  final Draft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasPreview =
        draft.body?.trim().isNotEmpty == true ||
        draft.forwardedBlocks.any((block) => block.hasContent);
    final attachmentCount = draft.attachmentMetadata.values.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (draft.subject?.trim() case final String subject
            when subject.isNotEmpty)
          Text(
            subject,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.chatPreviewSubject,
          ),
        if (hasPreview)
          Text(
            draftListSubtitleLabel(draft),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.supporting,
          ),
        if (attachmentCount > 0)
          Text(
            l10n.draftAttachmentCount(attachmentCount),
            style: context.textTheme.metadata,
          ),
        if (draft.hasConflict) AxiErrorText(l10n.draftConflictTitle),
      ],
    );
  }
}

@visibleForTesting
String draftListSubtitleLabel(Draft draft) {
  final body = draft.body?.trim();
  if (body != null && body.isNotEmpty) {
    return draftListOneLinePreview(body);
  }
  for (final block in draft.forwardedBlocks) {
    final forwardedText = block.activePlainText.trim();
    if (forwardedText.isNotEmpty) {
      return draftListOneLinePreview(forwardedText);
    }
  }
  return draftListOneLinePreview(draft.jids.join(', '));
}

@visibleForTesting
String draftListOneLinePreview(String value) {
  return value.trim().replaceAll(RegExp(r'\s+'), ' ');
}
