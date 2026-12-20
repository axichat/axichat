import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

class AxiSelectionArea extends StatelessWidget {
  const AxiSelectionArea({
    super.key,
    required this.child,
    this.onSelectionChanged,
    this.contextMenuBuilder,
  });

  final Widget child;
  final ValueChanged<SelectedContent?>? onSelectionChanged;
  final SelectableRegionContextMenuBuilder? contextMenuBuilder;

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<SelectionRegistrarScope>();
    if (scope != null &&
        (scope.registrar == null ||
            (onSelectionChanged == null && contextMenuBuilder == null))) {
      return child;
    }
    return _ActiveSelectionArea(
      onSelectionChanged: onSelectionChanged,
      contextMenuBuilder: contextMenuBuilder,
      child: child,
    );
  }
}

class _ActiveSelectionArea extends StatefulWidget {
  const _ActiveSelectionArea({
    required this.child,
    required this.onSelectionChanged,
    required this.contextMenuBuilder,
  });

  final Widget child;
  final ValueChanged<SelectedContent?>? onSelectionChanged;
  final SelectableRegionContextMenuBuilder? contextMenuBuilder;

  @override
  State<_ActiveSelectionArea> createState() => _ActiveSelectionAreaState();
}

class _ActiveSelectionAreaState extends State<_ActiveSelectionArea> {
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
    final canRequestFocus = !FocusManager.instance.isTextInputFocused;
    if (_focusNode.canRequestFocus == canRequestFocus) return;
    _focusNode.canRequestFocus = canRequestFocus;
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
    return SelectionArea(
      focusNode: _focusNode,
      onSelectionChanged: _selectionChanged,
      contextMenuBuilder:
          widget.contextMenuBuilder ??
          (_, state) => AdaptiveTextSelectionToolbar.selectableRegion(
            selectableRegionState: state,
          ),
      child: widget.child,
    );
  }
}
