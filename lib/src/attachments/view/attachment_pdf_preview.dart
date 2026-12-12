// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/bloc/attachment_pdf_cubit.dart';
import 'package:axichat/src/attachments/service/attachment_pdf_session.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AttachmentPdfPreviewContent extends StatelessWidget {
  const AttachmentPdfPreviewContent({
    super.key,
    required this.file,
    required this.maxWidth,
    required this.maxHeight,
  });

  final File file;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(file.path),
    create: (_) => AttachmentPdfCubit(path: file.path)..open(),
    child: SizedBox(
      width: maxWidth,
      child: _PdfPreview(maxHeight: maxHeight),
    ),
  );
}

class _PdfPreview extends StatefulWidget {
  const _PdfPreview({required this.maxHeight});

  final double maxHeight;

  @override
  State<_PdfPreview> createState() => _PdfPreviewState();
}

class _PdfPreviewState extends State<_PdfPreview> {
  final PdfViewerController _viewer = PdfViewerController();
  final FocusNode _pageHeading = FocusNode(
    debugLabel: 'PDF page',
    skipTraversal: true,
  );
  bool _showText = false;

  @override
  void dispose() {
    _pageHeading.dispose();
    super.dispose();
  }

  Future<void> _goToPage(int pageNumber) async {
    final state = context.read<AttachmentPdfCubit>().state;
    if (state.status != AttachmentPdfStatus.ready ||
        pageNumber < 1 ||
        pageNumber > state.pageCount) {
      return;
    }
    _pageHeading.requestFocus();
    await Future.wait([
      context.read<AttachmentPdfCubit>().readPage(pageNumber),
      if (_viewer.isReady && _viewer.documentRef == state.documentRef)
        _viewer.goToPage(pageNumber: pageNumber, duration: Duration.zero),
    ]);
  }

  Future<void> _toggleTextView() async {
    setState(() => _showText = !_showText);
    if (_showText) return;
    final state = context.read<AttachmentPdfCubit>().state;
    final pageNumber = state.pageNumber;
    if (pageNumber != null &&
        _viewer.isReady &&
        _viewer.documentRef == state.documentRef) {
      await _viewer.goToPage(pageNumber: pageNumber, duration: Duration.zero);
    }
  }

  KeyEventResult _handlePageKey(FocusNode node, KeyEvent event) {
    if (!_pageHeading.hasPrimaryFocus ||
        event is! KeyDownEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final state = context.read<AttachmentPdfCubit>().state;
    final pageNumber = state.pageNumber;
    if (pageNumber == null) return KeyEventResult.ignored;
    final target = switch (event.logicalKey) {
      LogicalKeyboardKey.pageUp => pageNumber - 1,
      LogicalKeyboardKey.pageDown => pageNumber + 1,
      LogicalKeyboardKey.home => 1,
      LogicalKeyboardKey.end => state.pageCount,
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    if (target >= 1 && target <= state.pageCount) _goToPage(target);
    return KeyEventResult.handled;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<AttachmentPdfCubit, AttachmentPdfState>(
    builder: (context, state) {
      final l10n = context.l10n;
      final spacing = context.spacing;
      if (state.status == AttachmentPdfStatus.passwordRequired ||
          state.status == AttachmentPdfStatus.passwordRejected ||
          state.status == AttachmentPdfStatus.unlocking) {
        return SizedBox(
          height: context.designMode.isRefined ? null : widget.maxHeight,
          child: _PdfPasswordPrompt(
            rejected: state.status == AttachmentPdfStatus.passwordRejected,
            loading: state.status == AttachmentPdfStatus.unlocking,
          ),
        );
      }
      if (state.status == AttachmentPdfStatus.loading) {
        return SizedBox(
          height: widget.maxHeight,
          child: Center(
            child: Semantics(
              liveRegion: true,
              label: l10n.attachmentPdfLoading,
              child: const AxiProgressIndicator(),
            ),
          ),
        );
      }
      if (state.status == AttachmentPdfStatus.failed ||
          state.status == AttachmentPdfStatus.empty) {
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: context.designMode.isRefined
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                state.status == AttachmentPdfStatus.empty
                    ? l10n.attachmentPdfEmpty
                    : l10n.attachmentPdfOpenFailed,
                style: context.textTheme.p,
              ),
            ),
            if (state.status == AttachmentPdfStatus.failed) ...[
              if (context.designMode.isRefined) SizedBox(height: spacing.m),
              AxiButton.outline(
                onPressed: () => context.read<AttachmentPdfCubit>().open(),
                child: Text(l10n.commonRetry),
              ),
            ],
          ],
        );
        return context.designMode.isRefined
            ? AxiModalSurface(
                padding: EdgeInsets.all(spacing.m),
                child: content,
              )
            : SizedBox(
                height: widget.maxHeight,
                child: Center(child: content),
              );
      }
      final pageNumber = state.pageNumber;
      final documentRef = state.documentRef;
      if (pageNumber == null || documentRef == null) {
        throw StateError('Ready PDF has no document or page');
      }
      final pageControls = <Widget>[
        AxiIconButton.ghost(
          iconData: LucideIcons.chevronLeft,
          semanticLabel: l10n.attachmentPdfPreviousPage,
          tooltip: l10n.attachmentPdfPreviousPage,
          onPressed: pageNumber > 1 ? () => _goToPage(pageNumber - 1) : null,
        ),
        Focus(
          focusNode: _pageHeading,
          skipTraversal: true,
          onKeyEvent: _handlePageKey,
          onFocusChange: (_) => setState(() {}),
          child: Semantics(
            header: true,
            liveRegion: true,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: context.radius,
                  side: context.borderSide.copyWith(
                    color: _pageHeading.hasFocus
                        ? context.colorScheme.ring
                        : Colors.transparent,
                  ),
                ),
              ),
              child: Padding(
                padding: context.designMode.isRefined
                    ? EdgeInsets.all(spacing.xs)
                    : EdgeInsets.zero,
                child: Text(
                  l10n.attachmentPdfPageSummary(pageNumber, state.pageCount),
                  style: context.designMode.isRefined
                      ? context.textTheme.fieldLabel
                      : context.textTheme.p,
                ),
              ),
            ),
          ),
        ),
        AxiIconButton.ghost(
          iconData: LucideIcons.chevronRight,
          semanticLabel: l10n.attachmentPdfNextPage,
          tooltip: l10n.attachmentPdfNextPage,
          onPressed: pageNumber < state.pageCount
              ? () => _goToPage(pageNumber + 1)
              : null,
        ),
      ];
      return SizedBox(
        height: widget.maxHeight,
        child: Column(
          crossAxisAlignment: context.designMode.isRefined
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.center,
          children: [
            ColoredBox(
              color: context.designMode.isRefined
                  ? context.colorScheme.card
                  : Colors.transparent,
              child: Padding(
                padding: context.designMode.isRefined
                    ? EdgeInsets.all(spacing.s)
                    : EdgeInsets.zero,
                child: Wrap(
                  alignment: context.designMode.isRefined
                      ? WrapAlignment.spaceBetween
                      : WrapAlignment.start,
                  spacing: spacing.s,
                  runSpacing: spacing.s,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (context.designMode.isRefined)
                      Wrap(
                        spacing: spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: pageControls,
                      )
                    else
                      ...pageControls,
                    AxiButton(
                      variant: context.designMode.isRefined
                          ? AxiButtonVariant.ghost
                          : AxiButtonVariant.outline,
                      size: context.designMode.isRefined
                          ? AxiButtonSize.toolbar
                          : AxiButtonSize.regular,
                      onPressed: _toggleTextView,
                      child: Text(
                        _showText
                            ? l10n.attachmentPdfShowDocument
                            : l10n.attachmentPdfShowText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: spacing.s),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: _showText,
                    child: ExcludeFocus(
                      excluding: _showText,
                      child: Semantics(
                        label: l10n.attachmentPdfPageSummary(
                          pageNumber,
                          state.pageCount,
                        ),
                        child: PdfViewer(
                          documentRef,
                          key: ValueKey(state.sessionIdentity),
                          controller: _viewer,
                          initialPageNumber: pageNumber,
                          params: PdfViewerParams(
                            backgroundColor: context.colorScheme.background,
                            layoutStrategy: SequentialPagesLayout(
                              margin: spacing.s,
                              spacing: spacing.s,
                            ),
                            pageDropShadow: null,
                            onPageChanged: (page) {
                              if (page == null || !mounted || _showText) return;
                              final current = context
                                  .read<AttachmentPdfCubit>()
                                  .state;
                              if (current.sessionIdentity ==
                                      state.sessionIdentity &&
                                  current.pageNumber != page) {
                                context.read<AttachmentPdfCubit>().readPage(
                                  page,
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_showText)
                    Positioned.fill(
                      child: _PdfPageReading(
                        key: ValueKey((
                          state.sessionIdentity,
                          state.pageNumber,
                        )),
                        state: state,
                        onPageSelected: _goToPage,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _PdfPasswordPrompt extends StatefulWidget {
  const _PdfPasswordPrompt({required this.rejected, required this.loading});
  final bool rejected;
  final bool loading;

  @override
  State<_PdfPasswordPrompt> createState() => _PdfPasswordPromptState();
}

class _PdfPasswordPromptState extends State<_PdfPasswordPrompt> {
  final TextEditingController _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _password.text;
    context.read<AttachmentPdfCubit>().submitPassword(password);
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final l10n = context.l10n;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: context.designMode.isRefined
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            widget.rejected
                ? l10n.attachmentPdfPasswordIncorrect
                : l10n.attachmentPdfPasswordRequired,
            style: context.designMode.isRefined
                ? (widget.rejected
                      ? context.textTheme.error
                      : context.textTheme.p)
                : context.textTheme.p,
          ),
        ),
        SizedBox(height: context.designMode.isRefined ? spacing.m : spacing.s),
        if (context.designMode.isRefined)
          PasswordInput(
            controller: _password,
            semanticsLabel: l10n.attachmentPdfPasswordLabel,
            readOnly: widget.loading,
            maxLength: null,
            textInputAction: TextInputAction.done,
            onSubmitted: widget.loading ? null : (_) => _submit(),
          )
        else
          AxiTextField(
            controller: _password,
            obscureText: true,
            readOnly: widget.loading,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.attachmentPdfPasswordLabel,
            ),
            onSubmitted: widget.loading ? null : (_) => _submit(),
          ),
        SizedBox(height: context.designMode.isRefined ? spacing.l : spacing.s),
        AxiButton.primary(
          onPressed: widget.loading ? null : _submit,
          loading: widget.loading,
          widthBehavior: AxiButtonWidth.expand,
          child: Text(l10n.attachmentPdfUnlock),
        ),
      ],
    );
    if (context.designMode.isRefined) {
      return AxiModalSurface(
        padding: EdgeInsets.all(spacing.m),
        child: SingleChildScrollView(child: content),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
          child: content,
        ),
      ),
    );
  }
}

class _PdfPageReading extends StatelessWidget {
  const _PdfPageReading({
    super.key,
    required this.state,
    required this.onPageSelected,
  });
  final AttachmentPdfState state;
  final ValueChanged<int> onPageSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final page = state.page;
    return AxiModalSurface(
      backgroundColor: context.colorScheme.background,
      padding: EdgeInsets.all(context.spacing.m),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.pageStatus == AttachmentPdfPageStatus.loading)
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.attachmentPdfPageLoading,
                  style: context.textTheme.p,
                ),
              ),
            if (state.pageStatus == AttachmentPdfPageStatus.failed) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.attachmentPdfPageFailed,
                  style: context.textTheme.p,
                ),
              ),
              if (context.designMode.isRefined)
                SizedBox(height: context.spacing.m),
              AxiButton.outline(
                onPressed: () {
                  final number = state.pageNumber;
                  if (number != null) onPageSelected(number);
                },
                child: Text(l10n.commonRetry),
              ),
            ],
            if (state.pageStatus == AttachmentPdfPageStatus.imageOnly)
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.attachmentPdfImageOnly,
                  style: context.textTheme.p,
                ),
              ),
            if (page != null) ...[
              if (page.text.isNotEmpty)
                SelectableText(page.text, style: context.textTheme.p),
              if (page.truncated)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.attachmentPdfTextTruncated,
                    style: context.textTheme.muted,
                  ),
                ),
              if (page.links.isNotEmpty) ...[
                SizedBox(height: context.spacing.m),
                Semantics(
                  header: true,
                  child: Text(
                    l10n.attachmentPdfPageLinks,
                    style: context.textTheme.p,
                  ),
                ),
                AxiCollectionFocus(
                  itemKeys: [
                    for (final link in page.links)
                      (state.pageNumber, link.sourceIndex),
                  ],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final AttachmentPdfPageLink link in page.links)
                        AxiCollectionItem(
                          key: ValueKey((state.pageNumber, link.sourceIndex)),
                          itemKey: (state.pageNumber, link.sourceIndex),
                          builder: (context, focusNode) {
                            final uri = link.uri;
                            final destination = link.destinationPage;
                            return AxiButton.link(
                              constrainChild: true,
                              focusNode: focusNode,
                              skipTraversal: true,
                              semanticLink: uri,
                              onPressed: uri != null
                                  ? () => openAxiLink(
                                      context,
                                      link: uri.toString(),
                                    )
                                  : destination != null
                                  ? () => onPageSelected(destination)
                                  : null,
                              child: Text(
                                uri != null
                                    ? uri.toString()
                                    : l10n.attachmentPdfGoToPage(destination!),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
