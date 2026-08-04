// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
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
    setState(() => _openingDraftIds.add(draftId));
    try {
      final draft = await context.read<DraftCubit>().loadDraft(draftId);
      if (!mounted) {
        return;
      }
      if (draft == null) {
        _showDraftUnavailable();
        return;
      }
      openComposeDraft(context, seed: ComposeDraftSeed.fromDraft(draft));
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

  @override
  Widget build(BuildContext context) {
    return BlocListener<HomeBloc, HomeState>(
      listener: (context, searchState) => _syncSearchSnapshot(searchState),
      child: BlocBuilder<DraftCubit, DraftState>(
        buildWhen: (_, current) => current is DraftsAvailable,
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
              return _DraftsListBody(
                items: state.visibleItems ?? cachedVisibleItems ?? items,
                l10n: l10n,
                avatarByJid: avatarByJid,
                openingDraftIds: _openingDraftIds,
                onOpenDraft: _openDraft,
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
    required this.onOpenDraft,
  });

  final List<Draft> items;
  final AppLocalizations l10n;
  final Map<String, String?> avatarByJid;
  final Set<int> openingDraftIds;
  final ValueChanged<int> onOpenDraft;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Text(l10n.draftsEmpty, style: context.textTheme.muted),
      );
    }

    final spacing = context.spacing;
    final sizing = context.sizing;
    return ColoredBox(
      color: context.colorScheme.background,
      child: ListView.builder(
        padding: EdgeInsets.only(top: spacing.m, bottom: spacing.xxl),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final opening = openingDraftIds.contains(item.id);
          final recipients = item.jids.length;
          final Widget leadingAvatar;
          if (recipients == 1) {
            final normalizedJid = item.jids[0].normalizedJidKey;
            final resolvedKey = normalizedJid ?? item.jids[0].toLowerCase();
            leadingAvatar = HydratedAxiAvatar(
              avatar: AvatarPresentation.avatar(
                label: item.jids[0],
                colorSeed: item.jids[0],
                avatar: Avatar.tryParseOrNull(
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
            child: AxiListTile(
              key: Key(item.id.toString()),
              onTap: opening ? null : () => onOpenDraft(item.id),
              menuItems: opening
                  ? null
                  : [
                      AxiDeleteMenuItem(
                        onPressed: () async {
                          if (await confirm(
                                    context,
                                    text: l10n.draftsDeleteConfirm,
                                  ) ==
                                  true &&
                              context.mounted) {
                            context.read<DraftCubit>().deleteDraft(id: item.id);
                          }
                        },
                      ),
                    ],
              contentPadding: EdgeInsetsDirectional.only(
                start: spacing.s,
                end: spacing.s,
                top: spacing.xs,
                bottom: spacing.xs,
              ),
              leading: leadingAvatar,
              title:
                  '${_subjectLabel(context, item)} — ${_recipientLabel(context, item)}',
              minTileHeight: sizing.chatTileMinHeight,
              horizontalTitleGap: spacing.s,
              subtitle: draftListSubtitleLabel(item),
            ),
          );
        },
      ),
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
