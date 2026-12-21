// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/home/view/home_screen.dart' show HomeShell;
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void showMeetingsPage(BuildContext context) =>
    const MeetingsRoute().go(context);

class MeetingsPage extends StatelessWidget {
  const MeetingsPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sizing = context.sizing;
        final inline =
            constraints.maxWidth >=
            MediaQuery.textScalerOf(context).scale(
              sizing.desktopPrimaryPaneMinWidth +
                  sizing.desktopSecondaryPaneMinWidth,
            );
        final compact =
            !inline &&
            EnvScope.maybeOf(context)?.isDesktopPlatform == true &&
            constraints.maxWidth < _headerWidth(context);
        final addMeeting = BlocSelector<MeetingBloc, MeetingState, bool>(
          selector: (state) => state.canCreateMeeting,
          builder: (_, canCreateMeeting) =>
              BlocSelector<CalendarBloc, CalendarState, CalendarCollection?>(
                selector: (state) => state.model.collection,
                builder: (_, collection) => _NewMeetingButton(
                  collection: collection,
                  enabled: canCreateMeeting,
                  compact: compact,
                ),
              ),
        );
        return BlocBuilder<MeetingBloc, MeetingState>(
          buildWhen: (previous, current) =>
              previous.startup != current.startup ||
              previous.requests != current.requests ||
              previous.upcoming != current.upcoming ||
              previous.history != current.history,
          builder: (_, state) => _MeetingsView(
            showBack: showBack,
            action: addMeeting,
            inline: inline,
            ready: state.startup == MeetingStartup.ready,
            requests: state.requests,
            upcoming: state.upcoming,
            history: state.history,
          ),
        );
      },
    );
  }

  double _headerWidth(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final l10n = context.l10n;
    double measure(String label, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    ).ceilToDouble();

    return spacing.m * 2 +
        (showBack ? sizing.iconButtonTapTarget + spacing.s : 0) +
        measure(l10n.meetingsTitle, context.textTheme.pageTitle) +
        spacing.s +
        measure(l10n.meetingsNewAction, context.textTheme.compactButtonLabel) +
        sizing.iconButtonIconSize +
        AxiButtonSize.sm.padding(spacing).horizontal +
        spacing.xs * 3;
  }
}

enum _MeetingsTab { requests, upcoming, history }

class _MeetingsView extends StatefulWidget {
  const _MeetingsView({
    required this.showBack,
    required this.action,
    required this.inline,
    required this.ready,
    required this.requests,
    required this.upcoming,
    required this.history,
  });

  final bool showBack;
  final Widget action;
  final bool inline;
  final bool ready;
  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;

  @override
  State<_MeetingsView> createState() => _MeetingsViewState();
}

class _MeetingsViewState extends State<_MeetingsView>
    with TickerProviderStateMixin {
  TabController? _tabController;
  _MeetingsTab _activeTab = _MeetingsTab.requests;
  final _selectedKeys = <_MeetingsTab, String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = context.reducePlatformMotion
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
  void didUpdateWidget(covariant _MeetingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selectedKeys.removeWhere(
      (tab, key) =>
          !_entriesFor(tab).any((meeting) => meeting.key.value == key),
    );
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
    final split =
        widget.inline && MediaQuery.sizeOf(context).width >= smallScreen;
    final selected = widget.ready && !split ? _selectedKeys[_activeTab] : null;
    final createInHeader =
        widget.inline || EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final tabs = AxiContentTabBar(
      alignment: widget.inline ? TabAlignment.start : TabAlignment.fill,
      controller: _tabController,
      selectedIndex: _activeTab.index,
      labels: [
        context.l10n.meetingsRequestsTab,
        context.l10n.meetingsUpcomingTab,
        context.l10n.meetingsHistoryTab,
      ],
      badgeCounts: [widget.requests.length],
    );
    final list = Scaffold(
      backgroundColor: context.colorScheme.background,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButton:
          createInHeader || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : widget.action,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            MeetingsHeader(
              showBack: widget.showBack,
              action: createInHeader ? widget.action : null,
              tabs: widget.ready && widget.inline ? tabs : null,
            ),
            if (widget.ready && !widget.inline) tabs,
            Expanded(
              child: !widget.ready
                  ? Center(
                      child: AxiProgressIndicator(
                        semanticsLabel: context.l10n.meetingsTitle,
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        for (final tab in _MeetingsTab.values)
                          _MeetingsTabContent(
                            key: PageStorageKey(tab),
                            split: split,
                            entries: _entriesFor(tab),
                            emptyLabel: _emptyLabel(context, tab),
                            selectedMeetingKey: _selectedKeys[tab],
                            onSelected: (meeting) => setState(
                              () => _selectedKeys[tab] = meeting.key.value,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
    if (split) return list;
    return AxiSurfacePopScope(
      canPop: selected == null,
      onBlockedPop: _closeMeeting,
      child: AxiAdaptiveLayout(
        allowSplitView: false,
        invertPriority: true,
        showSecondary: selected != null,
        onCompactSecondaryDismiss: () {
          _closeMeeting();
          return true;
        },
        primaryChild: list,
        secondaryPaneIdentity: selected,
        secondaryChild: selected == null
            ? const SizedBox.shrink()
            : KeyedSubtree(
                key: PageStorageKey(_activeTab),
                child: MeetingDetailsPage(
                  key: PageStorageKey<String>(selected),
                  meetingKey: selected,
                  onBack: _closeMeeting,
                ),
              ),
      ),
    );
  }

  void _closeMeeting() => setState(() => _selectedKeys.remove(_activeTab));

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
}

class MeetingsHeader extends StatelessWidget {
  const MeetingsHeader({
    super.key,
    required this.showBack,
    this.action,
    this.tabs,
  });

  final Widget? tabs;

  final Widget? action;

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final title = AxiSelectionArea(
      child: Text(
        context.l10n.meetingsTitle,
        style: context.textTheme.pageTitle,
        maxLines: desktop ? 1 : null,
        overflow: desktop ? TextOverflow.ellipsis : null,
      ),
    );
    return Container(
      constraints: BoxConstraints(minHeight: context.sizing.appBarHeight),
      padding: ResponsiveHelper.usesMobileControls(context)
          ? EdgeInsets.symmetric(horizontal: spacing.m, vertical: spacing.s)
          : EdgeInsets.symmetric(horizontal: spacing.m),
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
          if (tabs case final strip?) ...[
            title,
            SizedBox(width: spacing.m),
            Expanded(child: strip),
            SizedBox(width: spacing.m),
          ] else
            Expanded(child: title),
          ?action,
        ],
      ),
    );
  }
}

class _NewMeetingButton extends StatelessWidget {
  const _NewMeetingButton({
    required this.collection,
    required this.enabled,
    required this.compact,
  });

  final bool compact;

  final CalendarCollection? collection;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final zone = context.displayTimeZone;
    final label = context.l10n.meetingsNewAction;
    final VoidCallback? onPressed = enabled
        ? () => showMeetingEditorPage(
            context,
            seed: MeetingEditorSeed(
              collection: collection,
              prefilledTimeZone: zone.id,
              prefilledStart: zone.followsDevice ? null : DateTime.timestamp(),
            ),
            locate: context.read,
          )
        : null;
    if (compact) {
      return AxiButton.primary(
        leading: const Icon(Icons.add),
        tooltip: label,
        semanticLabel: label,
        onPressed: onPressed,
      );
    }
    return AxiFab(
      text: label,
      tooltip: label,
      iconData: Icons.add,
      onPressed: onPressed,
    );
  }
}

class _MeetingsTabContent extends StatelessWidget {
  const _MeetingsTabContent({
    super.key,
    required this.split,
    required this.entries,
    required this.emptyLabel,
    required this.selectedMeetingKey,
    required this.onSelected,
  });

  final bool split;
  final List<MeetingDetails> entries;
  final String emptyLabel;
  final String? selectedMeetingKey;
  final ValueChanged<MeetingDetails> onSelected;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: .all(context.spacing.l),
          child: Text(emptyLabel, style: context.textTheme.muted),
        ),
      );
    }
    if (!split) {
      return _MeetingsList(
        split: false,
        entries: entries,
        selectedMeetingKey: null,
        onSelected: onSelected,
      );
    }
    final selected = selectedMeetingKey == null
        ? entries.first.key.value
        : selectedMeetingKey!;
    return AxiAdaptiveLayout(
      primaryFraction: calendarSidebarWidthDefaultFraction,
      primaryChild: _MeetingsList(
        split: true,
        entries: entries,
        selectedMeetingKey: selected,
        onSelected: onSelected,
      ),
      secondaryChild: MeetingDetailsPage(
        key: PageStorageKey<String>(selected),
        meetingKey: selected,
        embedded: true,
      ),
    );
  }
}

class _MeetingsList extends StatelessWidget {
  const _MeetingsList({
    required this.split,
    required this.entries,
    required this.selectedMeetingKey,
    required this.onSelected,
  });

  final bool split;
  final List<MeetingDetails> entries;
  final String? selectedMeetingKey;
  final ValueChanged<MeetingDetails> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: .all(context.spacing.m),
      children: [
        for (final MeetingDetails entry in entries) ...[
          _MeetingListEntry(
            split: split,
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

class _MeetingListEntry extends StatelessWidget {
  const _MeetingListEntry({
    required this.split,
    required this.meeting,
    required this.selected,
    required this.onPressed,
  });

  final bool split;
  final MeetingDetails meeting;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final meetingTitle = meeting.title?.trim();
    final zone = context.displayTimeZone;
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({DateTime? start, bool hasEnded})
    >(
      selector: (state) => (
        start: state.presentationStartFor(meeting),
        hasEnded: state.endedMeetingKeys.contains(meeting.key.value),
      ),
      builder: (context, presentation) {
        final title = meetingTitle == null || meetingTitle.isEmpty
            ? context.l10n.meetingUntitledTitle
            : meetingTitle;
        final start = presentation.start;
        final String? dateLabel;
        if (start == null) {
          dateLabel = null;
        } else if (meeting.isAllDay) {
          dateLabel = TimeFormatter.formatFriendlyDate(start);
        } else if (meeting.scheduling?.sourceStart?.isFloating == true) {
          dateLabel = TimeFormatter.formatFriendlyDateTime(context.l10n, start);
        } else {
          final displayed = zone.display(start);
          dateLabel =
              '${TimeFormatter.formatFriendlyDateTime(context.l10n, displayed)} ${displayed.timeZoneName}';
        }
        final showLifecycle = meeting.lifecycle.showWithSchedule(
          hasEnded: presentation.hasEnded,
        );
        final statusLabels = [
          if (presentation.hasEnded) context.l10n.meetingStatusPast,
          if (showLifecycle) meetingStatusLabel(context, meeting.lifecycle),
        ];
        return AxiListButton(
          selected: selected,
          onPressed: onPressed,
          semanticLabel: [
            title,
            ?dateLabel,
            ...statusLabels,
            meeting.localAccountAddress,
          ].join('\n'),
          trailing: split
              ? null
              : Icon(
                  Icons.chevron_right,
                  size: context.sizing.menuItemIconSize,
                ),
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
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.sectionTitle,
                  ),
                ],
              ),
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  Column(
                    crossAxisAlignment: .start,
                    children: [
                      SizedBox(height: context.spacing.xxs),
                      Wrap(
                        spacing: context.spacing.s,
                        runSpacing: context.spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (dateLabel != null)
                            Text(
                              dateLabel,
                              style: context.textTheme.supporting,
                            ),
                          if (presentation.hasEnded)
                            Text(
                              context.l10n.meetingStatusPast,
                              style: context.textTheme.fieldLabel,
                            ),
                          if (showLifecycle)
                            MeetingStatusChip(lifecycle: meeting.lifecycle),
                        ],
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
        );
      },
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
  final content = MultiBlocProvider(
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
  );
  unawaited(
    HomeShell.pushMeetingDetails(
      context,
      axiHorizontalPageRoute<void>(
        platform: defaultTargetPlatform,
        builder: (_) => content,
      ),
    ),
  );
}

class MeetingDetailsPage extends StatelessWidget {
  const MeetingDetailsPage({
    super.key,
    required this.meetingKey,
    this.embedded = false,
    this.onBack,
    this.openedFromChat = false,
  });

  final String meetingKey;
  final bool embedded;
  final VoidCallback? onBack;
  final bool openedFromChat;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, MeetingDetails?>(
      selector: (state) => state.meetingForKey(meetingKey),
      builder: (context, selectedMeeting) {
        if (selectedMeeting == null) {
          return _MeetingUnavailable(embedded: embedded);
        }
        final card = MeetingActionCard(
          meetingDetails: selectedMeeting,
          detailsActions: selectedMeeting.canEdit || selectedMeeting.canCancel
              ? _MeetingDetailsActions(
                  key: ValueKey(selectedMeeting.key.value),
                  meeting: selectedMeeting,
                )
              : null,
          sourceAction: openedFromChat || selectedMeeting.requestSource != null
              ? _MeetingSourceAction(
                  source: selectedMeeting.requestSource,
                  openedFromChat: openedFromChat,
                )
              : null,
        );
        final body = LayoutBuilder(
          builder: (context, constraints) {
            final inset = EnvScope.maybeOf(context)?.isDesktopPlatform == true
                ? context.sizing.desktopColumnInset(constraints.maxWidth)
                : 0.0;
            return Column(
              crossAxisAlignment: .stretch,
              children: [
                _MeetingDetailsHeader(
                  inset: inset,
                  meeting: selectedMeeting,
                  onBack: embedded || onBack != null
                      ? onBack
                      : () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: ListView(
                    padding: .symmetric(
                      horizontal: inset + context.spacing.m,
                      vertical: context.spacing.m,
                    ),
                    children: [card],
                  ),
                ),
              ],
            );
          },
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
  const _MeetingDetailsActions({super.key, required this.meeting});

  final MeetingDetails meeting;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final zone = context.displayTimeZone;
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({bool canSend, bool cancelling, bool hasEnded})
    >(
      selector: (state) {
        final action = state.actionFor(meeting.key.value);
        return (
          hasEnded: state.endedMeetingKeys.contains(meeting.key.value),
          canSend: state.canSendFromAccount(meeting.key.deltaAccountId),
          cancelling:
              action?.kind == MeetingActionKind.cancellation &&
              action?.status.isSending == true,
        );
      },
      builder: (context, status) {
        if (status.hasEnded) {
          return AxiButton.ghost(
            size: AxiButtonSize.inline,
            minTapTargetHeight: context.sizing.compactControlTapTarget,
            foregroundColor: context.colorScheme.primary,
            leading: Icon(Icons.repeat, size: context.sizing.menuItemIconSize),
            onPressed: status.canSend
                ? () => _scheduleAgain(context, zone)
                : null,
            disabledReason: l10n.meetingExternalMailboxUnavailable(
              meeting.localAccountAddress,
            ),
            child: Text(l10n.meetingScheduleAgain),
          );
        }
        return Wrap(
          runSpacing: context.spacing.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: context.spacing.s,
          children: [
            if (meeting.canEdit)
              AxiButton.outline(
                minTapTargetHeight: context.sizing.iconButtonTapTarget,
                leading: Icon(
                  Icons.edit_outlined,
                  size: context.sizing.menuItemIconSize,
                ),
                semanticLabel: l10n.meetingEditAction,
                tooltip: l10n.meetingEditAction,
                onPressed: status.canSend
                    ? () => showMeetingEditorPage(
                        context,
                        seed: MeetingEditorSeed.fromMeeting(details: meeting),
                        locate: context.read,
                      )
                    : null,
                child: Text(l10n.chatActionEdit),
              ),
            if (meeting.canCancel)
              AxiButton.destructiveGhost(
                minTapTargetHeight: context.sizing.iconButtonTapTarget,
                leading: Icon(
                  Icons.event_busy_outlined,
                  size: context.sizing.menuItemIconSize,
                ),
                loading: status.cancelling,
                onPressed: status.canSend && !status.cancelling
                    ? () => showMeetingCancellationSheet(context, meeting)
                    : null,
                child: Text(l10n.meetingCancelAction),
              ),
          ],
        );
      },
    );
  }

  Future<void> _scheduleAgain(
    BuildContext context,
    DisplayTimeZone zone,
  ) async {
    final start = meeting.scheduling?.sourceStart;
    final now = DateTime.now();
    final wall = start == null
        ? null
        : const CalendarIcsCodec().schedulingWallTimeForSource(
            instant: now,
            source: start,
            collection: meeting.scheduling?.model?.collection,
          );
    final localNow = meeting.isAllDay
        ? zone.display(now)
        : wall?.wallTime ?? now;
    final today = DateUtils.dateOnly(localNow);
    final firstDate =
        meeting.isAllDay ||
            MeetingEditorSeed.scheduleAgain(meeting, today, after: now) == null
        ? today.addCalendarDays(1)
        : today;
    var month = DateTime(firstDate.year, firstDate.month);
    final seed = await showAdaptiveBottomSheet<MeetingEditorSeed>(
      context: context,
      showCloseButton: false,
      isScrollControlled: true,
      dialogMaxWidth: context.sizing.dialogMaxWidth,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setState) {
          void changeMonth(DateTime date) => setState(() => month = date);
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: .min,
              children: [
                CalendarDatePickerHeader(
                  label: DateFormat.yMMMM().format(month),
                  onPrevious: !month.isAfter(firstDate)
                      ? null
                      : () =>
                            changeMonth(DateTime(month.year, month.month - 1)),
                  onNext: () =>
                      changeMonth(DateTime(month.year, month.month + 1)),
                  onClose: () => Navigator.of(sheetContext).pop(),
                ),
                CalendarDatePickerGrid(
                  visibleMonth: month,
                  selectedDate: null,
                  initialDate: firstDate,
                  minDate: firstDate,
                  maxDate: null,
                  isDateWithinBounds: (date) => !date.isBefore(firstDate),
                  onVisibleMonthChanged: changeMonth,
                  onDaySelected: (date) {
                    final next = MeetingEditorSeed.scheduleAgain(
                      meeting,
                      date,
                      after: DateTime.now(),
                    );
                    if (next == null) {
                      FeedbackSystem.showError(
                        context,
                        context.l10n.meetingScheduleAgainInvalid,
                      );
                      return;
                    }
                    Navigator.of(sheetContext).pop(next);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
    if (seed == null || !context.mounted) return;
    showMeetingEditorPage(context, seed: seed, locate: context.read);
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
      if (!mounted || opened == ChatOpenResult.cancelled) return;
      if (opened == ChatOpenResult.unavailable) {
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
    return AxiButton.link(
      size: AxiButtonSize.sm,
      minTapTargetHeight: context.sizing.compactControlTapTarget,
      padding: EdgeInsetsDirectional.only(end: context.spacing.s),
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
        padding: .all(context.spacing.l),
        child: Text(
          context.l10n.meetingUnavailable,
          textAlign: .center,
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
          crossAxisAlignment: .stretch,
          children: [
            Container(
              padding: .symmetric(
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
  const _MeetingDetailsHeader({
    required this.meeting,
    required this.onBack,
    required this.inset,
  });

  final double inset;

  final MeetingDetails meeting;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final meetingTitle = meeting.title?.trim();
    final title = meetingTitle == null || meetingTitle.isEmpty
        ? context.l10n.meetingUntitledTitle
        : meetingTitle;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        inset + (onBack != null ? context.spacing.s : context.spacing.m),
        context.spacing.s,
        inset + context.spacing.m,
        context.spacing.s,
      ),
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: Row(
        children: [
          if (onBack != null) ...[
            AxiIconButton.ghost(
              iconData: Icons.arrow_back,
              semanticLabel: context.l10n.commonBack,
              tooltip: context.l10n.commonBack,
              onPressed: onBack,
            ),
            SizedBox(width: context.spacing.xxs),
          ],
          Expanded(
            child: AxiSelectionArea(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.pageTitle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
