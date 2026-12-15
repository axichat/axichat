// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:lucide_icons_flutter/lucide_icons_400.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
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
    this.iconsOnly = false,
  });

  final ConnectionState xmppState;
  final EmailSyncState emailState;
  final bool emailEnabled;
  final bool compact;
  final bool networkUnavailable;
  final bool showTransportLabels;
  final bool iconsOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final chatStatus = _chatStatusData(l10n, desktop: desktop);
    final emailStatus = _emailStatusData(l10n, desktop: desktop);
    final interStatusSpacing =
        chatStatus.showsText(showTransportLabels) ||
            emailStatus.showsText(showTransportLabels)
        ? spacing.m
        : spacing.s + spacing.xs;
    if (compact || iconsOnly) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: sizing.statusIndicatorMinHeight),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _CapabilityStatus(
              data: chatStatus,
              showTransportLabel: showTransportLabels,
              iconsOnly: iconsOnly,
            ),
            AnimatedContainer(
              key: const ValueKey<String>(
                'connection-status-inter-capability-gap',
              ),
              duration: baseAnimationDuration,
              curve: Curves.easeInOutCubic,
              width: interStatusSpacing,
            ),
            _CapabilityStatus(
              data: emailStatus,
              showTransportLabel: showTransportLabels,
              iconsOnly: iconsOnly,
            ),
          ],
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      duration: baseAnimationDuration,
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
            showTransportLabel: showTransportLabels,
          ),
          _CapabilityStatus(
            data: emailStatus,
            showTransportLabel: showTransportLabels,
          ),
        ],
      ),
    );
  }

  _CapabilityStatusData _chatStatusData(
    AppLocalizations l10n, {
    required bool desktop,
  }) {
    final level = networkUnavailable
        ? _CapabilityLevel.offline
        : switch (xmppState) {
            ConnectionState.connected => _CapabilityLevel.ready,
            ConnectionState.connecting => _CapabilityLevel.syncing,
            ConnectionState.error => _CapabilityLevel.error,
            _ => _CapabilityLevel.offline,
          };
    return _CapabilityStatusData(
      icon: desktop
          ? LucideIcons400.messageCircle
          : LucideIcons600.messageCircle,
      label: l10n.sessionCapabilityChat,
      status: _chatStatusLabel(l10n),
      level: level,
    );
  }

  _CapabilityStatusData _emailStatusData(
    AppLocalizations l10n, {
    required bool desktop,
  }) {
    final level = _emailLevel();
    return _CapabilityStatusData(
      icon: desktop ? LucideIcons400.mail : LucideIcons600.mail,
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
    required this.showTransportLabel,
    this.iconsOnly = false,
  });

  final _CapabilityStatusData data;
  final bool showTransportLabel;
  final bool iconsOnly;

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
            AxiTooltip(
              builder: (_) => Text(data.semanticsLabel),
              child: _StatusDot(
                color: fill,
                icon: data.icon,
                pulsing:
                    data.level == _CapabilityLevel.ready &&
                    !context.reduceOrnamentalMotion &&
                    AxiRouteVisibility.isCurrentOf(context),
                transitionDuration: baseAnimationDuration,
                pulseDuration: context.motion.statusPulseDuration,
                pulsePauseDuration: context.motion.statusPulsePauseDuration,
                haloOpacity: context.motion.statusPulseHaloOpacity,
                maxScale: context.motion.statusPulseMaxScale,
              ),
            ),
            if (!iconsOnly)
              Flexible(
                child: AnimatedSwitcher(
                  key: ValueKey(showTransportLabel),
                  duration: baseAnimationDuration,
                  reverseDuration: baseAnimationDuration,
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
                          key: ValueKey<String>(
                            'connection-status-text-hidden',
                          ),
                        ),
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
      padding: EdgeInsetsDirectional.only(
        start: spacing.xs,
        top: spacing.xxs,
        bottom: spacing.xxs,
      ),
      child: Wrap(
        spacing: spacing.s,
        runSpacing: spacing.xxs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showTransportLabel)
            Text(
              data.label,
              style: context.textTheme.small.strong,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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
    with SingleTickerProviderStateMixin, AxiVisibilityState<_StatusDot> {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.pulseDuration,
    value: 1,
  );
  Timer? _pulseTimer;

  @override
  void onAxiVisibilityChanged(bool visible) => _syncAnimation();

  @override
  void didUpdateWidget(covariant _StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulsing != widget.pulsing ||
        oldWidget.pulseDuration != widget.pulseDuration ||
        oldWidget.pulsePauseDuration != widget.pulsePauseDuration) {
      _controller.duration = widget.pulseDuration;
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    _pulseTimer?.cancel();
    _pulseTimer = null;
    if (widget.pulsing && isAxiVisible) {
      _controller.forward(from: 0);
      _pulseTimer = Timer.periodic(
        widget.pulseDuration + widget.pulsePauseDuration,
        (_) => _controller.forward(from: 0),
      );
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _pulseTimer?.cancel();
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
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, core) {
            final progress = Curves.easeOut.transform(_controller.value);
            final haloOpacity = widget.haloOpacity * (1 - progress);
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
                core!,
              ],
            );
          },
          child: AnimatedContainer(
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
        ),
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
