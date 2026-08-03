// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/service_advisory/bloc/service_advisory_cubit.dart';
import 'package:axichat/src/service_advisory/service_advisory_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class ServiceAdvisoryNotice extends StatelessWidget {
  const ServiceAdvisoryNotice.login({super.key})
    : _placement = ServiceAdvisoryPlacement.login;

  const ServiceAdvisoryNotice.app({super.key})
    : _placement = ServiceAdvisoryPlacement.app;

  final ServiceAdvisoryPlacement _placement;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceAdvisoryCubit, ServiceAdvisoryState>(
      builder: (context, state) {
        if (state.placement != _placement ||
            state.presentedAdvisories.isEmpty) {
          return const SizedBox.shrink();
        }
        return _ServiceAdvisorySurface(
          advisories: state.presentedAdvisories,
          placement: _placement,
        );
      },
    );
  }
}

class ServiceAdvisoryAppFrame extends StatelessWidget {
  const ServiceAdvisoryAppFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceAdvisoryCubit, ServiceAdvisoryState>(
      builder: (context, state) {
        final hasAdvisory =
            state.placement == ServiceAdvisoryPlacement.app &&
            state.presentedAdvisories.isNotEmpty;
        return LayoutBuilder(
          builder: (context, constraints) {
            final sizing = context.sizing;
            final maxAdvisoryHeight = constraints.hasBoundedHeight
                ? math.min(sizing.menuMaxHeight, constraints.maxHeight)
                : sizing.menuMaxHeight;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                hasAdvisory
                    ? ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: maxAdvisoryHeight,
                        ),
                        child: const SafeArea(
                          bottom: false,
                          child: ServiceAdvisoryNotice.app(),
                        ),
                      )
                    : const SizedBox.shrink(),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: hasAdvisory,
                    child: child,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ServiceAdvisorySurface extends StatelessWidget {
  const _ServiceAdvisorySurface({
    required this.advisories,
    required this.placement,
  });

  final List<ServiceAdvisoryPresentation> advisories;
  final ServiceAdvisoryPlacement placement;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final hasDowntime = advisories.any(
      (presentation) =>
          presentation.advisory.severity == ServiceAdvisorySeverity.downtime,
    );
    final backgroundColor = placement == ServiceAdvisoryPlacement.app
        ? colors.muted
        : colors.card;
    final accentColor = hasDowntime ? colors.destructive : colors.warning;
    final content = Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.all(spacing.s),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              LucideIcons.triangleAlert,
              size: context.sizing.iconButtonIconSize,
              color: accentColor,
            ),
            SizedBox(width: spacing.s),
            Expanded(child: _ServiceAdvisoryBody(advisories: advisories)),
            SizedBox(width: spacing.xs),
            AxiIconButton.ghost(
              key: const ValueKey<String>('service-advisory-dismiss'),
              iconData: LucideIcons.x,
              tooltip: context.l10n.serviceAdvisoryDismiss,
              semanticLabel: context.l10n.serviceAdvisoryDismiss,
              onPressed: context.read<ServiceAdvisoryCubit>().dismiss,
            ),
          ],
        ),
      ),
    );
    if (placement == ServiceAdvisoryPlacement.app) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border(bottom: context.borderSide),
        ),
        child: SingleChildScrollView(child: content),
      );
    }
    return AxiModalSurface(
      backgroundColor: backgroundColor,
      borderColor: accentColor,
      child: content,
    );
  }
}

class _ServiceAdvisoryBody extends StatelessWidget {
  const _ServiceAdvisoryBody({required this.advisories});

  final List<ServiceAdvisoryPresentation> advisories;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < advisories.length; index++) ...[
          if (index > 0) SizedBox(height: context.spacing.s),
          _ServiceAdvisoryDetails(presentation: advisories[index]),
        ],
        SizedBox(height: context.spacing.xs),
        const _ServiceStatusButton(),
      ],
    );
  }
}

class _ServiceAdvisoryDetails extends StatelessWidget {
  const _ServiceAdvisoryDetails({required this.presentation});

  final ServiceAdvisoryPresentation presentation;

  @override
  Widget build(BuildContext context) {
    final advisory = presentation.advisory;
    final fallbackTitle = switch (advisory.kind) {
      ServiceAdvisoryKind.incident => context.l10n.serviceAdvisoryIncidentTitle,
      ServiceAdvisoryKind.maintenance =>
        context.l10n.serviceAdvisoryMaintenanceTitle,
    };
    final kindLabel = switch (advisory.kind) {
      ServiceAdvisoryKind.incident => context.l10n.serviceAdvisoryIncidentLabel,
      ServiceAdvisoryKind.maintenance =>
        context.l10n.serviceAdvisoryMaintenanceLabel,
    };
    final timing = presentation.resolveTiming(context);
    final update = advisory.latestUpdate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(advisory.title ?? fallbackTitle, style: context.textTheme.small),
        Text(
          context.l10n.serviceAdvisoryKindTiming(kindLabel, timing),
          style: context.textTheme.small,
        ),
        if (update?.message case final String message) ...[
          SizedBox(height: context.spacing.xs),
          Text(message, style: context.textTheme.small),
        ],
        if (update != null)
          Text(
            context.l10n.serviceAdvisoryUpdated(
              _formatServiceAdvisoryTime(context, update.publishedAt),
            ),
            style: context.textTheme.small,
          ),
      ],
    );
  }
}

extension on ServiceAdvisoryPresentation {
  String resolveTiming(BuildContext context) {
    final advisory = this.advisory;
    final startsAt = _formatServiceAdvisoryTime(context, advisory.startsAt);
    final endsAt = advisory.endsAt;
    if (phase == ServiceAdvisoryPhase.scheduled) {
      return context.l10n.serviceAdvisoryScheduledFor(startsAt);
    }
    if (endsAt != null) {
      return context.l10n.serviceAdvisoryActiveUntil(
        _formatServiceAdvisoryTime(context, endsAt),
      );
    }
    return context.l10n.serviceAdvisoryActiveSince(startsAt);
  }
}

class _ServiceStatusButton extends StatefulWidget {
  const _ServiceStatusButton();

  @override
  State<_ServiceStatusButton> createState() => _ServiceStatusButtonState();
}

class _ServiceStatusButtonState extends State<_ServiceStatusButton> {
  bool _opening = false;

  Future<void> _open() async {
    setState(() {
      _opening = true;
    });
    try {
      final launched = await launchUrl(
        Uri.parse(statusUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.chatUnableToOpenHost('status.axi.chat'),
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _opening = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AxiButton.link(
      size: AxiButtonSize.sm,
      onPressed: _opening ? null : _open,
      child: Text(context.l10n.serviceAdvisoryViewStatus),
    );
  }
}

String _formatServiceAdvisoryTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final material = MaterialLocalizations.of(context);
  final date = material.formatMediumDate(local);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return context.l10n.commonDateTimeLabel(date, time);
}
