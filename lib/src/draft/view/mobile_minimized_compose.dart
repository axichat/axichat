// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'compose_launcher.dart';

class MobileMinimizedComposeFrame extends StatelessWidget {
  const MobileMinimizedComposeFrame({
    super.key,
    required this.draftIds,
    required this.onRestore,
    required this.onDismiss,
    required this.child,
  });

  final List<int> draftIds;
  final ValueChanged<ComposeDraftSeed> onRestore;
  final ValueChanged<int> onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animationDuration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    return BlocConsumer<DraftCubit, DraftState>(
      listenWhen: (previous, current) => previous.items != current.items,
      listener: (context, state) {
        final availableDraftIds = <int>{
          for (final draft in state.items ?? const <Draft>[]) draft.id,
        };
        for (final draftId in List<int>.of(draftIds)) {
          if (!availableDraftIds.contains(draftId)) {
            onDismiss(draftId);
          }
        }
      },
      buildWhen: (previous, current) => previous.items != current.items,
      builder: (context, state) {
        final draftsById = <int, Draft>{
          for (final draft in state.items ?? const <Draft>[]) draft.id: draft,
        };
        final drafts = <Draft>[
          for (final draftId in draftIds) ?draftsById[draftId],
        ];
        return LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AxiAnimatedSize(
                alignment: Alignment.topCenter,
                duration: animationDuration,
                curve: Curves.easeOutCubic,
                child: drafts.isEmpty
                    ? const SizedBox.shrink()
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: math.min(
                            context.sizing.appBarHeight * 3,
                            math.max(
                              0,
                              constraints.maxHeight -
                                  context.sizing.appBarHeight,
                            ),
                          ),
                        ),
                        child: MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          removeBottom: true,
                          child: ListView.builder(
                            key: ValueKey<int>(drafts.last.id),
                            primary: false,
                            reverse: true,
                            itemCount: drafts.length,
                            shrinkWrap: true,
                            itemBuilder: (context, index) {
                              final draft = drafts[drafts.length - index - 1];
                              return _MobileMinimizedDraftRow(
                                key: ValueKey<int>(draft.id),
                                draft: draft,
                                onRestore: onRestore,
                                onDismiss: onDismiss,
                              );
                            },
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: ComposerAttachmentDragScope(
                  enabled: drafts.isNotEmpty,
                  child: child,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MobileMinimizedDraftRow extends StatefulWidget {
  const _MobileMinimizedDraftRow({
    super.key,
    required this.draft,
    required this.onRestore,
    required this.onDismiss,
  });

  final Draft draft;
  final ValueChanged<ComposeDraftSeed> onRestore;
  final ValueChanged<int> onDismiss;

  @override
  State<_MobileMinimizedDraftRow> createState() =>
      _MobileMinimizedDraftRowState();
}

class _MobileMinimizedDraftRowState extends State<_MobileMinimizedDraftRow> {
  final Object _calendarHoverToken = Object();
  CalendarTaskOffGridDragController? _offGridDragController;
  bool _busy = false;
  Object? _hoveredPayload;

  bool get _available => !_busy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.read<CalendarTaskOffGridDragController>();
    if (_offGridDragController == controller) {
      return;
    }
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _calendarHoverToken,
      isActive: false,
    );
    _offGridDragController = controller;
    _syncCalendarHover();
  }

  @override
  void dispose() {
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _calendarHoverToken,
      isActive: false,
    );
    super.dispose();
  }

  void _syncCalendarHover() {
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.composeWindow,
      token: _calendarHoverToken,
      isActive: _hoveredPayload is CalendarDragPayload,
    );
  }

  void _setHoveredPayload(Object? payload) {
    final next = switch (payload) {
      CalendarDragPayload() || ComposerAttachmentDragPayload() => payload,
      _ => null,
    };
    if (identical(_hoveredPayload, next)) {
      return;
    }
    setState(() => _hoveredPayload = next);
    _syncCalendarHover();
  }

  Future<void> _restore() async {
    if (!_available) {
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await prepareResolvedDraftForEditing(
        context,
        widget.draft.id,
      );
      if (!mounted) {
        return;
      }
      if (result is! DraftReadyForEditing) {
        if (result == DraftNotOpened.deleted) widget.onDismiss(widget.draft.id);
        if (result != DraftNotOpened.cancelled) {
          _showFailure(context.l10n.chatDraftUnavailable);
        }
        return;
      }
      final composeDraft = result.draft;
      widget.onRestore(
        ComposeDraftSeed.fromResolvedDraft(
          composeDraft,
          causalToken: composeDraft.draft.causalToken,
        ),
      );
    } on XmppException {
      if (mounted) {
        _showFailure(context.l10n.chatDraftUnavailable);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _acceptDrop(Object payload) {
    _setHoveredPayload(null);
    if (!_available) {
      return;
    }
    unawaited(_appendDrop(payload));
  }

  Future<void> _appendDrop(Object payload) async {
    setState(() => _busy = true);
    try {
      final result = await prepareResolvedDraftForEditing(
        context,
        widget.draft.id,
      );
      if (!mounted) return;
      if (result is! DraftReadyForEditing) {
        if (result == DraftNotOpened.deleted) widget.onDismiss(widget.draft.id);
        if (result != DraftNotOpened.cancelled) {
          _showFailure(context.l10n.chatDraftUnavailable);
        }
        return;
      }
      final causalToken = result.draft.draft.causalToken;
      if (causalToken == null) {
        _showFailure(context.l10n.chatDraftUnavailable);
        return;
      }
      switch (payload) {
        case CalendarDragPayload():
          await context.read<DraftCubit>().appendAttachmentSourceToDraft(
            draftId: widget.draft.id,
            causalToken: causalToken,
            source: CalendarTaskAttachmentImportSource(task: payload.snapshot),
          );
        case ComposerAttachmentDragPayload():
          await context.read<DraftCubit>().appendClonedAttachmentToDraft(
            draftId: widget.draft.id,
            causalToken: causalToken,
            sourceMetadataId: payload.metadataId,
          );
      }
    } on DraftAttachmentAppendException catch (error) {
      if (!mounted) return;
      if (error == DraftAttachmentAppendException.draftUnavailable) {
        widget.onDismiss(widget.draft.id);
        _showFailure(context.l10n.chatDraftUnavailable);
      } else {
        _showFailure(context.l10n.chatAttachmentInaccessible);
      }
    } on XmppException {
      if (mounted) {
        _showFailure(context.l10n.chatAttachmentFailed);
      }
    } on ComposerAttachmentStagingException {
      if (mounted) {
        _showFailure(context.l10n.chatAttachmentFailed);
      }
    } on FileSystemException {
      if (mounted) {
        _showFailure(context.l10n.chatAttachmentFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showFailure(String message) {
    ShadToaster.maybeOf(context)?.show(FeedbackToast.error(message: message));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final l10n = context.l10n;
    final animationDuration = context.reduceOrnamentalMotion
        ? Duration.zero
        : baseAnimationDuration;
    final subject = widget.draft.subject?.trim() ?? '';
    final recipients = widget.draft.jids
        .map((recipient) => recipient.trim())
        .where((recipient) => recipient.isNotEmpty)
        .take(3)
        .join(', ');
    final attachmentCount =
        widget.draft.attachmentMetadataIds.length +
        (widget.draft.calendarTaskIcsMessage == null ? 0 : 1);
    final detail = subject.isNotEmpty
        ? subject
        : recipients.isNotEmpty
        ? recipients
        : l10n.draftNewMessage;
    return DragTarget<Object>(
      hitTestBehavior: HitTestBehavior.translucent,
      onWillAcceptWithDetails: (details) {
        if (!_available ||
            (details.data is! CalendarDragPayload &&
                details.data is! ComposerAttachmentDragPayload)) {
          return false;
        }
        _setHoveredPayload(details.data);
        return true;
      },
      onMove: (details) {
        if (_available) {
          _setHoveredPayload(details.data);
        }
      },
      onLeave: (_) => _setHoveredPayload(null),
      onAcceptWithDetails: (details) => _acceptDrop(details.data),
      builder: (context, _, _) => AnimatedContainer(
        key: ValueKey<String>(
          'mobile-compose-minimized-row-${widget.draft.id}',
        ),
        duration: animationDuration,
        curve: Curves.easeOutCubic,
        constraints: BoxConstraints(minHeight: sizing.appBarHeight),
        decoration: BoxDecoration(
          color: _hoveredPayload == null
              ? colors.card
              : Color.alphaBlend(
                  colors.primary.withValues(
                    alpha: context.motion.tapHoverAlpha,
                  ),
                  colors.card,
                ),
          border: Border(bottom: context.borderSide),
        ),
        child: Row(
          children: [
            Expanded(
              child: AxiListButton(
                onPressed: _available ? _restore : null,
                leading: Icon(
                  LucideIcons.pencilLine,
                  size: sizing.iconButtonIconSize,
                ),
                trailing: attachmentCount > 0
                    ? AxiCountBadge(
                        count: attachmentCount,
                        backgroundColor: colors.primary,
                        borderColor: colors.card,
                        textColor: colors.primaryForeground,
                      )
                    : null,
                semanticLabel: l10n.draftRestore,
                backgroundColor: Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.composeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.small,
                    ),
                    SizedBox(height: spacing.xxs),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.muted,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(right: spacing.s),
              child: AxiIconButton.ghost(
                iconData: LucideIcons.x,
                semanticLabel: l10n.draftCloseComposer,
                onPressed: _available
                    ? () => widget.onDismiss(widget.draft.id)
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
