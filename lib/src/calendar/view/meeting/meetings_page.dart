// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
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

void showMeetingsPage(BuildContext context) {
  final locate = context.read;
  Navigator.of(context).push<void>(
    axiHorizontalPageRoute<void>(
      platform: defaultTargetPlatform,
      duration: baseAnimationDuration,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
          BlocProvider<CalendarBloc>.value(value: locate<CalendarBloc>()),
          BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
          BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
          BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
          BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
        ],
        child: const MeetingsPage(),
      ),
    ),
  );
}

class MeetingsPage extends StatefulWidget {
  const MeetingsPage({super.key});

  @override
  State<MeetingsPage> createState() => _MeetingsPageState();
}

class _MeetingsPageState extends State<MeetingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String? _selectedMeetingKey;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colorScheme.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _MeetingsHeader(),
            BlocBuilder<MeetingBloc, MeetingState>(
              buildWhen: (previous, current) =>
                  previous.pendingRequestCount != current.pendingRequestCount,
              builder: (context, state) => AxiTabBar(
                controller: _tabController,
                tabs: [
                  Tab(text: context.l10n.meetingsRequestsTab),
                  Tab(text: context.l10n.meetingsUpcomingTab),
                  Tab(text: context.l10n.meetingsHistoryTab),
                ],
                badges: [state.pendingRequestCount],
                padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
              ),
            ),
            Divider(height: context.borderSide.width),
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
                  return TabBarView(
                    controller: _tabController,
                    children: [
                      _MeetingsTab(
                        entries: state.requests,
                        emptyLabel: context.l10n.meetingRequestsEmpty,
                        selectedMeetingKey: _selectedMeetingKey,
                        onSelected: _selectMeeting,
                      ),
                      _MeetingsTab(
                        entries: state.upcoming,
                        emptyLabel: context.l10n.meetingsUpcomingEmpty,
                        selectedMeetingKey: _selectedMeetingKey,
                        onSelected: _selectMeeting,
                      ),
                      _MeetingsTab(
                        entries: state.history,
                        emptyLabel: context.l10n.meetingsHistoryEmpty,
                        selectedMeetingKey: _selectedMeetingKey,
                        onSelected: _selectMeeting,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectMeeting(MeetingDetails meeting) {
    if (ResponsiveHelper.isExpanded(context)) {
      setState(() => _selectedMeetingKey = meeting.record.key.value);
      return;
    }
    showMeetingDetailsPage(context, meeting: meeting);
  }
}

class _MeetingsHeader extends StatelessWidget {
  const _MeetingsHeader();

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
          AxiIconButton.ghost(
            iconData: Icons.arrow_back,
            tooltip: context.l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          SizedBox(width: context.spacing.s),
          Expanded(
            child: Text(
              context.l10n.meetingsTitle,
              style: context.textTheme.h3,
            ),
          ),
          SizedBox(width: context.spacing.s),
          BlocSelector<MeetingBloc, MeetingState, bool>(
            selector: (state) => state.schedulingEnabled,
            builder: (context, schedulingEnabled) =>
                BlocSelector<CalendarBloc, CalendarState, CalendarCollection?>(
                  selector: (state) => state.model.collection,
                  builder: (context, collection) => AxiButton.primary(
                    onPressed: schedulingEnabled
                        ? () => showMeetingEditorPage(
                            context,
                            seed: MeetingEditorSeed(collection: collection),
                            locate: context.read,
                          )
                        : null,
                    leading: Icon(
                      Icons.add,
                      size: context.sizing.menuItemIconSize,
                    ),
                    child: Text(context.l10n.meetingsNewAction),
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

class _MeetingsTab extends StatelessWidget {
  const _MeetingsTab({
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
        selectedMeetingKey: selectedMeetingKey,
        onSelected: onSelected,
      );
    }
    final selected = entries
        .where((entry) => entry.record.key.value == selectedMeetingKey)
        .firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: context.sizing.calendarSidebarMinWidth,
          child: _MeetingsList(
            entries: entries,
            selectedMeetingKey:
                selected?.record.key.value ?? entries.first.record.key.value,
            onSelected: onSelected,
          ),
        ),
        VerticalDivider(width: context.borderSide.width),
        Expanded(
          child: MeetingDetailsPage(
            meeting: selected ?? entries.first,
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
    return ListView.separated(
      padding: EdgeInsets.all(context.spacing.m),
      itemCount: entries.length,
      separatorBuilder: (_, _) => SizedBox(height: context.spacing.xs),
      itemBuilder: (context, index) {
        final entry = entries[index];
        return _MeetingListEntry(
          meeting: entry,
          selected: entry.record.key.value == selectedMeetingKey,
          onPressed: () => onSelected(entry),
        );
      },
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
    return BlocSelector<MeetingBloc, MeetingState, DateTime?>(
      selector: (state) => state.presentationStartFor(meeting),
      builder: (context, start) => AxiListButton(
        selected: selected,
        onPressed: onPressed,
        leading: Icon(
          Icons.groups_outlined,
          size: context.sizing.menuItemIconSize,
        ),
        trailing: Icon(
          Icons.chevron_right,
          size: context.sizing.menuItemIconSize,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              meeting.title ?? meeting.record.key.uid,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.label,
            ),
            SizedBox(height: context.spacing.xxs),
            Text(
              start == null
                  ? _meetingLifecycleLabel(context, meeting.record.lifecycle)
                  : TimeFormatter.formatFriendlyDateTime(context.l10n, start),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.small,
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
}) {
  final locate = context.read;
  Navigator.of(context).push<void>(
    axiHorizontalPageRoute<void>(
      platform: defaultTargetPlatform,
      duration: baseAnimationDuration,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
          BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
          BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
          BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
          BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
        ],
        child: MeetingDetailsPage(meeting: meeting),
      ),
    ),
  );
}

class MeetingDetailsPage extends StatelessWidget {
  const MeetingDetailsPage({
    super.key,
    required this.meeting,
    this.embedded = false,
  });

  final MeetingDetails meeting;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, MeetingDetails?>(
      selector: (state) => state.meetingForKey(meeting.record.key.value),
      builder: (context, selectedMeeting) {
        final MeetingDetails currentMeeting = selectedMeeting ?? meeting;
        final Widget content = ListView(
          padding: EdgeInsets.all(context.spacing.m),
          children: [
            if (currentMeeting.canEdit) ...[
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _MeetingEditButton(meeting: currentMeeting),
              ),
              SizedBox(height: context.spacing.m),
            ],
            MeetingActionCard(meetingDetails: currentMeeting),
          ],
        );
        if (embedded) {
          return content;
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
                  child: Row(
                    children: [
                      AxiIconButton.ghost(
                        iconData: Icons.arrow_back,
                        tooltip: context.l10n.commonBack,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      SizedBox(width: context.spacing.s),
                      Expanded(
                        child: Text(
                          context.l10n.meetingDetailsTitle,
                          style: context.textTheme.h3,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MeetingEditButton extends StatelessWidget {
  const _MeetingEditButton({required this.meeting});

  final MeetingDetails meeting;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, bool>(
      selector: (state) => state.schedulingEnabled,
      builder: (context, schedulingEnabled) => AxiButton.outline(
        onPressed: schedulingEnabled
            ? () => showMeetingEditorPage(
                context,
                seed: MeetingEditorSeed.fromMeeting(
                  details: meeting,
                  collection: null,
                ),
                locate: context.read,
              )
            : null,
        leading: Icon(
          Icons.edit_outlined,
          size: context.sizing.menuItemIconSize,
        ),
        child: Text(context.l10n.meetingEditAction),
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
