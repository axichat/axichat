// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';
import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/avatar/view/app_icon_avatar.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chat/view/chat.dart'
    show ChatBackController, ChatReadingEntryScope;
import 'package:axichat/src/chats/utils/message_exporter.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:axichat/src/chats/view/contact_rename_dialog.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/contacts/bloc/contacts_cubit.dart';
import 'package:axichat/src/contacts/view/contacts_list.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/email/view/email_recipient_search.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/home/view/home_screen.dart' show HomeDetailScope;
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey, PlatformException;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'package:axichat/src/chats/view/unknown_senders.dart';

class ChatsList extends StatelessWidget {
  const ChatsList({super.key});

  @override
  Widget build(BuildContext context) {
    final isDesktopPlatform =
        EnvScope.maybeOf(context)?.isDesktopPlatform ?? false;
    return BlocBuilder<HomeBloc, HomeState>(
      builder: (context, searchState) => _ChatsListSync(
        strings: context.l10n,
        searchState: searchState,
        isDesktopPlatform: isDesktopPlatform,
      ),
    );
  }
}

class _ChatsListSync extends StatefulWidget {
  const _ChatsListSync({
    required this.strings,
    required this.searchState,
    required this.isDesktopPlatform,
  });

  final AppLocalizations strings;
  final HomeState searchState;
  final bool isDesktopPlatform;

  @override
  State<_ChatsListSync> createState() => _ChatsListSyncState();
}

class _ChatsListSyncState extends State<_ChatsListSync> {
  @override
  void initState() {
    super.initState();
    _syncSearch();
  }

  @override
  void didUpdateWidget(covariant _ChatsListSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchState != widget.searchState ||
        oldWidget.strings.localeName != widget.strings.localeName) {
      _syncSearch();
    }
  }

  void _syncSearch() {
    final tabState = widget.searchState.stateFor(HomeTab.chats);
    final query = widget.searchState.active ? tabState.query : '';
    context.read<ChatsCubit>().updateSearchSnapshot(
      strings: widget.strings,
      active: widget.searchState.active,
      query: query,
      filterId: tabState.filterId,
      sortOrder: tabState.sort,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ChatsCubit>().state;
    final search = widget.searchState.stateFor(HomeTab.chats);
    if (!widget.searchState.active ||
        (search.filterId != null &&
            search.filterId != SearchFilterId.all &&
            search.filterId != SearchFilterId.email)) {
      return _ChatsListBody(isDesktopPlatform: widget.isDesktopPlatform);
    }
    return EmailRecipientSearch(
      query: search.query,
      sort: search.sort,
      accountJid: state.accountFilterJid,
      sender: search.senderForAccount(state.accountFilterJid),
      filter: search.recipientForAccount(state.accountFilterJid),
      showFilterButton: false,
      onOpen: (result) => unawaited(
        context.read<ChatsCubit>().openImportantMessage(
          jid: result.chat.chatId,
          messageReferenceId: result.message.stanzaID,
        ),
      ),
      child: _ChatsListBody(isDesktopPlatform: widget.isDesktopPlatform),
    );
  }
}

class _ChatsListBody extends StatelessWidget {
  const _ChatsListBody({required this.isDesktopPlatform});

  final bool isDesktopPlatform;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final showToast = ShadToaster.maybeOf(context)?.show;
    final profile = context.watch<ProfileCubit>().state;
    final resolvedProfileJid = profile.jid.trim();
    final selfJid = resolvedProfileJid.isNotEmpty ? resolvedProfileJid : null;
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParse(path: profile.avatarPath, hash: null),
      hydrating: profile.avatarHydrating,
    );
    return BlocListener<ChatsCubit, ChatsState>(
      listenWhen: (previous, current) =>
          previous.creationStatus != current.creationStatus,
      listener: (context, state) {
        if (state.creationStatus.isSuccess) {
          showToast?.call(
            FeedbackToast.success(message: l10n.chatsCreateGroupSuccess),
          );
          context.read<ChatsCubit>().clearCreationStatus();
        } else if (state.creationStatus.isFailure) {
          showToast?.call(
            FeedbackToast.error(
              message:
                  state.creationFailure?.resolve(l10n) ??
                  l10n.chatsCreateGroupFailure,
            ),
          );
          context.read<ChatsCubit>().clearCreationStatus();
        }
      },
      child: BlocBuilder<ContactsCubit, ContactsState>(
        buildWhen: (previous, current) => previous.items != current.items,
        builder: (_, contactsState) {
          final contactsByRosterKey = _contactsByRosterKey(contactsState.items);
          return BlocBuilder<ChatsCubit, ChatsState>(
            builder: (context, state) {
              final items = state.items;
              Widget child;
              if (items == null) {
                child = KeyedSubtree(
                  key: const ValueKey('chats-loading'),
                  child: Center(
                    child: AxiProgressIndicator(
                      color: context.colorScheme.foreground,
                    ),
                  ),
                );
              } else {
                final visibleItems = state.visibleItems;
                final scrollPhysics = AlwaysScrollableScrollPhysics(
                  parent: ScrollConfiguration.of(
                    context,
                  ).getScrollPhysics(context),
                );
                child = KeyedSubtree(
                  key: const ValueKey('chats-loaded'),
                  child: ColoredBox(
                    color: context.colorScheme.background,
                    child: AnimatedChatsListView(
                      items: visibleItems,
                      sourceCount: items.length,
                      emptyLabel: state.searchInProgress
                          ? l10n.chatSearchInProgress
                          : state.unreadOnly
                          ? l10n.chatsUnreadFilteredEmpty
                          : l10n.chatsEmptyList,
                      contactsByRosterKey: contactsByRosterKey,
                      scrollPhysics: scrollPhysics,
                      selectedJids: state.selectedJids,
                      openJid: state.openJid,
                      selfIdentity: selfIdentity,
                      onNearEnd: () =>
                          unawaited(context.read<ChatsCubit>().loadMoreChats()),
                    ),
                  ),
                );
              }

              return child;
            },
          );
        },
      ),
    );
  }
}

class _AnimatedChatTile extends StatelessWidget {
  const _AnimatedChatTile({
    super.key,
    required this.chat,
    required this.contactsByRosterKey,
    required this.animation,
    required this.showContent,
    required this.archivedContext,
    required this.onArchivedTap,
    required this.selectionActive,
    required this.isSelected,
    required this.isOpen,
    required this.selfIdentity,
    this.focusNode,
  });

  final Chat chat;
  final Map<(String?, String), ContactDirectoryEntry> contactsByRosterKey;
  final Animation<double> animation;
  final bool showContent;
  final bool archivedContext;
  final Future<void> Function(Chat chat)? onArchivedTap;
  final bool selectionActive;
  final bool isSelected;
  final bool isOpen;
  final SelfAvatar selfIdentity;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    Widget child = _ChatTileSlot(
      chat: chat,
      contactsByRosterKey: contactsByRosterKey,
      archivedContext: archivedContext,
      onArchivedTap: onArchivedTap,
      selectionActive: selectionActive,
      isSelected: isSelected,
      isOpen: isOpen,
      selfIdentity: selfIdentity,
      focusNode: focusNode,
    );
    if (showContent) {
      child = FadeTransition(opacity: animation, child: child);
    } else {
      child = Visibility(
        visible: false,
        maintainAnimation: true,
        maintainSize: true,
        maintainState: true,
        child: child,
      );
    }
    final sizeFactor = animation.drive(
      CurveTween(curve: Curves.easeInOutCubic),
    );
    return LayoutBuilder(
      builder: (_, constraints) {
        final transitionChild = constraints.hasBoundedWidth
            ? SizedBox(width: constraints.maxWidth, child: child)
            : child;
        return SizeTransition(
          sizeFactor: sizeFactor,
          alignment: AlignmentDirectional.topStart,
          child: transitionChild,
        );
      },
    );
  }
}

class _ChatTileSlot extends StatelessWidget {
  const _ChatTileSlot({
    required this.chat,
    required this.contactsByRosterKey,
    required this.archivedContext,
    required this.onArchivedTap,
    required this.selectionActive,
    required this.isSelected,
    required this.isOpen,
    required this.selfIdentity,
    this.focusNode,
  });

  final Chat chat;
  final Map<(String?, String), ContactDirectoryEntry> contactsByRosterKey;
  final bool archivedContext;
  final Future<void> Function(Chat chat)? onArchivedTap;
  final bool selectionActive;
  final bool isSelected;
  final bool isOpen;
  final SelfAvatar selfIdentity;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final cachedBlocklistEntries = context
        .select<BlocklistCubit, List<BlocklistEntry>?>(
          (cubit) =>
              cubit[BlocklistCubit.blocklistItemsCacheKey]
                  as List<BlocklistEntry>?,
        );
    final blocklistState = context.watch<BlocklistCubit>().state;
    final blocklistEntries =
        blocklistState.items ??
        cachedBlocklistEntries ??
        const <BlocklistEntry>[];
    final blocked =
        blocklistEntryForChat(
          chat: chat,
          entries: blocklistEntries,
          canManageBlock: blocklistState.canManageBlockForChat(chat.chatId),
        ) !=
        null;
    final spacing = context.spacing;
    final textScaler = MediaQuery.textScalerOf(context);
    final badgeInset = textScaler.scale(spacing.xs) / 2;
    return AxiMessageListItem(
      mobilePadding: .fromLTRB(
        spacing.s,
        badgeInset,
        spacing.s,
        textScaler.scale(spacing.s) - badgeInset,
      ),
      builder: (inlineActions) => ChatListTile(
        inlineActions: inlineActions,
        item: chat,
        contactsByRosterKey: contactsByRosterKey,
        archivedContext: archivedContext,
        onArchivedTap: onArchivedTap,
        selectionActive: selectionActive,
        isSelected: isSelected,
        isOpen: isOpen,
        selfIdentity: selfIdentity,
        focusNode: focusNode,
        isBlocked: blocked,
      ),
    );
  }
}

class _GroupChatTitle extends StatelessWidget {
  const _GroupChatTitle({required this.title, required this.favorited});

  final String title;
  final bool favorited;

  @override
  Widget build(BuildContext context) {
    return _ChatTitleText(
      title: title,
      favorited: favorited,
      group: true,
      style: context.textTheme.chatTitle,
    );
  }
}

class _VerifiedChatTitle extends StatelessWidget {
  const _VerifiedChatTitle({required this.title, required this.favorited});

  final String title;
  final bool favorited;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Row(
      mainAxisSize: .min,
      children: [
        Flexible(
          fit: FlexFit.loose,
          child: _ChatTitleText(
            title: title,
            favorited: favorited,
            style: context.textTheme.chatTitle,
          ),
        ),
        SizedBox(width: spacing.xs),
        AxiTooltip(
          builder: (context) =>
              Text(context.l10n.chatVerifiedServerAnnouncementTooltip),
          child: Icon(
            LucideIcons.shieldCheck,
            size: sizing.menuItemIconSize,
            color: colors.primary,
          ),
        ),
      ],
    );
  }
}

class _ChatAvatar extends StatelessWidget {
  const _ChatAvatar({
    required this.chat,
    required this.selfIdentity,
    required this.size,
  });

  final Chat chat;
  final SelfAvatar selfIdentity;
  final double size;

  @override
  Widget build(BuildContext context) {
    final avatarData = chat.avatarPresentation(selfAvatar: selfIdentity);
    if (avatarData.isAppIcon) {
      return AxichatAppIconAvatar(size: size);
    }
    return HydratedAxiAvatar(avatar: avatarData, size: size);
  }
}

class _EmailChatTitle extends StatelessWidget {
  const _EmailChatTitle({required this.chat, required this.title});

  final Chat chat;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return Row(
      mainAxisSize: .min,
      children: [
        Icon(
          LucideIcons.mail,
          size: context.sizing.menuItemIconSize,
          color: colors.mutedForeground,
        ),
        SizedBox(width: spacing.xs),
        Flexible(
          child: _ChatTitleText(
            title: title,
            favorited: chat.favorited,
            style: context.textTheme.chatTitle,
          ),
        ),
      ],
    );
  }
}

class _BlockedChatTileIndicator extends StatelessWidget {
  const _BlockedChatTileIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
      child: AxiTooltip(
        builder: (context) => Text(context.l10n.blocklistBlockedStatus),
        child: Icon(
          LucideIcons.userX,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.destructive,
        ),
      ),
    );
  }
}

class _ChatTitleText extends StatelessWidget {
  const _ChatTitleText({
    required this.title,
    required this.style,
    required this.favorited,
    this.group = false,
  });

  final String title;
  final TextStyle style;
  final bool favorited;
  final bool group;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        if (favorited)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
              child: const _FavoriteChatIndicator(),
            ),
          ),
        if (group)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
              child: Icon(
                LucideIcons.users,
                size: context.sizing.menuItemIconSize,
                color: context.colorScheme.mutedForeground,
              ),
            ),
          ),
        TextSpan(text: title),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: style,
  );
}

class _ChatHeadingWithAddress extends StatelessWidget {
  const _ChatHeadingWithAddress({
    required this.heading,
    required this.name,
    required this.nameStyle,
    required this.mailIcon,
    required this.compactTitle,
    required this.favorited,
    required this.peer,
    required this.account,
    required this.badge,
  });

  final Widget heading;
  final String name;
  final TextStyle nameStyle;
  final bool mailIcon;
  final Widget compactTitle;
  final bool favorited;
  final String peer;
  final String? account;
  final _UnreadBadge? badge;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final linked = account;
    final textScaler = MediaQuery.textScalerOf(context);
    final defaultStyle = DefaultTextStyle.of(context).style;
    TextStyle measuredStyle(TextStyle style) => defaultStyle
        .merge(style)
        .copyWith(
          fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        );
    final titleStyle = measuredStyle(nameStyle);
    final addressStyle = measuredStyle(textTheme.metadata);
    final fontSize = titleStyle.fontSize ?? kDefaultFontSize;
    final favoriteWidth = favorited && fontSize > 0
        ? (context.sizing.chatFavoriteIconSize + spacing.xs) *
              (textScaler.scale(fontSize) / fontSize)
        : 0.0;
    const dash = '–';
    return LayoutBuilder(
      builder: (context, constraints) {
        double width(
          String value,
          TextStyle style, {
          TextDirection? direction,
        }) => TextPainter.computeWidth(
          text: TextSpan(text: value, style: style),
          textDirection: direction ?? Directionality.of(context),
          textScaler: textScaler,
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
        );
        final needed =
            width(name, titleStyle) +
            favoriteWidth +
            (mailIcon ? context.sizing.menuItemIconSize + spacing.xs : 0) +
            spacing.xs +
            width(dash, addressStyle) +
            spacing.xs +
            width(peer, addressStyle, direction: TextDirection.ltr) +
            (badge == null ? 0 : spacing.s + badge!.metrics.size.width) +
            (linked == null
                ? 0
                : spacing.l +
                      LinkedAccountLabel.leadingWidth(context) +
                      width(linked, addressStyle));
        if (needed > constraints.maxWidth) return compactTitle;
        return Row(
          children: [
            heading,
            SizedBox(width: spacing.xs),
            Text(dash, style: textTheme.metadata),
            SizedBox(width: spacing.xs),
            Text(
              peer,
              style: textTheme.metadata,
              textDirection: TextDirection.ltr,
              maxLines: 1,
            ),
            if (badge case final count?) ...[SizedBox(width: spacing.s), count],
            if (linked != null) ...[
              SizedBox(width: spacing.l),
              const Spacer(),
              AccountAddressLabel(address: linked, showLinkIcon: true),
            ],
          ],
        );
      },
    );
  }
}

class _FavoriteChatIndicator extends StatelessWidget {
  const _FavoriteChatIndicator();

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.commonFavorite,
    child: Icon(
      LucideIcons.star,
      size: context.sizing.chatFavoriteIconSize,
      color: context.colorScheme.mutedForeground,
    ),
  );
}

class _ReviewSubtitleSlot extends SingleChildRenderObjectWidget {
  const _ReviewSubtitleSlot({required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _RenderReviewSubtitleSlot();
}

class _RenderReviewSubtitleSlot extends RenderProxyBox {
  double _height = 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) => child == null
      ? constraints.constrain(Size(0, _height))
      : super.computeDryLayout(constraints);

  @override
  void performLayout() {
    if (child == null) {
      size = constraints.constrain(Size(0, _height));
      return;
    }
    super.performLayout();
    _height = size.height;
  }
}

class ChatReviewTile extends StatelessWidget {
  const ChatReviewTile({
    super.key,
    required this.selected,
    required this.focusNode,
    required this.onOpen,
    required this.title,
    required this.icon,
    required this.account,
    required this.timestamp,
    required this.unreadCount,
    required this.preview,
    this.previewPending = false,
    this.address,
    this.sourceLabel,
    this.actions,
  });

  final FocusNode focusNode;
  final bool selected;
  final VoidCallback? onOpen;
  final String title;
  final IconData icon;
  final String? account;
  final String? timestamp;
  final int unreadCount;
  final ({String subject, String body})? preview;
  final bool previewPending;
  final String? address;
  final String? sourceLabel;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final peerAddress = switch (address) {
      final peer? when peer != title => Text(
        peer,
        style: context.textTheme.metadata,
        maxLines: desktop ? 2 : null,
        overflow: desktop ? TextOverflow.ellipsis : null,
      ),
      _ => null,
    };
    final transport = Icon(
      icon,
      size: context.sizing.menuItemIconSize,
      color: context.colorScheme.mutedForeground,
    );
    final heading = Row(
      children: [
        if (!desktop) ...[transport, SizedBox(width: spacing.xs)],
        Flexible(
          fit: desktop ? FlexFit.loose : FlexFit.tight,
          child: AxiTooltip(
            builder: (_) => Text(title),
            child: Text(
              title,
              maxLines: desktop ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: unreadCount > 0
                  ? context.textTheme.chatTitleUnread
                  : context.textTheme.chatTitle,
            ),
          ),
        ),
        if (unreadCount > 0) ...[
          SizedBox(width: spacing.s),
          AxiCountBadge(count: unreadCount),
        ],
      ],
    );
    return ListItemPadding(
      padding: .symmetric(horizontal: spacing.s, vertical: spacing.xs),
      child: AxiListTile(
        focusNode: focusNode,
        selected: selected,
        onTap: onOpen,
        leading: desktop ? transport : null,
        horizontalTitleGap: desktop ? spacing.s : null,
        contentPadding: .all(spacing.s),
        minVerticalPadding: spacing.xs,
        titleWidget: AxiListSummary(
          stackedSpacing: spacing.xs,
          titleWidth: desktop
              ? null
              : context.sizing.desktopPrimaryPaneMinWidth +
                    context.sizing.menuItemIconSize +
                    context.sizing.countBadgeMinHeight +
                    spacing.s * 2,
          title: peerAddress == null
              ? heading
              : Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [heading, peerAddress],
                ),
          subtitle: previewPending || preview != null
              ? Stack(
                  children: [
                    _ReviewSubtitleSlot(
                      child: preview == null
                          ? null
                          : _ChatSubtitlePreview(
                              preview: preview!,
                              maxLines: 2,
                            ),
                    ),
                    if (preview == null)
                      Text('', style: context.textTheme.supporting),
                  ],
                )
              : null,
          metadata: AxiAdaptiveRow(
            mainAxisSize: desktop ? MainAxisSize.min : MainAxisSize.max,
            leading: switch ((sourceLabel, account)) {
              (final source?, final address?) => Text(
                '$source · $address',
                semanticsLabel:
                    '$source. ${context.l10n.chatReceivedThroughLabel(address)}',
                style: context.textTheme.metadata,
              ),
              (final source?, null) => Text(
                source,
                style: context.textTheme.metadata,
              ),
              (null, final address?) => Text(
                context.l10n.chatReceivedThroughLabel(address),
                style: context.textTheme.metadata,
              ),
              (null, null) => const SizedBox.shrink(),
            },
            trailing: timestamp == null
                ? const SizedBox.shrink()
                : Text(timestamp!, style: context.textTheme.metadata),
          ),
          actions: actions,
        ),
      ),
    );
  }
}

class _ChatSubtitlePreview extends StatelessWidget {
  const _ChatSubtitlePreview({required this.preview, this.maxLines = 1});

  final int maxLines;

  final ({String subject, String body}) preview;

  @override
  Widget build(BuildContext context) {
    return AxiSelectionArea(
      child: Text.rich(
        TextSpan(
          children: [
            if (preview.subject.isNotEmpty)
              TextSpan(
                text: preview.subject,
                style: context.textTheme.chatPreviewSubject,
              ),
            if (preview.subject.isNotEmpty && preview.body.isNotEmpty)
              const TextSpan(text: ' - '),
            if (preview.body.isNotEmpty) TextSpan(text: preview.body),
          ],
        ),
        style: context.textTheme.supporting,
        maxLines: maxLines,
        softWrap: maxLines > 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class ChatListTile extends StatefulWidget {
  const ChatListTile({
    super.key,
    required this.item,
    required this.selectionActive,
    required this.isSelected,
    required this.isOpen,
    required this.selfIdentity,
    this.inlineActions = false,
    this.contactsByRosterKey =
        const <(String?, String), ContactDirectoryEntry>{},
    this.archivedContext = false,
    this.isBlocked = false,
    this.onArchivedTap,
    this.focusNode,
  });

  final Chat item;
  final Map<(String?, String), ContactDirectoryEntry> contactsByRosterKey;
  final bool selectionActive;
  final bool isSelected;
  final bool isOpen;
  final bool inlineActions;
  final SelfAvatar selfIdentity;
  final bool archivedContext;
  final bool isBlocked;
  final Future<void> Function(Chat chat)? onArchivedTap;
  final FocusNode? focusNode;

  @override
  State<ChatListTile> createState() => _ChatListTileState();
}

class AnimatedChatsListView extends StatefulWidget {
  const AnimatedChatsListView({
    super.key,
    required this.items,
    required this.contactsByRosterKey,
    required this.scrollPhysics,
    required this.selectedJids,
    required this.openJid,
    required this.selfIdentity,
    this.onNearEnd,
    this.sourceCount,
    this.emptyLabel,
  });

  final List<Chat> items;
  final Map<(String?, String), ContactDirectoryEntry> contactsByRosterKey;
  final ScrollPhysics scrollPhysics;
  final Set<String> selectedJids;
  final String? openJid;
  final SelfAvatar selfIdentity;
  final VoidCallback? onNearEnd;
  final int? sourceCount;
  final String? emptyLabel;

  @override
  State<AnimatedChatsListView> createState() => _AnimatedChatsListViewState();
}

class _AnimatedChatsListViewState extends State<AnimatedChatsListView>
    with SingleTickerProviderStateMixin, AxiPageFade {
  GlobalKey<SliverAnimatedListState> _listKey =
      GlobalKey<SliverAnimatedListState>();
  final ScrollController _scrollController = ScrollController();
  final AxiCollectionFocusController _collectionController =
      AxiCollectionFocusController();
  late List<Chat> _displayedItems;

  Duration get _animationDuration => baseAnimationDuration * 2;

  @override
  void initState() {
    super.initState();
    _displayedItems = List<Chat>.from(widget.items);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _collectionController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AnimatedChatsListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateDisplayedItems(widget.items);
  }

  void _updateDisplayedItems(List<Chat> newItems) {
    final listState = _listKey.currentState;
    if (listState == null) {
      setState(() {
        _displayedItems = List<Chat>.from(newItems);
      });
      return;
    }

    Widget removedBuilder(
      Chat removedChat,
      Animation<double> animation, {
      required bool moved,
    }) {
      return ExcludeFocus(
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: _AnimatedChatTile(
              key: ValueKey<String>(
                moved
                    ? 'chat-list-moved-${removedChat.chatId}'
                    : 'chat-list-removed-${removedChat.chatId}',
              ),
              chat: removedChat,
              contactsByRosterKey: widget.contactsByRosterKey,
              animation: animation,
              showContent: true,
              archivedContext: false,
              onArchivedTap: null,
              selectionActive: widget.selectedJids.isNotEmpty,
              isSelected: widget.selectedJids.contains(removedChat.chatId),
              isOpen: widget.openJid == removedChat.chatId,
              selfIdentity: widget.selfIdentity,
            ),
          ),
        ),
      );
    }

    var mutated = false;
    var metadataChanged = false;
    const largeAnimatedDeltaItemCount = 20;
    if (_displayedItems.length == newItems.length) {
      var index = 0;
      while (index < newItems.length &&
          _displayedItems[index].chatId == newItems[index].chatId) {
        index++;
      }
      if (index == newItems.length) {
        _displayedItems.setAll(0, newItems);
        return;
      }
    }
    if (widget.onNearEnd != null &&
        fadeAppendedPage(
          _displayedItems.map((chat) => chat.chatId),
          newItems.map((chat) => chat.chatId),
        )) {
      final start = _displayedItems.length;
      if (newItems.length - start > largeAnimatedDeltaItemCount) {
        _resetDisplayedItems(newItems);
        return;
      }
      _displayedItems = List.of(newItems);
      listState.insertAllItems(
        start,
        newItems.length - start,
        duration: Duration.zero,
      );
      return;
    }
    final newJids = newItems.map((chat) => chat.chatId).toSet();
    var retainedCount = 0;
    for (final chat in _displayedItems) {
      if (newJids.contains(chat.chatId)) {
        retainedCount += 1;
      }
    }
    final removedCount = _displayedItems.length - retainedCount;
    final (insertedCount, stableRetainedChatIds) = _compareChatOrder(newItems);
    final movedCount = retainedCount - stableRetainedChatIds.length;
    if (removedCount + insertedCount + movedCount >
        largeAnimatedDeltaItemCount) {
      _resetDisplayedItems(newItems);
      return;
    }

    for (var i = _displayedItems.length - 1; i >= 0; i--) {
      final chat = _displayedItems[i];
      if (newJids.contains(chat.chatId)) {
        continue;
      }
      final removedChat = _displayedItems.removeAt(i);
      listState.removeItem(
        i,
        (_, animation) => removedBuilder(removedChat, animation, moved: false),
        duration: _animationDuration,
      );
      mutated = true;
    }

    for (var i = _displayedItems.length - 1; i >= 0; i--) {
      final chat = _displayedItems[i];
      if (stableRetainedChatIds.contains(chat.chatId)) {
        continue;
      }
      final movedChat = _displayedItems.removeAt(i);
      listState.removeItem(
        i,
        (_, animation) => removedBuilder(movedChat, animation, moved: true),
        duration: _animationDuration,
      );
      mutated = true;
    }

    for (var targetIndex = 0; targetIndex < newItems.length; targetIndex++) {
      final nextChat = newItems[targetIndex];
      if (targetIndex >= _displayedItems.length ||
          _displayedItems[targetIndex].chatId != nextChat.chatId) {
        final existingIndex = _displayedItems.indexWhere(
          (chat) => chat.chatId == nextChat.chatId,
          targetIndex + 1,
        );
        if (existingIndex != -1) {
          _resetDisplayedItems(newItems);
          return;
        }
        _displayedItems.insert(targetIndex, nextChat);
        listState.insertItem(targetIndex, duration: _animationDuration);
        mutated = true;
        continue;
      }

      if (_displayedItems[targetIndex] != nextChat) {
        _displayedItems[targetIndex] = nextChat;
        metadataChanged = true;
      }
    }

    if (_displayedItems.length != newItems.length) {
      _resetDisplayedItems(newItems);
      return;
    }
    if (mutated || metadataChanged) {
      setState(() {});
    }
  }

  (int, Set<String>) _compareChatOrder(List<Chat> newItems) {
    final oldIndexByChatId = <String, int>{};
    for (var index = 0; index < _displayedItems.length; index++) {
      oldIndexByChatId[_displayedItems[index].chatId] = index;
    }
    final retainedChatIds = <String>[];
    final retainedOldIndexes = <int>[];
    for (final chat in newItems) {
      final oldIndex = oldIndexByChatId[chat.chatId];
      if (oldIndex == null) {
        continue;
      }
      retainedChatIds.add(chat.chatId);
      retainedOldIndexes.add(oldIndex);
    }
    final stablePositions = _longestIncreasingSubsequencePositions(
      retainedOldIndexes,
    );
    return (
      newItems.length - retainedChatIds.length,
      {for (final position in stablePositions) retainedChatIds[position]},
    );
  }

  List<int> _longestIncreasingSubsequencePositions(List<int> values) {
    if (values.isEmpty) {
      return const <int>[];
    }
    final previousIndexes = List<int>.filled(values.length, -1);
    final tailPositions = <int>[];
    for (var index = 0; index < values.length; index++) {
      var low = 0;
      var high = tailPositions.length;
      while (low < high) {
        final mid = (low + high) >> 1;
        if (values[tailPositions[mid]] < values[index]) {
          low = mid + 1;
        } else {
          high = mid;
        }
      }
      if (low > 0) {
        previousIndexes[index] = tailPositions[low - 1];
      }
      if (low == tailPositions.length) {
        tailPositions.add(index);
      } else {
        tailPositions[low] = index;
      }
    }

    final positions = <int>[];
    var index = tailPositions.last;
    while (index != -1) {
      positions.add(index);
      index = previousIndexes[index];
    }
    return positions.reversed.toList(growable: false);
  }

  void _resetDisplayedItems(List<Chat> newItems) {
    setState(() {
      _listKey = GlobalKey<SliverAnimatedListState>();
      _displayedItems = List<Chat>.from(newItems);
    });
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final insetShift = !desktop && _displayedItems.isNotEmpty
        ? MediaQuery.textScalerOf(context).scale(spacing.xs) / 2
        : 0.0;
    final trailingInset = desktop
        ? spacing.m
        : context.sizing.buttonHeightRegular + spacing.m * 2;
    final scrollbarInset = spacing.xxs;
    final scrollbarThickness = spacing.xs;
    final slivers = <Widget>[
      if (!desktop)
        SliverToBoxAdapter(child: SizedBox(height: spacing.xs + insetShift)),
      AxiCollectionFocus.sliver(
        controller: _collectionController,
        itemKeys: [for (final chat in _displayedItems) chat.chatId],
        emptyLabel: widget.emptyLabel ?? context.l10n.chatsEmptyList,
        revealItem: (itemKey) => revealAxiCollectionItem(
          context: context,
          itemKey: itemKey,
          collectionController: _collectionController,
          scrollController: _scrollController,
        ),
        child: SliverMainAxisGroup(
          slivers: [
            if (_displayedItems.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: ExcludeSemantics(
                    child: Text(
                      widget.emptyLabel ?? context.l10n.chatsEmptyList,
                      style: context.textTheme.muted,
                    ),
                  ),
                ),
              ),
            SliverAnimatedList(
              key: _listKey,
              initialItemCount: _displayedItems.length,
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                final index = _displayedItems.indexWhere(
                  (chat) => chat.chatId == key.value,
                );
                return index < 0 ? null : index;
              },
              itemBuilder: (_, index, animation) {
                final chat = _displayedItems[index];
                return AxiCollectionItem(
                  key: ValueKey(chat.chatId),
                  itemKey: chat.chatId,
                  traverseChildren: true,
                  builder: (_, focusNode) => FadeTransition(
                    opacity: pageOpacity(chat.chatId),
                    child: _AnimatedChatTile(
                      chat: chat,
                      focusNode: focusNode,
                      contactsByRosterKey: widget.contactsByRosterKey,
                      animation: animation,
                      showContent: true,
                      archivedContext: false,
                      onArchivedTap: null,
                      selectionActive: widget.selectedJids.isNotEmpty,
                      isSelected: widget.selectedJids.contains(chat.chatId),
                      isOpen: widget.openJid == chat.chatId,
                      selfIdentity: widget.selfIdentity,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      SliverToBoxAdapter(child: SizedBox(height: trailingInset - insetShift)),
    ];
    return AxiPaginationBoundary(
      controller: _scrollController,
      itemCount: widget.sourceCount ?? widget.items.length,
      onLoadMore: widget.onNearEnd,
      trailingInset: trailingInset,
      child: Listener(
        onPointerDown: (_) => _collectionController.cancelPendingReveal(),
        onPointerSignal: (_) => _collectionController.cancelPendingReveal(),
        child: RawScrollbar(
          interactive: true,
          controller: _scrollController,
          thumbVisibility: true,
          crossAxisMargin: scrollbarInset,
          thickness: scrollbarThickness,
          radius: Radius.circular(context.radii.squircle),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: CustomScrollView(
              key: const PageStorageKey('chats-scroll'),
              controller: _scrollController,
              physics: widget.scrollPhysics,
              slivers: AxiListInset.slivers(context, slivers),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ChatTileOperation {
  openWith,
  editContact,
  rename,
  favorite,
  archive,
  requestPlacement,
  visibility,
  delete,
}

class _ChatListTileState extends State<ChatListTile>
    with SingleTickerProviderStateMixin {
  _ChatTileOperation? _pendingOperation;
  Future<void>? _exportOperation;
  bool _focused = false;
  bool _showActions = false;
  late final AnimationController _actionReveal;
  late final CurvedAnimation _actionRevealCurve;
  bool _peerAddressSelected = false;
  bool _accountAddressSelected = false;
  final FocusNode _tileFocusNode = FocusNode(canRequestFocus: false);
  final FocusNode _actionsToggleFocusNode = FocusNode();
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;
  String? _cachedTimestampLabel;
  Size? _cachedTimestampSize;

  @override
  void initState() {
    super.initState();
    _actionReveal = AnimationController(vsync: this);
    _actionRevealCurve = CurvedAnimation(
      parent: _actionReveal,
      curve: Curves.easeInOutCubic,
    );
    if (widget.focusNode == null) {
      _internalFocusNode = FocusNode(
        debugLabel: 'chat-tile-${widget.item.chatId}',
      );
    }
  }

  @override
  void dispose() {
    _actionRevealCurve.dispose();
    _actionReveal.dispose();
    _tileFocusNode.dispose();
    _actionsToggleFocusNode.dispose();
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _actionReveal.duration = context.reducePlatformMotion
        ? Duration.zero
        : baseAnimationDuration;
    if (context.reducePlatformMotion) {
      _actionReveal.value = _showActions ? 1 : 0;
    }
    _cachedTimestampLabel = null;
    _cachedTimestampSize = null;
  }

  @override
  void didUpdateWidget(covariant ChatListTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) {
      _internalFocusNode ??= FocusNode(
        debugLabel: 'chat-tile-${widget.item.chatId}',
      );
    }
    if (widget.selectionActive && !oldWidget.selectionActive) {
      if (_tileFocusNode.hasFocus) {
        _focusNode.requestFocus();
      }
      _showActions = false;
      _actionReveal.value = 0;
      _peerAddressSelected = false;
      _accountAddressSelected = false;
    }
  }

  void _toggleActions() {
    setState(() {
      _showActions = !_showActions;
      _peerAddressSelected = false;
      _accountAddressSelected = false;
    });
    if (_showActions) {
      _actionReveal.forward();
    } else {
      _actionReveal.reverse();
    }
    if (_showActions || context.showKeyboardFocus) {
      _actionsToggleFocusNode.requestFocus();
    } else if (_tileFocusNode.hasFocus) {
      _tileFocusNode.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final item = widget.item;
    final colors = context.colorScheme;
    final textScaler = MediaQuery.of(context).textScaler;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final motion = context.motion;
    final now = kEnableDemoChats ? demoNow() : DateTime.now();
    double scaled(double value) {
      if (!value.isFinite) {
        return value;
      }
      final scaledValue = textScaler.scale(value);
      if (!scaledValue.isFinite || scaledValue <= 0) {
        return value;
      }
      return scaledValue;
    }

    final displayName = item.localizedDisplayName(l10n);
    final isEmailChatRow = item.defaultTransport.isEmail;
    final editContact = widget.archivedContext
        ? null
        : _editableContactForChat(
            contactsByRosterKey: widget.contactsByRosterKey,
            chat: item,
            principalJid: widget.selfIdentity.jid,
          );
    final unreadCount = math.max(0, item.unreadCount);
    final showUnreadBadge = unreadCount > 0;
    final unreadBadgeMetrics = showUnreadBadge
        ? AxiCountBadgeMetrics.resolve(context, count: unreadCount)
        : null;
    final subtitlePreview = item.subtitlePreview(l10n);
    final env = EnvScope.maybeOf(context);
    final desktop = env?.isDesktopPlatform == true;
    final timestampStyle = desktop
        ? context.textTheme.metadata
        : context.textTheme.muted;
    final timestamp = item.latestMessage?.timestamp;
    final timestampLabel = timestamp == null
        ? null
        : context.compactTimestamp(timestamp, now: now);
    final timestampCutoutSideGap = spacing.xs;
    final timestampSize = timestampLabel == null || widget.inlineActions
        ? null
        : _resolveTimestampSize(context, timestampLabel, timestampStyle);
    final timestampCutoutDepth = timestampSize == null
        ? 0.0
        : (timestampSize.height / 2 + scaled(spacing.xs)) / textScaler.scale(1);
    final timestampThickness = timestampSize == null
        ? 0.0
        : (timestampSize.width + scaled(timestampCutoutSideGap * 2)) /
              textScaler.scale(1);
    final selectionActive = widget.selectionActive;
    final isSelected = widget.isSelected;
    final isOpen = widget.isOpen;
    final operationPending = _pendingOperation != null;

    final brightness = context.brightness;
    final overlayAlpha = brightness == Brightness.dark
        ? motion.tapHoverAlpha
        : motion.tapSplashAlpha;
    final selectionOverlay = colors.primary.withValues(alpha: overlayAlpha);
    final highlighted =
        isSelected || (isOpen && env?.usesMobileControls == false);
    final selected = selectionActive ? isSelected : highlighted;
    final selectedBackground = highlighted
        ? Color.alphaBlend(selectionOverlay, colors.card)
        : colors.card;
    final surfaceBorderColor = _focused && context.showKeyboardFocus
        ? AppTheme.focusIndicatorColor(
            preferred: colors.mutedForeground,
            fill: selectedBackground,
            surfaces: colors,
          )
        : colors.border;
    final actions = _chatContextMenuActions(item, editContact);
    late final VoidCallback tileOnTap;
    if (selectionActive) {
      tileOnTap = () =>
          context.read<ChatsCubit>().toggleChatSelection(item.chatId);
    } else {
      tileOnTap = () async {
        await _handleTap(item, enterHistory: !desktop);
      };
    }
    final leadingAvatarSize = sizing.iconButtonSize;
    final cutoutGap = spacing.xxs;
    final iconButtonSize = desktop
        ? sizing.compactControlSize
        : sizing.iconButtonSize;
    final iconCutoutDepth =
        (iconButtonSize / 2 + cutoutGap) / (desktop ? textScaler.scale(1) : 1);
    final verticalInset = desktop
        ? 0.0
        : scaled(isEmailChatRow ? spacing.xxs : spacing.xs);
    final badgeWidth = desktop && unreadBadgeMetrics != null
        ? unreadBadgeMetrics.size.width + scaled(cutoutGap * 2)
        : 0.0;
    final tilePadding = widget.inlineActions
        ? EdgeInsets.symmetric(horizontal: spacing.s, vertical: spacing.xs)
        : EdgeInsetsDirectional.only(
            start: scaled(spacing.s),
            end:
                scaled(
                  (showUnreadBadge ? spacing.m : spacing.s) + iconCutoutDepth,
                ) +
                badgeWidth,
            top: verticalInset,
            bottom: desktop
                ? timestampCutoutDepth * textScaler.scale(1)
                : verticalInset,
          );
    final tileAction = selectionActive
        ? _ChatSelectionCutoutButton(
            backgroundColor: selectedBackground,
            borderColor: surfaceBorderColor,
            selected: isSelected,
            onPressed: () =>
                context.read<ChatsCubit>().toggleChatSelection(item.chatId),
          )
        : FocusTraversalOrder(
            order: const NumericFocusOrder(0),
            child: _ChatActionsToggle(
              inline: widget.inlineActions,
              buttonSize: iconButtonSize,
              focusNode: _actionsToggleFocusNode,
              backgroundColor: selectedBackground,
              borderColor: surfaceBorderColor,
              expanded: _showActions,
              loading: operationPending,
              onPressed: _toggleActions,
            ),
          );
    final address =
        item.type == ChatType.chat &&
            !item.isSignupWelcomeChat(widget.selfIdentity.jid) &&
            !item.isDetachedArchive &&
            !item.isAxiImServerAnnouncementThread
        ? item.defaultTransport.validatedAddress(
            isEmailChatRow ? item.emailAddress : item.peerJid,
          )
        : null;
    final showMailIcon = isEmailChatRow && !desktop;
    final nameStyle = showUnreadBadge && !showMailIcon
        ? context.textTheme.chatTitleUnread
        : context.textTheme.chatTitle;
    final heading = AxiTooltip(
      triggerMode: TooltipTriggerMode.manual,
      builder: (_) => Text(displayName),
      child: showMailIcon
          ? _EmailChatTitle(chat: item, title: displayName)
          : item.type == ChatType.groupChat
          ? _GroupChatTitle(title: displayName, favorited: item.favorited)
          : item.isAxiImServerAnnouncementThread
          ? _VerifiedChatTitle(title: displayName, favorited: item.favorited)
          : _ChatTitleText(
              title: displayName,
              favorited: item.favorited,
              style: nameStyle,
            ),
    );
    final preview = subtitlePreview == null
        ? null
        : _ChatSubtitlePreview(preview: subtitlePreview);
    final badge = unreadBadgeMetrics == null
        ? null
        : _UnreadBadge(
            count: unreadCount,
            highlight: showUnreadBadge,
            metrics: unreadBadgeMetrics,
          );
    final linked = _linkedAccountJid;
    final inlineBadge = widget.inlineActions ? badge : null;
    final headingWithBadge = inlineBadge == null
        ? heading
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s,
            children: [
              Flexible(child: heading),
              inlineBadge,
            ],
          );
    final compactTitle = desktop
        ? headingWithBadge
        : AccountTileHeading(accountJid: linked, title: headingWithBadge);
    final Widget title;
    if (address != null && !sameNormalizedAddressValue(address, displayName)) {
      title = _ChatHeadingWithAddress(
        heading: heading,
        name: displayName,
        nameStyle: nameStyle,
        mailIcon: showMailIcon,
        compactTitle: compactTitle,
        favorited: item.favorited,
        peer: address,
        account: linked,
        badge: inlineBadge,
      );
    } else {
      title = desktop && linked != null
          ? AxiAdaptiveRow(
              wrapWhenBothLong: true,
              leading: headingWithBadge,
              trailing: AccountAddressLabel(
                address: linked,
                showLinkIcon: true,
              ),
            )
          : compactTitle;
    }
    final tile = AxiListTile(
      key: Key(item.chatId),
      focusNode: _focusNode,
      onFocusChange: (value) {
        if (_focused != value) setState(() => _focused = value);
      },
      skipTraversal: widget.focusNode?.skipTraversal ?? false,
      onTap: tileOnTap,
      onActivate: desktop && !selectionActive
          ? () => _handleTap(item, enterHistory: true)
          : null,
      onLongPress: () {
        if (selectionActive) {
          context.read<ChatsCubit>().toggleChatSelection(item.chatId);
        } else {
          context.read<ChatsCubit>().ensureChatSelected(item.chatId);
        }
      },
      leadingConstraints: BoxConstraints(
        maxWidth: scaled(sizing.iconButtonTapTarget),
        maxHeight: scaled(sizing.iconButtonTapTarget),
      ),
      selected: selected,
      paintSurface: false,
      showFocusIndicator: false,
      contentPadding: tilePadding,
      minTileHeight: scaled(sizing.chatTileMinHeight),
      minVerticalPadding: spacing.xs,
      horizontalTitleGap: desktop
          ? spacing.m
          : isEmailChatRow
          ? null
          : scaled(spacing.s),
      tapBounce: false,
      leading: isEmailChatRow
          ? desktop
                ? SizedBox.square(
                    dimension: leadingAvatarSize,
                    child: Icon(
                      LucideIcons.mail,
                      size: sizing.iconButtonIconSize,
                      color: colors.mutedForeground,
                    ),
                  )
                : null
          : _ChatAvatar(
              chat: item,
              selfIdentity: widget.selfIdentity,
              size: leadingAvatarSize,
            ),
      titleWidget: desktop
          ? AxiListSummary(title: title, subtitle: preview)
          : title,
      subtitleWidget: desktop ? null : preview,
      actions: [
        if (widget.isBlocked) const _BlockedChatTileIndicator(),
        if (widget.inlineActions) ...[
          if (timestampLabel != null) ...[
            Text(timestampLabel, style: timestampStyle),
            SizedBox(width: spacing.s),
          ],
          tileAction,
        ],
      ],
    );

    final iconCutoutThickness = iconCutoutDepth * 2;
    final iconCutoutRadius = desktop && !selectionActive
        ? AxiIconButton.desktopCutoutRadius(context, gap: cutoutGap)
        : context.radii.squircle;
    final cutouts = widget.inlineActions
        ? const <CutoutSpec>[]
        : <CutoutSpec>[
            if (unreadBadgeMetrics != null && badge != null)
              CutoutSpec(
                edge: CutoutEdge.top,
                alignment: desktop
                    ? Alignment.topRight
                    : const Alignment(0.8, -1),
                minimumRightClearance: iconCutoutDepth + spacing.s,
                depth: unreadBadgeMetrics.size.height / textScaler.scale(1),
                thickness:
                    unreadBadgeMetrics.size.width / textScaler.scale(1) +
                    (spacing.xxs * 2),
                interiorClearance: spacing.xs / 2,
                cornerRadius: context.radii.squircle,
                child: badge,
              ),
            CutoutSpec(
              edge: CutoutEdge.right,
              alignment: const Alignment(1, 0),
              depth: iconCutoutDepth,
              thickness: iconCutoutThickness,
              cornerRadius: iconCutoutRadius,
              child: tileAction,
            ),
            if (timestampLabel != null)
              CutoutSpec(
                edge: CutoutEdge.bottom,
                alignment: const Alignment(0.52, 1),
                minimumRightClearance: desktop
                    ? iconCutoutDepth + spacing.xs
                    : null,
                depth: timestampCutoutDepth,
                thickness: timestampThickness,
                interiorClearance: 0,
                cornerRadius: context.radii.container - spacing.xxs,
                child: Text(timestampLabel, style: timestampStyle),
              ),
          ];

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        return SizedBox(
          width: maxWidth,
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              FocusTraversalOrder(
                order: const NumericFocusOrder(-1),
                child: Theme(
                  data: context.materialTheme.copyWith(
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                  ),
                  child: tile,
                ),
              ),
              AnimatedBuilder(
                animation: _actionReveal,
                builder: (_, child) => _actionReveal.isDismissed
                    ? const SizedBox.shrink()
                    : SizeTransition(
                        alignment: AlignmentDirectional.topStart,
                        sizeFactor: _actionRevealCurve,
                        child: child,
                      ),
                child:
                    (_showActions || !_actionReveal.isDismissed) &&
                        !selectionActive
                    ? FocusTraversalOrder(
                        order: const NumericFocusOrder(1),
                        child: ExcludeFocus(
                          excluding: !_showActions,
                          child: ExcludeSemantics(
                            excluding: !_showActions,
                            child: IgnorePointer(
                              ignoring: !_showActions,
                              child: FocusTraversalGroup(
                                child: _ChatActionPanel(
                                  chat: item,
                                  linkedAccountJid: _linkedAccountJid,
                                  actions: actions,
                                  onPeerSelectionChanged: (selected) {
                                    if (_peerAddressSelected != selected) {
                                      setState(
                                        () => _peerAddressSelected = selected,
                                      );
                                    }
                                  },
                                  onAccountSelectionChanged: (selected) {
                                    if (_accountAddressSelected != selected) {
                                      setState(
                                        () =>
                                            _accountAddressSelected = selected,
                                      );
                                    }
                                  },
                                  bottomPadding: math.max(
                                    spacing.s,
                                    timestampSize == null
                                        ? 0.0
                                        : timestampSize.height / 2 +
                                              scaled(spacing.xs) +
                                              scaled(spacing.xxs),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (!desktop && timestampLabel != null)
                SizedBox(height: scaled(spacing.s)),
            ],
          ),
        );
      },
    );
    final tileSurface = CutoutSurface(
      backgroundColor: selectedBackground,
      borderColor: surfaceBorderColor,
      cutouts: cutouts,
      shape: SquircleBorder(
        cornerRadius: context.radii.squircle,
        side: BorderSide(
          color: surfaceBorderColor,
          width: context.borderSide.width,
        ),
      ),
      child: content,
    );

    final semanticsValue = l10n.chatsUnreadLabel(unreadCount);
    final semanticsHint = selectionActive
        ? (isSelected
              ? l10n.chatsSemanticsUnselectHint
              : l10n.chatsSemanticsSelectHint)
        : l10n.chatsSemanticsOpenHint;
    final focusableTile = Semantics(
      container: true,
      selected: selected,
      label: displayName,
      value: semanticsValue,
      hint: semanticsHint,
      child: AxiTapBounce(child: tileSurface),
    );
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: AxiActionContextMenuRegion(
        actions: actions,
        secondaryTapEnabled: !_peerAddressSelected && !_accountAddressSelected,
        longPressEnabled: false,
        child: Focus(
          focusNode: _tileFocusNode,
          onKeyEvent: (_, event) {
            if (_showActions &&
                event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              _toggleActions();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: focusableTile,
        ),
      ),
    );
  }

  String? get _linkedAccountJid {
    final principalJid = normalizedBareAddressValue(widget.selfIdentity.jid);
    final accountJid = normalizedBareAddressValue(widget.item.accountJid);
    if (principalJid == null || accountJid == null) return null;
    return widget.item.isLinkedChat(principalJid) ? accountJid : null;
  }

  Size _resolveTimestampSize(
    BuildContext context,
    String label,
    TextStyle style,
  ) {
    final cachedTimestampSize = _cachedTimestampSize;
    if (_cachedTimestampLabel == label && cachedTimestampSize != null) {
      return cachedTimestampSize;
    }
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.of(context).textScaler,
    )..layout();
    final size = painter.size;
    painter.dispose();
    _cachedTimestampLabel = label;
    _cachedTimestampSize = size;
    return size;
  }

  Future<void> _handleTap(Chat chat, {required bool enterHistory}) async {
    if (_pendingOperation != null) {
      return;
    }
    if (chat.archived) {
      await _runOperation(_ChatTileOperation.archive, () async {
        final handler = widget.onArchivedTap;
        if (handler != null) {
          await handler(chat);
        } else {
          await ArchivedChatRoute(jid: chat.chatId).push<void>(context);
        }
      });
      return;
    }
    if (enterHistory) {
      ChatReadingEntryScope.request(
        context,
        chatId: chat.chatId,
        origin: _focusNode,
      );
    } else {
      AxiCollectionFocus.unfocus(context);
    }
    await context.read<ChatsCubit>().openChat(jid: chat.chatId);
    if (mounted && context.read<ChatsCubit>().state.openJid == chat.chatId) {
      HomeDetailScope.forTab(context, HomeTab.chats)?.selectChat(chat.chatId);
    }
  }

  Future<void> _editContact(ContactDirectoryEntry contact) async {
    await showContactDetailsSheet(context: context, contact: contact);
  }

  Future<void> _runOperation(
    _ChatTileOperation operation,
    Future<void> Function() action,
  ) async {
    if (!mounted || _pendingOperation != null) {
      return;
    }
    setState(() {
      _pendingOperation = operation;
    });
    try {
      await action();
    } on XmppAbortedException {
      if (operation != _ChatTileOperation.favorite &&
          operation != _ChatTileOperation.archive &&
          operation != _ChatTileOperation.visibility) {
        rethrow;
      }
      if (mounted) _showMessage(context.l10n.settingsSaveStatusNotSaved);
    } finally {
      if (mounted) {
        setState(() {
          _pendingOperation = null;
        });
      }
    }
  }

  Future<void> _renameContact(Chat chat) async {
    final l10n = context.l10n;
    final result = await showContactRenameDialog(
      offlineReason: (context) => context.chatRenameOfflineReason(chat),
      context: context,
      initialValue: chat.localizedDisplayName(l10n),
      onSave: (value) async {
        if (!mounted) return false;
        return context.read<ChatsCubit>().renameContact(
          jid: chat.chatId,
          displayName: value,
        );
      },
    );
    if (!mounted || result == null) return;
    _showMessage(l10n.chatContactRenameSuccess);
  }

  Future<void> _confirmDelete(Chat chat) async {
    var deleteMessages = false;
    try {
      final selection = await context.read<ChatsCubit>().captureChatDeletion(
        chat.chatId,
      );
      if (!mounted) return;
      final displayName = chat.localizedDisplayName(context.l10n);
      final confirmed = await confirm(
        context,
        message: context.l10n.chatsRemoveConfirmMessage(displayName),
        checkboxLabel: context.l10n.chatsDeleteMessagesOption,
        checkedMessage: selection.deletesFromMailbox
            ? context.l10n.chatsDeleteConfirmMessage(displayName)
            : context.l10n.chatsDeleteLocalConfirmMessage(displayName),
        onCheckboxChanged: (value) => deleteMessages = value,
        confirmLabel: context.l10n.commonDelete,
      );
      if (!mounted || confirmed != true) return;
      await context.read<ChatsCubit>().deleteChat(
        jid: chat.chatId,
        selection: selection,
        deleteMessages: deleteMessages,
      );
      if (mounted) {
        _showConversationFeedback(
          chat,
          deleteMessages
              ? context.l10n.chatsDeleteSuccess
              : context.l10n.chatsHiddenNotice,
        );
      }
    } on XmppMessageException {
      if (mounted) {
        _showConversationFeedback(
          chat,
          context.l10n.chatDeletionFailed,
          tone: FeedbackTone.error,
        );
      }
    } on XmppAbortedException {
      if (mounted) {
        _showConversationFeedback(
          chat,
          context.l10n.chatDeletionFailed,
          tone: FeedbackTone.error,
        );
      }
    } on FormatException {
      if (mounted) {
        _showConversationFeedback(
          chat,
          context.l10n.chatDeletionFailed,
          tone: FeedbackTone.error,
        );
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      AxiSnackBar(
        content: Text(message),
        duration: context.motion.shortSnackBarDuration,
      ),
    );
  }

  void _showConversationFeedback(
    Chat chat,
    String message, {
    FeedbackTone tone = FeedbackTone.success,
  }) {
    if (!mounted) return;
    final displayName = chat.localizedDisplayName(context.l10n);
    if (chat.type == ChatType.note ||
        chat.isDetachedArchive ||
        chat.isSignupWelcomeChat(widget.selfIdentity.jid)) {
      _showMessage(context.l10n.commonLabeledValue(message, displayName));
      return;
    }
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast(tone: tone, title: displayName, message: message));
  }

  Future<void> _exportChatFromContextMenu(Chat chat) async {
    final l10n = context.l10n;
    File? exportFile;
    try {
      final confirmed = await confirmChatExport(context);
      if (!mounted || !confirmed) return;
      MessageExportResult? result;
      final export = context.read<ChatsCubit>().exportChats;
      final format = context.read<ChatsCubit>().exportFormat([chat]);
      final saved = await saveExportWithProgress(
        context,
        filename: context.read<ChatsCubit>().exportFilename([chat]),
        format: format.label,
        prepare: (report) async {
          result = await export([chat], onProgress: report);
          return result!.file;
        },
      );
      if (saved.outcome == ExportSaveOutcome.cancelled) return;
      if (result == null) return;
      exportFile = result!.file;
      if (!mounted) return;
      if (result!.outcome == MessageExportOutcome.failure ||
          result!.outcome == MessageExportOutcome.incomplete &&
              exportFile == null) {
        _showMessage(l10n.chatsExportFailure);
        return;
      }
      if (exportFile == null) {
        _showMessage(l10n.chatsExportNoContent);
        return;
      }
      exportFile = null;
      if (!mounted) return;
      if (result!.outcome == MessageExportOutcome.incomplete) {
        _showMessage(l10n.chatsExportIncomplete);
      }
    } on FileSystemException {
      if (!mounted) return;
      _showMessage(l10n.chatsExportFailure);
    } on PlatformException {
      if (!mounted) return;
      _showMessage(l10n.chatsExportFailure);
    }
  }

  List<AxiMenuAction> _chatContextMenuActions(
    Chat chat,
    ContactDirectoryEntry? editContact,
  ) {
    final l10n = context.l10n;
    final actionsEnabled = _pendingOperation == null;
    final offersOpenWith = !chat.archived && chat.canChooseConversationAccount;
    final openEnabled = actionsEnabled && (!offersOpenWith || !widget.isOpen);
    final renameOfflineReason = context.chatRenameOfflineReason(chat);
    final settingOfflineReason =
        chat.isDetachedArchive ||
            chat.isSignupWelcomeChat(widget.selfIdentity.jid) ||
            chat.type == ChatType.note
        ? null
        : context.chatSettingOfflineReason(chat);
    return [
      AxiMenuAction(
        key: (chat.chatId, 'open'),
        icon: LucideIcons.messagesSquare,
        label: offersOpenWith ? l10n.conversationOpenWith : l10n.commonOpen,
        enabled: openEnabled,
        onPressed: openEnabled
            ? () async {
                if (offersOpenWith) {
                  await _runOperation(
                    _ChatTileOperation.openWith,
                    () => openContactConversation(
                      context,
                      hintBehavior: AddressTransportHintBehavior.promptWithHint,
                      target: Contact.chat(chat: chat),
                    ),
                  );
                } else {
                  await _handleTap(
                    chat,
                    enterHistory:
                        !EnvScope.of(context).isDesktopPlatform ||
                        context.showKeyboardFocus,
                  );
                }
              }
            : null,
      ),
      AxiMenuAction(
        key: (chat.chatId, 'select'),
        icon: LucideIcons.squareCheck,
        label: l10n.commonSelect,
        enabled: actionsEnabled,
        onPressed: actionsEnabled
            ? () => context.read<ChatsCubit>().ensureChatSelected(chat.chatId)
            : null,
      ),
      if (chat.type == ChatType.chat &&
          !chat.hasWelcomeAddress &&
          !chat.isAxiImServerAnnouncementThread)
        AxiMenuAction(
          key: (chat.chatId, 'rename'),
          icon: LucideIcons.pencilLine,
          label: l10n.chatContactRenameAction,
          enabled: actionsEnabled && renameOfflineReason == null,
          disabledReason: renameOfflineReason,
          onPressed: actionsEnabled
              ? () async {
                  await _runOperation(
                    _ChatTileOperation.rename,
                    () => _renameContact(chat),
                  );
                }
              : null,
        ),
      if (editContact != null)
        AxiMenuAction(
          key: (chat.chatId, 'edit-contact'),
          icon: LucideIcons.userRound,
          label: l10n.chatContactEditAction,
          enabled: actionsEnabled,
          onPressed: actionsEnabled
              ? () async {
                  await _runOperation(
                    _ChatTileOperation.editContact,
                    () => _editContact(editContact),
                  );
                }
              : null,
        ),
      AxiMenuAction(
        key: (chat.chatId, 'export'),
        icon: LucideIcons.share2,
        label: l10n.commonExport,
        enabled: _exportOperation == null,
        loading: _exportOperation != null,
        onPressed: _exportOperation == null
            ? () async {
                final operation = _exportChatFromContextMenu(chat);
                setState(() {
                  _exportOperation = operation;
                });
                try {
                  await operation;
                } finally {
                  if (mounted) setState(() => _exportOperation = null);
                }
              }
            : null,
      ),
      AxiMenuAction(
        key: (chat.chatId, 'toggle-favorite'),
        icon: chat.favorited ? LucideIcons.starOff : LucideIcons.star,
        label: chat.favorited ? l10n.commonUnfavorite : l10n.commonFavorite,
        enabled: actionsEnabled && settingOfflineReason == null,
        disabledReason: settingOfflineReason,
        onPressed: actionsEnabled
            ? () async {
                await _runOperation(_ChatTileOperation.favorite, () async {
                  await context.read<ChatsCubit>().toggleFavorited(
                    jid: chat.chatId,
                    favorited: !chat.favorited,
                  );
                  if (!mounted) return;
                  _showConversationFeedback(
                    chat,
                    chat.favorited
                        ? context.l10n.chatsFavoriteRemoved
                        : context.l10n.chatsFavoriteAdded,
                  );
                });
              }
            : null,
      ),
      AxiMenuAction(
        key: (chat.chatId, 'toggle-archive'),
        icon: chat.archived ? LucideIcons.undo2 : LucideIcons.archive,
        label: chat.archived ? l10n.commonUnarchive : l10n.commonArchive,
        enabled: actionsEnabled && settingOfflineReason == null,
        disabledReason: settingOfflineReason,
        onPressed: actionsEnabled
            ? () async {
                await _runOperation(_ChatTileOperation.archive, () async {
                  final preparation = chat.archived
                      ? null
                      : context.read<ChatBackController?>()?.prepareExit(
                          chat.chatId,
                        );
                  if (preparation != null && (!await preparation || !mounted)) {
                    return;
                  }
                  await context.read<ChatsCubit>().toggleArchived(
                    jid: chat.chatId,
                    archived: !chat.archived,
                  );
                  if (!mounted) return;
                  _showConversationFeedback(
                    chat,
                    chat.archived
                        ? l10n.chatsArchivedRestored
                        : l10n.chatsArchivedHint,
                  );
                });
              }
            : null,
      ),
      if (chat.isMessageRequest)
        AxiMenuAction(
          key: (chat.chatId, 'request-placement'),
          icon: LucideIcons.inbox,
          label: l10n.chatMoveToInbox,
          enabled: actionsEnabled && settingOfflineReason == null,
          disabledReason: settingOfflineReason,
          onPressed: actionsEnabled
              ? () async {
                  await _runOperation(
                    _ChatTileOperation.requestPlacement,
                    () async {
                      try {
                        await context.read<ChatsCubit>().setRequestPlacement(
                          chatId: chat.chatId,
                          placement: ChatRequestPlacement.chats,
                        );
                      } on XmppException {
                        if (mounted) {
                          _showConversationFeedback(
                            chat,
                            context.l10n.messageRequestUpdateFailed,
                            tone: FeedbackTone.error,
                          );
                        }
                      }
                    },
                  );
                }
              : null,
        ),
      if (!widget.archivedContext)
        AxiMenuAction(
          key: (chat.chatId, 'toggle-hidden'),
          icon: chat.hidden ? LucideIcons.eye : LucideIcons.eyeOff,
          label: chat.hidden ? l10n.commonShow : l10n.commonHide,
          enabled: actionsEnabled && settingOfflineReason == null,
          disabledReason: settingOfflineReason,
          onPressed: actionsEnabled
              ? () async {
                  await _runOperation(_ChatTileOperation.visibility, () async {
                    final preparation = chat.hidden
                        ? null
                        : context.read<ChatBackController?>()?.prepareExit(
                            chat.chatId,
                          );
                    if (preparation != null &&
                        (!await preparation || !mounted)) {
                      return;
                    }
                    await context.read<ChatsCubit>().toggleHidden(
                      jid: chat.chatId,
                      hidden: !chat.hidden,
                    );
                    if (!mounted) return;
                    _showConversationFeedback(
                      chat,
                      chat.hidden
                          ? l10n.chatsVisibleNotice
                          : l10n.chatsHiddenNotice,
                    );
                  });
                }
              : null,
        ),
      if (!chat.archived)
        AxiMenuAction(
          key: (chat.chatId, 'settings'),
          icon: LucideIcons.settings,
          label: l10n.chatSettings,
          enabled: actionsEnabled,
          onPressed: actionsEnabled
              ? () async {
                  await context.read<ChatsCubit>().openChat(
                    jid: chat.chatId,
                    route: ChatRouteIndex.settings,
                  );
                }
              : null,
        ),
      AxiMenuAction(
        key: (chat.chatId, 'delete'),
        icon: LucideIcons.trash2,
        label: l10n.commonDelete,
        destructive: true,
        enabled: actionsEnabled,
        onPressed: actionsEnabled
            ? () async {
                await _runOperation(
                  _ChatTileOperation.delete,
                  () => _confirmDelete(chat),
                );
              }
            : null,
      ),
    ];
  }
}

ContactDirectoryEntry? _editableContactForChat({
  required Map<(String?, String), ContactDirectoryEntry> contactsByRosterKey,
  required Chat chat,
  required String? principalJid,
}) {
  if (chat.type != ChatType.chat ||
      chat.isDetachedArchive ||
      chat.hasWelcomeAddress ||
      chat.isAxiImServerAnnouncementThread) {
    return null;
  }
  if (chat.defaultTransport.isEmail) {
    for (final candidate in chat.identityAddresses) {
      final contact =
          contactsByRosterKey[(null, contactDirectoryAddressKey(candidate))];
      if (contact != null) return contact;
    }
    return null;
  }
  final principal = normalizedBareAddressValue(principalJid);
  final owner = normalizedBareAddressValue(chat.accountJid);
  final peer = normalizedBareAddressValue(chat.peerJid);
  if (principal == null || owner == null || peer == null) return null;
  return contactsByRosterKey[(owner == principal ? null : owner, peer)];
}

Map<(String?, String), ContactDirectoryEntry> _contactsByRosterKey(
  List<ContactDirectoryEntry>? contacts,
) => Map.unmodifiable({
  for (final contact in contacts ?? const <ContactDirectoryEntry>[])
    if (contact.directoryKey.$2.isNotEmpty) contact.directoryKey: contact,
});

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({
    required this.count,
    required this.highlight,
    required this.metrics,
  });

  final int count;
  final bool highlight;
  final AxiCountBadgeMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;

    final background = highlight
        ? colors.destructive
        : colors.destructive.withValues(alpha: context.motion.tapSplashAlpha);
    final borderColor = highlight ? colors.background : colors.border;
    final textColor = colors.destructiveForeground;
    return Semantics(
      container: true,
      label: context.l10n.chatsUnreadLabel(count),
      excludeSemantics: true,
      child: AxiCountBadge(
        count: count,
        metrics: metrics,
        backgroundColor: background,
        borderColor: borderColor,
        textColor: textColor,
      ),
    );
  }
}

class _ChatActionsToggle extends StatelessWidget {
  const _ChatActionsToggle({
    required this.inline,
    required this.buttonSize,
    required this.focusNode,
    required this.backgroundColor,
    required this.borderColor,
    required this.expanded,
    required this.loading,
    required this.onPressed,
  });

  final bool inline;
  final double buttonSize;
  final FocusNode focusNode;
  final Color backgroundColor;
  final Color borderColor;
  final bool expanded;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final sizing = context.sizing;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final tooltip = expanded
        ? context.l10n.chatsHideActions
        : context.l10n.chatsShowActions;
    return Semantics(
      expanded: expanded,
      child: AxiIconButton.raw(
        variant: inline
            ? AxiIconButtonVariant.ghost
            : AxiIconButtonVariant.primary,
        focusNode: focusNode,
        iconData: expanded ? LucideIcons.x : LucideIcons.ellipsisVertical,
        tooltip: tooltip,
        semanticLabel: tooltip,
        loading: loading,
        onPressed: loading ? null : onPressed,
        iconSize: sizing.iconButtonIconSize,
        buttonSize: buttonSize,
        tapTargetSize: desktop ? sizing.iconButtonTapTarget : buttonSize,
        color: colors.mutedForeground,
        backgroundColor: inline ? null : backgroundColor,
        pressedBackgroundColor: desktop ? null : backgroundColor,
        borderColor: inline ? null : borderColor,
        borderWidth: inline ? null : context.borderSide.width,
      ),
    );
  }
}

class _ChatActionPanel extends StatelessWidget {
  const _ChatActionPanel({
    required this.chat,
    required this.linkedAccountJid,
    required this.actions,
    required this.bottomPadding,
    required this.onPeerSelectionChanged,
    required this.onAccountSelectionChanged,
  });

  final Chat chat;
  final String? linkedAccountJid;
  final List<AxiMenuAction> actions;
  final double bottomPadding;
  final ValueChanged<bool> onPeerSelectionChanged;
  final ValueChanged<bool> onAccountSelectionChanged;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: .fromLTRB(spacing.s, spacing.s, spacing.s, bottomPadding),
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          if (chat.peerJid case final peerJid?)
            Focus(
              canRequestFocus: false,
              includeSemantics: false,
              onFocusChange: (focused) {
                if (!focused &&
                    WidgetsBinding.instance.lifecycleState ==
                        AppLifecycleState.resumed) {
                  onPeerSelectionChanged(false);
                }
              },
              child: SelectableText(
                peerJid,
                style: context.textTheme.muted,
                onSelectionChanged: (selection, _) =>
                    onPeerSelectionChanged(!selection.isCollapsed),
              ),
            ),
          if (linkedAccountJid case final accountJid?)
            Focus(
              canRequestFocus: false,
              includeSemantics: false,
              onFocusChange: (focused) {
                if (!focused &&
                    WidgetsBinding.instance.lifecycleState ==
                        AppLifecycleState.resumed) {
                  onAccountSelectionChanged(false);
                }
              },
              child: LinkedAccountLabel(
                child: Semantics(
                  label: context.l10n.conversationSendingAccount,
                  child: SelectableText(
                    accountJid,
                    style: context.textTheme.muted,
                    onSelectionChanged: (selection, _) =>
                        onAccountSelectionChanged(!selection.isCollapsed),
                  ),
                ),
              ),
            ),
          SizedBox(height: spacing.s),
          AxiMenu.inline(actions: actions),
        ],
      ),
    );
  }
}

class _ChatSelectionCutoutButton extends StatelessWidget {
  const _ChatSelectionCutoutButton({
    required this.backgroundColor,
    required this.borderColor,
    required this.selected,
    required this.onPressed,
  });

  final Color backgroundColor;
  final Color borderColor;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: backgroundColor,
        shape: SquircleBorder(
          cornerRadius: context.radii.squircle,
          side: BorderSide(color: borderColor, width: context.borderSide.width),
        ),
      ),
      child: SelectionIndicator(
        visible: true,
        selected: selected,
        onPressed: onPressed,
        semanticLabel: context.l10n.chatsSelectLabel,
      ),
    );
  }
}
