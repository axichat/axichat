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
    var leftCount = 0;
    var rightCount = 0;
    for (final action in actions) {
      switch (action.edge) {
        case CutoutEdge.left:
          leftCount++;
        case CutoutEdge.right:
          rightCount++;
        case CutoutEdge.top || CutoutEdge.bottom:
          break;
      }
    }
    final padding = EdgeInsets.fromLTRB(
      leftCount > 0 ? spacing.l : spacing.m,
      spacing.s,
      rightCount > 0 ? spacing.l : spacing.m,
      spacing.s,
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

    final textStyle = context.textTheme.body;
    final textStrutStyle = StrutStyle.fromTextStyle(
      textStyle,
      forceStrutHeight: true,
      height: textStyle.height,
      leading: 0,
    );
    final cutoutGap = spacing.xs;
    final iconButtonSize = sizing.iconButtonSize;
    final defaultCutoutThickness = iconButtonSize + (cutoutGap * 2);
    final defaultCutoutDepth = (iconButtonSize / 2) + cutoutGap;
    final defaultCutoutCornerRadius = context.radii.squircle;
    final sideActionCount = math.max(leftCount, rightCount);
    final constraints = BoxConstraints(
      minHeight: sideActionCount > 1
          ? (sizing.iconButtonTapTarget + spacing.s) * sideActionCount
          : sizing.composerMinHeight,
    );
    var leftPosition = 0;
    var rightPosition = 0;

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
          final alignment = switch (action.edge) {
            CutoutEdge.left => Alignment(
              -1,
              (leftPosition++ * 2 + 1) / leftCount - 1,
            ),
            CutoutEdge.right => Alignment(
              1,
              (rightPosition++ * 2 + 1) / rightCount - 1,
            ),
            CutoutEdge.top => Alignment.topCenter,
            CutoutEdge.bottom => Alignment.bottomCenter,
          };
          return CutoutSpec(
            edge: action.edge,
            alignment: action.alignment ?? alignment,
            depth: action.depth ?? defaultCutoutDepth,
            thickness: action.thickness ?? defaultCutoutThickness,
            cornerRadius: action.cornerRadius ?? defaultCutoutCornerRadius,
            child: action.child,
          );
        }).toList(),
        child: ConstrainedBox(
          constraints: constraints,
          child: Column(
            mainAxisSize: .min,
            mainAxisAlignment: .center,
            crossAxisAlignment: .stretch,
            children: [
              if (header != null) ...[
                Padding(
                  padding: padding.copyWith(bottom: spacing.xxs),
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
                        minimumTapHeight: header == null
                            ? constraints.minHeight
                            : null,
                        keyboardType: TextInputType.multiline,
                        textInputAction: sendOnEnter
                            ? TextInputAction.send
                            : TextInputAction.newline,
                        style: textStyle,
                        strutStyle: textStrutStyle,
                        cursorHeight: textStyle.fontSize,
                        decoration: InputDecoration(
                          fillColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          isCollapsed: true,
                          visualDensity: VisualDensity.standard,
                          contentPadding: padding,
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
    );
  }
}

class _SendMessageIntent extends Intent {
  const _SendMessageIntent();
}
