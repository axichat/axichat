// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

const double _feedbackProgressCornerRadius = 999.0;

class FeedbackMessage {
  final String? title;
  final String message;
  final FeedbackTone tone;
  final Duration? duration;
  final VoidCallback? onTap;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? action;

  const FeedbackMessage({
    this.title,
    required this.message,
    required this.tone,
    this.duration,
    this.onTap,
    this.actionLabel,
    this.onAction,
    this.action,
  });
}

class FeedbackSystem {
  static final Map<Object, OverlayEntry> _persistentFeedbackEntries =
      <Object, OverlayEntry>{};

  static void showTaskCopiedForPaste(BuildContext context) {
    final String message = switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS =>
        context.l10n.calendarTaskCopiedPasteInstructionTouch,
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        context.l10n.calendarTaskCopiedPasteInstructionPointer,
    };
    showExplanation(context, message, tone: FeedbackTone.success);
  }

  static void showSuccess(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? action,
  }) {
    _showFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.success,
        duration: duration,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
        action: action,
      ),
    );
  }

  static void showInfo(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _showFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.info,
        duration: duration,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  static void showExplanation(
    BuildContext context,
    String message, {
    FeedbackTone tone = FeedbackTone.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    _showSnackBar(
      context,
      FeedbackMessage(
        message: message,
        tone: tone,
        duration: context.motion.shortSnackBarDuration,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  static void showPersistentInfo(
    BuildContext context,
    String message, {
    required Object id,
    String? title,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _showPersistentFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.info,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
      id: id,
    );
  }

  static void showPersistentError(
    BuildContext context,
    String message, {
    required Object id,
    String? title,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _showPersistentFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.error,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
      id: id,
    );
  }

  static void dismissPersistent(Object id) {
    final OverlayEntry? entry = _persistentFeedbackEntries.remove(id);
    if (entry?.mounted == true) {
      entry!.remove();
    }
  }

  static void showWarning(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? action,
  }) {
    _showFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.warning,
        duration: duration,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
        action: action,
      ),
    );
  }

  static void showError(
    BuildContext context,
    String message, {
    String? title,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _showFeedback(
      context,
      FeedbackMessage(
        title: title,
        message: message,
        tone: FeedbackTone.error,
        duration: duration,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  static void _showFeedback(BuildContext context, FeedbackMessage feedback) {
    final toaster = ShadToaster.maybeOf(context);
    if (toaster != null) {
      toaster.show(
        FeedbackToast(
          tone: feedback.tone,
          title: feedback.title,
          message: feedback.message,
          duration: feedback.duration,
          onTap: feedback.onTap,
          actionLabel: feedback.actionLabel,
          onAction: feedback.onAction,
          action: feedback.action,
        ),
      );
      return;
    }
    _showSnackBar(context, feedback);
  }

  static void _showPersistentFeedback(
    BuildContext context,
    FeedbackMessage feedback, {
    required Object id,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      _showSnackBar(
        context,
        FeedbackMessage(
          title: feedback.title,
          message: feedback.message,
          tone: feedback.tone,
          duration: const Duration(days: 1),
          onTap: feedback.onTap,
          actionLabel: feedback.actionLabel,
          onAction: feedback.onAction,
          action: feedback.action,
        ),
      );
      return;
    }

    _persistentFeedbackEntries.remove(id)?.remove();

    late final OverlayEntry entry;
    void dismiss() {
      final current = _persistentFeedbackEntries[id];
      if (identical(current, entry)) {
        _persistentFeedbackEntries.remove(id);
      }
      if (entry.mounted) {
        entry.remove();
      }
    }

    entry = OverlayEntry(
      builder: (context) =>
          PersistentFeedback(feedback: feedback, onDismiss: dismiss),
    );
    _persistentFeedbackEntries[id] = entry;
    overlay.insert(entry);
  }

  static void _showSnackBar(BuildContext context, FeedbackMessage feedback) {
    final colorsForTone = _getColorsForTone(context, feedback.tone);
    final spacing = context.spacing;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }

    messenger.showSnackBar(
      AxiSnackBar(
        content: _FeedbackSnackBarContent(
          feedback: feedback,
          foreground: colorsForTone.foreground,
          onDismiss: () => messenger.hideCurrentSnackBar(),
        ),
        persist:
            feedback.tone == FeedbackTone.error ||
            feedback.onTap != null ||
            feedback.action != null ||
            (feedback.actionLabel != null && feedback.onAction != null),
        backgroundColor: colorsForTone.background,
        duration: feedback.duration ?? feedback.tone.readingDuration(context),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.radii.container),
        ),
        margin: EdgeInsets.only(
          left: spacing.m,
          right: spacing.m,
          bottom: MediaQuery.viewPaddingOf(context).bottom,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: spacing.m,
          vertical: spacing.s,
        ),
      ),
    );
  }

  static ({Color background, Color foreground}) _getColorsForTone(
    BuildContext context,
    FeedbackTone tone,
  ) {
    final scheme = context.colorScheme;
    switch (tone) {
      case FeedbackTone.success:
        return (background: scheme.green, foreground: scheme.primaryForeground);
      case FeedbackTone.info:
        return (
          background: calendarPrimaryColor,
          foreground: scheme.primaryForeground,
        );
      case FeedbackTone.warning:
        return (
          background: scheme.warning,
          foreground: scheme.primaryForeground,
        );
      case FeedbackTone.error:
        return (
          background: scheme.destructive,
          foreground: scheme.destructiveForeground,
        );
    }
  }

  static IconData _getIconForTone(FeedbackTone tone) {
    switch (tone) {
      case FeedbackTone.success:
        return Icons.check_circle_outline;
      case FeedbackTone.info:
        return Icons.info_outline;
      case FeedbackTone.warning:
        return Icons.warning_amber_outlined;
      case FeedbackTone.error:
        return Icons.error_outline;
    }
  }
}

class _FeedbackSnackBarContent extends StatelessWidget {
  const _FeedbackSnackBarContent({
    required this.feedback,
    required this.foreground,
    required this.onDismiss,
  });

  final FeedbackMessage feedback;
  final Color foreground;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AxiAdaptiveRow(
      allowLeadingWrap: true,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            FeedbackSystem._getIconForTone(feedback.tone),
            color: foreground,
            size: context.sizing.iconButtonIconSize,
          ),
          SizedBox(width: context.spacing.s),
          Flexible(
            child: feedback.onTap == null
                ? Text(
                    feedback.message,
                    textAlign: TextAlign.start,
                    style: context.textTheme.p.copyWith(color: foreground),
                  )
                : AxiButton.ghost(
                    onPressed: feedback.onTap,
                    child: Text(feedback.message, textAlign: TextAlign.start),
                  ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (feedback.action case final action?)
            Flexible(child: action)
          else if (feedback.actionLabel != null && feedback.onAction != null)
            Flexible(
              child: AxiButton.secondary(
                onPressed: () {
                  onDismiss();
                  feedback.onAction!();
                },
                child: Text(feedback.actionLabel!),
              ),
            ),
          if (feedback.tone == FeedbackTone.error ||
              feedback.onTap != null ||
              feedback.action != null ||
              feedback.onAction != null)
            AxiIconButton.ghost(
              semanticLabel: context.l10n.commonDismiss,
              tooltip: context.l10n.commonDismiss,
              iconData: Icons.close,
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

class PersistentFeedback extends StatelessWidget {
  const PersistentFeedback({
    super.key,
    required this.feedback,
    required this.onDismiss,
    this.action,
  });

  final FeedbackMessage feedback;
  final VoidCallback onDismiss;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final bool compactWidth = MediaQuery.sizeOf(context).width < smallScreen;
    final Alignment alignment = compactWidth
        ? Alignment.topCenter
        : Alignment.topRight;
    return Positioned.fill(
      child: SafeArea(
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: EdgeInsets.all(context.spacing.m),
            child: FeedbackToast(
              tone: feedback.tone,
              title: feedback.title,
              message: feedback.message,
              onTap: feedback.onTap,
              actionLabel: feedback.actionLabel,
              onAction: feedback.onAction,
              action: action,
              onDismiss: onDismiss,
              alignment: alignment,
              showCloseIconOnlyWhenHovered: false,
            ),
          ),
        ),
      ),
    );
  }
}

class InlineFeedback extends StatelessWidget {
  const InlineFeedback({
    super.key,
    required this.message,
    required this.tone,
    this.onDismiss,
  });

  final String message;
  final FeedbackTone tone;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final colors = FeedbackSystem._getColorsForTone(context, tone);

    return Container(
      padding: EdgeInsets.all(spacing.m),
      margin: EdgeInsets.symmetric(vertical: spacing.s),
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.1),
        border: Border.all(
          color: colors.background.withValues(alpha: 0.3),
          width: context.borderSide.width,
        ),
        borderRadius: context.radius,
      ),
      child: Row(
        children: [
          Icon(
            FeedbackSystem._getIconForTone(tone),
            color: colors.background,
            size: sizing.iconButtonIconSize,
          ),
          SizedBox(width: spacing.s),
          Expanded(
            child: Text(
              message,
              style: textTheme.small.copyWith(color: colors.background),
            ),
          ),
          if (onDismiss != null) ...[
            SizedBox(width: spacing.s),
            AxiIconButton.ghost(
              onPressed: onDismiss,
              iconData: Icons.close,
              semanticLabel: context.l10n.commonDismiss,
              tooltip: context.l10n.commonDismiss,
            ),
          ],
        ],
      ),
    );
  }
}

class ProgressIndicator extends StatelessWidget {
  const ProgressIndicator({
    super.key,
    required this.label,
    this.progress,
    this.showPercentage = false,
  });

  final String label;
  final double? progress;
  final bool showPercentage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: textTheme.small),
            if (showPercentage && progress != null)
              Text(
                context.l10n.commonPercentLabel((progress! * 100).toInt()),
                style: textTheme.small,
              ),
          ],
        ),
        SizedBox(height: context.spacing.s),
        ShadProgress(
          value: progress,
          minHeight: context.sizing.progressIndicatorBarHeight,
          backgroundColor: colors.border.withValues(alpha: 0.6),
          color: colors.primary,
          borderRadius: BorderRadius.circular(_feedbackProgressCornerRadius),
          innerBorderRadius: BorderRadius.circular(
            _feedbackProgressCornerRadius,
          ),
        ),
      ],
    );
  }
}
