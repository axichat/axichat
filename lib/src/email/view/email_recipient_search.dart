// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';
import 'package:axichat/src/folders/view/recipient_folder_rules.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<EmailRecipientFilter?> showEmailRecipientPicker(
  BuildContext context, {
  String? accountJid,
  bool bySender = false,
}) {
  final locate = context.read;
  final theme = ShadTheme.of(context);
  return showAdaptiveBottomSheet<EmailRecipientFilter>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showCloseButton: false,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => ShadTheme(
      data: theme,
      child: BlocProvider(
        create: (_) => EmailRecipientSearchCubit(
          messageService: locate<XmppService>(),
          accountJid: accountJid,
          suggestSenders: bySender,
        ),
        child: _EmailRecipientPicker(bySender: bySender),
      ),
    ),
  );
}

class EmailRecipientFilterButton extends StatelessWidget {
  const EmailRecipientFilterButton({
    super.key,
    required this.value,
    required this.onChanged,
    this.accountJid,
    this.compact = false,
    this.bySender = false,
  });

  final EmailRecipientFilter? value;
  final String? accountJid;
  final ValueChanged<EmailRecipientFilter?> onChanged;
  final bool compact;
  final bool bySender;

  Future<void> _select(BuildContext context) async {
    final selected = await showEmailRecipientPicker(
      context,
      accountJid: accountJid,
      bySender: bySender,
    );
    if (!context.mounted || selected == null) return;
    onChanged(selected);
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: (compact ? AxiButton.secondary : AxiButton.outline)(
          size: compact ? AxiButtonSize.sm : AxiButtonSize.regular,
          leading: const Icon(LucideIcons.mail),
          onPressed: () => unawaited(_select(context)),
          child: Text(
            value == null
                ? (bySender
                      ? context.l10n.chatForwardedFromLabel
                      : context.l10n.emailRecipientTo)
                : context.l10n.commonLabeledValue(
                    bySender
                        ? context.l10n.chatForwardedFromLabel
                        : context.l10n.emailRecipientTo,
                    value!.address,
                  ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (value != null)
        AxiIconButton.ghost(
          iconData: LucideIcons.x,
          semanticLabel: context.l10n.commonClear,
          onPressed: () => onChanged(null),
        ),
    ],
  );
}

class _EmailRecipientPicker extends StatefulWidget {
  const _EmailRecipientPicker({required this.bySender});
  final bool bySender;

  @override
  State<_EmailRecipientPicker> createState() => _EmailRecipientPickerState();
}

class _EmailRecipientPickerState extends State<_EmailRecipientPicker> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EmailRecipientSearchCubit>().state;
    final addresses = state.matchingAddresses;
    final exactFilter = state.exactFilter;
    final locate = context.read;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final search = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: spacing.xs),
        SearchInputField(
          controller: _controller,
          semanticsLabel: l10n.emailRecipientSearchPlaceholder,
          placeholder: Text(l10n.emailRecipientSearchPlaceholder),
          autofocus: true,
          onChanged: (value) =>
              locate<EmailRecipientSearchCubit>().updateSuggestionsQuery(value),
          onClear: () {
            _controller.clear();
            locate<EmailRecipientSearchCubit>().updateSuggestionsQuery('');
          },
        ),
        SizedBox(height: context.spacing.s),
        if (exactFilter != null && !addresses.contains(exactFilter.address))
          AxiListButton(
            leading: const Icon(LucideIcons.search),
            onPressed: () => Navigator.of(context).pop(exactFilter),
            child: Text(
              widget.bySender
                  ? l10n.commonLabeledValue(
                      l10n.chatForwardedFromLabel,
                      exactFilter.address,
                    )
                  : l10n.emailRecipientFindExact(exactFilter.address),
            ),
          ),
        if (addresses.isEmpty && exactFilter == null)
          Text(
            l10n.emailRecipientNoSuggestions,
            style: context.textTheme.muted,
          ),
      ],
    );
    return AxiSheetScaffold(
      header: AxiSheetHeader(
        title: Text(
          widget.bySender ? l10n.chatForwardedFromLabel : l10n.emailRecipientTo,
        ),
        onClose: () => Navigator.of(context).maybePop(),
      ),
      body: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing.s + spacing.xs),
          child: CustomScrollView(
            controller: _scroll,
            shrinkWrap: true,
            slivers: [
              SliverToBoxAdapter(child: search),
              SliverList.builder(
                itemCount: addresses.length,
                itemBuilder: (context, index) {
                  final address = addresses[index];
                  return AxiListButton(
                    key: ValueKey(address),
                    onPressed: () => Navigator.of(context).pop(
                      EmailRecipientFilter(
                        address: address,
                        accountJid: state.scopeAccountJid,
                      ),
                    ),
                    child: Text(address),
                  );
                },
              ),
              SliverToBoxAdapter(child: SizedBox(height: spacing.s)),
            ],
          ),
        ),
      ),
    );
  }
}

class EmailRecipientSearch extends StatelessWidget {
  const EmailRecipientSearch({
    super.key,
    required this.query,
    required this.sort,
    required this.child,
    required this.onOpen,
    this.accountJid,
    this.chatId,
    this.collectionId,
    this.filter,
    this.sender,
    this.showFilterButton = true,
  });

  final String query;
  final SearchSortOrder sort;
  final String? accountJid;
  final String? chatId;
  final String? collectionId;
  final EmailRecipientFilter? sender;
  final EmailRecipientFilter? filter;
  final bool showFilterButton;
  final Widget child;
  final ValueChanged<EmailRecipientSearchResult> onOpen;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey((accountJid, chatId, collectionId)),
    create: (context) => EmailRecipientSearchCubit(
      messageService: context.read<XmppService>(),
      accountJid: accountJid,
      chatId: chatId,
      collectionId: collectionId,
    ),
    child: _EmailRecipientSearchBody(
      query: query,
      sort: sort,
      accountJid: accountJid,
      sender: sender,
      filter: filter,
      showFilterButton: showFilterButton,
      onOpen: onOpen,
      child: child,
    ),
  );
}

class _EmailRecipientSearchBody extends StatefulWidget {
  const _EmailRecipientSearchBody({
    required this.query,
    required this.sort,
    required this.accountJid,
    required this.child,
    required this.onOpen,
    required this.filter,
    required this.sender,
    required this.showFilterButton,
  });

  final String query;
  final SearchSortOrder sort;
  final String? accountJid;
  final Widget child;
  final ValueChanged<EmailRecipientSearchResult> onOpen;
  final EmailRecipientFilter? filter;
  final bool showFilterButton;
  final EmailRecipientFilter? sender;

  @override
  State<_EmailRecipientSearchBody> createState() =>
      _EmailRecipientSearchBodyState();
}

class _EmailRecipientSearchBodyState extends State<_EmailRecipientSearchBody> {
  @override
  void initState() {
    super.initState();
    if (!widget.showFilterButton) {
      unawaited(
        context.read<EmailRecipientSearchCubit>().search(
          filter: widget.filter,
          sender: widget.sender,
          query: widget.query,
          sort: widget.sort,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _EmailRecipientSearchBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query ||
        oldWidget.sort != widget.sort ||
        oldWidget.sender != widget.sender ||
        oldWidget.filter != widget.filter ||
        oldWidget.showFilterButton != widget.showFilterButton) {
      final state = context.read<EmailRecipientSearchCubit>().state;
      unawaited(
        context.read<EmailRecipientSearchCubit>().search(
          filter: widget.showFilterButton ? state.filter : widget.filter,
          sender: widget.showFilterButton ? state.sender : widget.sender,
          query: widget.query,
          sort: widget.sort,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EmailRecipientSearchCubit>().state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showFilterButton)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
            child: Wrap(
              spacing: context.spacing.s,
              runSpacing: context.spacing.xs,
              children: [
                for (final bySender in [true, false])
                  EmailRecipientFilterButton(
                    bySender: bySender,
                    value: bySender ? state.sender : state.filter,
                    accountJid: widget.accountJid,
                    onChanged: (value) =>
                        context.read<EmailRecipientSearchCubit>().search(
                          filter: bySender ? state.filter : value,
                          sender: bySender ? value : state.sender,
                          query: widget.query,
                          sort: widget.sort,
                        ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: state.filter == null && state.sender == null
              ? widget.child
              : EmailRecipientResults(
                  state: state,
                  onOpen: widget.onOpen,
                  onRetry: () => unawaited(
                    context.read<EmailRecipientSearchCubit>().retry(),
                  ),
                  onLoadMore: () => unawaited(
                    context.read<EmailRecipientSearchCubit>().loadMore(),
                  ),
                ),
        ),
      ],
    );
  }
}

class EmailRecipientResults extends StatelessWidget {
  const EmailRecipientResults({
    super.key,
    required this.state,
    required this.onOpen,
    required this.onLoadMore,
    this.onRetry,
  });

  final EmailRecipientSearchState state;
  final ValueChanged<EmailRecipientSearchResult> onOpen;
  final VoidCallback? onRetry;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.results.isEmpty) {
      return const Center(child: AxiProgressIndicator());
    }
    if (state.failed && state.results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.chatSearchFailed),
            SizedBox(height: context.spacing.s),
            AxiButton.outline(
              onPressed: onRetry,
              child: Text(context.l10n.commonSearch),
            ),
          ],
        ),
      );
    }
    if (state.results.isEmpty) {
      return Center(child: Text(context.l10n.chatSearchNoMatches));
    }
    return Column(
      children: [
        Expanded(
          child: AxiCollectionListView(
            loadingMore: state.loading,
            onLoadMore: state.hasMore && !state.loading && !state.failed
                ? onLoadMore
                : null,
            footer: state.loading && !state.failed
                ? Padding(
                    padding: EdgeInsets.all(context.spacing.m),
                    child: const Center(child: AxiProgressIndicator()),
                  )
                : null,
            emptyLabel: context.l10n.chatSearchNoMatches,
            itemKeys: [
              for (final result in state.results)
                (result.chat.chatId, result.message.stanzaID),
            ],
            itemBuilder: (context, index, focusNode) {
              final result = state.results[index];
              return AxiListButton(
                focusNode: focusNode,
                onPressed: () => onOpen(result),
                leading: const Icon(LucideIcons.mail),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.chat.localizedDisplayName(context.l10n),
                      style: context.textTheme.small.strong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      result.message.emailPreviewText ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      result.address,
                      style: context.textTheme.muted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (state.failed)
          Padding(
            padding: EdgeInsets.all(context.spacing.m),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.chatSearchFailed,
                  style: context.textTheme.muted,
                ),
                SizedBox(height: context.spacing.s),
                AxiButton.outline(
                  loading: state.loading,
                  onPressed: state.loading ? null : onRetry,
                  child: Text(context.l10n.folderLoadMore),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class EmailMessageRecipients extends StatelessWidget {
  const EmailMessageRecipients({
    super.key,
    required this.chat,
    required this.message,
    required this.allowRuleCreation,
  });

  final Chat chat;
  final Message message;
  final bool allowRuleCreation;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey((chat.chatId, message.stanzaID)),
    create: (context) => EmailMessageRecipientsCubit(
      messageService: context.read<XmppService>(),
      chatId: chat.chatId,
      messageId: message.stanzaID,
    ),
    child: _EmailMessageRecipientsBody(
      chat: chat,
      allowRuleCreation: allowRuleCreation,
    ),
  );
}

class _EmailMessageRecipientsBody extends StatelessWidget {
  const _EmailMessageRecipientsBody({
    required this.chat,
    required this.allowRuleCreation,
  });

  final Chat chat;
  final bool allowRuleCreation;

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<EmailMessageRecipientsCubit>().groups;
    final account = chat.accountJid;
    if (groups.values.every((entries) => entries.isEmpty) || account == null) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in groups.entries)
          for (final recipient in group.value)
            _EmailRecipientActions(
              address: recipient.address,
              kind: group.key,
              accountJid: account,
              allowRuleCreation: allowRuleCreation,
            ),
      ],
    );
  }
}

class _EmailRecipientActions extends StatefulWidget {
  const _EmailRecipientActions({
    required this.address,
    required this.kind,
    required this.accountJid,
    required this.allowRuleCreation,
  });

  final String address;
  final EmailRecipientKind kind;
  final String accountJid;
  final bool allowRuleCreation;

  @override
  State<_EmailRecipientActions> createState() => _EmailRecipientActionsState();
}

class _EmailRecipientActionsState extends State<_EmailRecipientActions> {
  final _controller = AxiPopoverController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    _controller.hide();
    final locate = context.read;
    final theme = ShadTheme.of(context);
    final filter = EmailRecipientFilter(
      address: widget.address,
      accountJid: widget.accountJid,
    );
    await showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showCloseButton: false,
      surfacePadding: EdgeInsets.zero,
      builder: (_) => ShadTheme(
        data: theme,
        child: BlocProvider(
          create: (_) =>
              EmailRecipientSearchCubit(
                messageService: locate<XmppService>(),
                accountJid: widget.accountJid,
              )..search(
                filter: filter,
                query: '',
                sort: SearchSortOrder.newestFirst,
              ),
          child: _EmailRecipientMatchesSheet(
            address: widget.address,
            onOpen: (result) {
              unawaited(
                locate<ChatsCubit>().openImportantMessage(
                  jid: result.chat.chatId,
                  messageReferenceId: result.message.stanzaID,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiPopover(
      controller: _controller,
      padding: EdgeInsets.zero,
      popover: (_) => AxiMenu(
        actions: [
          AxiMenuAction(
            key: 'find',
            label: l10n.emailRecipientFindMessages,
            icon: LucideIcons.search,
            onPressed: () => unawaited(_find()),
          ),
          if (widget.allowRuleCreation)
            AxiMenuAction(
              key: 'rule',
              label: l10n.emailRecipientRuleCreate,
              icon: LucideIcons.listFilter,
              onPressed: () {
                _controller.hide();
                unawaited(
                  showRecipientFolderRuleEditor(
                    context,
                    accountJid: widget.accountJid,
                    address: widget.address,
                  ),
                );
              },
            ),
        ],
      ),
      child: AxiButton.ghost(
        onPressed: _controller.toggle,
        child: Text(
          l10n.commonLabeledValue(
            widget.kind == EmailRecipientKind.to
                ? l10n.emailRecipientTo
                : l10n.emailRecipientCc,
            widget.address,
          ),
        ),
      ),
    );
  }
}

class _EmailRecipientMatchesSheet extends StatelessWidget {
  const _EmailRecipientMatchesSheet({
    required this.address,
    required this.onOpen,
  });

  final String address;
  final ValueChanged<EmailRecipientSearchResult> onOpen;

  @override
  Widget build(BuildContext context) => AxiSheetScaffold(
    header: AxiSheetHeader(
      title: Text(
        context.l10n.commonLabeledValue(context.l10n.emailRecipientTo, address),
      ),
      onClose: () => Navigator.of(context).maybePop(),
    ),
    body: EmailRecipientResults(
      state: context.watch<EmailRecipientSearchCubit>().state,
      onRetry: () =>
          unawaited(context.read<EmailRecipientSearchCubit>().retry()),
      onLoadMore: () =>
          unawaited(context.read<EmailRecipientSearchCubit>().loadMore()),
      onOpen: (result) {
        Navigator.of(context).pop();
        onOpen(result);
      },
    ),
  );
}
