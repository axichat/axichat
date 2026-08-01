// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ConnectionStatusIndicators extends StatelessWidget {
  const ConnectionStatusIndicators({
    super.key,
    required this.xmppState,
    required this.emailState,
    required this.emailEnabled,
    this.compact = false,
    this.networkUnavailable = false,
    this.showTransportLabels = false,
  });

  final ConnectionState xmppState;
  final EmailSyncState emailState;
  final bool emailEnabled;
  final bool compact;
  final bool networkUnavailable;
  final bool showTransportLabels;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final animationDuration = context.watch<SettingsCubit>().animationDuration;
    final chatStatus = _chatStatusData(l10n);
    final emailStatus = _emailStatusData(l10n);
    final interStatusSpacing =
        chatStatus.showsText(showTransportLabels) ||
            emailStatus.showsText(showTransportLabels)
        ? spacing.m
        : spacing.s + spacing.xs;
    if (compact) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: sizing.statusIndicatorMinHeight),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _CapabilityStatus(
              data: chatStatus,
              animationDuration: animationDuration,
              showTransportLabel: showTransportLabels,
            ),
            AnimatedContainer(
              key: const ValueKey<String>(
                'connection-status-inter-capability-gap',
              ),
              duration: animationDuration,
              curve: Curves.easeInOutCubic,
              width: interStatusSpacing,
            ),
            _CapabilityStatus(
              data: emailStatus,
              animationDuration: animationDuration,
              showTransportLabel: showTransportLabels,
            ),
          ],
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      duration: animationDuration,
      curve: Curves.easeInOutCubic,
      tween: Tween<double>(begin: interStatusSpacing, end: interStatusSpacing),
      builder: (context, spacingBetweenStatuses, _) => Wrap(
        key: const ValueKey<String>('connection-status-wrap'),
        alignment: WrapAlignment.start,
        runAlignment: WrapAlignment.start,
        spacing: spacingBetweenStatuses,
        runSpacing: spacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _CapabilityStatus(
            data: chatStatus,
            animationDuration: animationDuration,
            showTransportLabel: showTransportLabels,
          ),
          _CapabilityStatus(
            data: emailStatus,
            animationDuration: animationDuration,
            showTransportLabel: showTransportLabels,
          ),
        ],
      ),
    );
  }

  _CapabilityStatusData _chatStatusData(AppLocalizations l10n) {
    final level = networkUnavailable
        ? _CapabilityLevel.offline
        : switch (xmppState) {
            ConnectionState.connected => _CapabilityLevel.ready,
            ConnectionState.connecting => _CapabilityLevel.syncing,
            ConnectionState.error => _CapabilityLevel.error,
            _ => _CapabilityLevel.offline,
          };
    return _CapabilityStatusData(
      icon: LucideIcons.messageCircle600,
      label: l10n.sessionCapabilityChat,
      status: _chatStatusLabel(l10n),
      level: level,
    );
  }

  _CapabilityStatusData _emailStatusData(AppLocalizations l10n) {
    final level = _emailLevel();
    return _CapabilityStatusData(
      icon: LucideIcons.mail600,
      label: l10n.sessionCapabilityEmail,
      status: _emailStatusLabel(l10n),
      level: level,
    );
  }

  _CapabilityLevel _emailLevel() {
    if (!emailEnabled) return _CapabilityLevel.disabled;
    if (networkUnavailable) return _CapabilityLevel.offline;
    return switch (emailState.status) {
      EmailSyncStatus.ready => _CapabilityLevel.ready,
      EmailSyncStatus.recovering => _CapabilityLevel.syncing,
      EmailSyncStatus.offline => _CapabilityLevel.offline,
      EmailSyncStatus.error => _CapabilityLevel.error,
    };
  }

  String _chatStatusLabel(AppLocalizations l10n) {
    if (networkUnavailable) return l10n.sessionCapabilityStatusOffline;
    switch (xmppState) {
      case ConnectionState.connected:
        return l10n.sessionCapabilityStatusConnected;
      case ConnectionState.connecting:
        return l10n.sessionCapabilityStatusConnecting;
      case ConnectionState.error:
        return l10n.sessionCapabilityStatusError;
      default:
        return l10n.sessionCapabilityStatusOffline;
    }
  }

  String _emailStatusLabel(AppLocalizations l10n) {
    if (!emailEnabled) return l10n.sessionCapabilityStatusOff;
    if (networkUnavailable) return l10n.sessionCapabilityStatusOffline;
    switch (emailState.status) {
      case EmailSyncStatus.ready:
        return l10n.sessionCapabilityStatusConnected;
      case EmailSyncStatus.recovering:
        return l10n.sessionCapabilityStatusSyncing;
      case EmailSyncStatus.offline:
        return l10n.sessionCapabilityStatusOffline;
      case EmailSyncStatus.error:
        return l10n.sessionCapabilityStatusError;
    }
  }
}

class _CapabilityStatusData {
  const _CapabilityStatusData({
    required this.icon,
    required this.label,
    required this.status,
    required this.level,
  });

  final IconData icon;
  final String label;
  final String status;
  final _CapabilityLevel level;

  bool get showsStatus => level != _CapabilityLevel.ready;

  bool showsText(bool showTransportLabel) => showTransportLabel || showsStatus;

  String get semanticsLabel => '$label $status';
}

class _CapabilityStatus extends StatelessWidget {
  const _CapabilityStatus({
    required this.data,
    required this.animationDuration,
    required this.showTransportLabel,
  });

  final _CapabilityStatusData data;
  final Duration animationDuration;
  final bool showTransportLabel;

  @override
  Widget build(BuildContext context) {
    final fill = _fillForLevel(data.level, context.colorScheme);
    return Semantics(
      container: true,
      label: data.semanticsLabel,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _StatusDot(
              color: fill,
              icon: data.icon,
              pulsing:
                  data.level == _CapabilityLevel.ready &&
                  animationDuration != Duration.zero,
              transitionDuration: animationDuration,
              pulseDuration: context.motion.statusPulseDuration,
              pulsePauseDuration: context.motion.statusPulsePauseDuration,
              haloOpacity: context.motion.statusPulseHaloOpacity,
              maxScale: context.motion.statusPulseMaxScale,
            ),
            AnimatedSwitcher(
              duration: animationDuration,
              reverseDuration: animationDuration,
              switchInCurve: Curves.easeInOutCubic,
              switchOutCurve: Curves.easeInOutCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [...previousChildren, ?currentChild],
              ),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  axis: Axis.horizontal,
                  alignment: AlignmentDirectional.centerStart,
                  sizeFactor: animation,
                  child: child,
                ),
              ),
              child: data.showsText(showTransportLabel)
                  ? _CapabilityStatusText(
                      key: ValueKey<(bool, String, String)>((
                        showTransportLabel,
                        showTransportLabel ? data.label : '',
                        data.showsStatus ? data.status : '',
                      )),
                      data: data,
                      showTransportLabel: showTransportLabel,
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('connection-status-text-hidden'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapabilityStatusText extends StatelessWidget {
  const _CapabilityStatusText({
    super.key,
    required this.data,
    required this.showTransportLabel,
  });

  final _CapabilityStatusData data;
  final bool showTransportLabel;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing.xxs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: spacing.xs),
          if (showTransportLabel)
            Text(
              data.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.small.strong,
            ),
          if (showTransportLabel && data.showsStatus)
            SizedBox(width: spacing.xxs),
          if (data.showsStatus)
            Text(
              data.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.small.strong.copyWith(
                color: _statusTextColorForLevel(
                  data.level,
                  context.colorScheme,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatefulWidget {
  const _StatusDot({
    required this.color,
    required this.icon,
    required this.pulsing,
    required this.transitionDuration,
    required this.pulseDuration,
    required this.pulsePauseDuration,
    required this.haloOpacity,
    required this.maxScale,
  });

  final Color color;
  final IconData icon;
  final bool pulsing;
  final Duration transitionDuration;
  final Duration pulseDuration;
  final Duration pulsePauseDuration;
  final double haloOpacity;
  final double maxScale;

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.pulseDuration + widget.pulsePauseDuration,
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulseDuration != widget.pulseDuration ||
        oldWidget.pulsePauseDuration != widget.pulsePauseDuration) {
      _controller.duration = widget.pulseDuration + widget.pulsePauseDuration;
    }
    if (oldWidget.pulsing != widget.pulsing ||
        oldWidget.pulseDuration != widget.pulseDuration ||
        oldWidget.pulsePauseDuration != widget.pulsePauseDuration) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.pulsing) {
      _controller.repeat();
      return;
    }
    _controller
      ..stop()
      ..value = 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final colors = context.colorScheme;
    final iconColor =
        ThemeData.estimateBrightnessForColor(colors.background) ==
            Brightness.dark
        ? colors.background
        : colors.foreground;
    return SizedBox.square(
      dimension: sizing.statusDotPulseExtent,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final totalMicroseconds =
              widget.pulseDuration.inMicroseconds +
              widget.pulsePauseDuration.inMicroseconds;
          final activeFraction =
              widget.pulseDuration.inMicroseconds / totalMicroseconds;
          final progress = Curves.easeOut.transform(
            (_controller.value / activeFraction).clamp(0.0, 1.0),
          );
          final haloOpacity =
              widget.pulsing && _controller.value <= activeFraction
              ? widget.haloOpacity * (1 - progress)
              : 0.0;
          final haloScale = 1 + ((widget.maxScale - 1) * progress);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: haloOpacity,
                child: Transform.scale(
                  scale: haloScale,
                  child: SizedBox.square(
                    dimension: sizing.statusDotSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedContainer(
                duration: widget.transitionDuration,
                curve: Curves.easeInOutCubic,
                width: sizing.statusDotSize,
                height: sizing.statusDotSize,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  widget.icon,
                  size: sizing.statusDotIconSize,
                  color: iconColor,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _CapabilityLevel { ready, syncing, offline, error, disabled }

Color _fillForLevel(_CapabilityLevel level, ShadColorScheme colors) {
  switch (level) {
    case _CapabilityLevel.ready:
      return colors.green;
    case _CapabilityLevel.syncing:
      return colors.yellow;
    case _CapabilityLevel.offline:
    case _CapabilityLevel.error:
      return colors.red;
    case _CapabilityLevel.disabled:
      return colors.mutedForeground;
  }
}

Color _statusTextColorForLevel(_CapabilityLevel level, ShadColorScheme colors) {
  switch (level) {
    case _CapabilityLevel.ready:
      return colors.green;
    case _CapabilityLevel.syncing:
      return colors.warning;
    case _CapabilityLevel.offline:
    case _CapabilityLevel.disabled:
      return colors.mutedForeground;
    case _CapabilityLevel.error:
      return colors.destructive;
  }
}
