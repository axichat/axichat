// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum FeedbackTone { success, info, warning, error }

class FeedbackToast extends ShadToast {
  FeedbackToast({
    super.key,
    required this.tone,
    String? title,
    String? message,
    Duration? duration,
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? action,
    this.onDismiss,
    Alignment? alignment,
    bool showCloseIconOnlyWhenHovered = false,
  }) : super.raw(
         variant: _variantForTone(tone),
         title: _resolvedText(_titleForTone(tone, title, message)),
         description: message == null
             ? null
             : _FeedbackToastDescription(message: message, onTap: onTap),
         action: action ?? _actionWidget(actionLabel, onAction, onDismiss),
         alignment: alignment ?? _defaultAlignment,
         duration: duration ?? _defaultDurationForTone(tone),
         showCloseIconOnlyWhenHovered: showCloseIconOnlyWhenHovered,
       );

  final FeedbackTone tone;
  final VoidCallback? onDismiss;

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
      value == null ? null : Text(value, textAlign: TextAlign.start);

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
    final double width = view.physicalSize.width / view.devicePixelRatio;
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
        size: AxiButtonSize.sm,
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

  static Duration _defaultDurationForTone(FeedbackTone tone) {
    switch (tone) {
      case FeedbackTone.success:
      case FeedbackTone.info:
        return const Duration(seconds: 3);
      case FeedbackTone.warning:
        return const Duration(seconds: 4);
      case FeedbackTone.error:
        return const Duration(seconds: 5);
    }
  }
}

class _FeedbackToastState extends State<FeedbackToast> {
  final dismissibleKey = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final effectiveToastTheme = switch (widget.variant) {
      ShadToastVariant.primary => theme.primaryToastTheme,
      ShadToastVariant.destructive => theme.destructiveToastTheme,
    };
    final effectiveForegroundColor = switch (widget.variant) {
      ShadToastVariant.primary => theme.colorScheme.foreground,
      ShadToastVariant.destructive => theme.colorScheme.destructiveForeground,
    };
    final effectiveCloseIcon =
        widget.closeIcon ??
        AxiIconButton.ghost(
          iconData:
              widget.closeIconData ??
              effectiveToastTheme.closeIconData ??
              LucideIcons.x,
          iconSize: context.sizing.inputSuffixIconSize,
          buttonSize: context.sizing.inputSuffixButtonSize,
          tapTargetSize: context.sizing.inputSuffixButtonSize,
          color: effectiveForegroundColor.withValues(alpha: .5),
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
    final effectiveTitleStyle =
        widget.titleStyle ??
        theme.textTheme.small.strong.copyWith(color: effectiveForegroundColor);
    final effectiveDescriptionStyle =
        widget.descriptionStyle ??
        theme.textTheme.small.copyWith(
          color: effectiveForegroundColor.withValues(alpha: .9),
        );
    final effectiveActionPadding = widget.actionPadding ?? EdgeInsets.zero;
    final bool compactWidth = FeedbackToast._isCompactToastWidth(
      MediaQuery.sizeOf(context).width,
    );
    final effectivePadding =
        widget.padding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: compactWidth ? context.spacing.xs : context.spacing.s,
        );
    final effectiveCrossAxisAlignment =
        widget.crossAxisAlignment ??
        effectiveToastTheme.crossAxisAlignment ??
        CrossAxisAlignment.center;
    final messageContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.title != null)
          DefaultTextStyle(style: effectiveTitleStyle, child: widget.title!),
        if (widget.description != null)
          DefaultTextStyle(
            style: effectiveDescriptionStyle,
            child: widget.description!,
          ),
      ],
    );

    return Semantics(
      liveRegion: true,
      child: Dismissible(
        key: dismissibleKey,
        direction: compactWidth
            ? DismissDirection.up
            : DismissDirection.horizontal,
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
                : context.sizing.dialogMaxWidth,
            minHeight: context.sizing.menuItemHeight,
          ),
          child: FeedbackToastSurface(
            toast: widget,
            child: SingleChildScrollView(
              child: Padding(
                padding: effectivePadding,
                child: AxiAdaptiveRow(
                  mainAxisSize: compactWidth
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  allowLeadingWrap: widget.action == null,
                  leading: messageContent,
                  trailing: Row(
                    textDirection: widget.textDirection,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: effectiveCrossAxisAlignment,
                    children: [
                      if (widget.action != null)
                        Flexible(
                          child: Padding(
                            padding: effectiveActionPadding,
                            child: widget.action,
                          ),
                        ),
                      if (widget.action != null)
                        SizedBox(width: context.spacing.s),
                      effectiveCloseIcon,
                    ],
                  ),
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
    final theme = ShadTheme.of(context);
    final toastTheme = switch (toast.variant) {
      ShadToastVariant.primary => theme.primaryToastTheme,
      ShadToastVariant.destructive => theme.destructiveToastTheme,
    };
    final toneColor = switch (toast) {
      FeedbackToast(tone: FeedbackTone.success) => theme.colorScheme.green,
      _ => null,
    };
    final border =
        toast.border ??
        (toneColor == null
            ? null
            : ShadBorder.fromBorderSide(
                ShadBorderSide(
                  color: toneColor,
                  width: context.borderSide.width,
                ),
              )) ??
        toastTheme.border ??
        ShadBorder.fromBorderSide(
          ShadBorderSide(
            color: theme.colorScheme.border,
            width: axiBorders.width,
          ),
        );
    final background =
        toast.backgroundColor ??
        (toneColor == null
            ? null
            : Color.alphaBlend(
                toneColor.withValues(alpha: context.motion.tapHoverAlpha),
                theme.colorScheme.card,
              )) ??
        toastTheme.backgroundColor ??
        theme.colorScheme.background;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: border.toBorder(),
        borderRadius: toast.radius ?? toastTheme.radius ?? theme.radius,
        boxShadow: toast.shadows ?? toastTheme.shadows ?? ShadShadows.lg,
        color: background,
      ),
      child: child,
    );
  }
}

class _FeedbackToastDescription extends StatelessWidget {
  const _FeedbackToastDescription({required this.message, required this.onTap});

  final String message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(message, textAlign: TextAlign.start);
    if (onTap == null) return text;
    return AxiButton.link(onPressed: onTap, child: text);
  }
}
