// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

class _HomeSearchPanel extends StatefulWidget {
  const _HomeSearchPanel({super.key, required this.tabs, required this.active});

  final List<HomeTabEntry> tabs;
  final bool active;

  @override
  State<_HomeSearchPanel> createState() => _HomeSearchPanelState();
}

class _HomeSearchPanelState extends State<_HomeSearchPanel> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  var _programmaticChange = false;
  bool _focusOnOpen = false;
  ValueListenable<FolderHomeSection?>? _foldersSectionNotifier;

  void toggleSearchWithFocus() {
    if (!widget.active || !AxiRouteVisibility.isCurrentOf(context)) return;
    final state = context.read<HomeBloc>().state;
    final presentation = _resolveHomeSearchPresentation(
      context,
      tabs: widget.tabs,
      activeTab: state.activeTab,
    );
    if (!presentation.available && !state.active) return;
    setState(() => _focusOnOpen = !state.active);
    context.read<HomeBloc>().add(const HomeSearchToggled());
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _focusNode = FocusNode();
    _controller.addListener(_handleTextChanged);
  }

  @override
  void didUpdateWidget(covariant _HomeSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _syncSearchAvailability();
    if (!widget.active && oldWidget.active) _releaseSearchFocus();
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _foldersSectionNotifier?.removeListener(_handleFoldersSectionChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextFoldersSection = _HomeShellScope.maybeOf(context)?.foldersSection;
    if (_foldersSectionNotifier != nextFoldersSection) {
      _foldersSectionNotifier?.removeListener(_handleFoldersSectionChanged);
      _foldersSectionNotifier = nextFoldersSection;
      _foldersSectionNotifier?.addListener(_handleFoldersSectionChanged);
    }
    _syncSearchAvailability();
  }

  void _handleTextChanged() {
    if (!widget.active || _programmaticChange) return;
    final locate = context.read;
    final state = locate<HomeBloc>().state;
    final searchSlot = _resolveHomeSearchSlot(
      activeTab: state.activeTab,
      foldersSection: _HomeShellScope.maybeOf(context)?.foldersSection.value,
    );
    locate<HomeBloc>().add(
      HomeSearchQueryChanged(_controller.text, slot: searchSlot),
    );
    setState(() {});
  }

  void _syncController(String text) {
    if (_controller.text == text) return;
    _programmaticChange = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _programmaticChange = false;
    setState(() {});
  }

  void _handleFoldersSectionChanged() {
    if (!mounted || !widget.active) {
      return;
    }
    _syncSearchAvailability();
    setState(() {});
  }

  void _syncSearchAvailability() {
    if (!widget.active) return;
    final state = context.read<HomeBloc>().state;
    final searchSlot = _resolveHomeSearchSlot(
      activeTab: state.activeTab,
      foldersSection: _HomeShellScope.maybeOf(context)?.foldersSection.value,
    );
    _syncController(state.stateForSlot(searchSlot).query);
    final searchPresentation = _resolveHomeSearchPresentation(
      context,
      tabs: widget.tabs,
      activeTab: state.activeTab,
    );
    if (!searchPresentation.available && state.active) {
      _releaseSearchFocus();
      context.read<HomeBloc>().add(const HomeSearchVisibilityChanged(false));
    }
  }

  void _releaseSearchFocus() {
    _focusOnOpen = false;
    if (!_focusNode.hasFocus) return;
    final scope = _focusNode.nearestScope;
    if (scope?.hasFocus == true) {
      scope!.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    }
  }

  String _filterLabel(List<HomeSearchFilter> filters, SearchFilterId? id) {
    for (final filter in filters) {
      if (filter.id == id) return filter.label;
    }
    return filters.isNotEmpty ? filters.first.label : '';
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<HomeBloc, HomeState>(
      listener: (context, state) {
        if (!widget.active) return;
        final searchSlot = _resolveHomeSearchSlot(
          activeTab: state.activeTab,
          foldersSection: _HomeShellScope.maybeOf(
            context,
          )?.foldersSection.value,
        );
        final query = state.stateForSlot(searchSlot).query;
        final searchPresentation = _resolveHomeSearchPresentation(
          context,
          tabs: widget.tabs,
          activeTab: state.activeTab,
        );
        _syncController(query);
        if (!searchPresentation.available) {
          _releaseSearchFocus();
          if (state.active) {
            context.read<HomeBloc>().add(
              const HomeSearchVisibilityChanged(false),
            );
          }
          return;
        }
        if (!state.active) _releaseSearchFocus();
      },
      builder: (context, state) {
        final locate = context.read;
        final l10n = context.l10n;
        final spacing = context.spacing;
        final tab = state.activeTab;
        final searchSlot = _resolveHomeSearchSlot(
          activeTab: tab,
          foldersSection: _HomeShellScope.maybeOf(
            context,
          )?.foldersSection.value,
        );
        final searchPresentation = _resolveHomeSearchPresentation(
          context,
          tabs: widget.tabs,
          activeTab: tab,
        );
        final active =
            widget.active && state.active && searchPresentation.available;
        final filters = searchPresentation.filters;
        final currentTabState = state.stateForSlot(searchSlot);
        final sortValue = currentTabState.sort;
        final sortLabel = searchPresentation.sortLabels.label(sortValue, l10n);
        final filterAccount = context.select(
          (ChatsCubit cubit) => cubit.state.accountFilterJid,
        );
        final selectedFilterId = currentTabState.filterId;
        final effectiveFilterId = filters.isEmpty
            ? null
            : (selectedFilterId ?? filters.first.id);
        final sender = currentTabState.senderForAccount(filterAccount);
        final recipient = currentTabState.recipientForAccount(filterAccount);
        final showAddressFilters =
            (searchSlot == HomeSearchSlot.chats &&
                (effectiveFilterId == null ||
                    effectiveFilterId == SearchFilterId.all ||
                    effectiveFilterId == SearchFilterId.email)) ||
            searchSlot == HomeSearchSlot.foldersImportant ||
            searchSlot == HomeSearchSlot.foldersCollection;
        final searching = context.select(
          (ChatsCubit cubit) =>
              active &&
              searchSlot == HomeSearchSlot.chats &&
              (!showAddressFilters || (sender == null && recipient == null)) &&
              cubit.state.searchInProgress,
        );
        final placeholder =
            searchPresentation.placeholder ??
            (searchPresentation.label == null
                ? l10n.homeSearchPlaceholderTabs
                : l10n.homeSearchPlaceholderForTab(searchPresentation.label!));
        final historyLocation =
            '${l10n.settingsButtonLabel} > ${l10n.settingsSectionData}';
        return AnimatedCrossFade(
          crossFadeState: active
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: baseAnimationDuration,
          reverseDuration: baseAnimationDuration,
          sizeCurve: Curves.easeInOutCubic,
          firstChild: const SizedBox.shrink(),
          secondChild: _HomeSearchFocusSession(
            key: ValueKey(active),
            child: ExcludeSemantics(
              excluding: !active,
              child: IgnorePointer(
                ignoring: !active,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: context.colorScheme.card,
                    border: Border(bottom: context.borderSide),
                  ),
                  child: _HomeListArea(
                    tab: tab,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: spacing.m,
                        vertical: spacing.s,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SearchInputField(
                                  leading: searchSlot != HomeSearchSlot.chats
                                      ? null
                                      : searching
                                      ? AxiProgressIndicator(
                                          iconSize: context
                                              .sizing
                                              .inputSuffixIconSize,
                                          semanticsLabel:
                                              l10n.chatSearchInProgress,
                                        )
                                      : Icon(
                                          LucideIcons.search,
                                          size: context
                                              .sizing
                                              .inputSuffixIconSize,
                                          color: context
                                              .colorScheme
                                              .mutedForeground,
                                        ),
                                  autofocus: active && _focusOnOpen,
                                  controller: _controller,
                                  focusNode: _focusNode,
                                  semanticsLabel: placeholder,
                                  placeholder: Text(placeholder),
                                  clearTooltip: l10n.commonClear,
                                  onClear: () => locate<HomeBloc>().add(
                                    HomeSearchQueryChanged(
                                      '',
                                      tab: tab,
                                      slot: searchSlot,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: spacing.s),
                              AxiButton.ghost(
                                size: AxiButtonSize.lg,
                                padding: AxiButtonSize.regular.padding(spacing),
                                onPressed: () => locate<HomeBloc>().add(
                                  HomeSearchCanceled(searchSlot),
                                ),
                                child: Text(l10n.commonCancel),
                              ),
                            ],
                          ),
                          SizedBox(height: spacing.s),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              crossAxisAlignment:
                                  EnvScope.of(context).isDesktopPlatform
                                  ? WrapCrossAlignment.center
                                  : WrapCrossAlignment.start,
                              spacing: spacing.s,
                              runSpacing: spacing.s,
                              children: [
                                if (showAddressFilters)
                                  for (final bySender in const [true, false])
                                    EmailRecipientFilterButton(
                                      bySender: bySender,
                                      compact: true,
                                      accountJid: filterAccount,
                                      value: bySender ? sender : recipient,
                                      onChanged: (recipient) =>
                                          locate<HomeBloc>().add(
                                            HomeSearchRecipientChanged(
                                              recipient,
                                              bySender: bySender,
                                              slot: searchSlot!,
                                            ),
                                          ),
                                    ),
                                if (tab == HomeTab.contacts)
                                  const ContactsSortControl()
                                else
                                  AxiDropdown<SearchSortOrder>(
                                    value: sortValue,
                                    onChanged: (value) {
                                      locate<HomeBloc>().add(
                                        HomeSearchSortChanged(
                                          value,
                                          tab: tab,
                                          slot: searchSlot,
                                        ),
                                      );
                                    },
                                    options: SearchSortOrder.values
                                        .map(
                                          (order) =>
                                              AxiDropdownOption<
                                                SearchSortOrder
                                              >(
                                                value: order,
                                                label: searchPresentation
                                                    .sortLabels
                                                    .label(order, l10n),
                                                child: Text(
                                                  searchPresentation.sortLabels
                                                      .label(order, l10n),
                                                ),
                                              ),
                                        )
                                        .toList(),
                                    selectedBuilder: (_, _) => Text(
                                      l10n.commonLabeledValue(
                                        l10n.commonSort,
                                        sortLabel,
                                      ),
                                    ),
                                  ),
                                if (filters.length > 1 &&
                                    effectiveFilterId != null) ...[
                                  AxiDropdown<SearchFilterId>(
                                    value: effectiveFilterId,
                                    onChanged: (value) {
                                      locate<HomeBloc>().add(
                                        HomeSearchFilterChanged(
                                          value,
                                          tab: tab,
                                          slot: searchSlot,
                                        ),
                                      );
                                    },
                                    options: filters
                                        .map(
                                          (
                                            filter,
                                          ) => AxiDropdownOption<SearchFilterId>(
                                            value: filter.id,
                                            label: filter.label,
                                            sectionLabel: tab != HomeTab.chats
                                                ? null
                                                : switch (filter.id) {
                                                    SearchFilterId.favorites =>
                                                      l10n.homeTabChats,
                                                    SearchFilterId.xmpp =>
                                                      l10n.attachmentGalleryTypeFilterLabel,
                                                    SearchFilterId
                                                        .contactFolderImportant =>
                                                      l10n.homeTabFolders,
                                                    _ => null,
                                                  },
                                            child: Text(filter.label),
                                          ),
                                        )
                                        .toList(),
                                    selectedBuilder: (_, value) => Text(
                                      l10n.commonLabeledValue(
                                        l10n.commonFilter,
                                        _filterLabel(filters, value),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (searchPresentation
                              .showEmailHistorySearchHint) ...[
                            SizedBox(height: spacing.s),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: AxiHighlightedSubstringText(
                                text: l10n.emailSearchOnDeviceHistoryHint(
                                  historyLocation,
                                ),
                                substring: historyLocation,
                                style: context.textTheme.muted,
                                highlightStyle: context.textTheme.muted.strong,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HomeSearchFocusSession extends StatefulWidget {
  const _HomeSearchFocusSession({super.key, required this.child});

  final Widget child;

  @override
  State<_HomeSearchFocusSession> createState() =>
      _HomeSearchFocusSessionState();
}

class _HomeSearchFocusSessionState extends State<_HomeSearchFocusSession> {
  final FocusScopeNode _scope = FocusScopeNode(
    debugLabel: 'Home search',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FocusScope(node: _scope, child: widget.child);
}
