// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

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
    required this.message,
    required this.tone,
    this.title,
    this.duration,
    this.onTap,
    this.actionLabel,
    this.onAction,
    this.action,
  });

  bool get showsDismissButton =>
      tone == FeedbackTone.error ||
      onTap != null ||
      action != null ||
      onAction != null;
}

class FeedbackSystem {
  static void showTaskCopiedForPaste(BuildContext context) {
    final message = switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS =>
        context.l10n.calendarTaskCopiedPasteInstructionTouch,
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        context.l10n.calendarTaskCopiedPasteInstructionPointer,
    };
    showExplanation(
      context,
      message,
      tone: FeedbackTone.success,
      showIcon: false,
    );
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
    Alignment? alignment,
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
      alignment: alignment,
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
    bool showIcon = true,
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
      showIcon: showIcon,
    );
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
    Alignment? alignment,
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
      alignment: alignment,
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

  static void _showFeedback(
    BuildContext context,
    FeedbackMessage feedback, {
    Alignment? alignment,
  }) {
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
          alignment: alignment,
        ),
      );
      return;
    }
    _showSnackBar(context, feedback);
  }

  static void _showSnackBar(
    BuildContext context,
    FeedbackMessage feedback, {
    bool showIcon = true,
  }) {
    final spacing = context.spacing;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }

    messenger.showSnackBar(
      AxiSnackBar(
        showDismiss: false,
        content: Builder(
          builder: (_) => CalendarFeedbackSurface(
            feedback: feedback,
            showIcon: showIcon,
            onDismiss: () => messenger.hideCurrentSnackBar(),
          ),
        ),
        persist:
            feedback.tone == FeedbackTone.error ||
            feedback.onTap != null ||
            feedback.action != null ||
            (feedback.actionLabel != null && feedback.onAction != null),
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: feedback.duration ?? feedback.tone.readingDuration(context),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(),
        margin: EdgeInsets.only(
          left: spacing.m,
          right: spacing.m,
          bottom: MediaQuery.viewPaddingOf(context).bottom + spacing.s,
        ),
      ),
    );
  }
}

class CalendarFeedbackSurface extends StatelessWidget {
  const CalendarFeedbackSurface({
    super.key,
    required this.feedback,
    required this.onDismiss,
    this.showIcon = true,
  });

  final FeedbackMessage feedback;
  final bool showIcon;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.spacing.m,
        context.spacing.s,
        feedback.showsDismissButton ? context.spacing.xs : context.spacing.m,
        context.spacing.s,
      ),
      child: AxiAdaptiveRow(
        allowLeadingWrap: true,
        leading: Row(
          mainAxisSize: .min,
          children: [
            if (showIcon) ...[
              Icon(
                feedback.tone.icon,
                color: feedback.tone.color(context.colorScheme),
                size: context.sizing.menuItemIconSize,
              ),
              SizedBox(width: context.spacing.s),
            ],
            Flexible(
              child: feedback.onTap == null
                  ? Text(
                      feedback.message,
                      textAlign: .start,
                      style: context.textTheme.toastBody.copyWith(
                        color: context.colorScheme.foreground,
                      ),
                    )
                  : AxiButton.ghost(
                      size: AxiButtonSize.toolbar,
                      onPressed: feedback.onTap,
                      child: Text(feedback.message, textAlign: .start),
                    ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: .min,
          children: [
            if (feedback.action case final action?)
              Flexible(child: action)
            else if (feedback.actionLabel != null && feedback.onAction != null)
              Flexible(
                child: AxiButton.outline(
                  size: AxiButtonSize.toolbar,
                  padding: AxiButtonSize.sm.padding(context.spacing),
                  onPressed: () {
                    onDismiss();
                    feedback.onAction!();
                  },
                  child: Text(feedback.actionLabel!),
                ),
              ),
            if (feedback.showsDismissButton)
              AxiIconButton.ghost(
                semanticLabel: context.l10n.commonDismiss,
                tooltip: context.l10n.commonDismiss,
                iconData: LucideIcons.x,
                color: context.colorScheme.foreground,
                onPressed: onDismiss,
              ),
          ],
        ),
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
    final compactWidth = MediaQuery.sizeOf(context).width < smallScreen;
    final alignment = compactWidth ? Alignment.topCenter : Alignment.topRight;
    return Positioned.fill(
      child: SafeArea(
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: .all(context.spacing.m),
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
