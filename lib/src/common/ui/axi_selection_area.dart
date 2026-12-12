import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

class AxiSelectionArea extends StatefulWidget {
  const AxiSelectionArea({
    super.key,
    required this.child,
    this.onSelectionChanged,
    this.contextMenuBuilder,
  });

  final Widget child;
  final ValueChanged<SelectedContent?>? onSelectionChanged;
  final Widget Function(BuildContext, SelectableRegionState)?
  contextMenuBuilder;

  @override
  State<AxiSelectionArea> createState() => _AxiSelectionAreaState();
}

class _AxiSelectionAreaState extends State<AxiSelectionArea> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'AxiSelectionArea');

  @override
  void initState() {
    super.initState();
    _focusNode.canRequestFocus = !FocusManager.instance.isTextInputFocused;
    FocusManager.instance.addListener(_syncFocusAvailability);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_syncFocusAvailability);
    _focusNode.dispose();
    super.dispose();
  }

  void _syncFocusAvailability() {
    if (_focusNode.canRequestFocus !=
        !FocusManager.instance.isTextInputFocused) {
      _focusNode.canRequestFocus = !FocusManager.instance.isTextInputFocused;
    }
  }

  void _selectionChanged(SelectedContent? content) {
    if (content != null && content.plainText.isNotEmpty) {
      _focusNode.canRequestFocus = true;
      _focusNode.requestFocus();
    }
    widget.onSelectionChanged?.call(content);
  }

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<SelectionRegistrarScope>();
    if (scope != null &&
        (scope.registrar == null ||
            (widget.onSelectionChanged == null &&
                widget.contextMenuBuilder == null))) {
      return widget.child;
    }
    return SelectionArea(
      focusNode: _focusNode,
      onSelectionChanged: _selectionChanged,
      contextMenuBuilder:
          widget.contextMenuBuilder ??
          (context, state) => AdaptiveTextSelectionToolbar.selectableRegion(
            selectableRegionState: state,
          ),
      child: widget.child,
    );
  }
}
