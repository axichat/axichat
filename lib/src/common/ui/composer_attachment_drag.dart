// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

@immutable
class ComposerAttachmentDragPayload {
  const ComposerAttachmentDragPayload({required this.metadataId});

  final String metadataId;
}

class ComposerAttachmentDragScope extends InheritedWidget {
  const ComposerAttachmentDragScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool enabledOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ComposerAttachmentDragScope>()
            ?.enabled ??
        false;
  }

  @override
  bool updateShouldNotify(ComposerAttachmentDragScope oldWidget) {
    return enabled != oldWidget.enabled;
  }
}

class ComposerAttachmentDragSource extends StatelessWidget {
  const ComposerAttachmentDragSource({
    super.key,
    required this.metadataId,
    required this.fileName,
    required this.child,
  });

  final String metadataId;
  final String fileName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final String resolvedMetadataId = metadataId.trim();
    if (!ComposerAttachmentDragScope.enabledOf(context) ||
        resolvedMetadataId.isEmpty) {
      return child;
    }
    return LongPressDraggable<ComposerAttachmentDragPayload>(
      data: ComposerAttachmentDragPayload(metadataId: resolvedMetadataId),
      rootOverlay: true,
      maxSimultaneousDrags: 1,
      feedback: ShadTheme(
        data: ShadTheme.of(context),
        child: _ComposerAttachmentDragFeedback(fileName: fileName),
      ),
      child: child,
    );
  }
}

class _ComposerAttachmentDragFeedback extends StatelessWidget {
  const _ComposerAttachmentDragFeedback({required this.fileName});

  final String fileName;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: context.sizing.menuMaxWidth),
        child: AxiModalSurface(
          padding: EdgeInsets.all(context.spacing.s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: context.spacing.xs,
            children: [
              Icon(
                LucideIcons.paperclip,
                size: context.sizing.menuItemIconSize,
                color: context.colorScheme.primary,
              ),
              Flexible(
                child: Text(
                  sanitizeUnicodeControls(fileName).value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.small,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
