// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_editable_text.dart' as axi;
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:flutter/services.dart';

class ChatComposerAccessory {
  const ChatComposerAccessory({
    required this.child,
    required this.edge,
    this.alignment,
    this.depth,
    this.thickness,
    this.cornerRadius,
  });

  final Widget child;
  final CutoutEdge edge;
  final Alignment? alignment;
  final double? depth;
  final double? thickness;
  final double? cornerRadius;

  factory ChatComposerAccessory.leading({
    required Widget child,
    double? depth,
    double? thickness,
    double? cornerRadius,
  }) {
    return ChatComposerAccessory(
      child: child,
      edge: CutoutEdge.left,
      depth: depth,
      thickness: thickness,
      cornerRadius: cornerRadius,
    );
  }

  factory ChatComposerAccessory.trailing({
    required Widget child,
    double? depth,
    double? thickness,
    double? cornerRadius,
  }) {
    return ChatComposerAccessory(
      child: child,
      edge: CutoutEdge.right,
      depth: depth,
      thickness: thickness,
      cornerRadius: cornerRadius,
    );
  }
}

class ChatCutoutComposer extends StatelessWidget {
  const ChatCutoutComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onSend,
    required this.actions,
    required this.sendEnabled,
    required this.sendOnEnter,
    this.minLines = 1,
    this.maxLines = 6,
    this.header,
    this.semanticsLabel,
    this.enabled = true,
    this.groupId = axi.EditableText,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final VoidCallback onSend;
  final List<ChatComposerAccessory> actions;
  final bool sendEnabled;
  final bool sendOnEnter;
  final int minLines;
  final int maxLines;
  final Widget? header;
  final String? semanticsLabel;
  final bool enabled;
  final Object groupId;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final horizontalInset = context.designMode.isRefined
        ? spacing.m
        : spacing.l;
    final verticalInset = context.designMode.isRefined ? spacing.s : spacing.m;
    final headerAwareTopInset = header == null ? verticalInset : spacing.s;
    final padding = EdgeInsets.fromLTRB(
      actions.any((action) => action.edge == CutoutEdge.left)
          ? spacing.l
          : horizontalInset,
      headerAwareTopInset,
      actions.any((action) => action.edge == CutoutEdge.right)
          ? spacing.l
          : horizontalInset,
      verticalInset,
    );
    final shortcuts = enabled && sendEnabled && sendOnEnter
        ? const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
                _SendMessageIntent(),
          }
        : const <ShortcutActivator, Intent>{};
    final actionsMap = {
      _SendMessageIntent: CallbackAction<_SendMessageIntent>(
        onInvoke: (_) {
          if (enabled && sendEnabled) onSend();
          return null;
        },
      ),
    };

    final textStyle = context.designMode.isRefined
        ? context.textTheme.body
        : context.textTheme.p.copyWith(height: 1.2);
    final textStrutStyle = StrutStyle.fromTextStyle(
      textStyle,
      forceStrutHeight: true,
      height: textStyle.height,
      leading: 0,
    );
    final cutoutGap = context.designMode.isRefined ? spacing.xs : spacing.xxs;
    final iconButtonSize = sizing.iconButtonSize;
    final defaultCutoutThickness = iconButtonSize + (cutoutGap * 2);
    final defaultCutoutDepth = (iconButtonSize / 2) + cutoutGap;
    final defaultCutoutCornerRadius = context.radii.squircle;
    final edgeCounts = <CutoutEdge, int>{};
    for (final action in actions) {
      edgeCounts.update(action.edge, (count) => count + 1, ifAbsent: () => 1);
    }
    final sideActionCount = math.max(
      edgeCounts[CutoutEdge.left] ?? 0,
      edgeCounts[CutoutEdge.right] ?? 0,
    );
    final edgePositions = <CutoutEdge, int>{};

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: CutoutSurface(
        backgroundColor: colors.card,
        borderColor: context.borderSide.color,
        shape: SquircleBorder(
          cornerRadius: defaultCutoutCornerRadius,
          side: BorderSide(
            color: context.borderSide.color,
            width: context.borderSide.width,
          ),
        ),
        cutouts: actions.map((action) {
          final position = edgePositions.update(
            action.edge,
            (value) => value + 1,
            ifAbsent: () => 0,
          );
          final alignment = _alignmentFor(action.edge);
          return CutoutSpec(
            edge: action.edge,
            alignment:
                action.alignment ??
                switch (action.edge) {
                  CutoutEdge.left || CutoutEdge.right => Alignment(
                    alignment.x,
                    (position * 2 + 1) / edgeCounts[action.edge]! - 1,
                  ),
                  CutoutEdge.top || CutoutEdge.bottom => alignment,
                },
            depth: action.depth ?? defaultCutoutDepth,
            thickness: action.thickness ?? defaultCutoutThickness,
            cornerRadius: action.cornerRadius ?? defaultCutoutCornerRadius,
            child: action.child,
          );
        }).toList(),
        child: ConstrainedBox(
          constraints: sideActionCount > 1
              ? BoxConstraints(
                  minHeight:
                      (sizing.iconButtonTapTarget + spacing.s) *
                      sideActionCount,
                )
              : context.designMode.isRefined
              ? BoxConstraints(minHeight: sizing.composerMinHeight)
              : const BoxConstraints(),
          child: Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (header != null) ...[
                  Padding(
                    padding: EdgeInsets.only(bottom: spacing.xxs),
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(0),
                      child: header!,
                    ),
                  ),
                  ShadSeparator.horizontal(
                    thickness: context.borderSide.width,
                    color: context.borderSide.color,
                    margin: EdgeInsets.zero,
                  ),
                  SizedBox(height: spacing.s),
                ],
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: Shortcuts(
                    shortcuts: shortcuts,
                    child: Actions(
                      actions: actionsMap,
                      child: Semantics(
                        label: semanticsLabel ?? hintText,
                        textField: true,
                        child: AxiTextField(
                          groupId: groupId,
                          controller: controller,
                          focusNode: focusNode,
                          enabled: true,
                          readOnly: !enabled,
                          retainInputConnectionOnReadOnly: true,
                          showCursor: enabled,
                          enableInteractiveSelection: enabled,
                          minLines: minLines,
                          maxLines: maxLines,
                          keyboardType: TextInputType.multiline,
                          textInputAction: sendOnEnter
                              ? TextInputAction.send
                              : TextInputAction.newline,
                          style: textStyle,
                          strutStyle: textStrutStyle,
                          cursorHeight: textStyle.fontSize,
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: hintText,
                            hintStyle: context.textTheme.muted.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                          onEditingComplete: sendOnEnter
                              ? controller.clearComposing
                              : null,
                          onTapOutside: (_) {},
                          onSubmitted: (_) {
                            if (enabled && sendEnabled && sendOnEnter) onSend();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Alignment _alignmentFor(CutoutEdge edge) {
    switch (edge) {
      case CutoutEdge.left:
        return const Alignment(-1, 0);
      case CutoutEdge.right:
        return const Alignment(1, 0);
      case CutoutEdge.top:
        return const Alignment(0, -1);
      case CutoutEdge.bottom:
        return const Alignment(0, 1);
    }
  }
}

class _SendMessageIntent extends Intent {
  const _SendMessageIntent();
}
