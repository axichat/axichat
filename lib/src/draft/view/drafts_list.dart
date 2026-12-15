// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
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
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DraftsList extends StatefulWidget {
  const DraftsList({super.key, this.physics});

  final ScrollPhysics? physics;

  @override
  State<DraftsList> createState() => _DraftsListState();
}

enum _OlderDraftsStatus { idle, loading, exhausted, failed }

class _DraftsListState extends State<DraftsList> {
  final Set<int> _openingDraftIds = <int>{};
  final Set<int> _deletingDraftIds = <int>{};
  final Set<int> _duplicatingDraftIds = <int>{};

  _OlderDraftsStatus? _olderStatus;

  DraftSearchSnapshot? _remoteSearch;
  bool _active = false;
  int _viewGeneration = 0;

  void _leaveView() {
    _viewGeneration++;
    _remoteSearch = null;
    if (_olderStatus != _OlderDraftsStatus.loading) _olderStatus = null;
  }

  Future<void> _loadOlder(
    DraftSearchSnapshot search, {
    bool automatic = false,
  }) async {
    if (!_active ||
        _olderStatus == _OlderDraftsStatus.loading ||
        (automatic && _olderStatus == _OlderDraftsStatus.failed)) {
      return;
    }
    setState(() {
      _olderStatus = _OlderDraftsStatus.loading;
      if (search.query.isNotEmpty) _remoteSearch = search;
    });
    final generation = _viewGeneration;
    var status = _OlderDraftsStatus.failed;
    try {
      final result = await context.read<DraftCubit>().loadOlderDrafts(
        active: () =>
            mounted &&
            _active &&
            generation == _viewGeneration &&
            context.read<HomeBloc>().state.activeTab == HomeTab.drafts,
      );
      status = switch (result) {
        DraftHistoryLoadResult.cancelled ||
        DraftHistoryLoadResult.more => _OlderDraftsStatus.idle,
        DraftHistoryLoadResult.exhausted => _OlderDraftsStatus.exhausted,
        DraftHistoryLoadResult.failed => _OlderDraftsStatus.failed,
      };
    } finally {
      if (mounted) {
        final current = context.read<HomeBloc>().state.draftSearchSnapshot;
        setState(
          () =>
              _olderStatus = generation == _viewGeneration && current == search
              ? status
              : null,
        );
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active =
        TickerMode.valuesOf(context).enabled &&
        AxiRouteVisibility.isCurrentOf(context);
    if (!_active) _leaveView();
    _syncSearchSnapshot(context.read<HomeBloc>().state);
  }

  void _syncSearchSnapshot(HomeState state) => context
      .read<DraftCubit>()
      .updateSearchSnapshot(state.draftSearchSnapshot);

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
          listenWhen: (previous, current) =>
              previous.draftSearchSnapshot != current.draftSearchSnapshot ||
              (previous.activeTab == HomeTab.drafts &&
                  current.activeTab != HomeTab.drafts),
          listener: (context, searchState) {
            _syncSearchSnapshot(searchState);
            setState(_leaveView);
          },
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
            (HomeBloc bloc) => bloc.state.draftSearchSnapshot,
          );
          final ready = context.canEditSynced;
          final canLoadHistory = context
              .watch<DraftCubit>()
              .canLoadDraftHistory;
          final active = context.select(
            (HomeBloc bloc) => bloc.state.activeTab == HomeTab.drafts,
          );
          final hasMore =
              canLoadHistory && context.watch<DraftCubit>().hasOlderDrafts;
          final status = switch (_olderStatus) {
            _OlderDraftsStatus.loading => _OlderDraftsStatus.loading,
            _OlderDraftsStatus.failed => _OlderDraftsStatus.failed,
            _ when canLoadHistory && !hasMore => _OlderDraftsStatus.exhausted,
            _ => _OlderDraftsStatus.idle,
          };
          final allowPaging =
              _active &&
              active &&
              ready &&
              canLoadHistory &&
              status == _OlderDraftsStatus.idle &&
              (snapshot.query.isEmpty || _remoteSearch == snapshot);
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
            onLoadMore: allowPaging
                ? () => _loadOlder(snapshot, automatic: true)
                : null,
            onOlder: !allowPaging && ready && hasMore
                ? () => _loadOlder(snapshot)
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
  DraftSearchSnapshot get draftSearchSnapshot {
    final tabState = stateFor(HomeTab.drafts);
    return DraftSearchSnapshot(
      query: active ? tabState.query.trim().toLowerCase() : '',
      filterAttachmentsOnly: tabState.filterId == SearchFilterId.attachments,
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
    required this.onLoadMore,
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
  final VoidCallback? onLoadMore;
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
    final desktop = EnvScope.of(context).isDesktopPlatform;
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
        onLoadMore: onLoadMore,
        physics: physics,
        footer: !showFooter
            ? null
            : Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.s,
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
          top: desktop ? 0 : spacing.m,
          bottom: !showFooter
              ? context.sizing.buttonHeightRegular + spacing.xl
              : 0,
        ),
        itemKeys: [
          for (final issue in listIssues) issue.revision,
          for (final item in items) item.id,
        ],
        traverseItemChildren: (_) => true,
        emptyLabel:
            onLoadMore != null || olderStatus == _OlderDraftsStatus.loading
            ? null
            : emptyLabel,
        empty: onLoadMore != null || olderStatus == _OlderDraftsStatus.loading
            ? null
            : ExcludeSemantics(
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
          return Align(
            alignment: Alignment.topCenter,
            heightFactor:
                showFooter && index == listIssues.length + items.length - 1
                ? AxiSizing.listEndItemHeightFactor
                : null,
            child: ListItemPadding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.s,
                vertical: desktop
                    ? MediaQuery.textScalerOf(context).scale(spacing.s)
                    : spacing.xs,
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
          if (status == _OlderDraftsStatus.failed && unavailable == null)
            Text(
              l10n.draftHistoryLoadFailed,
              style: context.textTheme.metadata,
            ),
          if (status == _OlderDraftsStatus.exhausted)
            Text(l10n.draftHistoryCheckAgain, style: context.textTheme.metadata)
          else if (onLoad != null ||
              unavailable != null ||
              status == _OlderDraftsStatus.loading)
            AxiButton.ghost(
              loading: status == _OlderDraftsStatus.loading,
              onPressed: status == _OlderDraftsStatus.loading ? null : onLoad,
              child: Text(switch (status) {
                _OlderDraftsStatus.loading => l10n.draftHistoryLoading,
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
    final timestamp = draft == null
        ? issue!.value.createdAt
        : draft.draftUpdatedAt;
    final timestampLabel = context.compactTimestamp(timestamp);
    final env = EnvScope.of(context);
    final usePopover = !env.usesMobileControls;
    final inlineActions = usePopover && !env.isDesktopPlatform;
    final buttonSize = env.isDesktopPlatform
        ? sizing.compactControlSize
        : sizing.iconButtonSize;
    final iconCutoutDepth =
        (buttonSize / 2 + spacing.xxs) /
        (env.isDesktopPlatform ? textScaler.scale(1) : 1);
    final direction = Directionality.of(context);
    final isLtr = direction == TextDirection.ltr;
    final timestampPainter = TextPainter(
      text: TextSpan(text: timestampLabel, style: context.textTheme.metadata),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final timestampSize = timestampPainter.size;
    timestampPainter.dispose();
    final timestampCutoutDepth =
        timestampSize.height / 2 + textScaler.scale(spacing.xs);
    final timestampCutoutWidth =
        timestampSize.width + textScaler.scale(spacing.xs * 2);
    final cutoutScale = textScaler.scale(1);
    final actionLabel = _actionsExpanded && !usePopover
        ? context.l10n.commonClose
        : context.l10n.commonMoreOptions;
    final more = AxiIconButton(
      iconData: _actionsExpanded && !usePopover
          ? LucideIcons.x
          : LucideIcons.ellipsisVertical,
      semanticLabel: actionLabel,
      tooltip: actionLabel,
      loading: widget.retrying,
      onPressed: widget.busy || widget.retrying
          ? null
          : usePopover
          ? _actionsController.toggle
          : () => setState(() => _actionsExpanded = !_actionsExpanded),
      iconSize: sizing.iconButtonIconSize,
      buttonSize: buttonSize,
      tapTargetSize: env.isDesktopPlatform
          ? sizing.iconButtonTapTarget
          : buttonSize,
      color: colors.mutedForeground,
      backgroundColor: inlineActions ? Colors.transparent : colors.card,
      pressedBackgroundColor: env.isDesktopPlatform ? null : colors.card,
      borderColor: inlineActions ? Colors.transparent : colors.border,
      borderWidth: context.borderSide.width,
      cornerRadius: context.radii.squircle,
    );
    final actionButton = usePopover
        ? AxiPopover(
            controller: _actionsController,
            scrollableMenu: true,
            closeOnTapOutside: true,
            padding: EdgeInsets.zero,
            decoration: ShadDecoration.none,
            shadows: const <BoxShadow>[],
            popover: (_) => AxiMenu(actions: widget.actions),
            child: more,
          )
        : Semantics(expanded: _actionsExpanded, child: more);
    final modified = DraftModifiedTime(
      timestamp: timestamp,
      compactLabel: timestampLabel,
    );
    final trailingInset = inlineActions || widget.actions.isEmpty
        ? spacing.s
        : spacing.s + textScaler.scale(iconCutoutDepth);
    return AxiActionContextMenuRegion(
      actions: widget.actions,
      longPressEnabled: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final timeBesidePreview =
              inlineActions &&
              constraints.maxWidth >=
                  sizing.desktopPrimaryPaneMinWidth + timestampSize.width;
          final heading = Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.chatTitle,
          );
          final preview = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (draft != null) _DraftPreview(draft: draft),
              if (issue != null) DraftSyncStatus(entry: issue),
              if (inlineActions && !timeBesidePreview) modified,
            ],
          );
          final tile = AxiListTile(
            key: draft == null
                ? ValueKey(issue!.revision)
                : Key(draft.id.toString()),
            focusNode: widget.focusNode,
            skipTraversal: true,
            busy: widget.busy,
            onTap: widget.onTap,
            paintSurface: inlineActions,
            surfaceColor: inlineActions ? colors.background : null,
            surfaceShape: inlineActions
                ? RoundedSuperellipseBorder(borderRadius: context.radius)
                : null,
            actions: inlineActions
                ? [
                    if (timeBesidePreview) modified,
                    if (widget.actions.isNotEmpty) ...[
                      SizedBox(width: spacing.s),
                      actionButton,
                    ],
                  ]
                : null,
            tapBounce: false,
            contentPadding: EdgeInsetsDirectional.only(
              start: spacing.s,
              end: trailingInset,
              top: usePopover ? 0 : spacing.s,
              bottom: inlineActions
                  ? 0
                  : env.isDesktopPlatform
                  ? timestampCutoutDepth
                  : spacing.s + timestampCutoutDepth,
            ),
            titleWidget: usePopover
                ? AxiListSummary(title: heading, subtitle: preview)
                : heading,
            minTileHeight: sizing.chatTileMinHeight,
            minVerticalPadding: spacing.xs,
            subtitleWidget: usePopover ? null : preview,
          );
          if (inlineActions) return tile.withTapBounce();
          return CutoutSurface(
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
                  thickness: iconCutoutDepth * 2,
                  cornerRadius: context.radii.squircle,
                  child: actionButton,
                ),
              CutoutSpec(
                edge: CutoutEdge.bottom,
                alignment: const AlignmentDirectional(
                  0.52,
                  1,
                ).resolve(direction),
                minimumRightClearance: env.isDesktopPlatform
                    ? iconCutoutDepth + spacing.xs
                    : spacing.xs,
                depth: timestampCutoutDepth / cutoutScale,
                thickness: timestampCutoutWidth / cutoutScale,
                interiorClearance: 0,
                cornerRadius: context.radii.container - spacing.xxs,
                child: modified,
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tile,
                AxiAnimatedSize(
                  duration: context.reduceOrnamentalMotion
                      ? Duration.zero
                      : baseAnimationDuration,
                  curve: Curves.easeInOutCubic,
                  alignment: AlignmentDirectional.topStart,
                  child:
                      !usePopover &&
                          _actionsExpanded &&
                          widget.actions.isNotEmpty
                      ? Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: spacing.s,
                            end: trailingInset,
                            bottom: spacing.s + timestampCutoutDepth,
                          ),
                          child: AxiMenu.inline(actions: widget.actions),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ).withTapBounce();
        },
      ),
    );
  }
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
