// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_snack_bar.dart';
import 'package:axichat/src/common/ui/axi_toaster.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/status_colors.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum FeedbackTone {
  success,
  info,
  warning,
  error;

  IconData get icon => switch (this) {
    success => LucideIcons.circleCheck,
    info => LucideIcons.info,
    warning => LucideIcons.triangleAlert,
    error => LucideIcons.circleAlert,
  };

  Color color(ShadColorScheme colors) => switch (this) {
    success => colors.green,
    info => colors.info,
    warning => colors.warning,
    error => colors.destructive,
  };

  Duration readingDuration(BuildContext context) => switch (this) {
    success => context.motion.shortSnackBarDuration,
    info || warning || error => context.motion.longSnackBarDuration,
  };
}

class FeedbackToast extends ShadToast {
  FeedbackToast({
    super.key,
    required this.tone,
    String? title,
    String? message,
    super.duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? action,
    this.onDismiss,
    Alignment? alignment,
    bool super.showCloseIconOnlyWhenHovered = false,
  }) : super.raw(
         variant: _variantForTone(tone),
         title: _resolvedText(_titleForTone(tone, title, message)),
         description: message == null
             ? null
             : _FeedbackToastDescription(message: message, onTap: onTap),
         action: action ?? _actionWidget(actionLabel, onAction, onDismiss),
         alignment: alignment ?? _defaultAlignment,
       );

  final FeedbackTone tone;
  final VoidCallback? onDismiss;

  Duration readingDuration(BuildContext context) =>
      duration ?? tone.readingDuration(context);

  @override
  State<FeedbackToast> createState() => _FeedbackToastState();

  FeedbackToast.success({
    Key? key,
    String? title,
    String? message,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
    Alignment? alignment,
    bool showCloseIconOnlyWhenHovered = false,
  }) : this(
         key: key,
         tone: FeedbackTone.success,
         title: title,
         message: message,
         duration: duration,
         onTap: onTap,
         actionLabel: actionLabel,
         onAction: onAction,
         onDismiss: onDismiss,
         alignment: alignment,
         showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
       );

  FeedbackToast.info({
    Key? key,
    String? title,
    String? message,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
    Alignment? alignment,
    bool showCloseIconOnlyWhenHovered = false,
  }) : this(
         key: key,
         tone: FeedbackTone.info,
         title: title,
         message: message,
         duration: duration,
         onTap: onTap,
         actionLabel: actionLabel,
         onAction: onAction,
         onDismiss: onDismiss,
         alignment: alignment,
         showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
       );

  FeedbackToast.warning({
    Key? key,
    String? title,
    String? message,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
    Alignment? alignment,
    bool showCloseIconOnlyWhenHovered = false,
  }) : this(
         key: key,
         tone: FeedbackTone.warning,
         title: title,
         message: message,
         duration: duration,
         onTap: onTap,
         actionLabel: actionLabel,
         onAction: onAction,
         onDismiss: onDismiss,
         alignment: alignment,
         showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
       );

  factory FeedbackToast.error({
    Key? key,
    String? title,
    String? message,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
    Alignment? alignment,
    bool showCloseIconOnlyWhenHovered = false,
  }) {
    if (kEnableDemoChats) {
      return FeedbackToast.success(
        key: key,
        title: null,
        message: null,
        duration: duration,
        onTap: onTap,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: onDismiss,
        alignment: alignment,
        showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
      );
    }
    return FeedbackToast(
      key: key,
      tone: FeedbackTone.error,
      title: title,
      message: message,
      duration: duration,
      onTap: onTap,
      actionLabel: actionLabel,
      onAction: onAction,
      onDismiss: onDismiss,
      alignment: alignment,
      showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
    );
  }

  static Text? _resolvedText(String? value) =>
      value == null ? null : Text(value, textAlign: .start);

  static String? _titleForTone(
    FeedbackTone tone,
    String? title,
    String? message,
  ) {
    if (title != null || message != null) {
      return title;
    }
    return _defaultTitleForTone(tone);
  }

  static Alignment get _defaultAlignment {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) {
      return Alignment.topRight;
    }
    final view = views.first;
    final width = view.physicalSize.width / view.devicePixelRatio;
    return _isCompactToastWidth(width)
        ? Alignment.topCenter
        : Alignment.topRight;
  }

  static bool _isCompactToastWidth(double width) {
    return width < smallScreen;
  }

  static Widget? _actionWidget(
    String? label,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
  ) {
    if (label == null || onAction == null) {
      return null;
    }
    return Builder(
      builder: (context) => AxiButton.outline(
        size: AxiButtonSize.toolbar,
        padding: AxiButtonSize.sm.padding(context.spacing),
        child: Text(label),
        onPressed: () {
          final dismiss = onDismiss;
          if (dismiss == null) {
            AxiToaster.dismiss(context);
          } else {
            dismiss();
          }
          onAction();
        },
      ),
    );
  }

  static void showError(BuildContext context, String message) {
    final toaster = ShadToaster.maybeOf(context);
    if (toaster != null) {
      toaster.show(FeedbackToast.error(message: message));
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      AxiSnackBar(
        content: Text(message),
        duration: context.motion.longSnackBarDuration,
      ),
    );
  }

  static ShadToastVariant _variantForTone(FeedbackTone tone) {
    switch (tone) {
      case FeedbackTone.warning:
      case FeedbackTone.error:
        return ShadToastVariant.destructive;
      case FeedbackTone.success:
      case FeedbackTone.info:
        return ShadToastVariant.primary;
    }
  }

  static String? _defaultTitleForTone(FeedbackTone tone) {
    switch (tone) {
      case FeedbackTone.success:
        return 'Success!';
      case FeedbackTone.info:
        return 'Heads up';
      case FeedbackTone.warning:
      case FeedbackTone.error:
        return 'Whoops!';
    }
  }
}

class _FeedbackToastState extends State<FeedbackToast> {
  final dismissibleKey = UniqueKey();
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final effectiveToastTheme = switch (widget.variant) {
      ShadToastVariant.primary => theme.primaryToastTheme,
      ShadToastVariant.destructive => theme.destructiveToastTheme,
    };
    final effectiveForegroundColor = context.colorScheme.foreground;
    final effectiveCloseIcon =
        widget.closeIcon ??
        AxiIconButton.ghost(
          iconData:
              widget.closeIconData ??
              effectiveToastTheme.closeIconData ??
              LucideIcons.x,
          iconSize: context.sizing.iconButtonIconSize,
          buttonSize: context.sizing.iconButtonSize,
          tapTargetSize: context.sizing.iconButtonTapTarget,
          color: context.colorScheme.mutedForeground,
          hoverColor: effectiveForegroundColor,
          pressedColor: effectiveForegroundColor,
          backgroundColor: Colors.transparent,
          hoverBackgroundColor: Colors.transparent,
          pressedBackgroundColor: Colors.transparent,
          borderColor: Colors.transparent,
          semanticLabel: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () {
            final dismiss = widget.onDismiss;
            if (dismiss == null) {
              AxiToaster.dismiss(context);
            } else {
              dismiss();
            }
          },
        );
    final compactWidth = FeedbackToast._isCompactToastWidth(
      MediaQuery.sizeOf(context).width,
    );
    final effectivePadding =
        widget.padding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: compactWidth ? context.spacing.xs : context.spacing.s,
        );

    return Semantics(
      liveRegion: true,
      child: Dismissible(
        key: dismissibleKey,
        direction:
            switch ((widget.alignment ?? FeedbackToast._defaultAlignment).y) {
              < 0 => DismissDirection.up,
              > 0 => DismissDirection.down,
              _ => DismissDirection.horizontal,
            },
        movementDuration: context.reduceOrnamentalMotion
            ? Duration.zero
            : baseAnimationDuration,
        resizeDuration: null,
        background: const SizedBox.expand(),
        secondaryBackground: const SizedBox.expand(),
        onDismissed: (_) {
          final dismiss = widget.onDismiss;
          if (dismiss == null) {
            AxiToaster.dismiss(context, animate: false);
          } else {
            dismiss();
          }
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: compactWidth ? double.infinity : 0,
            maxWidth: compactWidth
                ? double.infinity
                : context.sizing.toastMaxWidth,
            minHeight: context.sizing.menuItemHeight,
          ),
          child: FeedbackToastSurface(
            toast: widget,
            child: SingleChildScrollView(
              child: Padding(
                padding: effectivePadding,
                child: _RefinedToastContent(
                  toast: widget,
                  closeButton: effectiveCloseIcon,
                  expanded: _expanded,
                  onExpandedChanged: () {
                    setState(() => _expanded = !_expanded);
                    AxiToaster.setExpanded(context, _expanded);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FeedbackToastSurface extends StatelessWidget {
  const FeedbackToastSurface({
    super.key,
    required this.toast,
    required this.child,
  });

  final ShadToast toast;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      cornerRadius: context.radii.container,
      child: toast is FeedbackToast
          ? Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            context.colorScheme.feedbackTint(
                              (toast as FeedbackToast).tone.color(
                                context.colorScheme,
                              ),
                            ),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                child,
              ],
            )
          : child,
    );
  }
}

class _RefinedToastContent extends StatelessWidget {
  const _RefinedToastContent({
    required this.toast,
    required this.closeButton,
    required this.expanded,
    required this.onExpandedChanged,
  });

  final FeedbackToast toast;
  final Widget closeButton;
  final bool expanded;
  final VoidCallback onExpandedChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    final description = toast.description;
    final title = toast.title;
    final message = description is _FeedbackToastDescription
        ? description.message
        : null;
    return Row(
      crossAxisAlignment: .start,
      children: [
        SizedBox(
          height: context.sizing.iconButtonTapTarget,
          child: Center(
            child: Icon(
              toast.tone.icon,
              size: context.sizing.menuItemIconSize,
              color: toast.tone.color(colors),
            ),
          ),
        ),
        SizedBox(width: context.spacing.s),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final painter = TextPainter(
                text: TextSpan(text: message, style: textTheme.toastBody),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 2,
              )..layout(maxWidth: constraints.maxWidth);
              final overflows = painter.didExceedMaxLines;
              painter.dispose();
              return Padding(
                padding: .symmetric(vertical: context.spacing.xs),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: context.sizing.iconButtonSize,
                  ),
                  child: Column(
                    crossAxisAlignment: .start,
                    mainAxisAlignment: .center,
                    mainAxisSize: .min,
                    children: [
                      if (title != null)
                        DefaultTextStyle(
                          style: textTheme.toastTitle,
                          child: title,
                        ),
                      if (description != null)
                        DefaultTextStyle(
                          style: textTheme.toastBody,
                          maxLines: expanded ? null : 2,
                          overflow: expanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          child: description,
                        ),
                      if (overflows || toast.action != null)
                        Wrap(
                          spacing: context.spacing.s,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (overflows)
                              AxiIconButton.ghost(
                                iconData: expanded
                                    ? LucideIcons.chevronUp
                                    : LucideIcons.chevronDown,
                                semanticLabel: expanded
                                    ? context.l10n.toastCollapse
                                    : context.l10n.toastExpand,
                                onPressed: onExpandedChanged,
                              ),
                            ?toast.action,
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(width: context.spacing.s),
        closeButton,
      ],
    );
  }
}

class _FeedbackToastDescription extends StatelessWidget {
  const _FeedbackToastDescription({required this.message, required this.onTap});

  final String message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(message, textAlign: .start);
    if (onTap == null) return text;
    return AxiButton.link(onPressed: onTap, child: text);
  }
}
