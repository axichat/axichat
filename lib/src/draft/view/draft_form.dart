// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'package:async/async.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/interop/calendar_task_attachment_import_source.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/attachments/view/pending_attachment_preview.dart';
import 'package:axichat/src/common/attachment_drop.dart';
import 'package:axichat/src/common/attachment_import_source.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/draft_forwarded_content.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/draft_composer_view.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

class DraftForm extends StatefulWidget {
  const DraftForm({
    super.key,
    this.reopening = false,
    this.onReopened,
    this.id,
    this.causalToken,
    this.body = '',
    this.subject = '',
    this.quoteTarget,
    this.attachmentMetadataIds = const [],
    this.forwardedBlocks = const <DraftForwardedBlock>[],
    this.forwardedSourceAttachmentMetadataIds = const <String>[],
    this.autosaveEnabled = false,
    required this.initialRecipients,
    this.initialDraftRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
    this.suggestionAddresses = const <String>{},
    this.suggestionDomains = const <String>{},
    this.recipientCountAdjustment = 0,
    this.subjectTrailing,
    this.banner,
    this.onRecipientSelectionChanged,
    this.onClosed,
    this.onDiscarded,
    this.onDraftSaved,
    this.minimumContentHeight,
  }) : assert(!reopening || onReopened != null);

  final bool reopening;
  final ValueChanged<ResolvedDraft?>? onReopened;
  final int? id;
  final DraftCausalToken? causalToken;
  final String body;
  final String subject;
  final DraftQuoteTarget? quoteTarget;
  final List<String> attachmentMetadataIds;
  final List<DraftForwardedBlock> forwardedBlocks;
  final List<String> forwardedSourceAttachmentMetadataIds;
  final bool autosaveEnabled;
  final List<ComposerRecipient> initialRecipients;
  final Map<ComposerRecipientKey, DraftRecipientData> initialDraftRecipients;
  final Set<String> suggestionAddresses;
  final Set<String> suggestionDomains;
  final int recipientCountAdjustment;
  final Widget? subjectTrailing;
  final Widget? banner;
  final ValueChanged<({String? chatId, List<String> recipientKeys})>?
  onRecipientSelectionChanged;
  final VoidCallback? onClosed;
  final VoidCallback? onDiscarded;
  final FutureOr<void> Function(Draft)? onDraftSaved;
  final double? minimumContentHeight;

  @override
  State<DraftForm> createState() => DraftFormState();
}

enum _DraftFormCloseAction { save, discard, cancel }

enum _DraftSaveReason { manual, autosave, minimize }

enum DraftAttachmentHydrationException implements Exception { incomplete }

final class _DraftAttachmentRelease {
  const _DraftAttachmentRelease({
    required this.draftPersistenceOperation,
    required this.pendingAttachments,
    required this.seedAttachmentMetadataIds,
    required this.retainedAttachmentMetadataIds,
  });

  final ({Future<void> completion, Future<Draft?> persistedDraft})?
  draftPersistenceOperation;
  final List<PendingAttachment> pendingAttachments;
  final List<String> seedAttachmentMetadataIds;
  final List<String> retainedAttachmentMetadataIds;

  Future<Draft?> get persistedDraft async {
    final operation = draftPersistenceOperation;
    if (operation == null) return null;
    await operation.completion;
    return operation.persistedDraft;
  }
}

final class _ConvertedForwardRange {
  const _ConvertedForwardRange({required this.start, required this.end});

  final int start;
  final int end;

  _ConvertedForwardRange shift(int delta) {
    return _ConvertedForwardRange(start: start + delta, end: end + delta);
  }

  _ConvertedForwardRange replace({required int start, required int end}) {
    return _ConvertedForwardRange(start: start, end: end);
  }
}

class DraftFormState extends State<DraftForm> {
  final _formKey = GlobalKey<FormState>();
  bool _showValidationMessages = false;
  String? _sendErrorMessage;
  late final TextEditingController _bodyTextController;
  late final TextEditingController _subjectTextController;
  late final FocusNode _bodyFocusNode;
  late final FocusNode _subjectFocusNode;
  final TextEditingController _recipientInputController =
      TextEditingController();
  final FocusNode _recipientInputFocusNode = FocusNode();
  bool _showPendingRecipientError = false;
  final UndoHistoryController _bodyUndoController = UndoHistoryController();
  final Object _recipientTextInputTapRegionGroup = Object();
  late List<ComposerRecipient> _recipients;
  late Map<ComposerRecipientKey, DraftRecipientData> _draftRecipientsByKey;
  late List<PendingAttachment> _pendingAttachments;
  late List<DraftForwardedBlock> _forwardedBlocks;
  late List<String> _seedAttachmentMetadataIds;
  late List<String> _persistedAttachmentMetadataIds;
  late Set<String> _unhydratedAttachmentMetadataIds;
  late String _lastBodyText;
  late String _lastSubjectText;
  Map<ComposerRecipientKey, FanOutRecipientState>
  _latestEmailRecipientStatuses = const {};
  bool _partialSendNoticeVisible = false;
  final Map<String, _ConvertedForwardRange> _convertedForwardRanges =
      <String, _ConvertedForwardRange>{};
  final Map<String, bool> _forwardPreviewShowImages = <String, bool>{};
  final Map<String, bool> _forwardPreviewUnblockedOriginal = <String, bool>{};
  bool _hydrationScheduled = false;
  bool _forwardAttachmentCloneScheduled = false;
  late bool _attachmentHydrationComplete;
  late bool _forwardAttachmentCloneComplete;

  late var id = widget.id;
  late DraftCausalToken? _baseCausalToken = widget.causalToken;
  bool _loadingAttachments = false;
  bool _addingAttachment = false;
  late final String _sendOwnerId = 'draft-form-${identityHashCode(this)}';
  bool _savingDraft = false;
  bool _discardingDraft = false;
  bool _duplicatingDraft = false;
  Set<String> _draftSubmittedAttachmentKeys = const <String>{};
  bool _preparingSend = false;
  bool _sendCompletionHandled = false;
  bool _seedAttachmentCleanupHandled = false;
  bool _autosaveEnabled = false;
  bool _updatingAutosavePreference = false;
  Timer? _autosaveTimer;
  Timer? _autosaveSavedIndicatorTimer;
  List<Object?>? _lastSavedSignature;
  DateTime? _lastAutosaveAt;
  bool _autosaveInFlight = false;
  ({Future<void> completion, Future<Draft?> persistedDraft})?
  _draftPersistenceOperation;
  Future<void>? _autosavePreferenceOperation;
  Future<ResolvedDraft?>? _reopenOperation;
  Future<void>? _attachmentSnapshotOperation;
  Future<void>? _attachmentHydrationOperation;
  Future<void>? _attachmentPreparationOperation;
  CancelableCompleter<void>? _attachmentHydrationCancellation;
  CancelableCompleter<void>? _attachmentPreparationCancellation;
  Future<void> Function(String)? _deleteDraftAttachmentMetadata;
  late final String _draftComposerStagingSessionId = const Uuid().v4();
  int _saveEpoch = 0;
  bool _attachmentReleaseClaimed = false;

  Future<int?> persistForMinimize() async {
    if (!_requireResolvedRecipientInput()) {
      return null;
    }
    if (widget.reopening ||
        _preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return null;
    }
    var persisted = false;
    setState(() => _savingDraft = true);
    _autosaveTimer?.cancel();
    try {
      await _awaitDraftPersistenceReadiness();
      if (!mounted ||
          _discardingDraft ||
          context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
        return null;
      }
      final readyDraftId = _unchangedPersistedDraftId();
      if (readyDraftId != null) {
        persisted = true;
        return readyDraftId;
      }
      _ensureDraftAttachmentPersistenceReady();
      final draft = await _saveDraft(reason: _DraftSaveReason.minimize);
      if (draft == null || !mounted) {
        return null;
      }
      persisted = true;
      return draft.id;
    } finally {
      if (mounted) {
        setState(() => _savingDraft = false);
        if (!persisted) {
          _scheduleAutosave();
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _recipientInputController.addListener(_handleRecipientInputChanged);
    _forwardedBlocks = List<DraftForwardedBlock>.from(
      widget.forwardedBlocks,
      growable: false,
    );
    _seedAttachmentMetadataIds = List<String>.from(
      widget.attachmentMetadataIds,
      growable: false,
    );
    _persistedAttachmentMetadataIds = widget.id == null
        ? const <String>[]
        : _normalizedMetadataIds(widget.attachmentMetadataIds);
    _unhydratedAttachmentMetadataIds = _normalizedMetadataIds(
      _seedAttachmentMetadataIds,
    ).toSet();
    _attachmentHydrationComplete =
        _normalizedMetadataIds(_seedAttachmentMetadataIds).isEmpty &&
        _normalizedMetadataIds(
          widget.forwardedSourceAttachmentMetadataIds,
        ).isEmpty;
    _forwardAttachmentCloneComplete =
        widget.forwardedSourceAttachmentMetadataIds.isEmpty;
    final initialBodyText = _initialBodyTextWithConvertedForwards(
      _initialBodyTextWithPlainForwards(widget.body),
    );
    _lastBodyText = initialBodyText;
    _bodyTextController = TextEditingController(text: initialBodyText)
      ..addListener(_bodyListener);
    _lastSubjectText = widget.subject;
    _subjectTextController = TextEditingController(text: widget.subject)
      ..addListener(_subjectListener);
    _bodyFocusNode = FocusNode();
    _subjectFocusNode = FocusNode();
    _pendingAttachments = const [];
    _recipients = widget.initialRecipients
        .where(
          (recipient) =>
              !isAxiImServerAnnouncementRecipientTarget(recipient.target),
        )
        .toList();
    _draftRecipientsByKey =
        Map<ComposerRecipientKey, DraftRecipientData>.from(
          widget.initialDraftRecipients,
        )..removeWhere(
          (key, _) =>
              !_recipients.any((recipient) => recipient.recipientKey == key),
        );
    _autosaveEnabled = widget.autosaveEnabled;
    _lastSavedSignature = _savedSignatureFromSeed();
    unawaited(_reopen());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    if (_hydrationScheduled ||
        (_seedAttachmentMetadataIds.isEmpty &&
            widget.forwardedSourceAttachmentMetadataIds.isEmpty)) {
      return;
    }
    _hydrationScheduled = true;
    _loadingAttachments = true;
    unawaited(_hydrateAttachments());
  }

  @override
  void didUpdateWidget(covariant DraftForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reopening && !widget.reopening) {
      _scheduleAutosave();
    }
    final newId = widget.id;
    if (newId != null && newId != id) {
      id = newId;
    }
    if (oldWidget.id == widget.id &&
        oldWidget.quoteTarget != widget.quoteTarget) {
      _scheduleAutosave();
    }
    unawaited(_reopen());
  }

  @override
  void dispose() {
    final deleteDraftAttachmentMetadata = _deleteDraftAttachmentMetadata;
    final attachmentRelease = deleteDraftAttachmentMetadata == null
        ? null
        : _claimDraftAttachmentRelease();
    if (deleteDraftAttachmentMetadata != null && attachmentRelease != null) {
      unawaited(
        _releaseDraftComposerAttachmentsAfterPersistence(
          attachmentRelease: attachmentRelease,
          deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
        ),
      );
    } else {
      _stopDraftWork();
    }
    _bodyTextController.removeListener(_bodyListener);
    _bodyTextController.dispose();
    _subjectTextController.removeListener(_subjectListener);
    _subjectTextController.dispose();
    _bodyFocusNode.dispose();
    _recipientInputController
      ..removeListener(_handleRecipientInputChanged)
      ..dispose();
    _recipientInputFocusNode.dispose();
    _subjectFocusNode.dispose();
    _bodyUndoController.dispose();
    super.dispose();
  }

  String _initialBodyTextWithConvertedForwards(String introText) {
    var bodyText = introText;
    _convertedForwardRanges.clear();
    for (final block in _forwardedBlocks) {
      if (!block.isConverted) {
        continue;
      }
      final convertedText = block.convertedText ?? '';
      if (convertedText.trim().isEmpty) {
        continue;
      }
      final separator = bodyText.trim().isEmpty ? '' : '\n\n';
      final start = bodyText.length + separator.length;
      bodyText = '$bodyText$separator$convertedText';
      _convertedForwardRanges[block.blockId] = _ConvertedForwardRange(
        start: start,
        end: bodyText.length,
      );
    }
    return bodyText;
  }

  String _initialBodyTextWithPlainForwards(String introText) {
    if (_forwardedBlocks.isEmpty) {
      return introText;
    }
    final retainedBlocks = <DraftForwardedBlock>[];
    var bodyText = introText;
    for (final block in _forwardedBlocks) {
      if (_shouldPreviewForwardedBlock(block)) {
        retainedBlocks.add(block);
        continue;
      }
      final forwardedText = block.isConverted
          ? block.activePlainText
          : DraftForwardedContent.plainForwardedBlock(block);
      if (forwardedText.trim().isEmpty) {
        continue;
      }
      final separator = bodyText.trim().isEmpty ? '' : '\n\n';
      bodyText = '$bodyText$separator$forwardedText';
    }
    _forwardedBlocks = retainedBlocks;
    return bodyText;
  }

  bool _shouldPreviewForwardedBlock(DraftForwardedBlock block) {
    final normalizedHtml = HtmlContentCodec.normalizeHtml(block.originalHtml);
    if (normalizedHtml == null) {
      return false;
    }
    final derivation = HtmlContentCodec.emailDerivations(normalizedHtml);
    return HtmlContentCodec.shouldRenderRichEmailHtml(
      normalizedHtmlBody: normalizedHtml,
      normalizedHtmlText: derivation.visibleBodyText,
      renderedText: block.originalPlainText,
      derivation: derivation,
    );
  }

  void _bodyListener() {
    if (!mounted) {
      return;
    }
    final nextText = _bodyTextController.text;
    if (nextText == _lastBodyText) {
      return;
    }
    _updateConvertedForwardRanges(
      previousText: _lastBodyText,
      nextText: nextText,
    );
    _lastBodyText = nextText;
    _syncConvertedForwardBlocksFromBody();
    setState(() {
      _sendErrorMessage = null;
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
    });
    _scheduleAutosave();
  }

  void _updateConvertedForwardRanges({
    required String previousText,
    required String nextText,
  }) {
    if (_convertedForwardRanges.isEmpty || previousText == nextText) {
      return;
    }
    var prefixLength = 0;
    final shortestLength = previousText.length < nextText.length
        ? previousText.length
        : nextText.length;
    while (prefixLength < shortestLength &&
        previousText.codeUnitAt(prefixLength) ==
            nextText.codeUnitAt(prefixLength)) {
      prefixLength += 1;
    }
    var previousSuffix = previousText.length;
    var nextSuffix = nextText.length;
    while (previousSuffix > prefixLength &&
        nextSuffix > prefixLength &&
        previousText.codeUnitAt(previousSuffix - 1) ==
            nextText.codeUnitAt(nextSuffix - 1)) {
      previousSuffix -= 1;
      nextSuffix -= 1;
    }
    final delta = nextText.length - previousText.length;
    final updated = <String, _ConvertedForwardRange>{};
    for (final entry in _convertedForwardRanges.entries) {
      final range = entry.value;
      if (previousSuffix <= range.start) {
        updated[entry.key] = range.shift(delta);
        continue;
      }
      if (prefixLength >= range.end) {
        updated[entry.key] = range;
        continue;
      }
      final nextStart = range.start < prefixLength ? range.start : prefixLength;
      final nextEnd = (range.end + delta)
          .clamp(nextStart, nextText.length)
          .toInt();
      updated[entry.key] = range.replace(start: nextStart, end: nextEnd);
    }
    _convertedForwardRanges
      ..clear()
      ..addAll(updated);
  }

  void _syncConvertedForwardBlocksFromBody() {
    if (_convertedForwardRanges.isEmpty) {
      return;
    }
    final bodyText = _bodyTextController.text;
    _forwardedBlocks = _forwardedBlocks
        .map((block) {
          if (!block.isConverted) {
            return block;
          }
          final range = _convertedForwardRanges[block.blockId];
          if (range == null) {
            return block;
          }
          final start = range.start.clamp(0, bodyText.length).toInt();
          final end = range.end.clamp(start, bodyText.length).toInt();
          return block.copyWith(convertedText: bodyText.substring(start, end));
        })
        .toList(growable: false);
  }

  void _subjectListener() {
    if (!mounted) {
      return;
    }
    final nextText = _subjectTextController.text;
    if (nextText == _lastSubjectText) {
      return;
    }
    _lastSubjectText = nextText;
    setState(() {
      _sendErrorMessage = null;
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
    });
    _scheduleAutosave();
  }

  void _handleTaskDrop(CalendarDragPayload payload) {
    unawaited(_addCalendarTaskAttachment(payload));
  }

  Future<void> _addCalendarTaskAttachment(CalendarDragPayload payload) =>
      _handleAttachmentsDropped(
        DroppedAttachmentSourceResult(
          sources: <AttachmentImportSource>[
            CalendarTaskAttachmentImportSource(task: payload.snapshot),
          ],
          skippedCount: 0,
        ),
      );

  Widget? _composerBanner(Widget? baseBanner) {
    final banners = <Widget>[
      if (_partialSendNoticeVisible) const _DraftPartialSendBanner(),
      ?baseBanner,
    ];
    if (banners.isEmpty) {
      return null;
    }
    if (banners.length == 1) {
      return banners.single;
    }
    return Column(mainAxisSize: MainAxisSize.min, children: banners);
  }

  Widget? _forwardedPreview(double baseFontSize, {required bool enabled}) {
    if (_forwardedBlocks.isEmpty) {
      return null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final block in _forwardedBlocks)
          _DraftForwardedBlockPreview(
            enabled: enabled,
            block: block,
            showImages: _forwardPreviewShowImages[block.blockId] == true,
            originalContentUnblocked:
                _forwardPreviewUnblockedOriginal[block.blockId] == true,
            baseFontSize: baseFontSize,
            onShowImages: () => _handleForwardShowImages(block.blockId),
            onUnblockOriginal: () =>
                _handleForwardUnblockOriginal(block.blockId),
            onConvert: () => _handleForwardConvert(block),
            onRestore: () => _handleForwardRestore(block),
            onLinkTap: (url) => unawaited(_handleForwardPreviewLinkTap(url)),
          ),
      ],
    );
  }

  void _handleForwardShowImages(String blockId) {
    if (_savingDraft || _discardingDraft) {
      return;
    }
    setState(() {
      _forwardPreviewShowImages[blockId] = true;
    });
  }

  Future<void> _handleForwardUnblockOriginal(String blockId) async {
    if (_savingDraft || _discardingDraft) {
      return;
    }
    final l10n = context.l10n;
    final confirmed = await confirm(
      context,
      title: l10n.chatEmailOriginalContentConfirmTitle,
      message: l10n.chatEmailOriginalContentConfirmMessage,
      confirmLabel: l10n.chatEmailViewOriginalButton,
      destructiveConfirm: false,
    );
    if (!mounted || confirmed != true || _savingDraft || _discardingDraft) {
      return;
    }
    setState(() {
      _forwardPreviewUnblockedOriginal[blockId] = true;
    });
  }

  void _handleForwardConvert(DraftForwardedBlock block) {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        block.isConverted) {
      return;
    }
    final text = DraftForwardedContent.plainForwardedBlock(block);
    final separator = _bodyTextController.text.trim().isEmpty ? '' : '\n\n';
    final start = _bodyTextController.text.length + separator.length;
    final nextText = '${_bodyTextController.text}$separator$text';
    _convertedForwardRanges[block.blockId] = _ConvertedForwardRange(
      start: start,
      end: nextText.length,
    );
    _replaceForwardedBlock(block.asConverted(text));
    _lastBodyText = nextText;
    _bodyTextController.value = _bodyTextController.value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
      composing: TextRange.empty,
    );
    _bodyFocusNode.requestFocus();
    _scheduleAutosave();
  }

  Future<void> _handleForwardRestore(DraftForwardedBlock block) async {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        !block.isConverted) {
      return;
    }
    final restore = await showFadeScaleDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final pop = Navigator.of(dialogContext).pop;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: dialogContext.sizing.dialogMaxWidth,
          ),
          title: Text(
            dialogContext.l10n.draftForwardRestoreTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          description: Text(dialogContext.l10n.draftForwardRestoreMessage),
          actions: [
            AxiButton.outline(
              onPressed: () => pop(false),
              child: Text(dialogContext.l10n.commonCancel),
            ),
            AxiButton.primary(
              onPressed: () => pop(true),
              child: Text(dialogContext.l10n.draftForwardRestoreAction),
            ),
          ],
        );
      },
    );
    if (!mounted ||
        restore != true ||
        _preparingSend ||
        _savingDraft ||
        _discardingDraft) {
      return;
    }
    _removeConvertedForwardText(block.blockId);
    _replaceForwardedBlock(block.restoredOriginal());
    _scheduleAutosave();
  }

  void _removeConvertedForwardText(String blockId) {
    final range = _convertedForwardRanges.remove(blockId);
    if (range == null) {
      return;
    }
    final bodyText = _bodyTextController.text;
    final removal = _convertedForwardRemovalRange(range, bodyText);
    var nextText = bodyText.replaceRange(removal.start, removal.end, '');
    nextText = _collapseTrailingForwardSeparators(nextText);
    _bodyTextController.value = _bodyTextController.value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(
        offset: removal.start.clamp(0, nextText.length).toInt(),
      ),
      composing: TextRange.empty,
    );
    _lastBodyText = nextText;
  }

  void _replaceForwardedBlock(DraftForwardedBlock replacement) {
    setState(() {
      _forwardedBlocks = _forwardedBlocks
          .map(
            (block) =>
                block.blockId == replacement.blockId ? replacement : block,
          )
          .toList(growable: false);
    });
  }

  Future<void> _handleForwardPreviewLinkTap(String url) async {
    if (!mounted) return;
    final l10n = context.l10n;
    final report = assessLinkSafety(raw: url, kind: LinkSafetyKind.message);
    if (report == null || !report.isSafe) {
      _showToast(l10n.chatInvalidLink(url.trim()));
      return;
    }
    final hostLabel = formatLinkSchemeHostLabel(report);
    final baseMessage = report.needsWarning
        ? l10n.chatOpenLinkWarningMessage(report.displayUri, hostLabel)
        : l10n.chatOpenLinkMessage(report.displayUri, hostLabel);
    final warningBlock = formatLinkWarningText(report.warnings);
    final action = await showLinkActionDialog(
      context,
      title: l10n.chatOpenLinkTitle,
      message: '$baseMessage$warningBlock',
      openLabel: l10n.chatOpenLinkConfirm,
      copyLabel: l10n.chatActionCopy,
      cancelLabel: l10n.commonCancel,
    );
    if (action == null) return;
    if (action == LinkAction.copy) {
      await Clipboard.setData(ClipboardData(text: report.displayUri));
      return;
    }
    final launched = await launchUrl(
      report.uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      _showToast(l10n.chatUnableToOpenHost(report.displayHost));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settingsState = context.watch<SettingsCubit>().state;
    final endpointConfig = settingsState.endpointConfig;

    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, profileState) {
        final profileJid = profileState.jid;
        final resolvedProfileJid = profileJid.trim();
        final String? selfJid = resolvedProfileJid.isNotEmpty
            ? resolvedProfileJid
            : null;
        final selfIdentity = SelfAvatar(
          jid: selfJid,
          avatar: Avatar.tryParse(path: profileState.avatarPath, hash: null),
          hydrating: profileState.avatarHydrating,
        );
        return BlocBuilder<RosterCubit, RosterState>(
          builder: (context, rosterState) {
            final rosterItems = rosterState.items ?? const <RosterItem>[];
            return BlocBuilder<ChatsCubit, ChatsState>(
              builder: (context, chatsState) {
                final chats = chatsState.items ?? const <Chat>[];
                final autovalidateMode = _showValidationMessages
                    ? AutovalidateMode.always
                    : AutovalidateMode.disabled;
                return SingleChildScrollView(
                  padding: widget.minimumContentHeight == null
                      ? EdgeInsets.only(
                          bottom: MediaQuery.viewPaddingOf(context).bottom,
                        )
                      : EdgeInsets.only(
                          bottom:
                              MediaQuery.viewPaddingOf(context).bottom +
                              MediaQuery.viewInsetsOf(context).bottom +
                              context.spacing.l,
                        ),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: autovalidateMode,
                    child: BlocConsumer<DraftCubit, DraftState>(
                      listener: (context, state) {
                        if (state is DraftSending) {
                          if (state.ownerId == _sendOwnerId && mounted) {
                            setState(() {
                              _sendErrorMessage = null;
                              _partialSendNoticeVisible = false;
                              if (!state.preparing) {
                                _pendingAttachments = _pendingAttachments
                                    .map(
                                      (pending) => pending.copyWith(
                                        status:
                                            PendingAttachmentStatus.uploading,
                                        clearErrorMessage: true,
                                      ),
                                    )
                                    .toList();
                              }
                            });
                          }
                        } else if (state is DraftFailure) {
                          if (state.ownerId != _sendOwnerId) return;
                          if (mounted) {
                            setState(() {
                              _sendErrorMessage = _draftFailureMessage(
                                state.type,
                                l10n,
                              );
                            });
                          }
                        }
                      },
                      builder: (context, state) {
                        final sendFlowActive =
                            _preparingSend ||
                            state.isSendingOwner(_sendOwnerId);
                        final enabled =
                            !widget.reopening &&
                            !sendFlowActive &&
                            !_savingDraft &&
                            !_discardingDraft &&
                            !_duplicatingDraft;
                        final editable = enabled;
                        final bodyText = _bodyTextController.text.trim();
                        final subjectText = _subjectTextController.text.trim();
                        final pendingAttachments = _pendingAttachments;
                        final hasAttachments = pendingAttachments.isNotEmpty;
                        final hasForwardedBlocks = _forwardedBlocks.isNotEmpty;
                        final hasQuoteTarget = widget.quoteTarget != null;
                        final hasPreparingAttachments = pendingAttachments.any(
                          (pending) => pending.isPreparing,
                        );
                        final activeRecipients = _recipients.includedRecipients;
                        final hasActiveRecipients = activeRecipients.isNotEmpty;
                        final hasEmailRecipients =
                            activeRecipients.hasEmailRecipients;
                        final hasContent = _hasContent();
                        final recipientCount = activeRecipients.length;
                        var effectiveRecipientCount =
                            recipientCount - widget.recipientCountAdjustment;
                        if (effectiveRecipientCount < 0) {
                          effectiveRecipientCount = 0;
                        }
                        final recipientOnlyDraftAllowed =
                            effectiveRecipientCount > 0;
                        final canSave =
                            editable &&
                            (recipientOnlyDraftAllowed ||
                                _hasMeaningfulBodyText(bodyText) ||
                                subjectText.isNotEmpty ||
                                hasQuoteTarget ||
                                hasAttachments ||
                                hasForwardedBlocks);
                        final canDiscard =
                            enabled &&
                            (id != null ||
                                recipientOnlyDraftAllowed ||
                                _hasMeaningfulBodyText(bodyText) ||
                                subjectText.isNotEmpty ||
                                hasQuoteTarget ||
                                hasAttachments ||
                                hasForwardedBlocks);
                        final draftRevisionCurrent = state.canSendValue(
                          draftId: id,
                          causalToken: _baseCausalToken,
                        );
                        final sendBlocker = switch (draftRevisionCurrent) {
                          false => l10n.draftConflictSendBlocked,
                          true
                              when activeRecipients.any(
                                (recipient) => !recipient.available,
                              ) =>
                            l10n.chatComposerDraftRecipientsUnavailable,
                          true => _sendValidationMessage(
                            hasActiveRecipients: hasActiveRecipients,
                            hasContent: hasContent,
                            emailRecipientsUnavailable:
                                !endpointConfig.smtpEnabled &&
                                hasEmailRecipients,
                          ),
                        };
                        final bool showSendBlockerMessage =
                            _showValidationMessages &&
                            sendBlocker != null &&
                            sendBlocker != l10n.draftNoRecipients;
                        final String? sendErrorMessage = _sendErrorMessage;
                        final readyToSend =
                            editable &&
                            sendBlocker == null &&
                            !_addingAttachment &&
                            !_loadingAttachments &&
                            !hasPreparingAttachments;
                        final canSendAsEmail =
                            readyToSend &&
                            _canForceSendRecipientsAsEmail(
                              recipients: activeRecipients,
                              endpointConfig: endpointConfig,
                            );
                        final bool showAutosaveHint =
                            !_hasPendingRecipientInput &&
                            _autosaveEnabled &&
                            _lastAutosaveAt != null &&
                            _sameDraftSignature(
                              _lastSavedSignature,
                              _currentDraftSignature(),
                            );
                        return DraftComposerView(
                          presentation: widget.minimumContentHeight == null
                              ? DraftComposerPresentation.standalone
                              : DraftComposerPresentation.standaloneMobile,
                          minimumContentHeight: widget.minimumContentHeight,
                          enabled: editable,
                          showValidationMessages: _showValidationMessages,
                          recipients: _recipients,
                          recipientInputController: _recipientInputController,
                          recipientInputFocusNode: _recipientInputFocusNode,
                          recipientInputError: _hasPendingRecipientInput
                              ? (_showPendingRecipientError
                                    ? l10n.composerPendingRecipientRequired
                                    : l10n.composerPendingRecipientUnsaved)
                              : null,
                          availableChats: chats,
                          rosterItems: rosterItems,
                          databaseSuggestionAddresses:
                              chatsState.recipientAddressSuggestions,
                          selfJid: selfJid,
                          selfIdentity: selfIdentity,
                          latestStatuses: _latestEmailRecipientStatuses,
                          collapsedRecipientsByDefault: false,
                          suggestionAddresses: widget.suggestionAddresses,
                          suggestionDomains: widget.suggestionDomains,
                          recipientAddError: _recipientAddError,
                          onRecipientAdded: _handleRecipientAdded,
                          onRecipientRemoved: _handleRecipientRemoved,
                          subjectController: _subjectTextController,
                          subjectFocusNode: _subjectFocusNode,
                          bodyController: _bodyTextController,
                          bodyFocusNode: _bodyFocusNode,
                          bodyUndoController: _bodyUndoController,
                          onSubjectSubmitted: _bodyFocusNode.requestFocus,
                          forwardedPreview: _forwardedPreview(
                            settingsState.messageTextSize.fontSize,
                            enabled: editable,
                          ),
                          banner: _composerBanner(widget.banner),
                          subjectTrailing: widget.subjectTrailing,
                          loadingAttachments: _loadingAttachments,
                          loadingAttachmentCount: _normalizedMetadataIds([
                            ...widget.attachmentMetadataIds,
                            ...widget.forwardedSourceAttachmentMetadataIds,
                          ]).length,
                          attachments: _pendingAttachments,
                          addingAttachment: _addingAttachment,
                          onAddAttachment: _handleAttachmentAdded,
                          onAttachmentsDropped:
                              editable &&
                                  !_addingAttachment &&
                                  !_loadingAttachments &&
                                  !hasPreparingAttachments
                              ? _handleAttachmentsDropped
                              : null,
                          onAttachmentRetry: _handlePendingAttachmentRetry,
                          onAttachmentRemove: _handlePendingAttachmentRemoved,
                          onAttachmentPressed: _handlePendingAttachmentPressed,
                          onAttachmentPreview: _showAttachmentPreview,
                          readyToSend: readyToSend,
                          sending: sendFlowActive,
                          disabledSendReason: sendBlocker,
                          onSendPressed: readyToSend ? _handleSendDraft : null,
                          sendContextMenuActions:
                              !editable ||
                                  _addingAttachment ||
                                  _loadingAttachments ||
                                  hasPreparingAttachments ||
                                  !canSendAsEmail
                              ? const <AxiMenuAction>[]
                              : [
                                  AxiMenuAction(
                                    key: 'send-as-email',
                                    label: context.l10n.chatSendAsEmail,
                                    icon: LucideIcons.mail,
                                    onPressed: () async {
                                      _bodyFocusNode.requestFocus();
                                      await _handleSendDraft(forceEmail: true);
                                    },
                                  ),
                                ],
                          showSendBlockerMessage: showSendBlockerMessage,
                          sendBlockerMessage: sendBlocker,
                          sendErrorMessage: sendBlocker == null
                              ? sendErrorMessage
                              : null,
                          showSendingStatus: sendFlowActive,
                          showAutosaveHint: showAutosaveHint,
                          autosaveEnabled: _autosaveEnabled,
                          autosaveSaving: _autosaveInFlight,
                          autosaveUpdating: _updatingAutosavePreference,
                          onAutosaveChanged: _handleAutosaveEnabledChanged,
                          canDiscard: canDiscard,
                          canSave: canSave,
                          canDuplicate: canSave && draftRevisionCurrent,
                          onDiscardPressed: _handleDiscard,
                          onSavePressed: _handleSaveDraft,
                          onDuplicatePressed: _handleDuplicateDraft,
                          onTaskDropped:
                              editable &&
                                  !_addingAttachment &&
                                  !_loadingAttachments &&
                                  !hasPreparingAttachments
                              ? _handleTaskDrop
                              : null,
                          tapRegionGroup: _recipientTextInputTapRegionGroup,
                        );
                      },
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _hydrateAttachments() async {
    final cancellation = CancelableCompleter<void>();
    final cloneDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .cloneDraftAttachmentMetadata;
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    final loadDraftWorkingAttachments = context
        .read<DraftCubit>()
        .loadDraftWorkingAttachments;
    final loadDraftAttachmentSnapshots = context
        .read<DraftCubit>()
        .loadDraftAttachmentSnapshots;
    final attachmentSnapshotOperation = _prepareDraftAttachmentSnapshots(
      cancellation: cancellation,
      cloneDraftAttachmentMetadata: cloneDraftAttachmentMetadata,
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      loadDraftAttachmentSnapshots: (ids) => loadDraftAttachmentSnapshots(
        ids,
        sessionId: _draftComposerStagingSessionId,
      ),
    );
    final operation = _performAttachmentHydration(
      cancellation: cancellation,
      loadWorkingAttachments: (snapshots) => loadDraftWorkingAttachments(
        snapshots: snapshots,
        sessionId: _draftComposerStagingSessionId,
      ),
      attachmentSnapshotOperation: attachmentSnapshotOperation,
    );
    _attachmentHydrationCancellation = cancellation;
    _attachmentSnapshotOperation = attachmentSnapshotOperation;
    _attachmentHydrationOperation = operation;
    try {
      await operation;
    } finally {
      if (identical(
        _attachmentSnapshotOperation,
        attachmentSnapshotOperation,
      )) {
        _attachmentSnapshotOperation = null;
      }
      if (_attachmentHydrationOperation == operation) {
        _attachmentHydrationOperation = null;
      }
      if (identical(_attachmentHydrationCancellation, cancellation)) {
        _attachmentHydrationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
  }

  Future<void> _performAttachmentHydration({
    required CancelableCompleter<void> cancellation,
    required Future<List<PendingAttachment>> Function(List<PendingAttachment>)
    loadWorkingAttachments,
    required Future<void> attachmentSnapshotOperation,
  }) async {
    if (_seedAttachmentMetadataIds.isEmpty &&
        widget.forwardedSourceAttachmentMetadataIds.isEmpty) {
      return;
    }
    try {
      await attachmentSnapshotOperation;
      if (!mounted || cancellation.isCanceled) return;
      final pending = await loadWorkingAttachments(
        _pendingAttachments
            .where((item) => item.status == PendingAttachmentStatus.failed)
            .toList(growable: false),
      );
      if (!mounted || cancellation.isCanceled) {
        await _deleteDraftStagedAttachments(pending);
        return;
      }
      final retainedIds = _pendingAttachments.map((item) => item.id).toSet();
      final restoredById = <String, PendingAttachment>{
        for (final item in pending) item.id: item,
      };
      final retained = <PendingAttachment>[
        for (final item in _pendingAttachments) restoredById[item.id] ?? item,
      ];
      final removed = pending
          .where((item) => !retainedIds.contains(item.id))
          .toList(growable: false);
      final hydratedMetadataIds = _normalizedMetadataIds(
        retained
            .where(
              (attachment) =>
                  attachment.status != PendingAttachmentStatus.failed,
            )
            .map((attachment) => attachment.attachment.metadataId),
      ).toSet();
      final seedMetadataIds = _normalizedMetadataIds(
        _seedAttachmentMetadataIds,
      );
      setState(() {
        _pendingAttachments = retained;
        _unhydratedAttachmentMetadataIds = seedMetadataIds
            .where((metadataId) => !hydratedMetadataIds.contains(metadataId))
            .toSet();
        _attachmentHydrationComplete =
            _forwardAttachmentCloneComplete &&
            seedMetadataIds.every(hydratedMetadataIds.contains);
      });
      await _deleteDraftStagedAttachments(removed);
    } finally {
      if (mounted &&
          identical(_attachmentHydrationCancellation, cancellation)) {
        setState(() => _loadingAttachments = false);
      }
    }
  }

  Future<void> _prepareDraftAttachmentSnapshots({
    required CancelableCompleter<void> cancellation,
    required Future<List<String>> Function(Iterable<String>)
    cloneDraftAttachmentMetadata,
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
    required Future<List<PendingAttachment>> Function(List<String>)
    loadDraftAttachmentSnapshots,
  }) async {
    await _cloneForwardedAttachmentMetadata(
      cancellation: cancellation,
      cloneDraftAttachmentMetadata: cloneDraftAttachmentMetadata,
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
    );
    if (!mounted || cancellation.isCanceled) return;
    final snapshots = await loadDraftAttachmentSnapshots(
      _normalizedMetadataIds(_seedAttachmentMetadataIds),
    );
    if (!mounted || cancellation.isCanceled) {
      await _deleteDraftStagedAttachments(snapshots);
      return;
    }
    setState(() {
      _pendingAttachments = snapshots;
      final availableIds = snapshots
          .where((item) => item.status != PendingAttachmentStatus.failed)
          .map((item) => item.attachment.metadataId)
          .toSet();
      _unhydratedAttachmentMetadataIds.removeAll(availableIds);
      _attachmentHydrationComplete =
          _forwardAttachmentCloneComplete &&
          _unhydratedAttachmentMetadataIds.isEmpty;
    });
  }

  Future<void> _cloneForwardedAttachmentMetadata({
    required CancelableCompleter<void> cancellation,
    required Future<List<String>> Function(Iterable<String>)
    cloneDraftAttachmentMetadata,
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
  }) async {
    if (_forwardAttachmentCloneScheduled ||
        widget.forwardedSourceAttachmentMetadataIds.isEmpty) {
      return;
    }
    _forwardAttachmentCloneScheduled = true;
    final clonedIds = await cloneDraftAttachmentMetadata(
      widget.forwardedSourceAttachmentMetadataIds,
    );
    if (!mounted || cancellation.isCanceled) {
      await _deleteAttachmentMetadataIds(
        deleteDraftAttachmentMetadata,
        clonedIds,
      );
      return;
    }
    _seedAttachmentMetadataIds = [..._seedAttachmentMetadataIds, ...clonedIds];
    _unhydratedAttachmentMetadataIds = _normalizedMetadataIds(
      _seedAttachmentMetadataIds,
    ).toSet();
    _forwardAttachmentCloneComplete =
        _normalizedMetadataIds(clonedIds).length ==
        _normalizedMetadataIds(
          widget.forwardedSourceAttachmentMetadataIds,
        ).length;
  }

  Future<bool> _handleRecipientAdded(Contact target) async {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        isAxiImServerAnnouncementRecipientTarget(target)) {
      return false;
    }
    final address = target.resolvedAddress;
    if (target.needsTransportSelection &&
        address != null &&
        address.isNotEmpty) {
      final transport = await _resolveAddressTransport(address);
      if (!mounted ||
          transport == null ||
          _preparingSend ||
          _savingDraft ||
          _discardingDraft) {
        return false;
      }
      return _applyRecipient(target.withTransport(transport));
    }
    return _applyRecipient(target);
  }

  Future<bool> _ensureRecipientTransports() async {
    final nextRecipients = List<ComposerRecipient>.from(_recipients);
    var updated = false;
    for (var index = 0; index < nextRecipients.length; index++) {
      final recipient = nextRecipients[index];
      if (!recipient.included || !recipient.needsTransportSelection) {
        continue;
      }
      final address = recipient.target.resolvedAddress;
      if (address == null || address.isEmpty) continue;
      final transport = await _resolveAddressTransport(address);
      if (!mounted || transport == null) return false;
      nextRecipients[index] = recipient.withTarget(
        recipient.target.withTransport(transport),
      );
      updated = true;
    }
    if (updated && mounted) {
      setState(() => _recipients = nextRecipients);
      _notifyRecipientSelectionChanged();
    }
    return true;
  }

  List<DraftRecipientSelection> _savedRecipientSelections() =>
      _recipients.standaloneDraftRecipientSelections(
        authoritativeRecipients: _draftRecipientsByKey,
      );

  Future<bool> _resolveRecipientsForSend({required bool forceEmail}) async {
    if (!forceEmail && !await _ensureRecipientTransports()) return false;
    if (!mounted) return false;
    final candidates = <ComposerRecipient, Contact>{};
    for (final recipient in _recipients.includedRecipients) {
      if (!recipient.available) return false;
      var target = recipient.target;
      if (forceEmail && target.configuredTransport != MessageTransport.email) {
        if (recipient.pinned || target.chatType != ChatType.chat) return false;
        final address = target.preferredEmailAddress;
        if (address == null) return false;
        target = Contact.address(
          address: address,
          displayName: target.displayName,
          shareSignatureEnabled: target.shareSignatureEnabled,
          transport: MessageTransport.email,
        );
      }
      candidates[recipient] = target;
    }
    if (candidates.isEmpty) return false;
    try {
      final resolved = await selectDraftConversationRecipients(
        context,
        recipients: [
          for (final entry in candidates.entries)
            entry.key.withTarget(entry.value),
          ..._recipients.where((recipient) => !recipient.included),
        ],
      );
      if (!mounted || resolved == null) return false;
      setState(() {
        _recipients = resolved.values.toList();
        _draftRecipientsByKey = {
          for (final entry in resolved.entries)
            entry.value.recipientKey: ?_draftRecipientsByKey[entry.key],
        };
      });
      _notifyRecipientSelectionChanged();
      return true;
    } on XmppException {
      if (!mounted) return false;
    } on EmailProvisioningException {
      if (!mounted) return false;
    } on EmailServiceException {
      if (!mounted) return false;
    }
    setState(
      () => _sendErrorMessage = context.l10n.conversationAccountUnavailable,
    );
    return false;
  }

  bool _canForceSendRecipientsAsEmail({
    required List<ComposerRecipient> recipients,
    required EndpointConfig endpointConfig,
  }) {
    if (recipients.isEmpty || !endpointConfig.smtpEnabled) {
      return false;
    }
    return recipients.forcedEmailPartition(
          emailDomain: endpointConfig.domain,
        ) !=
        null;
  }

  String? _recipientAddError(Contact target) {
    if (!exceedsComposeRecipientLimit(
      recipients: _recipients,
      target: target,
    )) {
      return null;
    }
    return context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit);
  }

  bool _applyRecipient(Contact target) {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        isAxiImServerAnnouncementRecipientTarget(target)) {
      return false;
    }
    final addError = _recipientAddError(target);
    if (addError != null) {
      _showToast(addError);
      return false;
    }
    final existingIndex = _recipients.indexWhere(
      (recipient) => recipient.key == target.key,
    );
    setState(() {
      _sendErrorMessage = null;
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
      if (existingIndex >= 0) {
        _recipients[existingIndex] = _recipients[existingIndex]
            .withTarget(target)
            .withIncluded(true);
        return;
      }
      _recipients.add(ComposerRecipient(target: target));
    });
    _notifyRecipientSelectionChanged();
    _revalidateFormIfNeeded();
    _scheduleAutosave();
    return true;
  }

  Future<MessageTransport?> _resolveAddressTransport(String address) async {
    final endpointConfig = context.read<SettingsCubit>().state.endpointConfig;
    return resolveAddressTransportChoice(
      context,
      address: address,
      endpointConfig: endpointConfig,
    );
  }

  void _handleRecipientRemoved(String key) {
    if (_preparingSend || _savingDraft || _discardingDraft) {
      return;
    }
    setState(() {
      _sendErrorMessage = null;
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
      _recipients.removeWhere((recipient) => recipient.key == key);
      _draftRecipientsByKey.remove(ComposerRecipientKey(key));
    });
    _notifyRecipientSelectionChanged();
    _revalidateFormIfNeeded();
    _scheduleAutosave();
  }

  Future<void> _handleAttachmentAdded() async {
    final pending = _attachmentPreparationOperation;
    if (pending != null) {
      await pending;
      return;
    }
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        _loadingAttachments) {
      return;
    }
    final cancellation = CancelableCompleter<void>();
    final operation = _performAttachmentAdded(cancellation: cancellation);
    _attachmentPreparationCancellation = cancellation;
    _attachmentPreparationOperation = operation;
    try {
      await operation;
    } finally {
      if (_attachmentPreparationOperation == operation) {
        _attachmentPreparationOperation = null;
      }
      if (identical(_attachmentPreparationCancellation, cancellation)) {
        _attachmentPreparationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
  }

  Future<void> _handleAttachmentsDropped(
    DroppedAttachmentSourceResult result,
  ) async {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        _addingAttachment) {
      return;
    }
    if (result.hasSkippedItems) {
      _showToast(context.l10n.draftAttachmentInaccessible);
    }
    if (result.sources.isEmpty) {
      return;
    }
    final cancellation = CancelableCompleter<void>();
    final operation = _performDroppedAttachmentsAdded(
      result.sources,
      cancellation: cancellation,
    );
    _attachmentPreparationCancellation = cancellation;
    _attachmentPreparationOperation = operation;
    try {
      await operation;
    } finally {
      if (_attachmentPreparationOperation == operation) {
        _attachmentPreparationOperation = null;
      }
      if (identical(_attachmentPreparationCancellation, cancellation)) {
        _attachmentPreparationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
  }

  Future<void> _performAttachmentAdded({
    required CancelableCompleter<void> cancellation,
  }) async {
    if (_addingAttachment) return;
    setState(() => _addingAttachment = true);
    final attachmentInaccessibleMessage =
        context.l10n.draftAttachmentInaccessible;
    final attachmentFailedMessage = context.l10n.draftAttachmentFailed;
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withReadStream: false,
      );
      if (result == null || result.files.isEmpty || !mounted) {
        return;
      }
      if (cancellation.isCanceled) {
        return;
      }
      final sources = <AttachmentImportSource>[];
      var hasInvalidPath = false;
      for (final file in result.files) {
        final path = file.path;
        if (path == null) {
          hasInvalidPath = true;
          continue;
        }
        final fileName = file.name.isNotEmpty
            ? file.name
            : path.split('/').last;
        sources.add(
          LocalFileAttachmentImportSource(
            path: path,
            fileName: fileName,
            sizeBytes: file.size,
          ),
        );
      }
      if (sources.isEmpty) {
        if (hasInvalidPath && mounted && !cancellation.isCanceled) {
          _showToast(attachmentInaccessibleMessage);
        }
        return;
      }
      if (hasInvalidPath && mounted && !cancellation.isCanceled) {
        _showToast(attachmentInaccessibleMessage);
      }
      await _prepareDraftAttachments(sources, cancellation: cancellation);
    } on PlatformException catch (error) {
      if (!mounted || cancellation.isCanceled) return;
      setState(() {
        _pendingAttachments = _pendingAttachments
            .where((pending) => !pending.isPreparing)
            .toList();
      });
      _showToast(error.message ?? attachmentFailedMessage);
    } on ComposerAttachmentStagingException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } on XmppException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } on FileSystemException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } finally {
      if (mounted &&
          identical(_attachmentPreparationCancellation, cancellation)) {
        setState(() => _addingAttachment = false);
      }
      if (mounted && !cancellation.isCanceled) {
        _scheduleAutosave();
      }
    }
  }

  Future<void> _performDroppedAttachmentsAdded(
    List<AttachmentImportSource> sources, {
    required CancelableCompleter<void> cancellation,
  }) async {
    if (_addingAttachment) return;
    setState(() => _addingAttachment = true);
    final attachmentFailedMessage = context.l10n.draftAttachmentFailed;
    try {
      await _prepareDraftAttachments(sources, cancellation: cancellation);
    } on ComposerAttachmentStagingException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } on XmppException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } on FileSystemException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } on PlatformException {
      _handleAttachmentPreparationFailure(
        cancellation: cancellation,
        message: attachmentFailedMessage,
      );
    } finally {
      if (mounted &&
          identical(_attachmentPreparationCancellation, cancellation)) {
        setState(() => _addingAttachment = false);
      }
      if (mounted && !cancellation.isCanceled) {
        _scheduleAutosave();
      }
    }
  }

  void _handleAttachmentPreparationFailure({
    required CancelableCompleter<void> cancellation,
    required String message,
  }) {
    if (!mounted || cancellation.isCanceled) return;
    setState(() {
      _pendingAttachments = _pendingAttachments
          .where((pending) => !pending.isPreparing)
          .toList();
    });
    _showToast(message);
  }

  Future<void> _prepareDraftAttachments(
    List<AttachmentImportSource> sources, {
    required CancelableCompleter<void> cancellation,
  }) async {
    if (!mounted || cancellation.isCanceled || sources.isEmpty) {
      return;
    }
    final entries = [
      for (final source in sources)
        (pendingId: _nextPendingAttachmentId(), source: source),
    ];
    final placeholders = [
      for (final entry in entries)
        PendingAttachment(
          id: entry.pendingId,
          attachment: Attachment(
            path: entry.source.path,
            fileName: entry.source.fileName,
            sizeBytes: 0,
            mimeType: entry.source.mimeType,
            metadataId: entry.pendingId,
          ),
          isPreparing: true,
        ),
    ];
    if (cancellation.isCanceled) {
      return;
    }
    setState(() {
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
      _pendingAttachments = [..._pendingAttachments, ...placeholders];
    });
    await _mapDraftAttachmentEntries(entries, (entry) {
      if (!mounted || cancellation.isCanceled) {
        _removeDraftPendingAttachmentPlaceholder(entry.pendingId);
        return Future<bool>.value(false);
      }
      if (!_pendingAttachments.any(
        (pending) => pending.id == entry.pendingId,
      )) {
        return Future<bool>.value(false);
      }
      final stagedFuture = context.read<DraftCubit>().stageComposerAttachment(
        source: entry.source,
        sessionId: _draftComposerStagingSessionId,
        fallbackId: entry.pendingId,
      );
      return _resolveDraftAttachmentSource(
        pendingId: entry.pendingId,
        stagedFuture: stagedFuture,
        cancellation: cancellation,
      );
    });
  }

  Future<List<T>> _mapDraftAttachmentEntries<E, T>(
    List<E> entries,
    Future<T> Function(E entry) resolve,
  ) async {
    const concurrency = 3;
    final results = List<T?>.filled(entries.length, null);
    var nextIndex = 0;
    final workers = <Future<void>>[];
    for (
      var worker = 0;
      worker < entries.length && worker < concurrency;
      worker += 1
    ) {
      workers.add(() async {
        while (nextIndex < entries.length) {
          final index = nextIndex;
          nextIndex += 1;
          results[index] = await resolve(entries[index]);
        }
      }());
    }
    await Future.wait(workers);
    return results.cast<T>();
  }

  Future<bool> _resolveDraftAttachmentSource({
    required String pendingId,
    required Future<ComposerAttachmentStage> stagedFuture,
    required CancelableCompleter<void> cancellation,
  }) async {
    final ({bool canceled, ComposerAttachmentStage? stage}) stagedResult;
    try {
      stagedResult = await _awaitDraftAttachmentStage(
        stagedFuture,
        cancellation: cancellation,
      );
    } on ComposerAttachmentStagingException {
      _removeDraftPendingAttachmentPlaceholder(pendingId);
      if (mounted && !cancellation.isCanceled) {
        _showToast(context.l10n.draftAttachmentFailed);
      }
      return false;
    }
    if (stagedResult.canceled) {
      _removeDraftPendingAttachmentPlaceholder(pendingId);
      return false;
    }
    final staged = stagedResult.stage;
    if (staged == null) {
      _removeDraftPendingAttachmentPlaceholder(pendingId);
      return false;
    }
    if (!mounted) {
      await deleteComposerStagedAttachment(staged.staged);
      return false;
    }
    final replaced = _replaceDraftPendingAttachment(
      PendingAttachment(
        id: pendingId,
        attachment: staged.attachment.copyWith(metadataId: pendingId),
        stagedAttachment: staged.staged,
      ),
    );
    if (!replaced) {
      await deleteComposerStagedAttachment(staged.staged);
      return false;
    }
    return true;
  }

  bool _replaceDraftPendingAttachment(PendingAttachment pending) {
    if (!mounted) {
      return false;
    }
    final index = _pendingAttachments.indexWhere(
      (candidate) => candidate.id == pending.id,
    );
    if (index == -1) {
      return false;
    }
    setState(() {
      final updated = List<PendingAttachment>.from(_pendingAttachments);
      updated[index] = pending;
      _pendingAttachments = updated;
    });
    return true;
  }

  void _removeDraftPendingAttachmentPlaceholder(String pendingId) {
    if (!mounted) {
      return;
    }
    setState(() {
      _pendingAttachments = _pendingAttachments
          .where((pending) => pending.id != pendingId)
          .toList();
    });
  }

  Future<({bool canceled, ComposerAttachmentStage? stage})>
  _awaitDraftAttachmentStage(
    Future<ComposerAttachmentStage> stageFuture, {
    required CancelableCompleter<void> cancellation,
  }) async {
    final canceled = Object();
    final result = await Future.any<Object?>([
      stageFuture,
      cancellation.operation.valueOrCancellation().then<Object?>(
        (_) => canceled,
      ),
    ]);
    if (!identical(result, canceled)) {
      return (canceled: false, stage: result as ComposerAttachmentStage);
    }
    unawaited(
      stageFuture.then(
        (stage) => deleteComposerStagedAttachment(stage.staged),
        onError: (_) {},
      ),
    );
    return (canceled: true, stage: null);
  }

  void _handlePendingAttachmentRemoved(String id) {
    if (_preparingSend || _savingDraft || _discardingDraft) {
      return;
    }
    final removed = _pendingAttachments
        .where((pending) => pending.id == id)
        .toList(growable: false);
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    final attachmentRelease = _DraftAttachmentRelease(
      draftPersistenceOperation: _draftPersistenceOperation,
      pendingAttachments: removed,
      seedAttachmentMetadataIds: const <String>[],
      retainedAttachmentMetadataIds: List<String>.from(
        _persistedAttachmentMetadataIds,
        growable: false,
      ),
    );
    final removedMetadataIds = _normalizedMetadataIds(
      removed.map((pending) => pending.attachment.metadataId),
    ).toSet();
    setState(() {
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
      _pendingAttachments = _pendingAttachments
          .where((pending) => pending.id != id)
          .toList();
      _seedAttachmentMetadataIds = _seedAttachmentMetadataIds
          .where(
            (metadataId) => !removedMetadataIds.contains(metadataId.trim()),
          )
          .toList(growable: false);
      _unhydratedAttachmentMetadataIds.removeAll(removedMetadataIds);
      _attachmentHydrationComplete =
          _forwardAttachmentCloneComplete &&
          _unhydratedAttachmentMetadataIds.isEmpty;
    });
    unawaited(
      _releaseDraftComposerAttachmentsAfterPersistence(
        attachmentRelease: attachmentRelease,
        deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      ),
    );
    _scheduleAutosave();
  }

  bool get _hasPendingRecipientInput =>
      _recipientInputController.text.trim().isNotEmpty;

  void _handleRecipientInputChanged() {
    setState(() {
      if (!_hasPendingRecipientInput) {
        _showPendingRecipientError = false;
      }
    });
  }

  bool _requireResolvedRecipientInput() {
    if (!_hasPendingRecipientInput) {
      return true;
    }
    setState(() => _showPendingRecipientError = true);
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      _recipientInputFocusNode,
    );
    return false;
  }

  Future<void> _handleSaveDraft() async {
    if (!_requireResolvedRecipientInput()) {
      return;
    }
    if (_savingDraft || _discardingDraft || _attachmentReleaseClaimed) {
      return;
    }
    final saveEpoch = _saveEpoch;
    setState(() => _savingDraft = true);
    _autosaveTimer?.cancel();
    try {
      await _awaitDraftPersistenceReadiness();
      if (!mounted ||
          _discardingDraft ||
          _attachmentReleaseClaimed ||
          saveEpoch != _saveEpoch) {
        return;
      }
      final draft = await _saveDraft(reason: _DraftSaveReason.manual);
      if (draft != null && mounted) {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.success(title: context.l10n.draftSaved));
      }
    } on DraftAttachmentHydrationException {
      if (mounted) {
        _showToast(context.l10n.draftAttachmentFailed);
      }
    } on XmppException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on ComposerAttachmentStagingException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on FileSystemException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on DraftMutationException catch (error) {
      if (mounted) {
        _showToast(
          error == DraftMutationException.sendInProgress
              ? context.l10n.draftSendInProgress
              : context.l10n.draftConflictChanged,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingDraft = false);
      }
    }
  }

  Future<void> _handleAutosaveEnabledChanged(bool enabled) async {
    if (_savingDraft ||
        _discardingDraft ||
        _autosaveEnabled == enabled ||
        _updatingAutosavePreference ||
        _autosaveInFlight) {
      return;
    }
    final previous = _autosaveEnabled;
    final draftId = id;
    setState(() {
      _autosaveEnabled = enabled;
      _updatingAutosavePreference = draftId != null;
      if (!enabled) {
        _lastAutosaveAt = null;
      }
    });
    _autosaveTimer?.cancel();
    if (!enabled) {
      _autosaveSavedIndicatorTimer?.cancel();
      _autosaveSavedIndicatorTimer = null;
    }
    if (enabled) {
      _scheduleAutosave();
    }
    if (draftId == null) {
      return;
    }
    final operation = _updateAutosavePreference(
      draftId: draftId,
      enabled: enabled,
      previous: previous,
    );
    _autosavePreferenceOperation = operation;
    try {
      await operation;
    } finally {
      _autosavePreferenceOperation = null;
    }
  }

  Future<void> _updateAutosavePreference({
    required int draftId,
    required bool enabled,
    required bool previous,
  }) async {
    try {
      await context.read<DraftCubit>().updateDraftAutosaveEnabled(
        id: draftId,
        enabled: enabled,
      );
    } on XmppException {
      if (!mounted) return;
      setState(() => _autosaveEnabled = previous);
      _autosaveTimer?.cancel();
      if (previous) {
        _scheduleAutosave();
      }
    } finally {
      if (mounted) {
        setState(() => _updatingAutosavePreference = false);
      }
    }
  }

  Future<Draft?> _saveDraft({required _DraftSaveReason reason}) async {
    if (reason != _DraftSaveReason.autosave &&
        !_requireResolvedRecipientInput()) {
      return null;
    }
    final persistedDraft = Completer<Draft?>();
    final completion = Completer<void>();
    final completionFuture = completion.future;
    final operation = (
      completion: completionFuture,
      persistedDraft: persistedDraft.future,
    );
    _draftPersistenceOperation = operation;
    try {
      return await _performDraftSave(
        reason: reason,
        onDraftPersisted: persistedDraft.complete,
      );
    } on FormatException {
      if (mounted) {
        _showToast(context.l10n.chatComposerDraftRecipientsUnavailable);
      }
      return null;
    } finally {
      if (!persistedDraft.isCompleted) {
        persistedDraft.complete(null);
      }
      completion.complete();
      if (identical(_draftPersistenceOperation?.completion, completionFuture)) {
        _draftPersistenceOperation = null;
      }
    }
  }

  Future<Draft?> _performDraftSave({
    required _DraftSaveReason reason,
    required void Function(Draft) onDraftPersisted,
  }) async {
    final autosavePreferenceOperation = _autosavePreferenceOperation;
    if (autosavePreferenceOperation != null) {
      await autosavePreferenceOperation;
      if (!mounted) {
        return null;
      }
    }
    _ensureDraftAttachmentPersistenceReady();
    final autoSave = reason == _DraftSaveReason.autosave;
    final int saveEpoch = _saveEpoch;
    final List<PendingAttachment> pendingAttachments = _pendingAttachments
        .where((pending) {
          final metadataId = pending.attachment.metadataId?.trim();
          return metadataId == null ||
              metadataId.isEmpty ||
              !_unhydratedAttachmentMetadataIds.contains(metadataId);
        })
        .toList(growable: false);
    final includedRecipients = _recipients.includedRecipients;
    final recipientSignatures = <String>[
      ...includedRecipients.map((recipient) => recipient.key),
      ...includedRecipients.recipientTransportSignatures,
    ];
    final recipients = _savedRecipientSelections();
    _syncConvertedForwardBlocksFromBody();
    final String body = _draftIntroText();
    final String subject = _subjectTextController.text;
    final DraftQuoteTarget? quoteTarget = widget.quoteTarget;
    final forwardedBlocks = List<DraftForwardedBlock>.of(_forwardedBlocks);
    final List<Attachment> attachments = pendingAttachments
        .map((pending) => pending.attachment)
        .toList();
    final saveDraft = context.read<DraftCubit>().saveDraft;
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    final draft = await saveDraft(
      id: id,
      baseCausalToken: _baseCausalToken,
      recipients: recipients,
      body: body,
      subject: subject,
      quoteTarget: quoteTarget,
      attachments: attachments,
      preservedAttachmentMetadata: _preservedDraftAttachmentMetadata(),
      forwardedBlocks: forwardedBlocks,
      autoSave: reason != _DraftSaveReason.manual,
      autosaveEnabled: _autosaveEnabled,
    );
    id = draft.id;
    _baseCausalToken = draft.causalToken!;
    onDraftPersisted(draft);
    if (!mounted || saveEpoch != _saveEpoch) return draft;
    await _applySavedDraftAttachmentMetadata(
      draft: draft,
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      saveEpoch: saveEpoch,
    );
    if (!mounted || saveEpoch != _saveEpoch) return draft;
    setState(() {
      _lastSavedSignature = _draftSignature(
        recipientSignatures: recipientSignatures,
        body: body,
        subject: subject,
        quoteTarget: quoteTarget,
        attachmentSignatures: draft.attachmentMetadata.values,
        forwardedBlocks: forwardedBlocks,
      );
      _lastAutosaveAt = autoSave ? DateTime.now() : null;
    });
    if (autoSave) {
      _scheduleAutosaveSavedIndicatorDismissal();
    } else {
      _autosaveSavedIndicatorTimer?.cancel();
      _autosaveSavedIndicatorTimer = null;
    }
    final onDraftSaved = widget.onDraftSaved;
    if (onDraftSaved != null) {
      await onDraftSaved(draft);
    }
    return draft;
  }

  Future<void> _applySavedDraftAttachmentMetadata({
    required Draft draft,
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
    required int saveEpoch,
  }) async {
    if (!mounted || saveEpoch != _saveEpoch) {
      return;
    }
    final previousSeedMetadataIds = _normalizedMetadataIds(
      _seedAttachmentMetadataIds,
    );
    final previousPersistedMetadataIds = _normalizedMetadataIds(
      _persistedAttachmentMetadataIds,
    ).toSet();
    final savedMetadataIds = _normalizedMetadataIds(
      draft.attachmentMetadata.values,
    );
    _seedAttachmentMetadataIds = savedMetadataIds;
    _persistedAttachmentMetadataIds = savedMetadataIds;
    _unhydratedAttachmentMetadataIds = _normalizedMetadataIds(
      _pendingAttachments
          .where((pending) => pending.status == PendingAttachmentStatus.failed)
          .map((pending) => pending.attachment.metadataId),
    ).where(savedMetadataIds.contains).toSet();
    _attachmentHydrationComplete =
        _forwardAttachmentCloneComplete &&
        _unhydratedAttachmentMetadataIds.isEmpty;
    _seedAttachmentCleanupHandled = true;
    final retainedMetadataIds = savedMetadataIds.toSet();
    await _deleteAttachmentMetadataIds(
      deleteDraftAttachmentMetadata,
      previousSeedMetadataIds.where(
        (metadataId) =>
            !retainedMetadataIds.contains(metadataId) &&
            !previousPersistedMetadataIds.contains(metadataId),
      ),
    );
  }

  List<String> _normalizedMetadataIds(Iterable<String?> metadataIds) {
    final normalized = <String>[];
    final seen = <String>{};
    for (final metadataId in metadataIds) {
      final trimmed = metadataId?.trim();
      if (trimmed == null || trimmed.isEmpty || !seen.add(trimmed)) {
        continue;
      }
      normalized.add(trimmed);
    }
    return normalized;
  }

  void _ensureAttachmentHydrationComplete() {
    if (!_attachmentHydrationComplete) {
      throw DraftAttachmentHydrationException.incomplete;
    }
  }

  void _ensureDraftAttachmentPersistenceReady() {
    if (!_forwardAttachmentCloneComplete ||
        _unhydratedAttachmentMetadataIds.any(
          (id) => !_pendingAttachments.any(
            (pending) => pending.attachment.sourceMetadata?.id == id,
          ),
        )) {
      throw DraftAttachmentHydrationException.incomplete;
    }
  }

  void _scheduleAutosave() {
    if (!mounted || widget.reopening || _preparingSend) {
      return;
    }
    if (!_autosaveEnabled) {
      _autosaveTimer?.cancel();
      return;
    }
    if (context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return;
    }
    if (_savingDraft || _discardingDraft || _attachmentReleaseClaimed) {
      return;
    }
    if (_addingAttachment) {
      return;
    }
    _autosaveTimer?.cancel();
    const delay = Duration(seconds: 2);
    _autosaveTimer = Timer(delay, _handleAutosaveTick);
  }

  void _invalidatePendingSaves() {
    _saveEpoch += 1;
    _autosaveSavedIndicatorTimer?.cancel();
    _autosaveSavedIndicatorTimer = null;
    _lastAutosaveAt = null;
  }

  void _scheduleAutosaveSavedIndicatorDismissal() {
    _autosaveSavedIndicatorTimer?.cancel();
    _autosaveSavedIndicatorTimer = Timer(const Duration(seconds: 3), () {
      _autosaveSavedIndicatorTimer = null;
      if (!mounted || _lastAutosaveAt == null) {
        return;
      }
      setState(() => _lastAutosaveAt = null);
    });
  }

  void _invalidateAttachmentWork() {
    final hydrationCancellation = _attachmentHydrationCancellation;
    _attachmentHydrationCancellation = null;
    if (hydrationCancellation != null) {
      hydrationCancellation.operation.cancel();
    }
    final preparationCancellation = _attachmentPreparationCancellation;
    _attachmentPreparationCancellation = null;
    if (preparationCancellation != null) {
      preparationCancellation.operation.cancel();
    }
    _attachmentSnapshotOperation = null;
    _attachmentHydrationOperation = null;
    _attachmentPreparationOperation = null;
    _loadingAttachments = false;
    _addingAttachment = false;
  }

  List<Object?>? _savedSignatureFromSeed() {
    if (widget.id == null) {
      return null;
    }
    final recipients = widget.initialRecipients.includedRecipients;
    final recipientSignatures = <String>[
      ...recipients.map((recipient) => recipient.key),
      ...recipients.recipientTransportSignatures,
    ];
    final attachmentIds = _seedAttachmentMetadataIds
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    return _draftSignature(
      recipientSignatures: recipientSignatures,
      body: widget.body,
      subject: widget.subject,
      quoteTarget: widget.quoteTarget,
      attachmentSignatures: attachmentIds,
      forwardedBlocks: _forwardedBlocks,
    );
  }

  Future<void> _awaitDraftPersistenceIfNeeded() async {
    final operation = _draftPersistenceOperation;
    if (operation == null) {
      return;
    }
    await operation.completion;
  }

  Future<void> _awaitDraftPersistenceReadiness() async {
    while (true) {
      final preparationOperation = _attachmentPreparationOperation;
      if (preparationOperation == null) {
        break;
      }
      await _awaitAttachmentOperation(preparationOperation, bestEffort: true);
    }
    final attachmentSnapshotOperation = _attachmentSnapshotOperation;
    if (attachmentSnapshotOperation != null) {
      await _awaitAttachmentOperation(
        attachmentSnapshotOperation,
        bestEffort: true,
      );
    }
    await _awaitDraftPersistenceIfNeeded();
  }

  _DraftAttachmentRelease? _claimDraftAttachmentRelease() {
    if (_attachmentReleaseClaimed) {
      _stopDraftWork();
      return null;
    }
    final attachmentRelease = _DraftAttachmentRelease(
      draftPersistenceOperation: _draftPersistenceOperation,
      pendingAttachments: _unsubmittedDraftPendingAttachments(),
      seedAttachmentMetadataIds: _seedAttachmentMetadataIdsForRelease(),
      retainedAttachmentMetadataIds: List<String>.from(
        _persistedAttachmentMetadataIds,
        growable: false,
      ),
    );
    _attachmentReleaseClaimed = true;
    _stopDraftWork();
    return attachmentRelease;
  }

  void _stopDraftWork() {
    _autosaveTimer?.cancel();
    _invalidatePendingSaves();
    _invalidateAttachmentWork();
    _draftPersistenceOperation = null;
    _autosaveInFlight = false;
  }

  Future<void> _releaseDraftComposerAttachmentsAfterPersistence({
    required _DraftAttachmentRelease attachmentRelease,
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
  }) async {
    final persistedDraft = await attachmentRelease.persistedDraft;
    final attachmentMetadataIds = <String?>[
      ...attachmentRelease.pendingAttachments.map(
        (pending) => pending.attachment.metadataId,
      ),
      ...attachmentRelease.seedAttachmentMetadataIds,
    ];
    final retainedMetadataIds = _normalizedMetadataIds(<String?>[
      ...attachmentRelease.retainedAttachmentMetadataIds,
      ...?persistedDraft?.attachmentMetadata.values,
    ]);
    await _releaseDraftComposerAttachments(
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      pendingAttachments: attachmentRelease.pendingAttachments,
      seedAttachmentMetadataIds: attachmentRelease.seedAttachmentMetadataIds,
      excludedAttachmentMetadataIds:
          attachmentRelease.draftPersistenceOperation != null &&
              persistedDraft == null
          ? attachmentMetadataIds
          : retainedMetadataIds,
    );
  }

  Future<void> _releaseDraftComposerAttachments({
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
    required List<PendingAttachment> pendingAttachments,
    required List<String> seedAttachmentMetadataIds,
    required Iterable<String?> excludedAttachmentMetadataIds,
  }) async {
    await _deleteDraftStagedAttachments(pendingAttachments);
    final excludedMetadataIds = _normalizedMetadataIds(
      excludedAttachmentMetadataIds,
    ).toSet();
    await _deleteAttachmentMetadataIds(
      deleteDraftAttachmentMetadata,
      <String?>[
        ...pendingAttachments.map((pending) => pending.attachment.metadataId),
        ...seedAttachmentMetadataIds,
      ].where(
        (metadataId) => !excludedMetadataIds.contains(metadataId?.trim()),
      ),
    );
  }

  List<String> _seedAttachmentMetadataIdsForRelease() {
    if (_seedAttachmentCleanupHandled) {
      return const <String>[];
    }
    _seedAttachmentCleanupHandled = true;
    return List<String>.from(_seedAttachmentMetadataIds, growable: false);
  }

  Future<void> _awaitAttachmentWorkIfNeeded({bool bestEffort = true}) async {
    while (true) {
      final hydrationOperation = _attachmentHydrationOperation;
      if (hydrationOperation != null) {
        await _awaitAttachmentOperation(
          hydrationOperation,
          bestEffort: bestEffort,
        );
        continue;
      }
      final preparationOperation = _attachmentPreparationOperation;
      if (preparationOperation == null) {
        return;
      }
      await _awaitAttachmentOperation(
        preparationOperation,
        bestEffort: bestEffort,
      );
    }
  }

  Future<void> _awaitAttachmentOperation(
    Future<void> operation, {
    required bool bestEffort,
  }) async {
    try {
      await operation;
    } on ComposerAttachmentStagingException {
      if (!bestEffort) rethrow;
    } on XmppException {
      if (!bestEffort) rethrow;
    } on FileSystemException {
      if (!bestEffort) rethrow;
    } on PlatformException {
      if (!bestEffort) rethrow;
    }
  }

  Future<void> _handleAutosaveTick() async {
    if (!mounted ||
        widget.reopening ||
        _preparingSend ||
        _autosaveInFlight ||
        _savingDraft ||
        _discardingDraft ||
        _attachmentReleaseClaimed) {
      return;
    }
    if (!_autosaveEnabled) {
      return;
    }
    if (context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return;
    }
    if (_pendingAttachments.any((pending) => pending.isPreparing) ||
        !_hasDraftableContent()) {
      return;
    }
    final signature = _currentDraftSignature();
    if (_sameDraftSignature(_lastSavedSignature, signature)) {
      return;
    }
    setState(() => _autosaveInFlight = true);
    final int attemptedSaveEpoch = _saveEpoch;
    final operation = _saveDraft(reason: _DraftSaveReason.autosave);
    Draft? savedDraft;
    try {
      savedDraft = await operation;
    } on DraftAttachmentHydrationException {
      if (mounted) {
        _showToast(context.l10n.draftAttachmentFailed);
      }
    } on XmppException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on ComposerAttachmentStagingException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on FileSystemException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
    } on DraftMutationException catch (error) {
      if (mounted) {
        _showToast(
          error == DraftMutationException.sendInProgress
              ? context.l10n.draftSendInProgress
              : context.l10n.draftConflictChanged,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _autosaveInFlight = false);
      } else {
        _autosaveInFlight = false;
      }
    }
    if (savedDraft != null &&
        mounted &&
        _saveEpoch == attemptedSaveEpoch &&
        !_sameDraftSignature(_lastSavedSignature, _currentDraftSignature())) {
      _scheduleAutosave();
    }
  }

  bool _hasDraftableContent() {
    final String body = _bodyTextController.text.trim();
    final String subject = _subjectTextController.text.trim();
    final bool hasAttachments = _pendingAttachments.isNotEmpty;
    final recipientCount = _recipients.includedRecipients.length;
    var effectiveRecipientCount =
        recipientCount - widget.recipientCountAdjustment;
    if (effectiveRecipientCount < 0) {
      effectiveRecipientCount = 0;
    }
    final bool hasRecipients = effectiveRecipientCount > 0;
    return hasRecipients ||
        _hasMeaningfulBodyText(body) ||
        subject.isNotEmpty ||
        widget.quoteTarget != null ||
        hasAttachments ||
        _forwardedBlocks.isNotEmpty;
  }

  List<Object?> _currentDraftSignature() {
    final recipients = _recipients.includedRecipients;
    final recipientSignatures = <String>[
      ...recipients.map((recipient) => recipient.key),
      ...recipients.recipientTransportSignatures,
    ];
    _syncConvertedForwardBlocksFromBody();
    return _draftSignature(
      recipientSignatures: recipientSignatures,
      body: _draftIntroText(),
      subject: _subjectTextController.text,
      quoteTarget: widget.quoteTarget,
      attachmentSignatures: _currentAttachmentSignatures(),
      forwardedBlocks: _forwardedBlocks,
    );
  }

  String _draftIntroText() {
    if (_convertedForwardRanges.isEmpty) {
      return _bodyTextController.text;
    }
    final bodyText = _bodyTextController.text;
    final ranges = _convertedForwardRanges.values.toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    var introText = bodyText;
    for (final range in ranges) {
      final removal = _convertedForwardRemovalRange(range, introText);
      introText = introText.replaceRange(removal.start, removal.end, '');
    }
    return _collapseTrailingForwardSeparators(introText);
  }

  String _outgoingPreviewText() {
    return DraftForwardedContent.compose(
      introText: _draftIntroText(),
      forwardedBlocks: _forwardedBlocks,
    ).plainText;
  }

  String _collapseTrailingForwardSeparators(String value) {
    return value.replaceFirst(RegExp(r'\n{3,}$'), '\n\n');
  }

  ({int start, int end}) _convertedForwardRemovalRange(
    _ConvertedForwardRange range,
    String bodyText,
  ) {
    var start = range.start.clamp(0, bodyText.length).toInt();
    final end = range.end.clamp(start, bodyText.length).toInt();
    if (start >= 2 && bodyText.substring(start - 2, start) == '\n\n') {
      final before = bodyText.substring(0, start - 2);
      if (before.trim().isNotEmpty) {
        start -= 2;
      }
    }
    return (start: start, end: end);
  }

  List<Object?> _draftSignature({
    required List<String> recipientSignatures,
    required String body,
    required String subject,
    required DraftQuoteTarget? quoteTarget,
    required Iterable<Object> attachmentSignatures,
    required List<DraftForwardedBlock> forwardedBlocks,
  }) {
    return List<Object?>.unmodifiable(<Object?>[
      body,
      subject,
      quoteTarget,
      ...recipientSignatures.map(
        (recipientIdentity) => (recipientIdentity: recipientIdentity),
      ),
      ...attachmentSignatures.map(
        (attachmentSignature) => (attachment: attachmentSignature),
      ),
      ...forwardedBlocks.map(_forwardedBlockSignature),
    ]);
  }

  bool _sameDraftSignature(List<Object?>? first, List<Object?> second) =>
      first != null && listEquals(first, second);

  Object _forwardedBlockSignature(DraftForwardedBlock block) => (
    blockId: block.blockId,
    sourceMessageId: block.sourceMessageId,
    senderJid: block.senderJid,
    senderLabel: block.senderLabel,
    timestamp: block.timestamp,
    originalSubject: block.originalSubject,
    originalPlainText: block.originalPlainText,
    originalHtml: block.originalHtml,
    quotedSenderLabel: block.quotedContext?.senderLabel,
    quotedPlainText: block.quotedContext?.plainText,
    conversionState: block.conversionState,
    convertedText: block.convertedText,
  );

  Object _attachmentSignature(Attachment attachment) {
    final String? metadataId = attachment.metadataId;
    if (metadataId != null && metadataId.isNotEmpty) {
      return metadataId;
    }
    return (
      path: attachment.path,
      fileName: attachment.fileName,
      sizeBytes: attachment.sizeBytes,
      mimeType: attachment.mimeType,
    );
  }

  List<Object> _currentAttachmentSignatures() {
    final pendingByMetadataId = <String, PendingAttachment>{};
    for (final pending in _pendingAttachments) {
      final metadataId = pending.attachment.metadataId?.trim();
      if (metadataId != null && metadataId.isNotEmpty) {
        pendingByMetadataId[metadataId] = pending;
      }
    }
    final signatures = <Object>[];
    final includedMetadataIds = <String>{};
    for (final metadataId in _normalizedMetadataIds(
      _seedAttachmentMetadataIds,
    )) {
      final pending = pendingByMetadataId[metadataId];
      if (pending != null) {
        signatures.add(_attachmentSignature(pending.attachment));
        includedMetadataIds.add(metadataId);
      } else if (_unhydratedAttachmentMetadataIds.contains(metadataId)) {
        signatures.add(metadataId);
      }
    }
    for (final pending in _pendingAttachments) {
      final metadataId = pending.attachment.metadataId?.trim();
      if (metadataId != null && includedMetadataIds.contains(metadataId)) {
        continue;
      }
      signatures.add(_attachmentSignature(pending.attachment));
    }
    return signatures;
  }

  int? _unchangedPersistedDraftId() {
    final draftId = id;
    if (draftId == null ||
        !_sameDraftSignature(_lastSavedSignature, _currentDraftSignature())) {
      return null;
    }
    return draftId;
  }

  Future<void> _handleDiscard() async {
    await _discardLogicalDraftAndClose();
  }

  Future<bool> _discardLogicalDraftAndClose() async {
    if (_discardingDraft) return false;
    final deleteDraft = context.read<DraftCubit>().deleteDraft;
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    _autosaveTimer?.cancel();
    setState(() => _discardingDraft = true);
    var deleteFailed = false;
    try {
      await _awaitDraftPersistenceReadiness();
      if (!mounted) return false;
      final draftId = id;
      if (draftId != null) {
        await deleteDraft(id: draftId);
      }
      final attachmentRelease = _claimDraftAttachmentRelease();
      if (attachmentRelease != null) {
        await _releaseDraftComposerAttachmentsAfterPersistence(
          attachmentRelease: attachmentRelease,
          deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
        );
      }
    } on XmppException {
      deleteFailed = true;
      _lastSavedSignature = null;
      _invalidatePendingSaves();
    } on DraftMutationException {
      deleteFailed = true;
      _lastSavedSignature = null;
      _invalidatePendingSaves();
    } finally {
      if (mounted) {
        setState(() => _discardingDraft = false);
      }
    }
    if (!mounted) {
      return false;
    }
    if (deleteFailed) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.draftDiscardFailed));
      _scheduleAutosave();
      return false;
    }
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.success(title: context.l10n.draftDiscarded));
    _closeDiscardedComposer();
    return true;
  }

  Future<void> _handleDuplicateDraft() async {
    if (!_requireResolvedRecipientInput()) {
      return;
    }
    if (_savingDraft || _discardingDraft || _duplicatingDraft) {
      return;
    }
    _autosaveTimer?.cancel();
    setState(() => _duplicatingDraft = true);
    try {
      await _awaitDraftPersistenceReadiness();
      if (!mounted) {
        return;
      }
      _ensureDraftAttachmentPersistenceReady();
      final draftId = id;
      final causalToken = _baseCausalToken;
      if ((draftId == null) != (causalToken == null)) {
        _showToast(context.l10n.draftConflictChanged);
        return;
      }
      _syncConvertedForwardBlocksFromBody();
      await context.read<DraftCubit>().duplicateDraftSnapshot(
        sourceDraftId: draftId,
        sourceCausalToken: causalToken,
        recipients: _savedRecipientSelections(),
        body: _draftIntroText(),
        subject: _subjectTextController.text,
        quoteTarget: widget.quoteTarget,
        attachments: <Attachment>[
          for (final pending in _pendingAttachments)
            if (!_unhydratedAttachmentMetadataIds.contains(
              pending.attachment.metadataId,
            ))
              pending.attachment,
        ],
        preservedAttachmentMetadata: _preservedDraftAttachmentMetadata(),
        forwardedBlocks: List<DraftForwardedBlock>.from(
          _forwardedBlocks,
          growable: false,
        ),
        autosaveEnabled: _autosaveEnabled,
      );
      if (!mounted) {
        return;
      }
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.success(title: context.l10n.draftDuplicated));
    } on FormatException {
      if (mounted) {
        _showToast(context.l10n.chatComposerDraftRecipientsUnavailable);
      }
    } on XmppException {
      if (mounted) {
        _showToast(context.l10n.draftDuplicateFailed);
      }
    } on DraftMutationException {
      if (mounted) {
        _showToast(context.l10n.draftDuplicateFailed);
      }
    } on DraftAttachmentHydrationException {
      if (mounted) {
        _showToast(context.l10n.draftDuplicateFailed);
      }
    } on ComposerAttachmentStagingException {
      if (mounted) {
        _showToast(context.l10n.draftDuplicateFailed);
      }
    } on FileSystemException {
      if (mounted) {
        _showToast(context.l10n.draftDuplicateFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _duplicatingDraft = false);
        _scheduleAutosave();
      }
    }
  }

  Future<bool> _discardUnsavedChangesAndClose() async {
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    setState(() => _discardingDraft = true);
    try {
      final attachmentRelease = _claimDraftAttachmentRelease();
      if (attachmentRelease != null) {
        await _releaseDraftComposerAttachmentsAfterPersistence(
          attachmentRelease: attachmentRelease,
          deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _discardingDraft = false);
      }
    }
    if (!mounted) {
      return false;
    }
    _closeDiscardedComposer();
    return true;
  }

  void _closeDiscardedComposer() {
    final onDiscarded = widget.onDiscarded;
    if (onDiscarded != null) {
      onDiscarded();
      return;
    }
    _closeComposer();
  }

  Future<bool> handleCloseRequest() async {
    if (widget.reopening ||
        _preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return false;
    }
    _autosaveTimer?.cancel();
    if (!_shouldPromptBeforeClose()) {
      if (!mounted) {
        return false;
      }
      final deleteDraftAttachmentMetadata = context
          .read<DraftCubit>()
          .deleteDraftAttachmentMetadata;
      final attachmentRelease = _claimDraftAttachmentRelease();
      _closeComposer();
      if (attachmentRelease != null) {
        unawaited(
          _releaseDraftComposerAttachmentsAfterPersistence(
            attachmentRelease: attachmentRelease,
            deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
          ),
        );
      }
      return true;
    }
    final action = await _confirmCloseAction();
    if (!mounted || action == null || action == _DraftFormCloseAction.cancel) {
      _scheduleAutosave();
      return false;
    }
    if (action == _DraftFormCloseAction.discard) {
      return _discardUnsavedChangesAndClose();
    }
    final closed = await _saveDraftAndClose();
    if (!closed) {
      _scheduleAutosave();
    }
    return closed;
  }

  Future<void> _reopen() async {
    if (!widget.reopening || _reopenOperation != null) return;
    final onReopened = widget.onReopened!;
    final operation = _prepareForReopen();
    _reopenOperation = operation;
    ResolvedDraft? resolvedDraft;
    try {
      resolvedDraft = await operation;
    } finally {
      _reopenOperation = null;
      onReopened(mounted ? resolvedDraft : null);
    }
  }

  Future<ResolvedDraft?> _prepareForReopen() async {
    if (_attachmentReleaseClaimed ||
        _preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        _duplicatingDraft ||
        context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return null;
    }
    _autosaveTimer?.cancel();
    try {
      await _awaitDraftPersistenceReadiness();
      await _autosavePreferenceOperation;
      if (!mounted) return null;
      final draftId = id;
      if (draftId == null) return null;
      final latest = await context.read<DraftCubit>().loadDraft(draftId);
      if (!mounted) return null;
      if (latest == null) {
        _showToast(context.l10n.chatDraftUnavailable);
        return null;
      }
      if (!latest.hasConflict && latest.causalToken == _baseCausalToken) {
        return null;
      }
      if (_shouldPromptBeforeClose()) {
        final action = await _confirmCloseAction();
        if (!mounted ||
            action == null ||
            action == _DraftFormCloseAction.cancel) {
          return null;
        }
        if (action == _DraftFormCloseAction.save) {
          if (await _saveDraft(reason: _DraftSaveReason.manual) == null ||
              !mounted) {
            return null;
          }
        }
      }
      final result = await prepareResolvedDraftForEditing(context, draftId);
      if (!mounted) return null;
      if (result is DraftReadyForEditing) return result.draft;
      if (result == DraftNotOpened.deleted) {
        _closeComposer();
      } else if (result != DraftNotOpened.cancelled) {
        _showToast(context.l10n.chatDraftUnavailable);
      }
    } on DraftMutationException {
      if (mounted) _showToast(context.l10n.draftConflictChanged);
    } on DraftAttachmentHydrationException {
      if (mounted) _showToast(context.l10n.draftAttachmentFailed);
    } on ComposerAttachmentStagingException {
      if (mounted) _showToast(context.l10n.chatDraftSaveFailed);
    } on FileSystemException {
      if (mounted) _showToast(context.l10n.chatDraftSaveFailed);
    } on XmppException {
      if (mounted) _showToast(context.l10n.chatDraftUnavailable);
    } finally {
      _scheduleAutosave();
    }
    return null;
  }

  bool _shouldPromptBeforeClose() {
    if (_hasPendingRecipientInput) {
      return true;
    }
    if (_loadingAttachments && _lastSavedSignature == null) {
      return true;
    }
    final savedSignature = _lastSavedSignature;
    if (savedSignature != null) {
      return !_sameDraftSignature(savedSignature, _currentDraftSignature());
    }
    return _hasDraftableContent();
  }

  Future<_DraftFormCloseAction?> _confirmCloseAction({bool allowSave = true}) {
    final l10n = context.l10n;
    return showFadeScaleDialog<_DraftFormCloseAction>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final pop = Navigator.of(dialogContext).pop;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: dialogContext.sizing.dialogMaxWidth,
          ),
          title: Text(
            l10n.draftUnsavedChangesTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.destructive(
              onPressed: () => pop(_DraftFormCloseAction.discard),
              child: Text(l10n.draftDiscard),
            ),
            AxiButton.outline(
              onPressed: () => pop(_DraftFormCloseAction.cancel),
              child: Text(l10n.draftGoBack),
            ),
            if (allowSave)
              AxiButton.primary(
                onPressed: () => pop(_DraftFormCloseAction.save),
                child: Text(l10n.draftSave),
              ),
          ],
        );
      },
    );
  }

  Future<bool> _saveDraftAndClose() async {
    if (!_requireResolvedRecipientInput()) {
      return false;
    }
    if (_savingDraft) {
      return false;
    }
    setState(() => _savingDraft = true);
    try {
      await _awaitDraftPersistenceReadiness();
      if (!mounted) {
        return false;
      }
      final draft = await _saveDraft(reason: _DraftSaveReason.manual);
      if (draft == null) {
        return false;
      }
    } on DraftAttachmentHydrationException {
      if (mounted) {
        _showToast(context.l10n.draftAttachmentFailed);
      }
      return false;
    } on XmppException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
      return false;
    } on ComposerAttachmentStagingException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
      return false;
    } on FileSystemException {
      if (mounted) {
        _showToast(context.l10n.chatDraftSaveFailed);
      }
      return false;
    } on DraftMutationException {
      if (mounted) {
        _showToast(context.l10n.draftConflictChanged);
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _savingDraft = false);
      }
    }
    if (!mounted) {
      return false;
    }
    _closeComposer();
    return true;
  }

  void _closeComposer() {
    final onClosed = widget.onClosed;
    if (onClosed != null) {
      onClosed();
      return;
    }
    if (Navigator.of(context).canPop()) {
      context.pop();
    }
  }

  Future<void> _deleteAttachmentMetadataIds(
    Future<void> Function(String) deleteDraftAttachmentMetadata,
    Iterable<String?> metadataIds,
  ) async {
    final released = <String>{};
    for (final metadataId in metadataIds) {
      final normalized = metadataId?.trim();
      if (normalized == null || normalized.isEmpty) {
        continue;
      }
      if (!released.add(normalized)) {
        continue;
      }
      try {
        await deleteDraftAttachmentMetadata(normalized);
      } on XmppException {
        // Best-effort cleanup for abandoned compose attachment metadata.
      }
    }
  }

  Future<bool> _confirmEmailSendIfNeeded({
    required bool emailSendConfirmationEnabled,
    required Future<void> Function(bool) updateEmailSendConfirmation,
    required List<String> recipients,
    required String body,
    required List<String> attachmentNames,
  }) async {
    if (!emailSendConfirmationEnabled) {
      return true;
    }
    final decision = await confirmEmailSend(
      context,
      recipients: recipients,
      body: body,
      attachmentNames: attachmentNames,
    );
    if (!mounted || decision == null || !decision.confirmed) {
      return false;
    }
    if (decision.dontShowAgain) {
      unawaited(
        fireAndForget(
          () => updateEmailSendConfirmation(false),
          operationName: 'DraftForm.disableEmailSendConfirmation',
        ),
      );
    }
    return true;
  }

  Future<void> _handleSendDraft({bool forceEmail = false}) async {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        _duplicatingDraft ||
        context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return;
    }
    if (!_requireResolvedRecipientInput()) {
      return;
    }
    setState(() => _preparingSend = true);
    try {
      await _performSendDraft(forceEmail: forceEmail);
    } finally {
      if (mounted) setState(() => _preparingSend = false);
    }
  }

  Future<void> _performSendDraft({required bool forceEmail}) async {
    final sendComposerDraft = context.read<DraftCubit>().sendComposerDraft;
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;

    _autosaveTimer?.cancel();
    setState(() {
      _showValidationMessages = true;
      _sendErrorMessage = null;
      _latestEmailRecipientStatuses = const {};
      _partialSendNoticeVisible = false;
      _sendCompletionHandled = false;
    });
    try {
      await _awaitAttachmentWorkIfNeeded(bestEffort: false);
      await _awaitDraftPersistenceIfNeeded();
      _ensureAttachmentHydrationComplete();
    } on DraftAttachmentHydrationException {
      _handleSendAttachmentReadinessFailure();
      return;
    } on ComposerAttachmentStagingException {
      _handleSendAttachmentReadinessFailure();
      return;
    } on XmppException {
      _handleSendAttachmentReadinessFailure();
      return;
    } on FileSystemException {
      _handleSendAttachmentReadinessFailure();
      return;
    } on PlatformException {
      _handleSendAttachmentReadinessFailure();
      return;
    }
    if (!mounted) {
      return;
    }
    _invalidatePendingSaves();
    if (_addingAttachment ||
        _pendingAttachments.any((pending) => pending.isPreparing)) {
      setState(() {
        _pendingAttachments = _resetUploadingPendingAttachments();
      });
      return;
    }
    final settingsState = context.read<SettingsCubit>().state;
    final updateEmailSendConfirmation = context
        .read<SettingsCubit>()
        .toggleEmailSendConfirmation;
    final endpointConfig = settingsState.endpointConfig;
    final recipientsReady = await _resolveRecipientsForSend(
      forceEmail: forceEmail,
    );
    if (!mounted) return;
    if (!recipientsReady) {
      setState(() {
        _pendingAttachments = _resetUploadingPendingAttachments();
      });
      return;
    }
    _syncConvertedForwardBlocksFromBody();
    final includedRecipients = _recipients.includedRecipients;
    final partition = forceEmail
        ? includedRecipients.forcedEmailPartition(
            emailDomain: endpointConfig.domain,
          )
        : includedRecipients.sendPartition;
    if (partition == null) {
      setState(() {
        _sendErrorMessage = context.l10n.chatComposerEmailRecipientUnavailable;
        _pendingAttachments = _resetUploadingPendingAttachments();
      });
      return;
    }
    if (partition.pending.isNotEmpty || partition.unresolved.isNotEmpty) {
      setState(() {
        _sendErrorMessage = context.l10n.chatComposerDraftRecipientsUnavailable;
        _pendingAttachments = _resetUploadingPendingAttachments();
      });
      return;
    }
    final validationMessage = _sendValidationMessage(
      hasActiveRecipients: includedRecipients.isNotEmpty,
      hasContent: _hasContent(),
      emailRecipientsUnavailable:
          !endpointConfig.smtpEnabled && partition.email.isNotEmpty,
      recipients: includedRecipients,
      emailRecipientCount: partition.email.length,
    );
    final formValid = _formKey.currentState?.validate() ?? false;
    if (validationMessage != null || !formValid) {
      setState(() {
        _pendingAttachments = _resetUploadingPendingAttachments();
      });
      return;
    }
    final submittedSignature = _currentDraftSignature();
    if (partition.email.isNotEmpty) {
      final shouldSend = await _confirmEmailSendIfNeeded(
        emailSendConfirmationEnabled:
            settingsState.emailSendConfirmationEnabled,
        updateEmailSendConfirmation: updateEmailSendConfirmation,
        recipients: _visibleRecipientAddresses(),
        body: _outgoingPreviewText(),
        attachmentNames: _currentAttachments()
            .map((attachment) => attachment.fileName)
            .toList(growable: false),
      );
      if (!mounted || !shouldSend) {
        if (mounted) {
          setState(() {
            _pendingAttachments = _resetUploadingPendingAttachments();
          });
        }
        return;
      }
    }
    if (!_requireResolvedRecipientInput()) return;
    if (!_sameDraftSignature(submittedSignature, _currentDraftSignature())) {
      setState(() => _sendErrorMessage = context.l10n.draftConflictChanged);
      return;
    }
    _syncConvertedForwardBlocksFromBody();
    final submittedAttachments = List<PendingAttachment>.from(
      _pendingAttachments,
    );
    final recipientSelections = includedRecipients
        .draftRecipientSelectionsByKey(
          authoritativeRecipients: _draftRecipientsByKey,
        );
    final sendEpoch = _saveEpoch;
    _markDraftAttachmentsSubmittedForSend(submittedAttachments);
    final accepted = Completer<Draft?>();
    final Draft? acceptedDraft;
    final DraftSendOutcome outcome;
    try {
      final operation = sendComposerDraft(
        id: id,
        autosaveEnabled: _autosaveEnabled,
        causalToken: _baseCausalToken,
        recipientSelections: recipientSelections,
        xmppTargets: partition.xmpp,
        emailTargets: partition.email,
        body: _draftIntroText(),
        shareTokenSignatureEnabled: settingsState.shareTokenSignatureEnabled,
        ownerId: _sendOwnerId,
        subject: _subjectTextController.text,
        quoteTarget: widget.quoteTarget,
        attachments: submittedAttachments
            .map((pending) => pending.attachment)
            .toList(growable: false),
        preservedAttachmentMetadata: _preservedDraftAttachmentMetadata(),
        forwardedBlocks: List<DraftForwardedBlock>.from(
          _forwardedBlocks,
          growable: false,
        ),
        accepted: accepted,
      );
      acceptedDraft = await accepted.future;
      if (acceptedDraft != null) {
        _persistedAttachmentMetadataIds = _normalizedMetadataIds([
          ..._persistedAttachmentMetadataIds,
          ...acceptedDraft.attachmentMetadata.values,
        ]);
        if (mounted && sendEpoch == _saveEpoch) {
          setState(() {
            _pendingAttachments = const [];
            _seedAttachmentMetadataIds = const [];
            _seedAttachmentCleanupHandled = true;
          });
          _closeComposer();
        }
      }
      outcome = await operation;
    } finally {
      _releaseDraftAttachmentsSubmittedForSend(submittedAttachments);
    }
    if (acceptedDraft != null) {
      await _releaseUnmountedSendAttachments(
        deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
        pendingAttachments: submittedAttachments,
      );
      return;
    }
    if (!mounted) {
      await _releaseUnmountedSendAttachments(
        deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
        pendingAttachments: submittedAttachments,
      );
      return;
    }
    if (!outcome.succeeded) {
      final partialSend = outcome.incomplete;
      final failureType =
          outcome.failureType ?? DraftSendFailureType.sendFailed;
      final failureMessage = partialSend
          ? null
          : _draftFailureMessage(failureType, context.l10n);
      final pendingAttachments = _resetUploadingPendingAttachments();
      if (!mounted) {
        await _releaseUnmountedSendAttachments(
          deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
          pendingAttachments: pendingAttachments,
        );
        return;
      }
      setState(() {
        _latestEmailRecipientStatuses = outcome.latestEmailRecipientStatuses;
        _partialSendNoticeVisible = partialSend;
        _sendErrorMessage = failureMessage;
        _pendingAttachments = pendingAttachments;
        _sendCompletionHandled = true;
      });
      final remainingDraft = outcome.remainingDraft;
      if (remainingDraft != null) {
        await _adoptManagedSendDraft(
          draft: remainingDraft,
          saveEpoch: sendEpoch,
        );
      }
      return;
    }
    if (outcome.remainingDraft != null) {
      _showToast(context.l10n.draftSentClearFailed);
    }
    await _handleSendComplete();
  }

  Future<void> _adoptManagedSendDraft({
    required Draft draft,
    required int saveEpoch,
  }) async {
    id = draft.id;
    _baseCausalToken = draft.causalToken!;
    if (!mounted || saveEpoch != _saveEpoch) {
      return;
    }
    await _applySavedDraftAttachmentMetadata(
      draft: draft,
      deleteDraftAttachmentMetadata: context
          .read<DraftCubit>()
          .deleteDraftAttachmentMetadata,
      saveEpoch: saveEpoch,
    );
    if (!mounted || saveEpoch != _saveEpoch) {
      return;
    }
    setState(() {
      _lastSavedSignature = _currentDraftSignature();
      _lastAutosaveAt = null;
    });
    final onDraftSaved = widget.onDraftSaved;
    if (onDraftSaved != null) {
      await onDraftSaved(draft);
    }
  }

  Future<void> _handleSendComplete() async {
    if (_sendCompletionHandled) {
      return;
    }
    _sendCompletionHandled = true;
    if (!mounted) return;
    final deleteDraftAttachmentMetadata = context
        .read<DraftCubit>()
        .deleteDraftAttachmentMetadata;
    final sentAttachments = List<PendingAttachment>.from(_pendingAttachments);
    final persistedAttachmentMetadataIds = _normalizedMetadataIds(
      _persistedAttachmentMetadataIds,
    );
    final persistedAttachmentMetadataIdSet = persistedAttachmentMetadataIds
        .toSet();
    final unownedSeedAttachmentMetadataIds =
        _normalizedMetadataIds(_seedAttachmentMetadataIds)
            .where(
              (metadataId) =>
                  !persistedAttachmentMetadataIdSet.contains(metadataId),
            )
            .toList(growable: false);
    setState(() {
      _pendingAttachments = const [];
      _partialSendNoticeVisible = false;
      _lastAutosaveAt = null;
      _lastSavedSignature = null;
      _seedAttachmentCleanupHandled = true;
    });
    await _releaseDraftComposerAttachments(
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      pendingAttachments: sentAttachments,
      seedAttachmentMetadataIds: unownedSeedAttachmentMetadataIds,
      excludedAttachmentMetadataIds: persistedAttachmentMetadataIds,
    );
    if (!mounted) {
      return;
    }
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.success(title: context.l10n.draftSent));
    _closeComposer();
  }

  List<String> _visibleRecipientAddresses() =>
      _recipients.includedRecipients.visibleRecipientAddresses;

  Future<void> _deleteDraftStagedAttachments(
    Iterable<PendingAttachment> pendingAttachments,
  ) async {
    for (final pending in pendingAttachments) {
      final staged = pending.stagedAttachment;
      if (staged == null) {
        continue;
      }
      await deleteComposerStagedAttachment(staged);
    }
  }

  void _handleSendAttachmentReadinessFailure() {
    if (!mounted) return;
    setState(() {
      _pendingAttachments = _resetUploadingPendingAttachments();
    });
    _showToast(context.l10n.draftAttachmentFailed);
  }

  Future<void> _releaseUnmountedSendAttachments({
    required Future<void> Function(String) deleteDraftAttachmentMetadata,
    required List<PendingAttachment> pendingAttachments,
  }) {
    return _releaseDraftComposerAttachments(
      deleteDraftAttachmentMetadata: deleteDraftAttachmentMetadata,
      pendingAttachments: pendingAttachments,
      seedAttachmentMetadataIds: const <String>[],
      excludedAttachmentMetadataIds: _persistedAttachmentMetadataIds,
    );
  }

  Set<String> _submittedKeysForPendingAttachments(
    Iterable<PendingAttachment> pendingAttachments,
  ) {
    final keys = <String>{};
    for (final pending in pendingAttachments) {
      final pendingId = pending.id.trim();
      if (pendingId.isNotEmpty) {
        keys.add('pending:$pendingId');
      }
      final metadataId = pending.attachment.metadataId?.trim();
      if (metadataId != null && metadataId.isNotEmpty) {
        keys.add('metadata:$metadataId');
      }
      final stagedPath = pending.stagedAttachment?.path.trim();
      if (stagedPath != null && stagedPath.isNotEmpty) {
        keys.add('staged:$stagedPath');
      }
    }
    return keys;
  }

  List<PendingAttachment> _unsubmittedDraftPendingAttachments() {
    return _pendingAttachments
        .where((pending) {
          final submittedKeys = _submittedKeysForPendingAttachments([pending]);
          return submittedKeys.isEmpty ||
              submittedKeys.every(
                (key) => !_draftSubmittedAttachmentKeys.contains(key),
              );
        })
        .toList(growable: false);
  }

  void _markDraftAttachmentsSubmittedForSend(
    Iterable<PendingAttachment> pendingAttachments,
  ) {
    final submittedKeys = _submittedKeysForPendingAttachments(
      pendingAttachments,
    );
    if (submittedKeys.isEmpty) {
      return;
    }
    _draftSubmittedAttachmentKeys = {
      ..._draftSubmittedAttachmentKeys,
      ...submittedKeys,
    };
  }

  void _releaseDraftAttachmentsSubmittedForSend(
    Iterable<PendingAttachment> pendingAttachments,
  ) {
    final submittedKeys = _submittedKeysForPendingAttachments(
      pendingAttachments,
    );
    if (submittedKeys.isEmpty || _draftSubmittedAttachmentKeys.isEmpty) {
      return;
    }
    _draftSubmittedAttachmentKeys = {
      for (final key in _draftSubmittedAttachmentKeys)
        if (!submittedKeys.contains(key)) key,
    };
  }

  void _notifyRecipientSelectionChanged() {
    final onRecipientSelectionChanged = widget.onRecipientSelectionChanged;
    if (onRecipientSelectionChanged == null) {
      return;
    }
    final recipients = _recipients.includedRecipients;
    final selectedChatIds = recipients
        .map((recipient) => recipient.target.chatId?.trim())
        .whereType<String>()
        .where((chatId) => chatId.isNotEmpty)
        .toList(growable: false);
    onRecipientSelectionChanged((
      chatId: recipients.length == 1 && selectedChatIds.length == 1
          ? selectedChatIds.single
          : null,
      recipientKeys: recipients.recipientKeys,
    ));
  }

  List<Attachment> _currentAttachments() =>
      _pendingAttachments.map((pending) => pending.attachment).toList();

  List<FileMetadataData> _preservedDraftAttachmentMetadata() =>
      <FileMetadataData>[
        for (final pending in _pendingAttachments)
          if (_unhydratedAttachmentMetadataIds.contains(
            pending.attachment.metadataId,
          ))
            ?pending.attachment.sourceMetadata,
      ];

  List<PendingAttachment> _resetUploadingPendingAttachments() =>
      _pendingAttachments
          .map(
            (pending) => pending.status == PendingAttachmentStatus.uploading
                ? pending.copyWith(
                    status: PendingAttachmentStatus.queued,
                    clearErrorMessage: true,
                  )
                : pending,
          )
          .toList();

  void _showToast(String message) {
    ShadToaster.maybeOf(context)?.show(FeedbackToast.error(message: message));
  }

  String _nextPendingAttachmentId() => const Uuid().v4();

  bool _hasContent() {
    return _hasMeaningfulBodyText(_outgoingPreviewText().trim()) ||
        _subjectTextController.text.trim().isNotEmpty ||
        widget.quoteTarget != null ||
        _forwardedBlocks.isNotEmpty ||
        _pendingAttachments.isNotEmpty ||
        _pendingAttachments.any(
          (attachment) => attachment.status == PendingAttachmentStatus.queued,
        );
  }

  bool _hasMeaningfulBodyText(String trimmedBody) {
    if (trimmedBody.isEmpty) {
      return false;
    }
    final watermark = context.l10n.chatComposerEmailWatermark.trim();
    if (watermark.isEmpty) {
      return true;
    }
    return trimmedBody != watermark;
  }

  String? _sendValidationMessage({
    required bool hasActiveRecipients,
    required bool hasContent,
    required bool emailRecipientsUnavailable,
    Iterable<ComposerRecipient>? recipients,
    int? emailRecipientCount,
  }) {
    final resolvedEmailRecipientCount =
        emailRecipientCount ??
        (recipients ?? _recipients).emailComposeHintCount;
    if (resolvedEmailRecipientCount > composeRecipientLimit) {
      return context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit);
    }
    if (emailRecipientsUnavailable) {
      return context.l10n.chatComposerEmailRecipientUnavailable;
    }
    if (!hasActiveRecipients) {
      return context.l10n.draftNoRecipients;
    }
    if (!hasContent) {
      return context.l10n.draftValidationNoContent;
    }
    return null;
  }

  String _draftFailureMessage(
    DraftSendFailureType type,
    AppLocalizations l10n,
  ) {
    return switch (type) {
      DraftSendFailureType.noRecipients => l10n.draftNoRecipients,
      DraftSendFailureType.noContent => l10n.draftValidationNoContent,
      DraftSendFailureType.draftConflict => l10n.draftConflictSendBlocked,
      DraftSendFailureType.sendInProgress => l10n.draftSendInProgress,
      DraftSendFailureType.sendFailed => l10n.draftSendFailed,
    };
  }

  void _revalidateFormIfNeeded() {
    if (!_showValidationMessages) return;
    _formKey.currentState?.validate();
  }

  void _handlePendingAttachmentRetry(PendingAttachment pending) {
    if (_preparingSend ||
        _savingDraft ||
        _discardingDraft ||
        pending.status != PendingAttachmentStatus.failed) {
      return;
    }
    unawaited(_retryPendingDraftAttachment(pending));
  }

  Future<void> _retryPendingDraftAttachment(PendingAttachment pending) async {
    final metadataId = pending.attachment.metadataId?.trim();
    if (metadataId == null || metadataId.isEmpty) {
      return;
    }
    _replaceDraftPendingAttachment(
      pending.copyWith(status: PendingAttachmentStatus.uploading),
    );
    try {
      final attachments = await context
          .read<DraftCubit>()
          .loadDraftWorkingAttachments(
            snapshots: <PendingAttachment>[pending],
            sessionId: _draftComposerStagingSessionId,
          );
      if (!mounted || attachments.length != 1) {
        await _deleteDraftStagedAttachments(attachments);
        _restoreFailedDraftAttachment(pending);
        return;
      }
      final restored = attachments.single;
      if (restored.status == PendingAttachmentStatus.failed) {
        _restoreFailedDraftAttachment(pending);
        return;
      }
      if (!mounted ||
          !_replaceDraftPendingAttachment(
            pending.copyWith(
              attachment: restored.attachment,
              stagedAttachment: restored.stagedAttachment,
              status: PendingAttachmentStatus.queued,
              clearErrorMessage: true,
            ),
          )) {
        await _deleteDraftStagedAttachments(attachments);
        return;
      }
      setState(() {
        _unhydratedAttachmentMetadataIds.remove(metadataId);
        _attachmentHydrationComplete =
            _forwardAttachmentCloneComplete &&
            _unhydratedAttachmentMetadataIds.isEmpty;
      });
    } on XmppException {
      _restoreFailedDraftAttachment(pending);
    } on FileSystemException {
      _restoreFailedDraftAttachment(pending);
    }
  }

  void _restoreFailedDraftAttachment(PendingAttachment pending) {
    if (!mounted) {
      return;
    }
    _replaceDraftPendingAttachment(
      pending.copyWith(
        status: PendingAttachmentStatus.failed,
        errorMessage: ChatMessageKey.messageErrorFileDownloadFailure,
      ),
    );
  }

  void _handlePendingAttachmentPressed(PendingAttachment pending) {
    if (_savingDraft || _discardingDraft) {
      return;
    }
    _showAttachmentPreview(pending);
  }

  Future<void> _showAttachmentPreview(PendingAttachment pending) async {
    if (!mounted || _savingDraft || _discardingDraft) return;
    final l10n = context.l10n;
    await showPendingAttachmentPreview(
      context: context,
      pending: pending,
      onRemove: () => _handlePendingAttachmentRemoved(pending.id),
      removeTooltip: l10n.draftRemoveAttachment,
      closeTooltip: l10n.commonClose,
    );
  }
}

class _DraftForwardedBlockPreview extends StatelessWidget {
  const _DraftForwardedBlockPreview({
    required this.enabled,
    required this.block,
    required this.showImages,
    required this.originalContentUnblocked,
    required this.baseFontSize,
    required this.onShowImages,
    required this.onUnblockOriginal,
    required this.onConvert,
    required this.onRestore,
    required this.onLinkTap,
  });

  final bool enabled;
  final DraftForwardedBlock block;
  final bool showImages;
  final bool originalContentUnblocked;
  final double baseFontSize;
  final VoidCallback onShowImages;
  final Future<void> Function() onUnblockOriginal;
  final VoidCallback onConvert;
  final Future<void> Function() onRestore;
  final ValueChanged<String> onLinkTap;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final originalHtml = block.originalHtml?.trim();
    final originalSubject = block.originalSubject?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          originalSubject?.isNotEmpty == true
              ? originalSubject!
              : context.l10n.chatForwardedMessageHeader,
          style: context.textTheme.small,
        ),
        SizedBox(height: spacing.s),
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            if (block.isConverted)
              AxiButton.outline(
                size: AxiButtonSize.sm,
                onPressed: enabled ? () => unawaited(onRestore()) : null,
                child: Text(context.l10n.draftForwardRestoreAction),
              )
            else
              AxiButton.outline(
                size: AxiButtonSize.sm,
                onPressed: enabled ? onConvert : null,
                child: Text(context.l10n.draftForwardConvertAction),
              ),
          ],
        ),
        if (!block.isConverted) ...[
          SizedBox(height: spacing.s),
          if (originalHtml != null && originalHtml.isNotEmpty)
            AxiEmailHtmlPreview(
              html: originalHtml,
              shouldLoadSafeRemoteImages: showImages,
              originalContentUnblocked: originalContentUnblocked,
              baseFontSize: baseFontSize,
              onRemoteImagesApproved: onShowImages,
              onOriginalContentUnblocked: onUnblockOriginal,
              onLinkTap: onLinkTap,
            ),
        ],
      ],
    );
  }
}

class _DraftPartialSendBanner extends StatelessWidget {
  const _DraftPartialSendBanner();

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.destructive,
          border: Border(
            top: context.borderSide.copyWith(color: colors.destructive),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(spacing.m),
          child: Row(
            children: [
              Icon(
                Icons.priority_high_rounded,
                color: colors.destructiveForeground,
                size: context.sizing.menuItemIconSize,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  context.l10n.draftPartialSendNotice,
                  style: context.textTheme.p.copyWith(
                    color: colors.destructiveForeground,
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
