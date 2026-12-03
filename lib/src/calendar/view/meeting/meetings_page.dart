// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void showMeetingsPage(BuildContext context) =>
    const MeetingsRoute().go(context);

class MeetingsPage extends StatelessWidget {
  const MeetingsPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colorScheme.background,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButton: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : BlocSelector<MeetingBloc, MeetingState, bool>(
              selector: (state) => state.canCreateMeeting,
              builder: (context, canCreateMeeting) =>
                  BlocSelector<
                    CalendarBloc,
                    CalendarState,
                    CalendarCollection?
                  >(
                    selector: (state) => state.model.collection,
                    builder: (context, collection) => _NewMeetingButton(
                      collection: collection,
                      enabled: canCreateMeeting,
                    ),
                  ),
            ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MeetingsHeader(showBack: showBack),
            Expanded(
              child: BlocBuilder<MeetingBloc, MeetingState>(
                buildWhen: (previous, current) =>
                    previous.startup != current.startup ||
                    previous.requests != current.requests ||
                    previous.upcoming != current.upcoming ||
                    previous.history != current.history,
                builder: (context, state) {
                  if (state.startup != MeetingStartup.ready) {
                    return Center(
                      child: AxiProgressIndicator(
                        semanticsLabel: context.l10n.meetingsTitle,
                      ),
                    );
                  }
                  return _MeetingsReadyView(
                    requests: state.requests,
                    upcoming: state.upcoming,
                    history: state.history,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _MeetingsTab { requests, upcoming, history }

class _MeetingsReadyView extends StatefulWidget {
  const _MeetingsReadyView({
    required this.requests,
    required this.upcoming,
    required this.history,
  });

  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;

  @override
  State<_MeetingsReadyView> createState() => _MeetingsReadyViewState();
}

class _MeetingsReadyViewState extends State<_MeetingsReadyView>
    with TickerProviderStateMixin {
  TabController? _tabController;
  late _MeetingsTab _activeTab;
  late final Map<_MeetingsTab, String?> _selectedKeys;

  @override
  void initState() {
    super.initState();
    _activeTab = _MeetingsTab.requests;
    _selectedKeys = <_MeetingsTab, String?>{
      for (final _MeetingsTab tab in _MeetingsTab.values)
        tab: _entriesFor(tab).firstOrNull?.key.value,
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    if (_tabController?.animationDuration == duration) return;
    _tabController
      ?..removeListener(_handleTabChanged)
      ..dispose();
    _tabController = TabController(
      length: _MeetingsTab.values.length,
      initialIndex: _activeTab.index,
      animationDuration: duration,
      vsync: this,
    )..addListener(_handleTabChanged);
  }

  @override
  void didUpdateWidget(covariant _MeetingsReadyView oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final _MeetingsTab tab in _MeetingsTab.values) {
      final List<MeetingDetails> entries = _entriesFor(tab);
      final String? selectedKey = _selectedKeys[tab];
      if (selectedKey == null ||
          !entries.any((entry) => entry.key.value == selectedKey)) {
        _selectedKeys[tab] = entries.firstOrNull?.key.value;
      }
    }
  }

  @override
  void dispose() {
    _tabController
      ?..removeListener(_handleTabChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AxiContentTabBar(
          controller: _tabController,
          selectedIndex: _activeTab.index,
          labels: <String>[
            context.l10n.meetingsRequestsTab,
            context.l10n.meetingsUpcomingTab,
            context.l10n.meetingsHistoryTab,
          ],
          badgeCounts: <int>[widget.requests.length],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              for (final tab in _MeetingsTab.values)
                _MeetingsTabContent(
                  key: PageStorageKey(tab),
                  entries: _entriesFor(tab),
                  emptyLabel: _emptyLabel(context, tab),
                  selectedMeetingKey: _selectedKeys[tab],
                  onSelected: (meeting) => _selectMeeting(tab, meeting),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<MeetingDetails> _entriesFor(_MeetingsTab tab) => switch (tab) {
    _MeetingsTab.requests => widget.requests,
    _MeetingsTab.upcoming => widget.upcoming,
    _MeetingsTab.history => widget.history,
  };

  String _emptyLabel(BuildContext context, _MeetingsTab tab) => switch (tab) {
    _MeetingsTab.requests => context.l10n.meetingRequestsEmpty,
    _MeetingsTab.upcoming => context.l10n.meetingsUpcomingEmpty,
    _MeetingsTab.history => context.l10n.meetingsHistoryEmpty,
  };

  void _handleTabChanged() {
    if (_activeTab.index == _tabController!.index) {
      return;
    }
    setState(() => _activeTab = _MeetingsTab.values[_tabController!.index]);
  }

  void _selectMeeting(_MeetingsTab tab, MeetingDetails meeting) {
    if (ResponsiveHelper.isExpanded(context)) {
      setState(() => _selectedKeys[tab] = meeting.key.value);
      return;
    }
    showMeetingDetailsPage(context, meeting: meeting);
  }
}

class _MeetingsHeader extends StatelessWidget {
  const _MeetingsHeader({required this.showBack});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.s,
      ),
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: Row(
        children: [
          if (showBack) ...[
            AxiIconButton.ghost(
              iconData: Icons.arrow_back,
              semanticLabel: context.l10n.commonBack,
              tooltip: context.l10n.commonBack,
              onPressed: () {
                final router = GoRouter.maybeOf(context);
                if (router == null) {
                  Navigator.of(context).maybePop();
                } else if (router.canPop()) {
                  router.pop();
                } else {
                  const HomeRoute().go(context);
                }
              },
            ),
            SizedBox(width: context.spacing.s),
          ],
          Expanded(
            child: AxiSelectionArea(
              child: Text(
                context.l10n.meetingsTitle,
                style: context.designMode.isRefined
                    ? context.textTheme.pageTitle
                    : context.textTheme.h3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewMeetingButton extends StatelessWidget {
  const _NewMeetingButton({required this.collection, required this.enabled});

  final CalendarCollection? collection;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AxiFab(
      text: context.l10n.meetingsNewAction,
      tooltip: context.l10n.meetingsNewAction,
      iconData: Icons.add,
      onPressed: enabled
          ? () => showMeetingEditorPage(
              context,
              seed: MeetingEditorSeed(collection: collection),
              locate: context.read,
            )
          : null,
    );
  }
}

class _MeetingsTabContent extends StatelessWidget {
  const _MeetingsTabContent({
    super.key,
    required this.entries,
    required this.emptyLabel,
    required this.selectedMeetingKey,
    required this.onSelected,
  });

  final List<MeetingDetails> entries;
  final String emptyLabel;
  final String? selectedMeetingKey;
  final ValueChanged<MeetingDetails> onSelected;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.l),
          child: Text(emptyLabel, style: context.textTheme.muted),
        ),
      );
    }
    if (!ResponsiveHelper.isExpanded(context)) {
      return _MeetingsList(
        entries: entries,
        selectedMeetingKey: null,
        onSelected: onSelected,
      );
    }
    final MeetingDetails? selected = entries
        .where((entry) => entry.key.value == selectedMeetingKey)
        .firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: ResponsiveHelper.sidebarDimensions(context).defaultWidth,
          child: _MeetingsList(
            entries: entries,
            selectedMeetingKey: selectedMeetingKey,
            onSelected: onSelected,
          ),
        ),
        VerticalDivider(width: context.borderSide.width),
        Expanded(
          child: selected == null
              ? const _MeetingSelectionPlaceholder()
              : MeetingDetailsPage(
                  meetingKey: selected.key.value,
                  embedded: true,
                ),
        ),
      ],
    );
  }
}

class _MeetingsList extends StatelessWidget {
  const _MeetingsList({
    required this.entries,
    required this.selectedMeetingKey,
    required this.onSelected,
  });

  final List<MeetingDetails> entries;
  final String? selectedMeetingKey;
  final ValueChanged<MeetingDetails> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(context.spacing.m),
      children: [
        for (final MeetingDetails entry in entries) ...[
          _MeetingListEntry(
            meeting: entry,
            selected: entry.key.value == selectedMeetingKey,
            onPressed: () => onSelected(entry),
          ),
          if (entry != entries.last) SizedBox(height: context.spacing.xs),
        ],
      ],
    );
  }
}

class _MeetingSelectionPlaceholder extends StatelessWidget {
  const _MeetingSelectionPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: context.sizing.iconButtonSize,
            color: context.colorScheme.mutedForeground,
          ),
          SizedBox(height: context.spacing.s),
          Text(
            context.l10n.meetingDetailsTitle,
            style: context.textTheme.muted,
          ),
        ],
      ),
    );
  }
}

class _MeetingListEntry extends StatelessWidget {
  const _MeetingListEntry({
    required this.meeting,
    required this.selected,
    required this.onPressed,
  });

  final MeetingDetails meeting;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String? title = meeting.title?.trim();
    return BlocSelector<MeetingBloc, MeetingState, DateTime?>(
      selector: (state) => state.presentationStartFor(meeting),
      builder: (context, start) => AxiListButton(
        selected: selected,
        onPressed: onPressed,
        semanticLabel: [
          title == null || title.isEmpty
              ? context.l10n.meetingUntitledTitle
              : title,
          if (start != null)
            TimeFormatter.formatFriendlyDateTime(context.l10n, start),
          _meetingLifecycleLabel(context, meeting.lifecycle),
          meeting.localAccountAddress,
        ].join('\n'),
        trailing: ResponsiveHelper.isExpanded(context)
            ? null
            : Icon(Icons.chevron_right, size: context.sizing.menuItemIconSize),
        child: Table(
          columnWidths: {
            0: const IntrinsicColumnWidth(),
            1: FixedColumnWidth(context.spacing.s),
            2: const FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                Icon(
                  Icons.groups_outlined,
                  size: context.sizing.menuItemIconSize,
                ),
                const SizedBox.shrink(),

                Text(
                  title == null || title.isEmpty
                      ? context.l10n.meetingUntitledTitle
                      : title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.designMode.isRefined
                      ? context.textTheme.sectionTitle
                      : context.textTheme.label,
                ),
              ],
            ),
            TableRow(
              children: [
                const SizedBox.shrink(),
                const SizedBox.shrink(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: context.spacing.xxs),
                    if (context.designMode.isRefined)
                      Wrap(
                        spacing: context.spacing.s,
                        runSpacing: context.spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (start != null)
                            Text(
                              TimeFormatter.formatFriendlyDateTime(
                                context.l10n,
                                start,
                              ),
                              style: context.textTheme.supporting,
                            ),
                          MeetingStatusChip(lifecycle: meeting.lifecycle),
                        ],
                      )
                    else
                      Text(
                        start == null
                            ? _meetingLifecycleLabel(context, meeting.lifecycle)
                            : context.l10n.commonRangeLabel(
                                TimeFormatter.formatFriendlyDateTime(
                                  context.l10n,
                                  start,
                                ),
                                _meetingLifecycleLabel(
                                  context,
                                  meeting.lifecycle,
                                ),
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.small,
                      ),
                    Text(
                      meeting.localAccountAddress,
                      style: context.textTheme.accountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void showMeetingDetailsPage(
  BuildContext context, {
  required MeetingDetails meeting,
  bool openedFromChat = false,
}) {
  final locate = context.read;
  final theme = ShadTheme.of(context);
  Navigator.of(context).push<void>(
    axiHorizontalPageRoute<void>(
      platform: defaultTargetPlatform,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
          BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
          BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
          BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
          BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
        ],
        child: ShadTheme(
          data: theme,
          child: MeetingDetailsPage(
            meetingKey: meeting.key.value,
            openedFromChat: openedFromChat,
          ),
        ),
      ),
    ),
  );
}

class MeetingDetailsPage extends StatelessWidget {
  const MeetingDetailsPage({
    super.key,
    required this.meetingKey,
    this.embedded = false,
    this.openedFromChat = false,
  });

  final String meetingKey;
  final bool embedded;
  final bool openedFromChat;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, MeetingDetails?>(
      selector: (state) => state.meetingForKey(meetingKey),
      builder: (context, selectedMeeting) {
        if (selectedMeeting == null) {
          return _MeetingUnavailable(embedded: embedded);
        }
        final Widget content = ListView(
          padding: EdgeInsets.fromLTRB(
            context.spacing.m,
            context.spacing.l,
            context.spacing.m,
            context.spacing.m,
          ),
          children: [
            MeetingActionCard(
              meetingDetails: selectedMeeting,
              detailsActions:
                  openedFromChat ||
                      selectedMeeting.requestSource != null ||
                      selectedMeeting.canEdit ||
                      selectedMeeting.canCancel ||
                      !selectedMeeting.canSendResponse
                  ? _MeetingDetailsActions(
                      meeting: selectedMeeting,
                      openedFromChat: openedFromChat,
                    )
                  : null,
            ),
          ],
        );
        final body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MeetingDetailsHeader(
              meeting: selectedMeeting,
              showBack: !embedded,
            ),
            Expanded(child: content),
          ],
        );
        if (embedded) return body;
        return Scaffold(
          backgroundColor: context.colorScheme.background,
          body: SafeArea(child: body),
        );
      },
    );
  }
}

class _MeetingDetailsActions extends StatelessWidget {
  const _MeetingDetailsActions({
    required this.meeting,
    required this.openedFromChat,
  });

  final MeetingDetails meeting;
  final bool openedFromChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.xs,
      children: [
        if (!meeting.canSendResponse || meeting.canEdit || meeting.canCancel)
          Row(
            children: [
              if (!meeting.canSendResponse)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MeetingStatusChip(lifecycle: meeting.lifecycle),
                  ),
                )
              else
                const Spacer(),
              if (meeting.canEdit) _MeetingEditButton(meeting: meeting),
              if (meeting.canCancel)
                _MeetingCancelMenu(
                  key: ValueKey(meeting.key.value),
                  meeting: meeting,
                ),
            ],
          ),
        if (openedFromChat || meeting.requestSource != null) ...[
          ShadSeparator.horizontal(
            thickness: context.borderSide.width,
            color: context.borderSide.color,
          ),
          _MeetingSourceAction(
            source: meeting.requestSource,
            openedFromChat: openedFromChat,
          ),
        ],
      ],
    );
  }
}

class _MeetingSourceAction extends StatefulWidget {
  const _MeetingSourceAction({
    required this.source,
    required this.openedFromChat,
  });

  final MeetingMessage? source;
  final bool openedFromChat;

  @override
  State<_MeetingSourceAction> createState() => _MeetingSourceActionState();
}

class _MeetingSourceActionState extends State<_MeetingSourceAction> {
  bool _opening = false;

  Future<void> _open() async {
    if (widget.openedFromChat) {
      await Navigator.of(context).maybePop();
      return;
    }
    final source = widget.source;
    if (source == null) return;
    final router = GoRouter.maybeOf(context);
    setState(() => _opening = true);
    try {
      final opened = await context.read<ChatsCubit>().openStoredEmailMessage(
        chatId: source.source.chatId,
        stanzaId: source.sourceMessageId,
        deltaAccountId: source.key.deltaAccountId,
      );
      if (!mounted) return;
      if (!opened) {
        FeedbackSystem.showError(
          context,
          context.l10n.meetingSourceUnavailable,
        );
        return;
      }
      if (router == null) {
        await Navigator.of(context).maybePop();
      } else {
        router.go(const HomeRoute().location);
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AxiListButton(
      padding: EdgeInsetsDirectional.only(
        start: context.sizing.menuItemIconSize + context.spacing.s,
      ),
      trailing: Icon(
        Icons.arrow_forward,
        size: context.sizing.menuItemIconSize,
      ),
      loading: _opening,
      onPressed: _opening ? null : _open,
      semanticLabel: context.l10n.meetingViewInChat,
      child: Text(
        context.l10n.meetingViewInChat,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _MeetingUnavailable extends StatelessWidget {
  const _MeetingUnavailable({required this.embedded});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final Widget message = Center(
      child: Padding(
        padding: EdgeInsets.all(context.spacing.l),
        child: Text(
          context.l10n.meetingUnavailable,
          textAlign: TextAlign.center,
          style: context.textTheme.muted,
        ),
      ),
    );
    if (embedded) {
      return message;
    }
    return Scaffold(
      backgroundColor: context.colorScheme.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.spacing.m,
                vertical: context.spacing.s,
              ),
              decoration: BoxDecoration(
                border: Border(bottom: context.borderSide),
              ),
              alignment: AlignmentDirectional.centerStart,
              child: AxiIconButton.ghost(
                iconData: Icons.arrow_back,
                semanticLabel: context.l10n.commonBack,
                tooltip: context.l10n.commonBack,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(child: message),
          ],
        ),
      ),
    );
  }
}

class _MeetingDetailsHeader extends StatelessWidget {
  const _MeetingDetailsHeader({required this.meeting, this.showBack = false});

  final MeetingDetails meeting;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final String? meetingTitle = meeting.title?.trim();
    final String title = meetingTitle == null || meetingTitle.isEmpty
        ? context.l10n.meetingUntitledTitle
        : meetingTitle;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        showBack ? context.spacing.s : context.spacing.m,
        context.spacing.s,
        context.spacing.m,
        context.spacing.s,
      ),
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: Row(
        children: [
          if (showBack) ...[
            AxiIconButton.ghost(
              iconData: Icons.arrow_back,
              semanticLabel: context.l10n.commonBack,
              tooltip: context.l10n.commonBack,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            SizedBox(width: context.spacing.xxs),
          ],
          Expanded(
            child: AxiSelectionArea(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.designMode.isRefined
                    ? context.textTheme.pageTitle
                    : context.pageTitleTextStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MeetingEditButton extends StatelessWidget {
  const _MeetingEditButton({required this.meeting});

  final MeetingDetails meeting;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, bool>(
      selector: (state) => state.canSendFromAccount(meeting.key.deltaAccountId),
      builder: (context, canSendFromAccount) {
        return AxiIconButton.ghost(
          iconData: Icons.edit_outlined,
          semanticLabel: context.l10n.meetingEditAction,
          tooltip: context.l10n.meetingEditAction,
          onPressed: canSendFromAccount
              ? () => showMeetingEditorPage(
                  context,
                  seed: MeetingEditorSeed.fromMeeting(details: meeting),
                  locate: context.read,
                )
              : null,
        );
      },
    );
  }
}

class _MeetingCancelMenu extends StatefulWidget {
  const _MeetingCancelMenu({super.key, required this.meeting});

  final MeetingDetails meeting;

  @override
  State<_MeetingCancelMenu> createState() => _MeetingCancelMenuState();
}

class _MeetingCancelMenuState extends State<_MeetingCancelMenu> {
  final _menu = AxiPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final meeting = widget.meeting;
    return BlocSelector<MeetingBloc, MeetingState, ({bool canSend, bool busy})>(
      selector: (state) {
        final action = state.actionFor(meeting.key.value);
        return (
          canSend: state.canSendFromAccount(meeting.key.deltaAccountId),
          busy:
              action?.kind == MeetingActionKind.cancellation &&
              action?.status.isSending == true,
        );
      },
      builder: (context, status) => AxiPopover(
        controller: _menu,
        padding: EdgeInsets.zero,
        decoration: ShadDecoration.none,
        shadows: const [],
        popover: (_) => AxiMenu(
          actions: [
            AxiMenuAction(
              key: MeetingActionKind.cancellation,
              label: l10n.meetingCancelAction,
              destructive: true,
              enabled: status.canSend && !status.busy,
              onPressed: () => showMeetingCancellationSheet(context, meeting),
            ),
          ],
        ),
        child: AxiIconButton.ghost(
          iconData: Icons.more_horiz,
          semanticLabel: l10n.commonMoreOptions,
          tooltip: l10n.commonMoreOptions,
          loading: status.busy,
          onPressed: status.canSend && !status.busy ? _menu.toggle : null,
        ),
      ),
    );
  }
}

String _meetingLifecycleLabel(
  BuildContext context,
  MeetingLifecycle lifecycle,
) {
  return switch (lifecycle) {
    MeetingLifecycle.draft => context.l10n.meetingStatusDraft,
    MeetingLifecycle.scheduled => context.l10n.meetingStatusScheduled,
    MeetingLifecycle.needsAction => context.l10n.meetingStatusNeedsAction,
    MeetingLifecycle.accepted => context.l10n.meetingStatusAccepted,
    MeetingLifecycle.tentative => context.l10n.meetingStatusTentative,
    MeetingLifecycle.declined => context.l10n.meetingStatusDeclined,
    MeetingLifecycle.cancelled => context.l10n.meetingStatusCancelled,
    MeetingLifecycle.invalid => context.l10n.meetingStatusInvalid,
  };
}
