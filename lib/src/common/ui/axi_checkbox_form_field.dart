// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiCheckboxFormField extends FormField<bool> {
  AxiCheckboxFormField({
    super.key,
    bool initialValue = false,
    super.enabled = true,
    this.busy = false,
    Widget? inputLabel,
    Widget? inputSublabel,
    ValueChanged<bool>? onChanged,
    super.validator,
    super.forceErrorText,
    super.autovalidateMode,
    this.focusNode,
    this.autofocus = false,
  }) : super(
         initialValue: initialValue,
         builder: (state) {
           final checkboxState = state as _AxiCheckboxFormFieldState;
           final context = state.context;
           final colors = context.colorScheme;
           final textTheme = context.textTheme;
           final spacing = context.spacing;
           final sizing = context.sizing;
           final value = state.value ?? false;
           final isEnabled = state.widget.enabled && !checkboxState.widget.busy;
           final labelStyle = textTheme.small.copyWith(
             color: isEnabled ? colors.foreground : colors.mutedForeground,
             fontWeight: FontWeight.w600,
           );
           final sublabelStyle = textTheme.muted;
           final borderColor = state.hasError
               ? colors.destructive
               : (value ? colors.primary : colors.border);
           final highlightColor = state.hasError
               ? colors.destructive.withValues(
                   alpha: context.motion.tapHoverAlpha,
                 )
               : Colors.transparent;

           void handleChanged(bool newValue) {
             if (!isEnabled) return;
             state.didChange(newValue);
             onChanged?.call(newValue);
           }

           Widget row = AnimatedContainer(
             duration: context.reduceOrnamentalMotion
                 ? Duration.zero
                 : baseAnimationDuration,
             curve: Curves.easeInOut,
             padding: EdgeInsets.symmetric(
               horizontal: spacing.s,
               vertical: spacing.xs,
             ),
             decoration: ShapeDecoration(
               color: highlightColor,
               shape: RoundedSuperellipseBorder(
                 borderRadius: BorderRadius.circular(context.radii.squircle),
                 side: checkboxState.focused
                     ? context.borderSide.copyWith(color: colors.ring)
                     : BorderSide.none,
               ),
             ),
             child: Row(
               crossAxisAlignment: CrossAxisAlignment.center,
               children: [
                 SizedBox(
                   width: sizing.inputSuffixButtonSize,
                   height: sizing.inputSuffixButtonSize,
                   child: Center(
                     child: AnimatedScale(
                       scale: context.reduceOrnamentalMotion || value
                           ? 1
                           : 0.92,
                       duration: context.reduceOrnamentalMotion
                           ? Duration.zero
                           : baseAnimationDuration,
                       curve: Curves.easeOut,
                       child: ExcludeFocus(
                         child: ExcludeSemantics(
                           child: Checkbox(
                             value: value,
                             onChanged: isEnabled
                                 ? (checked) => handleChanged(checked ?? !value)
                                 : null,
                             fillColor: WidgetStateProperty.resolveWith((
                               states,
                             ) {
                               if (states.contains(WidgetState.disabled)) {
                                 return colors.mutedForeground.withValues(
                                   alpha: 0.2,
                                 );
                               }
                               if (states.contains(WidgetState.selected)) {
                                 return colors.primary;
                               }
                               return Colors.transparent;
                             }),
                             materialTapTargetSize:
                                 MaterialTapTargetSize.shrinkWrap,
                             visualDensity: VisualDensity.compact,
                             shape: RoundedRectangleBorder(
                               borderRadius: BorderRadius.circular(
                                 context.radii.squircleSm,
                               ),
                             ),
                             side: BorderSide(
                               color: borderColor,
                               width: context.borderSide.width,
                             ),
                             activeColor: colors.primary,
                             checkColor: colors.primaryForeground,
                           ),
                         ),
                       ),
                     ),
                   ),
                 ),
                 SizedBox(width: spacing.s),
                 Expanded(
                   child: Column(
                     crossAxisAlignment: CrossAxisAlignment.start,
                     children: [
                       if (inputLabel != null)
                         DefaultTextStyle(style: labelStyle, child: inputLabel),
                       if (inputSublabel != null) ...[
                         SizedBox(height: spacing.xs),
                         DefaultTextStyle(
                           style: sublabelStyle,
                           child: inputSublabel,
                         ),
                       ],
                     ],
                   ),
                 ),
               ],
             ),
           );

           row = AxiButtonInteraction(
             enabled: state.widget.enabled,
             busy: checkboxState.widget.busy,
             checked: value,
             focusNode: checkboxState.focusNode,
             autofocus: checkboxState.widget.autofocus,
             onFocusChange: checkboxState.focusChanged,
             onPressed: () => handleChanged(!value),
             child: ShadGestureDetector(
               excludeFromSemantics: true,
               cursor: isEnabled ? SystemMouseCursors.click : MouseCursor.defer,
               hoverStrategies: ShadTheme.of(context).hoverStrategies,
               onTap: isEnabled ? () => handleChanged(!value) : null,
               child: AxiTapBounce(enabled: isEnabled, child: row),
             ),
           );

           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               row,
               if (state.hasError && state.errorText != null)
                 Padding(
                   padding: EdgeInsets.only(left: spacing.xs, top: spacing.xs),
                   child: Semantics(
                     liveRegion: true,
                     child: Text(
                       state.errorText!,
                       style: textTheme.label.copyWith(
                         color: colors.destructive,
                       ),
                     ),
                   ),
                 ),
             ],
           );
         },
       );
  final FocusNode? focusNode;
  final bool autofocus;
  final bool busy;

  @override
  FormFieldState<bool> createState() => _AxiCheckboxFormFieldState();
}

class _AxiCheckboxFormFieldState extends FormFieldState<bool>
    implements AxiFormFieldFocus {
  FocusNode? _internalFocusNode;
  bool focused = false;

  @override
  AxiCheckboxFormField get widget => super.widget as AxiCheckboxFormField;

  @override
  FocusNode get focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) _internalFocusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant AxiCheckboxFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) _internalFocusNode ??= FocusNode();
  }

  void focusChanged(bool value) => setState(() => focused = value);

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }
}
