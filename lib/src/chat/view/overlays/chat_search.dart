// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

extension MessageTimelineFilterLabels on MessageTimelineFilter {
  String menuLabel(AppLocalizations l10n) => switch (this) {
    MessageTimelineFilter.directOnly => l10n.chatFilterDirectOnly,
    MessageTimelineFilter.allWithContact => l10n.chatFilterAllWithContact,
  };

  String statusLabel(AppLocalizations l10n) => switch (this) {
    MessageTimelineFilter.directOnly => l10n.chatShowingDirectOnly,
    MessageTimelineFilter.allWithContact => l10n.chatShowingAll,
  };
}

String _sortLabel(SearchSortOrder order, AppLocalizations l10n) =>
    switch (order) {
      SearchSortOrder.newestFirst => l10n.chatSearchSortNewestFirst,
      SearchSortOrder.oldestFirst => l10n.chatSearchSortOldestFirst,
    };

class _ChatSearchPanel extends StatelessWidget {
  const _ChatSearchPanel();

  @override
  Widget build(BuildContext context) => BlocSelector<ChatBloc, ChatState, bool>(
    selector: (state) => state.chat?.defaultTransport.isEmail == true,
    builder: (_, emailSearchScope) =>
        BlocBuilder<ChatSearchCubit, ChatSearchState>(
          builder: (_, state) => LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              primary: false,
              child: _ChatSearchControls(
                state: state,
                emailSearchScope: emailSearchScope,
                compact: constraints.maxHeight < compactDeviceBreakpoint,
              ),
            ),
          ),
        ),
  );
}

class _ChatSearchControls extends StatefulWidget {
  const _ChatSearchControls({
    required this.state,
    required this.emailSearchScope,
    required this.compact,
  });

  final ChatSearchState state;
  final bool emailSearchScope;
  final bool compact;

  @override
  State<_ChatSearchControls> createState() => _ChatSearchControlsState();
}

class _ChatSearchControlsState extends State<_ChatSearchControls> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode(debugLabel: 'Chat search query');
  final FocusScopeNode _focusScope = FocusScopeNode(
    debugLabel: 'Chat search',
    traversalEdgeBehavior: .parentScope,
  );
  var _programmatic = false;
  bool _filtersExpanded = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.state.query);
    _controller.addListener(_handleTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    _focusScope.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ChatSearchControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController(widget.state.query);
    if (oldWidget.state.active &&
        !widget.state.active &&
        _focusScope.hasFocus) {
      _focusScope.unfocus(
        disposition: UnfocusDisposition.previouslyFocusedChild,
      );
    }
  }

  void _handleTextChanged() {
    if (_programmatic) return;
    context.read<ChatSearchCubit>().updateQuery(_controller.text);
  }

  void _syncController(String text) {
    if (_controller.text == text) return;
    _programmatic = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _programmatic = false;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final emailSearchScope = widget.emailSearchScope;
    final showFilters = !widget.compact || _filtersExpanded;
    final locate = context.read;
    final l10n = context.l10n;
    final colors = context.colorScheme;
    return ExcludeFocus(
      excluding: !state.active,
      child: ExcludeSemantics(
        excluding: !state.active,
        child: FocusScope(
          node: _focusScope,
          onKeyEvent: (_, event) {
            if (event is! KeyDownEvent ||
                event.logicalKey != LogicalKeyboardKey.escape ||
                !_controller.value.composing.isCollapsed) {
              return KeyEventResult.ignored;
            }
            locate<ChatSearchCubit>().cancelSearch();
            return KeyEventResult.handled;
          },
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.card,
              border: Border(bottom: context.borderSide),
            ),
            child: SearchPanelContent(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: state.active && EnvScope.of(context).isDesktopPlatform,
              placeholder: emailSearchScope
                  ? l10n.chatSearchOnDeviceEmailPlaceholder
                  : l10n.homeSearchOnDeviceMessagesPlaceholder,
              onClear: _controller.clear,
              onCancel: () => locate<ChatSearchCubit>().cancelSearch(),
              searching: state.status.isLoading,
              showEmailHistoryHint: emailSearchScope && showFilters,
              status: switch (state.error) {
                final error? => Text(
                  error,
                  style: context.textTheme.muted.copyWith(
                    color: colors.destructive,
                  ),
                ),
                null
                    when state.hasSearchCriteria &&
                        state.status.isSuccess &&
                        state.results.isNotEmpty =>
                  Text(
                    l10n.chatSearchMatchCount(state.results.length),
                    style: context.textTheme.muted,
                  ),
                null => null,
              },
              filters: [
                if (widget.compact)
                  AxiButton.outline(
                    size: AxiButtonSize.toolbar,
                    selected: _filtersExpanded,
                    trailing: Icon(
                      _filtersExpanded
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                    ),
                    onPressed: () =>
                        setState(() => _filtersExpanded = !_filtersExpanded),
                    child: Text(l10n.commonFilter),
                  ),
                if (showFilters) ...[
                  if (emailSearchScope)
                    for (final bySender in const [true, false])
                      EmailRecipientFilterButton(
                        bySender: bySender,
                        compact: true,
                        value: bySender ? state.sender : state.recipient,
                        accountJid: context
                            .watch<ChatBloc>()
                            .state
                            .chat
                            ?.accountJid,
                        onChanged: (value) => bySender
                            ? locate<ChatSearchCubit>().updateSender(value)
                            : locate<ChatSearchCubit>().updateRecipient(value),
                      ),
                  AxiDropdown<SearchSortOrder>(
                    value: state.sort,
                    onChanged: (value) =>
                        locate<ChatSearchCubit>().updateSort(value),
                    options: SearchSortOrder.values.map((order) {
                      final label = _sortLabel(order, l10n);
                      return AxiDropdownOption(
                        value: order,
                        label: label,
                        child: Text(label),
                      );
                    }).toList(),
                    selectedBuilder: (_, value) => Text(
                      l10n.commonLabeledValue(
                        l10n.commonSort,
                        _sortLabel(value, l10n),
                      ),
                    ),
                  ),
                  AxiDropdown<MessageTimelineFilter>(
                    value: state.filter,
                    onChanged: (value) =>
                        locate<ChatSearchCubit>().updateFilter(value),
                    options: MessageTimelineFilter.values.map((filter) {
                      final label = filter.menuLabel(l10n);
                      return AxiDropdownOption(
                        value: filter,
                        label: label,
                        child: Text(label),
                      );
                    }).toList(),
                    selectedBuilder: (_, value) => Text(
                      l10n.commonLabeledValue(
                        l10n.commonFilter,
                        value.menuLabel(l10n),
                      ),
                    ),
                  ),
                  AxiDropdown<String>(
                    value: state.subjectFilter ?? '',
                    onChanged: (value) {
                      locate<ChatSearchCubit>().updateSubjectFilter(
                        value.isEmpty ? null : value,
                      );
                    },
                    options: [
                      AxiDropdownOption<String>(
                        value: '',
                        label: l10n.chatSearchAnySubject,
                        child: Text(l10n.chatSearchAnySubject),
                      ),
                      ...state.subjects.map(
                        (subject) => AxiDropdownOption<String>(
                          value: subject,
                          label: subject,
                          child: Text(subject),
                        ),
                      ),
                    ],
                    selectedBuilder: (_, value) => Text(
                      l10n.commonLabeledValue(
                        l10n.chatMessageSubjectLabel,
                        value.isNotEmpty ? value : l10n.chatSearchAnySubject,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: context.spacing.s,
                    runSpacing: context.spacing.s,
                    crossAxisAlignment: .center,
                    children: [
                      AxiSwitch(
                        label: Text(
                          l10n.chatSearchExcludeSubject,
                          style: context.textTheme.muted,
                        ),
                        value: state.excludeSubject,
                        onChanged: (value) => locate<ChatSearchCubit>()
                            .toggleExcludeSubject(value),
                      ),
                      AxiSwitch(
                        label: Text(
                          l10n.chatSearchImportantOnly,
                          style: context.textTheme.muted,
                        ),
                        value: state.importantOnly,
                        onChanged: (value) => locate<ChatSearchCubit>()
                            .updateImportantOnly(value),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
