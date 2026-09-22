import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum FocusRegionRole { navigation, collection, content, editor, details }

class FocusRegionTraversal extends StatelessWidget {
  const FocusRegionTraversal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const <ShortcutActivator, Intent>{
      SingleActivator(LogicalKeyboardKey.f6): _MoveFocusRegionIntent(true),
      SingleActivator(LogicalKeyboardKey.f6, shift: true):
          _MoveFocusRegionIntent(false),
    },
    child: Actions(
      actions: <Type, Action<Intent>>{
        _MoveFocusRegionIntent: CallbackAction<_MoveFocusRegionIntent>(
          onInvoke: (intent) {
            unawaited(_moveRegion(intent.forward));
            return null;
          },
        ),
      },
      child: child,
    ),
  );

  Future<void> _moveRegion(bool forward) async {
    final current = FocusManager.instance.primaryFocus;
    if (current == null) return;
    FocusScopeNode? boundary = current.nearestScope;
    while (boundary != null &&
        boundary.traversalEdgeBehavior != TraversalEdgeBehavior.closedLoop) {
      boundary = boundary.enclosingScope;
    }
    if (boundary == null) return;
    final regions = boundary.traversalDescendants
        .whereType<_RegionFocusScopeNode>()
        .toList(growable: false);
    final ordered = <_RegionFocusScopeNode>[
      for (final role in FocusRegionRole.values)
        ...regions.where((region) => region.role == role),
    ];
    if (ordered.isEmpty) return;
    final currentIndex = ordered.indexWhere(
      (region) =>
          identical(region, current) || region.descendants.contains(current),
    );
    final nextIndex = currentIndex < 0
        ? (forward ? 0 : ordered.length - 1)
        : (currentIndex + (forward ? 1 : -1)) % ordered.length;
    final region = ordered[nextIndex];
    final onEnter = region.onEnter;
    if (onEnter != null) {
      await onEnter();
      return;
    }
    final remembered = region.focusedChild;
    final initial = region.initialFocusNode;
    final FocusNode target;
    if (remembered != null &&
        remembered.canRequestFocus &&
        remembered.context != null) {
      target = remembered;
    } else if (initial != null &&
        initial.canRequestFocus &&
        initial.context != null) {
      target = initial;
    } else if (region.traversalDescendants.isNotEmpty) {
      target = region.traversalDescendants.first;
    } else {
      target = region;
    }
    target.requestFocus();
    final targetContext = target.context;
    if (targetContext != null) {
      unawaited(Scrollable.ensureVisible(targetContext));
    }
  }
}

class FocusRegion extends StatefulWidget {
  const FocusRegion({
    super.key,
    required this.role,
    required this.label,
    required this.child,
    this.initialFocusNode,
    this.onEnter,
  });

  final FocusRegionRole role;
  final String label;
  final Widget child;
  final FocusNode? initialFocusNode;

  final Future<bool> Function()? onEnter;

  @override
  State<FocusRegion> createState() => _FocusRegionState();
}

class _FocusRegionState extends State<FocusRegion> {
  late final _RegionFocusScopeNode _node;

  @override
  void initState() {
    super.initState();
    _node = _RegionFocusScopeNode(
      widget.role,
      widget.initialFocusNode,
      widget.onEnter,
    );
  }

  @override
  void didUpdateWidget(covariant FocusRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _node
      ..role = widget.role
      ..initialFocusNode = widget.initialFocusNode
      ..onEnter = widget.onEnter;
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: widget.label,
    child: FocusScope(node: _node, child: widget.child),
  );
}

class _RegionFocusScopeNode extends FocusScopeNode {
  _RegionFocusScopeNode(this.role, this.initialFocusNode, this.onEnter)
    : super(traversalEdgeBehavior: TraversalEdgeBehavior.parentScope);

  FocusRegionRole role;
  FocusNode? initialFocusNode;
  Future<bool> Function()? onEnter;
}

class _MoveFocusRegionIntent extends Intent {
  const _MoveFocusRegionIntent(this.forward);

  final bool forward;
}
