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
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DraftsList extends StatefulWidget {
  const DraftsList({super.key});

  @override
  State<DraftsList> createState() => _DraftsListState();
}

enum _OlderDraftsStatus { idle, loading, checked, exhausted, failed }

class _DraftsListState extends State<DraftsList> {
  final Set<int> _openingDraftIds = <int>{};
  final Set<int> _deletingDraftIds = <int>{};
  final Set<int> _duplicatingDraftIds = <int>{};

  _OlderDraftsStatus _olderStatus = _OlderDraftsStatus.idle;

  Future<void> _loadOlder({required bool search}) async {
    if (_olderStatus == _OlderDraftsStatus.loading) return;
    setState(() => _olderStatus = _OlderDraftsStatus.loading);
    var status = _OlderDraftsStatus.failed;
    try {
      final result = await context.read<DraftCubit>().loadOlderDrafts(
        search: search,
        active: () => mounted,
      );
      status = switch (result) {
        DraftHistoryLoadResult.checked => _OlderDraftsStatus.checked,
        DraftHistoryLoadResult.exhausted => _OlderDraftsStatus.exhausted,
        DraftHistoryLoadResult.failed => _OlderDraftsStatus.failed,
      };
    } finally {
      if (mounted) setState(() => _olderStatus = status);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSearchSnapshot(context.read<HomeBloc>().state);
  }

  void _syncSearchSnapshot(HomeState searchState) {
    final tabState = searchState.stateFor(HomeTab.drafts);
    final query = searchState.active ? tabState.query.trim().toLowerCase() : '';
    final filterAttachmentsOnly =
        tabState.filterId == SearchFilterId.attachments;
    final sortOrder = switch (tabState.sort) {
      SearchSortOrder.oldestFirst => DraftSortOrder.oldestFirst,
      _ => DraftSortOrder.newestFirst,
    };
    context.read<DraftCubit>().updateSearchSnapshot(
      DraftSearchSnapshot(
        query: query,
        filterAttachmentsOnly: filterAttachmentsOnly,
        sortOrder: sortOrder,
      ),
    );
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

  Future<void> _retryDraftSync(DraftReplicaValue value) async {
    try {
      final synchronized = await context
          .read<DraftCubit>()
          .retryDraftReplicaSync(value);
      if (!synchronized && mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.draftSyncRetryFailed),
        );
      }
    } on XmppException {
      if (mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.draftSyncRetryFailed),
        );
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

          final searching = context.watch<DraftCubit>().searchingDrafts;
          final ready = context.canEditSynced;
          final historyUnavailable = switch (_olderStatus) {
            _OlderDraftsStatus.checked || _OlderDraftsStatus.failed
                when !ready =>
              context.l10n.draftHistoryReconnect,
            _OlderDraftsStatus.checked || _OlderDraftsStatus.failed
                when !context.watch<DraftCubit>().canLoadDraftHistory =>
              context.l10n.draftHistoryUnavailable,
            _ => null,
          };
          return _DraftsListBody(
            searching: searching,
            olderStatus: _olderStatus,
            historyUnavailable: historyUnavailable,
            onOlder: ready && context.watch<DraftCubit>().hasOlderDrafts
                ? () => _loadOlder(search: searching)
                : null,
            items: state.visibleItems ?? cachedVisibleItems ?? items,
            openingDraftIds: _openingDraftIds,
            deletingDraftIds: _deletingDraftIds,
            duplicatingDraftIds: _duplicatingDraftIds,
            sendingDraftIds: state.sendingDraftIds,
            issuesForDraft: state.syncIssuesForDraft,
            unmatchedIssues: searching
                ? const []
                : state.syncIssuesWithoutDraft,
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

class _DraftsListBody extends StatelessWidget {
  const _DraftsListBody({
    required this.searching,
    required this.olderStatus,
    required this.historyUnavailable,
    required this.onOlder,
    required this.items,
    required this.openingDraftIds,
    required this.deletingDraftIds,
    required this.duplicatingDraftIds,
    required this.sendingDraftIds,
    required this.issuesForDraft,
    required this.unmatchedIssues,
    required this.retryingSyncItems,
    required this.onOpenDraft,
    required this.onDeleteDraft,
    required this.onDuplicateDraft,
    required this.onRetryDraftSync,
  });

  final bool searching;
  final _OlderDraftsStatus olderStatus;
  final String? historyUnavailable;
  final VoidCallback? onOlder;
  final List<Draft> items;
  final Set<int> openingDraftIds;
  final Set<int> deletingDraftIds;
  final Set<int> duplicatingDraftIds;
  final Set<int> sendingDraftIds;
  final Iterable<DraftReplicaValue> Function(Draft) issuesForDraft;
  final Iterable<DraftReplicaValue> unmatchedIssues;
  final Set<(String, int)> retryingSyncItems;
  final ValueChanged<int> onOpenDraft;
  final Future<void> Function(int) onDeleteDraft;
  final Future<void> Function(Draft) onDuplicateDraft;
  final Future<void> Function(DraftReplicaValue) onRetryDraftSync;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final horizontalPadding = EnvScope.of(context).isDesktopPlatform
        ? spacing.xs
        : spacing.s;
    final showFooter =
        onOlder != null || olderStatus != _OlderDraftsStatus.idle;
    return ColoredBox(
      color: context.colorScheme.background,
      child: AxiCollectionListView(
        footer: !showFooter
            ? null
            : Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: spacing.s,
                ),
                child: _OlderDraftsFooter(
                  status: olderStatus,
                  searching: searching,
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
        itemKeys: [for (final item in items) item.id],
        traverseItemChildren: (_) => true,
        emptyLabel: l10n.draftsEmpty,
        empty: ExcludeSemantics(
          child: Center(
            child: Text(l10n.draftsEmpty, style: context.textTheme.supporting),
          ),
        ),
        header: unmatchedIssues.isEmpty
            ? null
            : _DraftSyncIssues(
                issues: unmatchedIssues.toList(growable: false),
                retryingSyncItems: retryingSyncItems,
                onRetry: onRetryDraftSync,
              ),
        itemBuilder: (context, index, focusNode) {
          final item = items[index];
          final busy =
              openingDraftIds.contains(item.id) ||
              deletingDraftIds.contains(item.id) ||
              duplicatingDraftIds.contains(item.id) ||
              sendingDraftIds.contains(item.id);
          return ListItemPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              spacing.xs,
              horizontalPadding,
              spacing.xs,
            ),
            child: _DraftListTile(
              draft: item,
              focusNode: focusNode,
              busy: busy,
              onTap: busy ? null : () => onOpenDraft(item.id),
              issueRows: [
                for (final issue in issuesForDraft(item))
                  _DraftSyncIssueRow(
                    key: ValueKey((issue.itemId, issue.counter)),
                    value: issue,
                    retrying: retryingSyncItems.contains((
                      issue.itemId,
                      issue.counter,
                    )),
                    onRetry: onRetryDraftSync,
                    onEdit: busy ? null : () => onOpenDraft(item.id),
                    showTitle: false,
                  ),
              ],
              actions: [
                AxiMenuAction(
                  key: (item.id, 'duplicate'),
                  label: context.l10n.draftDuplicate,
                  icon: LucideIcons.copy,
                  enabled:
                      !busy && !item.hasConflict && item.causalToken != null,
                  onPressed: () => unawaited(onDuplicateDraft(item)),
                ),
                AxiMenuAction(
                  key: (item.id, 'delete'),
                  label: context.l10n.commonDelete,
                  icon: LucideIcons.trash2,
                  destructive: true,
                  enabled: !busy,
                  onPressed: () => unawaited(onDeleteDraft(item.id)),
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
    final label = switch (status) {
      _OlderDraftsStatus.checked => l10n.draftHistoryPageChecked,
      _OlderDraftsStatus.exhausted when onLoad == null => l10n.draftHistoryEnd,
      _OlderDraftsStatus.failed => l10n.draftHistoryLoadFailed,
      _ => null,
    };
    return Padding(
      padding: EdgeInsets.only(
        bottom: context.sizing.buttonHeightRegular + context.spacing.xl,
      ),
      child: Column(
        children: [
          if (label != null)
            Semantics(
              liveRegion: true,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: context.textTheme.metadata.copyWith(
                  color: status == _OlderDraftsStatus.failed
                      ? context.colorScheme.destructive
                      : context.colorScheme.mutedForeground,
                ),
              ),
            ),
          if (onLoad != null ||
              unavailable != null ||
              status == _OlderDraftsStatus.loading)
            AxiButton.ghost(
              loading: status == _OlderDraftsStatus.loading,
              onPressed: status == _OlderDraftsStatus.loading ? null : onLoad,
              child: Text(
                status == _OlderDraftsStatus.failed
                    ? l10n.commonRetry
                    : searching
                    ? l10n.draftSearchOlder
                    : l10n.draftLoadOlder,
              ),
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
    required this.focusNode,
    required this.busy,
    required this.onTap,
    required this.actions,
    required this.issueRows,
  });

  final Draft draft;
  final FocusNode focusNode;
  final bool busy;
  final VoidCallback? onTap;
  final List<AxiMenuAction> actions;
  final List<Widget> issueRows;

  @override
  State<_DraftListTile> createState() => _DraftListTileState();
}

class _DraftListTileState extends State<_DraftListTile> {
  final AxiPopoverController _actionsController = AxiPopoverController();
  bool _focused = false;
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
    final String title;
    if (draft.recipients.jids.isNotEmpty) {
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
    final timestamp = widget.draft.draftUpdatedAt.toLocal();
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
    final borderColor = _focused ? colors.primary : colors.border;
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
      onPressed: widget.busy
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
    final trailingInset = spacing.s + textScaler.scale(iconCutoutDepth);
    return AxiActionContextMenuRegion(
      actions: widget.actions,
      longPressEnabled: false,
      child: CutoutSurface(
        backgroundColor: colors.card,
        borderColor: borderColor,
        shape: SquircleBorder(
          cornerRadius: context.radii.squircle,
          side: context.borderSide.copyWith(color: borderColor),
        ),
        cutouts: [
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
              key: Key(draft.id.toString()),
              focusNode: widget.focusNode,
              skipTraversal: true,
              busy: widget.busy,
              onFocusChange: (focused) {
                if (_focused != focused) setState(() => _focused = focused);
              },
              onTap: widget.onTap,
              paintSurface: false,
              showFocusIndicator: false,
              tapBounce: false,
              contentPadding: EdgeInsetsDirectional.only(
                start: spacing.s,
                end: trailingInset,
                top: spacing.s,
                bottom: spacing.s,
              ),
              titleWidget: _DraftHeading(title: title, date: timestampLabel),
              minTileHeight: sizing.chatTileMinHeight,
              minVerticalPadding: spacing.xs,
              subtitleWidget: _DraftPreview(draft: draft),
            ),
            if (widget.issueRows.isNotEmpty)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start: spacing.s,
                  end: trailingInset,
                  bottom: spacing.s,
                ),
                child: Column(
                  spacing: spacing.xs,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.issueRows,
                ),
              ),
            AxiAnimatedSize(
              duration: context.reduceOrnamentalMotion
                  ? Duration.zero
                  : baseAnimationDuration,
              curve: Curves.easeInOutCubic,
              alignment: AlignmentDirectional.topStart,
              child: _actionsExpanded && !desktop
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
  const _DraftHeading({required this.title, required this.date});

  final String title;
  final String date;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final titleText = Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.chatTitle,
      );
      final dateText = Text(date, style: context.textTheme.metadata);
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

class _DraftSyncIssues extends StatelessWidget {
  const _DraftSyncIssues({
    required this.issues,
    required this.retryingSyncItems,
    required this.onRetry,
  });

  final List<DraftReplicaValue> issues;
  final Set<(String, int)> retryingSyncItems;
  final Future<void> Function(DraftReplicaValue) onRetry;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return ListItemPadding(
      child: AxiModalSurface(
        padding: EdgeInsets.all(spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AxiErrorText(context.l10n.draftSyncIssueTitle),
            SizedBox(height: spacing.s),
            for (final issue in issues) ...[
              _DraftSyncIssueRow(
                key: ValueKey((issue.itemId, issue.counter)),
                value: issue,
                retrying: retryingSyncItems.contains((
                  issue.itemId,
                  issue.counter,
                )),
                onRetry: onRetry,
              ),
              if (issue != issues.last) SizedBox(height: spacing.s),
            ],
          ],
        ),
      ),
    );
  }
}

class _DraftSyncIssueRow extends StatelessWidget {
  const _DraftSyncIssueRow({
    super.key,
    required this.value,
    required this.retrying,
    required this.onRetry,
    this.onEdit,
    this.showTitle = true,
  });

  final DraftReplicaValue value;
  final bool retrying;
  final VoidCallback? onEdit;
  final bool showTitle;
  final Future<void> Function(DraftReplicaValue) onRetry;

  String _title(BuildContext context) {
    return switch (value.kind) {
      DraftReplicaKind.content =>
        value.document?.subject?.trim().isNotEmpty == true
            ? value.document!.subject!.trim()
            : context.l10n.draftNoSubject,
      DraftReplicaKind.discarded => context.l10n.draftConflictDiscardedVersion,
      DraftReplicaKind.sent => context.l10n.draftConflictSentVersion,
    };
  }

  String _message(BuildContext context) {
    return switch (DraftSyncIssue.fromStorage(value.syncIssue)) {
      DraftSyncIssue.payloadTooLarge => context.l10n.draftSyncPayloadTooLarge,
      DraftSyncIssue.invalidPayload => context.l10n.draftSyncInvalidPayload,
      DraftSyncIssue.attachmentUnavailable =>
        context.l10n.draftSyncAttachmentUnavailable,
      DraftSyncIssue.serverRejected => context.l10n.draftSyncServerRejected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final needsEdit =
        !showTitle &&
        switch (DraftSyncIssue.fromStorage(value.syncIssue)) {
          DraftSyncIssue.invalidPayload ||
          DraftSyncIssue.payloadTooLarge => true,
          _ => false,
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            _title(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.chatTitle,
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.xs,
          children: [
            AxiErrorText(_message(context)),
            AxiButton.ghost(
              size: AxiButtonSize.toolbar,
              onPressed: retrying
                  ? null
                  : needsEdit
                  ? onEdit
                  : () => onRetry(value),
              loading: retrying,
              child: Text(
                needsEdit
                    ? context.l10n.chatActionEdit
                    : context.l10n.commonRetry,
              ),
            ),
          ],
        ),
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
