// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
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

class _DraftsListState extends State<DraftsList> {
  final Set<int> _openingDraftIds = <int>{};
  final Set<int> _deletingDraftIds = <int>{};
  final Set<int> _duplicatingDraftIds = <int>{};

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
    if (_openingDraftIds.contains(draftId)) {
      return;
    }
    if (context.read<ComposeWindowCubit>().requestReopenDraft(draftId)) {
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
        _deletingDraftIds.contains(draftId)) {
      return;
    }
    if (await confirm(context, text: context.l10n.draftsDeleteConfirm) !=
            true ||
        !mounted) {
      return;
    }
    setState(() => _deletingDraftIds.add(draftId));
    try {
      await context.read<DraftCubit>().deleteDraft(id: draftId);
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
        _duplicatingDraftIds.contains(draftId)) {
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
    return BlocListener<HomeBloc, HomeState>(
      listener: (context, searchState) => _syncSearchSnapshot(searchState),
      child: BlocBuilder<DraftCubit, DraftState>(
        buildWhen: (previous, current) =>
            previous.items != current.items ||
            previous.visibleItems != current.visibleItems ||
            previous.syncIssues != current.syncIssues ||
            previous.retryingSyncItems != current.retryingSyncItems,
        builder: (context, state) {
          final l10n = context.l10n;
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

          return BlocBuilder<RosterCubit, RosterState>(
            buildWhen: (previous, current) => previous.items != current.items,
            builder: (context, rosterState) {
              final rosterItems =
                  rosterState.items ??
                  (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
                      as List<RosterItem>?) ??
                  const <RosterItem>[];
              final avatarByJid = <String, String?>{
                for (final item in rosterItems)
                  item.jid.normalizedJidKey ?? item.jid.toLowerCase():
                      item.avatarPath,
              };
              return BlocBuilder<ComposeWindowCubit, ComposeWindowState>(
                buildWhen: (previous, current) =>
                    previous.reopeningWindowIds != current.reopeningWindowIds,
                builder: (context, windowState) => _DraftsListBody(
                  items: state.visibleItems ?? cachedVisibleItems ?? items,
                  l10n: l10n,
                  avatarByJid: avatarByJid,
                  openingDraftIds: {
                    ..._openingDraftIds,
                    ...windowState.reopeningDraftIds,
                  },
                  deletingDraftIds: _deletingDraftIds,
                  duplicatingDraftIds: _duplicatingDraftIds,
                  syncIssues: state.syncIssues,
                  retryingSyncItems: state.retryingSyncItems,
                  onOpenDraft: _openDraft,
                  onDeleteDraft: _deleteDraft,
                  onDuplicateDraft: _duplicateDraft,
                  onRetryDraftSync: _retryDraftSync,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _DraftsListBody extends StatelessWidget {
  const _DraftsListBody({
    required this.items,
    required this.l10n,
    required this.avatarByJid,
    required this.openingDraftIds,
    required this.deletingDraftIds,
    required this.duplicatingDraftIds,
    required this.syncIssues,
    required this.retryingSyncItems,
    required this.onOpenDraft,
    required this.onDeleteDraft,
    required this.onDuplicateDraft,
    required this.onRetryDraftSync,
  });

  final List<Draft> items;
  final AppLocalizations l10n;
  final Map<String, String?> avatarByJid;
  final Set<int> openingDraftIds;
  final Set<int> deletingDraftIds;
  final Set<int> duplicatingDraftIds;
  final List<DraftReplicaValue> syncIssues;
  final Set<(String, int)> retryingSyncItems;
  final ValueChanged<int> onOpenDraft;
  final Future<void> Function(int) onDeleteDraft;
  final Future<void> Function(Draft) onDuplicateDraft;
  final Future<void> Function(DraftReplicaValue) onRetryDraftSync;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textScaler = MediaQuery.textScalerOf(context);
    final horizontalPadding = EnvScope.of(context).isDesktopPlatform
        ? spacing.xs
        : spacing.s;
    return ColoredBox(
      color: context.colorScheme.background,
      child: AxiCollectionListView(
        padding: EdgeInsets.only(top: spacing.m, bottom: spacing.xxl),
        itemKeys: [for (final item in items) item.id],
        emptyLabel: l10n.draftsEmpty,
        empty: ExcludeSemantics(
          child: Center(
            child: Text(l10n.draftsEmpty, style: context.textTheme.muted),
          ),
        ),
        header: syncIssues.isEmpty
            ? null
            : _DraftSyncIssues(
                issues: syncIssues,
                retryingSyncItems: retryingSyncItems,
                onRetry: onRetryDraftSync,
              ),
        itemBuilder: (context, index, focusNode) {
          final item = items[index];
          final busy =
              openingDraftIds.contains(item.id) ||
              deletingDraftIds.contains(item.id) ||
              duplicatingDraftIds.contains(item.id);
          final recipients = item.jids.length;
          final Widget leadingAvatar;
          if (recipients == 1) {
            final normalizedJid = item.jids[0].normalizedJidKey;
            final resolvedKey = normalizedJid ?? item.jids[0].toLowerCase();
            leadingAvatar = HydratedAxiAvatar(
              avatar: AvatarPresentation.avatar(
                label: item.jids[0],
                colorSeed: item.jids[0],
                avatar: Avatar.tryParse(
                  path: avatarByJid[resolvedKey],
                  hash: null,
                ),
                loading: false,
              ),
            );
          } else {
            leadingAvatar = AxiAvatar(
              avatar: AvatarPresentation.avatar(
                label: recipients.toString(),
                colorSeed: recipients.toString(),
                loading: false,
              ),
            );
          }
          return ListItemPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              textScaler.scale(spacing.xs),
              horizontalPadding,
              textScaler.scale(spacing.xs + spacing.xxs),
            ),
            child: _DraftListTile(
              draft: item,
              focusNode: focusNode,
              busy: busy,
              onTap: busy ? null : () => onOpenDraft(item.id),
              actions: [
                AxiMenuAction(
                  key: (item.id, 'duplicate'),
                  label: context.l10n.draftDuplicate,
                  leading: const Icon(LucideIcons.copy),
                  enabled:
                      !busy && !item.hasConflict && item.causalToken != null,
                  onPressed: () => unawaited(onDuplicateDraft(item)),
                ),
                AxiMenuAction(
                  key: (item.id, 'delete'),
                  label: context.l10n.commonDelete,
                  leading: const Icon(LucideIcons.trash2),
                  destructive: true,
                  enabled: !busy,
                  onPressed: () => unawaited(onDeleteDraft(item.id)),
                ),
              ],
              leading: leadingAvatar,
            ),
          );
        },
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
    required this.leading,
  });

  final Draft draft;
  final FocusNode focusNode;
  final bool busy;
  final VoidCallback? onTap;
  final List<AxiMenuAction> actions;
  final Widget leading;

  @override
  State<_DraftListTile> createState() => _DraftListTileState();
}

class _DraftListTileState extends State<_DraftListTile> {
  final AxiPopoverController _actionsController = AxiPopoverController();
  bool _focused = false;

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
    final timestampPainter = TextPainter(
      text: TextSpan(text: timestampLabel, style: context.textTheme.muted),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
    )..layout();
    final timestampSize = timestampPainter.size;
    timestampPainter.dispose();
    final iconCutoutDepth = sizing.iconButtonSize / 2 + spacing.xxs;
    final borderColor = _focused ? colors.primary : colors.border;
    return AxiActionContextMenuRegion(
      actions: widget.actions,
      child: CutoutSurface(
        backgroundColor: colors.card,
        borderColor: borderColor,
        shape: SquircleBorder(
          cornerRadius: context.radii.squircle,
          side: context.borderSide.copyWith(color: borderColor),
        ),
        cutouts: [
          CutoutSpec(
            edge: CutoutEdge.right,
            alignment: const Alignment(1, 0),
            depth: iconCutoutDepth,
            thickness: sizing.iconButtonSize + spacing.xxs * 2,
            cornerRadius: context.radii.squircle,
            child: AxiPopover(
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
                      leading: action.leading,
                      enabled: action.enabled,
                      destructive: action.destructive,
                      onPressed: () {
                        _actionsController.hide();
                        action.onPressed?.call();
                      },
                    ),
                ],
              ),
              child: AxiIconButton(
                iconData: LucideIcons.ellipsisVertical,
                semanticLabel: context.l10n.commonMoreOptions,
                tooltip: context.l10n.commonMoreOptions,
                onPressed: widget.busy ? null : _actionsController.toggle,
                iconSize: sizing.iconButtonIconSize,
                buttonSize: sizing.iconButtonSize,
                tapTargetSize: sizing.iconButtonSize,
                color: colors.mutedForeground,
                backgroundColor: colors.card,
                pressedBackgroundColor: colors.card,
                borderColor: colors.border,
                borderWidth: context.borderSide.width,
                preserveDesktopSurface: true,
                cornerRadius: context.radii.squircle,
              ),
            ),
          ),
          CutoutSpec(
            edge: CutoutEdge.bottom,
            alignment: const Alignment(0.52, 1),
            depth:
                (timestampSize.height / 2 + textScaler.scale(spacing.xs)) /
                textScaler.scale(1),
            thickness:
                (timestampSize.width + textScaler.scale(spacing.xs * 2)) /
                textScaler.scale(1),
            interiorClearance: 0,
            cornerRadius: context.radii.container - spacing.xxs,
            child: Text(timestampLabel, style: context.textTheme.muted),
          ),
        ],
        child: LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            width: (constraints.maxWidth - textScaler.scale(iconCutoutDepth))
                .clamp(0.0, constraints.maxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AxiListTile(
                  key: Key(widget.draft.id.toString()),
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
                    start: textScaler.scale(spacing.s),
                    end: textScaler.scale(spacing.s + iconCutoutDepth),
                    top: textScaler.scale(spacing.xs),
                    bottom: textScaler.scale(spacing.xs),
                  ),
                  leadingConstraints: BoxConstraints(
                    maxWidth: textScaler.scale(sizing.iconButtonTapTarget),
                    maxHeight: textScaler.scale(sizing.iconButtonTapTarget),
                  ),
                  leading: widget.leading,
                  titleWidget: _DraftTileTitle(draft: widget.draft),
                  minTileHeight: textScaler.scale(sizing.chatTileMinHeight),
                  horizontalTitleGap: textScaler.scale(spacing.s),
                  subtitle: widget.draft.hasConflict
                      ? context.l10n.draftConflictTitle
                      : draftListSubtitleLabel(widget.draft),
                ),
                SizedBox(height: textScaler.scale(spacing.s)),
              ],
            ),
          ),
        ),
      ).withTapBounce(),
    );
  }
}

class _DraftTileTitle extends StatelessWidget {
  const _DraftTileTitle({required this.draft});

  final Draft draft;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<ProfileCubit, ProfileState, String>(
      selector: (state) => state.jid,
      builder: (context, principalJid) {
        final accountAddress = draft.recipients.sendingAccountAddress;
        return Row(
          children: [
            Expanded(
              child: Text(
                '${_subjectLabel(context, draft)} — ${_recipientLabel(context, draft)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.small.strong,
              ),
            ),
            if (accountAddress != null &&
                normalizedBareAddressValue(principalJid) != null &&
                !sameBareAddress(accountAddress, principalJid)) ...[
              SizedBox(width: context.spacing.s),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AxiTooltip(
                    triggerMode: TooltipTriggerMode.manual,
                    builder: (context) =>
                        Text(context.l10n.chatsLinkedThrough(accountAddress)),
                    child: Text(
                      context.l10n.chatsThruAccount(accountAddress),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      semanticsLabel: context.l10n.chatsLinkedThrough(
                        accountAddress,
                      ),
                      style: context.textTheme.muted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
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
  });

  final DraftReplicaValue value;
  final bool retrying;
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
      DraftSyncIssue.attachmentUnavailable =>
        context.l10n.draftSyncAttachmentUnavailable,
      DraftSyncIssue.serverRejected => context.l10n.draftSyncServerRejected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _title(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.p,
              ),
              SizedBox(height: spacing.xxs),
              AxiErrorText(_message(context)),
            ],
          ),
        ),
        SizedBox(width: spacing.s),
        AxiButton.outline(
          onPressed: retrying ? null : () => onRetry(value),
          loading: retrying,
          child: Text(context.l10n.commonRetry),
        ),
      ],
    );
  }
}

String _subjectLabel(BuildContext context, Draft draft) {
  final subject = draft.subject?.trim();
  if (subject == null || subject.isEmpty) {
    return context.l10n.draftNoSubject;
  }
  return subject;
}

String _recipientLabel(BuildContext context, Draft draft) {
  final count = draft.jids.length;
  return context.l10n.draftRecipientCount(count);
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
