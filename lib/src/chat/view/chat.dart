// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:async/async.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart' as flutter_widgets show ConnectionState;
import 'package:delta_ffi/delta_safe.dart' show DeltaMessageRfc822Body;
import 'package:axichat/src/profile/view/hosted_access_dialog.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/email/view/external_email_accounts.dart';
import 'package:axichat/src/chat/view/message_actions.dart';
import 'package:axichat/src/verification/view/verification_selector.dart';
import 'package:axichat/src/verification/bloc/verification_cubit.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/email_html_logging.dart';
import 'package:axichat/src/avatar/view/app_icon_avatar.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/bloc/attachment_gallery_bloc.dart';
import 'package:axichat/src/attachments/view/attachment_gallery_view.dart';
import 'package:axichat/src/attachments/view/pending_attachment_preview.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/chat_calendar_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_coordinator.dart';
import 'package:axichat/src/calendar/interop/calendar_fragment_formatter.dart';
import 'package:axichat/src/calendar/interop/calendar_task_attachment_import_source.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/task/task_share_formatter.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/chat_calendar_widget.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/meeting/meetings_page.dart';
import 'package:axichat/src/calendar/view/tasks/quick_add_modal.dart';
import 'package:axichat/src/calendar/view/tasks/task_view_sheet.dart';
import 'package:axichat/src/chat/bloc/chat_bloc.dart';
import 'package:axichat/src/chat/models/chat_timeline.dart';
import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/chat/bloc/chat_search_cubit.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/chat/models/pinned_message_item.dart';
import 'package:axichat/src/chat/models/chat_timeline_projection.dart';
import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/attachment_import_source.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/chat/view/composer/attachment_preview.dart';
import 'package:axichat/src/chat/view/timeline/message/bubble_surface.dart';
import 'package:axichat/src/chat/view/composer/cutout_composer.dart';
import 'package:axichat/src/chat/view/composer_handoff.dart';
import 'package:axichat/src/chat/view/timeline/message/text_parser.dart';
import 'package:axichat/src/chat/view/composer/pending_attachment_list.dart';
import 'package:axichat/src/calendar/view/availability/availability_card.dart';
import 'package:axichat/src/calendar/view/availability/availability_viewer.dart';
import 'package:axichat/src/calendar/view/tasks/fragment_card.dart';
import 'package:axichat/src/calendar/view/chat/chat_critical_path_card.dart';
import 'package:axichat/src/chat/view/timeline/message/email_html_web_view.dart';
import 'package:axichat/src/chat/view/timeline/message/email_image_extension.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/contact_rename_dialog.dart';
import 'package:axichat/src/chats/view/selection_panel_shell.dart';
import 'package:axichat/src/common/attachment_drop.dart';
import 'package:axichat/src/common/bool_tool.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/notification_privacy.dart';
import 'package:axichat/src/common/policy.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_composer_view.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/share_context.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/view/email_recipient_search.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/important/view/important_messages_list.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/chat/view/overlays/room_members_sheet.dart';
import 'package:axichat/src/xmpp/muc/occupant.dart';
import 'package:axichat/src/xmpp/muc/room_state.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/models/chat_models.dart' as chat_models;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:animations/animations.dart';
import 'package:dash_chat_2/dash_chat_2.dart';
import 'package:axichat/src/common/ui/axi_emoji_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_html/flutter_html.dart' as html_widget;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        PipelineOwner,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderProxyBox,
        ScrollCacheExtent,
        SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:intl/intl.dart' as intl;
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:axichat/src/storage/models.dart' as storage_models;

part 'frame/chat_alert.dart';

part 'overlays/chat_message_details.dart';

part 'composer/composer_section.dart';

part 'frame/scaffold_chrome.dart';

part 'frame/scaffold_body.dart';

part 'overlays/chat_search.dart';

part 'overlays/chat_settings.dart';

part 'overlays/calendar_text_selection_dialog.dart';

part 'overlays/chat_overlay.dart';

part 'selection/selection_toolbar.dart';

part 'timeline/conversation_surface.dart';

part 'timeline/message_list.dart';

part 'timeline/message_chrome.dart';

part 'timeline/message_row.dart';

part 'timeline/message_shell.dart';

part 'timeline/pinned_panel.dart';

part 'timeline/timeline_item.dart';

part 'timeline/timeline_pane.dart';

part 'timeline/timeline_visual.dart';

part 'timeline/message/message_body.dart';

const List<BlocklistEntry> _emptyBlocklistEntries = <BlocklistEntry>[];
const int _chatBaseActionCount = 3;
const String _composerShareSeparator = '\n\n';
const String _emptyText = '';
const List<InlineSpan> _emptyInlineSpans = <InlineSpan>[];
const _bubbleFocusDuration = Duration(milliseconds: 620);
const _bubbleFocusCurve = Curves.easeOutCubic;

String _emailOriginalContentKeyForMessage(Message message) {
  final deltaMessageId = message.deltaMsgId;
  if (deltaMessageId != null) {
    return 'delta:$deltaMessageId';
  }
  return 'id:${message.stanzaID}';
}

String _emailOriginalContentKeyForBlock(ChatTimelineEmailBodyBlock block) {
  final deltaMessageId = block.sourceDeltaMsgId;
  if (deltaMessageId != null) {
    return 'delta:$deltaMessageId';
  }
  return 'id:${block.sourceMessageId}';
}

List<BoxShadow> _selectedBubbleShadows(Color color) => [
  BoxShadow(
    color: color.withValues(alpha: 0.12),
    blurRadius: 26,
    offset: const Offset(0, 14),
  ),
  const BoxShadow(
    color: Color(0x33000000),
    blurRadius: 10,
    offset: Offset(0, 4),
  ),
];

List<BoxShadow> _scaleShadows(List<BoxShadow> shadows, double factor) => shadows
    .map(
      (shadow) => shadow.copyWith(
        color: shadow.color.withValues(alpha: shadow.color.a * factor),
      ),
    )
    .toList();

bool _emailHtmlHasVisibleTimelineContent({
  required String? normalizedHtmlText,
  EmailHtmlDerivation? derivation,
}) =>
    (derivation?.visibleBodyText ?? normalizedHtmlText)?.trim().isNotEmpty ==
    true;

@visibleForTesting
bool emailHtmlHasVisibleTimelineContentForTesting({
  required String? normalizedHtmlText,
  EmailHtmlDerivation? derivation,
}) => _emailHtmlHasVisibleTimelineContent(
  normalizedHtmlText: normalizedHtmlText,
  derivation: derivation,
);

@visibleForTesting
bool shouldUseSelectedInlineEmailWebViewForTesting({
  required bool isSingleSelection,
  required bool shouldRenderHtmlBody,
}) => isSingleSelection && shouldRenderHtmlBody;

@visibleForTesting
bool shouldRenderSelectedOriginalEmailHtmlBodyForTesting({
  required bool isSingleSelection,
  required bool containsBlockedHtmlContent,
  required bool originalContentApproved,
  required String? normalizedHtmlBody,
}) =>
    isSingleSelection &&
    containsBlockedHtmlContent &&
    originalContentApproved &&
    normalizedHtmlBody?.trim().isNotEmpty == true;

@visibleForTesting
bool shouldRenderInlineEmailHtmlBodyForTesting({
  required bool hasEmailHtmlBody,
  required bool shouldRenderTextContent,
  required bool showsAttachmentOnlySurface,
  required bool hasVisibleEmailHtmlContent,
  required bool defaultShowsInlineEmailHtmlBody,
  required bool isSingleSelection,
  required bool shouldRenderSelectedOriginalHtmlBody,
}) =>
    hasEmailHtmlBody &&
    shouldRenderTextContent &&
    !showsAttachmentOnlySurface &&
    (isSingleSelection ||
        (hasVisibleEmailHtmlContent && defaultShowsInlineEmailHtmlBody) ||
        shouldRenderSelectedOriginalHtmlBody);

@visibleForTesting
bool shouldShowEmailImageLoadButtonForTesting({
  required bool shouldRenderHtmlBody,
  required bool hasRemoteHtmlImages,
  required bool shouldLoadImages,
  required bool hasLoadCallback,
}) =>
    shouldRenderHtmlBody &&
    hasRemoteHtmlImages &&
    !shouldLoadImages &&
    hasLoadCallback;

@visibleForTesting
bool shouldShowEmailOriginalViewButtonForTesting({
  required bool containsBlockedHtmlContent,
  required bool originalContentApproved,
}) => containsBlockedHtmlContent && !originalContentApproved;

@visibleForTesting
EmailOriginalContentAction emailOriginalContentActionForTesting({
  required bool containsBlockedHtmlContent,
  required bool originalContentVisible,
}) {
  if (!containsBlockedHtmlContent) {
    return EmailOriginalContentAction.hidden;
  }
  if (originalContentVisible) {
    return EmailOriginalContentAction.active;
  }
  return EmailOriginalContentAction.available;
}

@visibleForTesting
bool shouldShowAttachmentOnlyEmailSurfaceForTesting({
  required bool shouldRenderTextContent,
  required bool isSingleSelection,
  required String trimmedDisplayMessageText,
  required bool hasVisibleEmailHtmlContent,
  required bool shouldRenderSelectedOriginalHtmlBody,
  required bool hasAttachments,
}) =>
    shouldRenderTextContent &&
    !isSingleSelection &&
    trimmedDisplayMessageText.isEmpty &&
    !hasVisibleEmailHtmlContent &&
    !shouldRenderSelectedOriginalHtmlBody &&
    hasAttachments;

@visibleForTesting
bool shouldArmWebViewTransitionAutoScrollForTesting({
  required bool targetMessageHasWebView,
  required bool previousMessageHasWebView,
}) => targetMessageHasWebView || previousMessageHasWebView;

@visibleForTesting
bool shouldWaitForWebViewTransitionHeightForTesting({
  required bool targetMessageHasWebView,
  required bool targetMessageIsSelected,
}) => targetMessageHasWebView && targetMessageIsSelected;

bool _shouldRunWebViewCloseAutoScrollFallback({
  required bool closeTransitionPending,
  required bool targetMounted,
}) => closeTransitionPending && !targetMounted;

@visibleForTesting
bool shouldRunWebViewCloseAutoScrollFallbackForTesting({
  required bool closeTransitionPending,
  required bool targetMounted,
}) => _shouldRunWebViewCloseAutoScrollFallback(
  closeTransitionPending: closeTransitionPending,
  targetMounted: targetMounted,
);

bool _shouldSwitchWebViewCloseAutoScrollToFallback({
  required bool closeTransitionPending,
  required bool unmountedTarget,
}) => closeTransitionPending && unmountedTarget;

@visibleForTesting
bool shouldSwitchWebViewCloseAutoScrollToFallbackForTesting({
  required bool closeTransitionPending,
  required bool unmountedTarget,
}) => _shouldSwitchWebViewCloseAutoScrollToFallback(
  closeTransitionPending: closeTransitionPending,
  unmountedTarget: unmountedTarget,
);

String _messageActionWrapBottomAnchorId(String messageId) {
  return 'message-action-wrap-bottom:$messageId';
}

@visibleForTesting
bool shouldSuppressWebViewOpenAutoScrollForTesting({
  required bool targetMessageHasWebView,
  required bool targetMessageIsSelected,
  required double? actionWrapBottom,
  required double? actionWrapHeight,
  required double viewportTop,
  required double viewportBottom,
}) {
  if (!targetMessageHasWebView ||
      !targetMessageIsSelected ||
      actionWrapBottom == null ||
      actionWrapHeight == null ||
      actionWrapHeight <= 0 ||
      viewportBottom <= viewportTop) {
    return false;
  }
  final actionWrapTop = actionWrapBottom - actionWrapHeight;
  return actionWrapTop >= viewportTop && actionWrapBottom <= viewportBottom;
}

@visibleForTesting
bool shouldSuppressWebViewTopAnchorAutoScrollForTesting({
  required double? anchorTop,
  required double viewportTop,
  required double viewportBottom,
}) {
  if (anchorTop == null || viewportBottom <= viewportTop) {
    return false;
  }
  final viewportMidpoint = (viewportTop + viewportBottom) / 2;
  return anchorTop >= viewportTop && anchorTop <= viewportMidpoint;
}

@visibleForTesting
bool shouldShowEmailWebViewTipForTesting({
  required bool isEmailMessage,
  required bool readOnly,
  required bool multiSelectActive,
  required bool isSingleSelection,
  required String? normalizedHtmlBody,
  required String? renderedText,
  required EmailHtmlDerivation? emailDerivation,
}) {
  if (!isEmailMessage ||
      readOnly ||
      multiSelectActive ||
      isSingleSelection ||
      normalizedHtmlBody == null ||
      emailDerivation == null) {
    return false;
  }
  final hasSelectedWebViewContent =
      _emailHtmlHasVisibleTimelineContent(
        normalizedHtmlText: emailDerivation.visibleBodyText,
        derivation: emailDerivation,
      ) ||
      emailDerivation.containsBlockedWebViewContent ||
      emailDerivation.containsCidImages;
  if (!hasSelectedWebViewContent) {
    return false;
  }
  return HtmlContentCodec.shouldRenderRichEmailHtml(
        normalizedHtmlBody: normalizedHtmlBody,
        normalizedHtmlText: emailDerivation.visibleBodyText,
        renderedText: renderedText ?? _emptyText,
        derivation: emailDerivation,
      ) ||
      emailDerivation.containsBlockedWebViewContent ||
      emailDerivation.containsCidImages;
}

@visibleForTesting
bool shouldDeferReadThresholdSyncForTesting({
  required bool messagesLoaded,
  required bool initialTimelineReadinessPending,
}) => _chatTimelineLoadingOverlayVisible(
  messagesLoaded: messagesLoaded,
  initialTimelineReadinessPending: initialTimelineReadinessPending,
);

bool _chatTimelineLoadingOverlayVisible({
  required bool messagesLoaded,
  required bool initialTimelineReadinessPending,
}) => !messagesLoaded || initialTimelineReadinessPending;

({bool loadingMessages, bool hideTimelineUntilInitialReadiness})
_effectiveChatTimelineLoadingState({
  required bool messagesLoaded,
  required bool initialTimelineReadinessPending,
  required bool loadingTimedOut,
}) {
  if (loadingTimedOut) {
    return (loadingMessages: false, hideTimelineUntilInitialReadiness: false);
  }
  return (
    loadingMessages: !messagesLoaded,
    hideTimelineUntilInitialReadiness: initialTimelineReadinessPending,
  );
}

@visibleForTesting
({bool loadingMessages, bool hideTimelineUntilInitialReadiness})
effectiveChatTimelineLoadingStateForTesting({
  required bool messagesLoaded,
  required bool initialTimelineReadinessPending,
  required bool loadingTimedOut,
}) => _effectiveChatTimelineLoadingState(
  messagesLoaded: messagesLoaded,
  initialTimelineReadinessPending: initialTimelineReadinessPending,
  loadingTimedOut: loadingTimedOut,
);

String _chatEmptyTimelineLabel({
  required bool searchFiltering,
  required bool loadingCapReached,
  required bool isEmailBacked,
  required bool hasMessages,
  required String searchLabel,
  required String timedOutEmailLabel,
  required String emptyLabel,
}) {
  if (searchFiltering) {
    return searchLabel;
  }
  if (loadingCapReached && isEmailBacked && !hasMessages) {
    return timedOutEmailLabel;
  }
  return emptyLabel;
}

@visibleForTesting
String chatEmptyTimelineLabelForTesting({
  required bool searchFiltering,
  required bool loadingCapReached,
  required bool isEmailBacked,
  required bool hasMessages,
  required String searchLabel,
  required String timedOutEmailLabel,
  required String emptyLabel,
}) => _chatEmptyTimelineLabel(
  searchFiltering: searchFiltering,
  loadingCapReached: loadingCapReached,
  isEmailBacked: isEmailBacked,
  hasMessages: hasMessages,
  searchLabel: searchLabel,
  timedOutEmailLabel: timedOutEmailLabel,
  emptyLabel: emptyLabel,
);

@visibleForTesting
bool emailMessageRenderSettledForTesting({
  required Message message,
  List<String> attachmentIds = const <String>[],
  Map<int, String> emailFullHtmlByDeltaId = const <int, String>{},
  Set<int> emailFullHtmlUnavailable = const <int>{},
}) => _emailMessageRenderSettled(
  message: message,
  attachmentIds: attachmentIds,
  emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
  emailFullHtmlUnavailable: emailFullHtmlUnavailable,
);

bool _emailMessageRenderSettled({
  required Message message,
  required List<String> attachmentIds,
  required Map<int, String> emailFullHtmlByDeltaId,
  required Set<int> emailFullHtmlUnavailable,
}) {
  if (!message.isEmailBacked) {
    return true;
  }
  if (message.error.isNotNone || message.retracted) {
    return true;
  }
  if (!message.rfc822BodyStatus.isPendingDownload &&
      _hasRenderableEmailBodyText(message.body)) {
    return true;
  }
  if (message.subject?.trim().isNotEmpty == true) {
    return true;
  }
  if (HtmlContentCodec.normalizeHtml(message.htmlBody) != null) {
    return true;
  }
  if (message.hasRfc822BodyContent || message.rfc822BodyContentUnavailable) {
    return true;
  }
  if (message.fileMetadataID?.trim().isNotEmpty == true) {
    return true;
  }
  for (final attachmentId in attachmentIds) {
    if (attachmentId.trim().isNotEmpty) {
      return true;
    }
  }
  final deltaMessageId = message.deltaMsgId;
  if (deltaMessageId == null || deltaMessageId <= 0) {
    return false;
  }
  return emailFullHtmlByDeltaId.containsKey(deltaMessageId) ||
      emailFullHtmlUnavailable.contains(deltaMessageId);
}

bool _hasRenderableEmailBodyText(String? body) {
  final text = body?.trim();
  if (text == null || text.isEmpty) {
    return false;
  }
  return true;
}

double _bubbleCornerClearance(BorderRadius baseRadius) =>
    math.max(baseRadius.topLeft.x, baseRadius.topLeft.y);

BorderRadius _bubbleBorderRadius({
  required BorderRadius baseRadius,
  required bool alignRight,
  required bool chainedPrevious,
  required bool chainedNext,
  bool isSelected = false,
  bool flattenBottom = false,
}) {
  var topLeading = baseRadius.topLeft;
  var topTrailing = baseRadius.topRight;
  var bottomLeading = baseRadius.bottomLeft;
  var bottomTrailing = baseRadius.bottomRight;
  if (!isSelected) {
    if (alignRight) {
      if (chainedPrevious) topTrailing = Radius.zero;
      if (chainedNext) bottomTrailing = Radius.zero;
    } else {
      if (chainedPrevious) topLeading = Radius.zero;
      if (chainedNext) bottomLeading = Radius.zero;
    }
  }
  if (flattenBottom) {
    if (alignRight) {
      bottomTrailing = Radius.zero;
    } else {
      bottomLeading = Radius.zero;
    }
  }
  return BorderRadius.only(
    topLeft: topLeading,
    topRight: topTrailing,
    bottomLeft: bottomLeading,
    bottomRight: bottomTrailing,
  );
}

enum _InlineComposerCloseAction { save, discard, cancel }

final class ChatBackController {
  String? _chatId;
  Future<bool> Function()? _onBack;
  Future<bool> Function()? _prepareExit;
  final _calendarBackChatId = ValueNotifier<String?>(null);

  ValueListenable<String?> get calendarBackChatId => _calendarBackChatId;

  Future<bool>? requestBack(String chatId) =>
      _chatId == chatId ? _onBack?.call() : null;

  Future<bool>? prepareExit(String chatId) =>
      _chatId == chatId ? _prepareExit?.call() : null;

  void _attach(
    String chatId,
    Future<bool> Function() onBack,
    Future<bool> Function() prepareExit,
  ) {
    _chatId = chatId;
    _onBack = onBack;
    _prepareExit = prepareExit;
  }

  void clearCalendarBackOwner() => _calendarBackChatId.value = null;

  void _setCalendarBackChatId(Future<bool> Function() onBack, String? chatId) {
    if (_onBack == onBack) _calendarBackChatId.value = chatId;
  }

  void _detach(Future<bool> Function() onBack) {
    if (_onBack != onBack) return;
    _chatId = null;
    _onBack = null;
    _prepareExit = null;
  }

  void dispose() => _calendarBackChatId.dispose();
}

class ChatBackControllerScope extends InheritedWidget {
  const ChatBackControllerScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ChatBackController controller;

  static ChatBackController? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<ChatBackControllerScope>()
      ?.controller;

  @override
  bool updateShouldNotify(ChatBackControllerScope oldWidget) =>
      controller != oldWidget.controller;
}

Future<bool> requestChatNavigation(
  BuildContext context,
  Future<bool> Function() navigate,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final unavailable = context.l10n.commonActionUnavailable;
  final duration = context.motion.shortSnackBarDuration;
  try {
    return await navigate();
  } on XmppException {
    if (messenger != null && messenger.mounted) {
      messenger.showSnackBar(
        AxiSnackBar(content: Text(unavailable), duration: duration),
      );
    }
    return false;
  }
}

class Chat extends StatelessWidget {
  const Chat({
    super.key,
    this.readOnly = false,
    this.active = true,
    this.isOpen = true,
    this.syncWithOpenChatRoute = true,
    this.calendarSurfaceActive = true,
    this.backController,
    this.onExternalEmailSettingsRequested,
    this.composerTransport,
    this.loadingTitle,
  });

  final bool readOnly;
  final bool active;
  final bool isOpen;
  final bool syncWithOpenChatRoute;
  final bool calendarSurfaceActive;
  final ChatBackController? backController;
  final VoidCallback? onExternalEmailSettingsRequested;
  final MessageTransport? composerTransport;
  final String? loadingTitle;

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatBloc, ChatState>(
    buildWhen: (previous, current) =>
        previous.chat?.chatId != current.chat?.chatId,
    builder: (context, state) {
      final chat = state.chat;
      if (chat == null) {
        return _ChatLoadingView(title: loadingTitle);
      }
      return _ChatSession(
        key: ValueKey(chat.chatId),
        initialChat: chat,
        readOnly: readOnly || chat.isDetachedArchive,
        active: active,
        isOpen: isOpen,
        syncWithOpenChatRoute: syncWithOpenChatRoute,
        calendarSurfaceActive: calendarSurfaceActive,
        backController: backController,
        onExternalEmailSettingsRequested: onExternalEmailSettingsRequested,
        composerTransport: composerTransport,
      );
    },
  );
}

class _ChatLoadingView extends StatelessWidget {
  const _ChatLoadingView({this.title});

  final String? title;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (title case final title?)
        AxiAppBar(
          showTitle: false,
          leading: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.chatTitle,
          ),
        ),
      const Expanded(child: Center(child: AxiProgressIndicator())),
    ],
  );
}

class _ChatSession extends StatefulWidget {
  const _ChatSession({
    super.key,
    required this.initialChat,
    required this.readOnly,
    required this.active,
    required this.isOpen,
    required this.syncWithOpenChatRoute,
    required this.calendarSurfaceActive,
    required this.backController,
    required this.onExternalEmailSettingsRequested,
    required this.composerTransport,
  });

  final chat_models.Chat initialChat;
  final bool readOnly;
  final bool active;
  final bool isOpen;
  final bool syncWithOpenChatRoute;
  final bool calendarSurfaceActive;
  final ChatBackController? backController;
  final VoidCallback? onExternalEmailSettingsRequested;
  final MessageTransport? composerTransport;

  @override
  State<_ChatSession> createState() => _ChatState();
}

enum _InitialEmailViewportWarmupStatus { pending, warming, warmed }

final class _RenderedHydrationSnapshot {
  const _RenderedHydrationSnapshot({
    required this.emailServiceAvailable,
    required this.emailFullHtmlUnavailableCount,
    required this.emailQuotedTextUnavailableCount,
    required this.messages,
  });

  final bool emailServiceAvailable;
  final int emailFullHtmlUnavailableCount;
  final int emailQuotedTextUnavailableCount;
  final List<_RenderedMessageHydrationSnapshot> messages;

  @override
  bool operator ==(Object other) {
    return other is _RenderedHydrationSnapshot &&
        other.emailServiceAvailable == emailServiceAvailable &&
        other.emailFullHtmlUnavailableCount == emailFullHtmlUnavailableCount &&
        other.emailQuotedTextUnavailableCount ==
            emailQuotedTextUnavailableCount &&
        listEquals(other.messages, messages);
  }

  @override
  int get hashCode => Object.hash(
    emailServiceAvailable,
    emailFullHtmlUnavailableCount,
    emailQuotedTextUnavailableCount,
    Object.hashAll(messages),
  );
}

final class _RenderedMessageHydrationSnapshot {
  const _RenderedMessageHydrationSnapshot({
    required this.messageId,
    required this.deltaMessageId,
    required this.displayed,
    required this.rfc822BodyStatus,
    required this.bodyHash,
    required this.htmlBodyHash,
    required this.subjectHash,
    required this.fileMetadataId,
  });

  factory _RenderedMessageHydrationSnapshot.fromMessage(Message message) {
    return _RenderedMessageHydrationSnapshot(
      messageId: message.stanzaID,
      deltaMessageId: message.deltaMsgId,
      displayed: message.displayed,
      rfc822BodyStatus: message.rfc822BodyStatus,
      bodyHash: message.body?.hashCode,
      htmlBodyHash: message.htmlBody?.hashCode,
      subjectHash: message.subject?.hashCode,
      fileMetadataId: message.fileMetadataID?.trim(),
    );
  }

  final String messageId;
  final int? deltaMessageId;
  final bool displayed;
  final EmailRfc822BodyStatus rfc822BodyStatus;
  final int? bodyHash;
  final int? htmlBodyHash;
  final int? subjectHash;
  final String? fileMetadataId;

  @override
  bool operator ==(Object other) {
    return other is _RenderedMessageHydrationSnapshot &&
        other.messageId == messageId &&
        other.deltaMessageId == deltaMessageId &&
        other.displayed == displayed &&
        other.rfc822BodyStatus == rfc822BodyStatus &&
        other.bodyHash == bodyHash &&
        other.htmlBodyHash == htmlBodyHash &&
        other.subjectHash == subjectHash &&
        other.fileMetadataId == fileMetadataId;
  }

  @override
  int get hashCode => Object.hash(
    messageId,
    deltaMessageId,
    displayed,
    rfc822BodyStatus,
    bodyHash,
    htmlBodyHash,
    subjectHash,
    fileMetadataId,
  );
}

enum _WebViewAutoScrollTransition {
  interaction,
  close;

  bool get isClose => this == _WebViewAutoScrollTransition.close;
}

class _ChatState extends State<_ChatSession> {
  Future<void>? _messageDeletionAction;

  Future<void> _handleDeleteMessageForMe(
    Message message, {
    required bool deleteFromMailbox,
  }) async {
    final pending = _messageDeletionAction;
    if (pending != null) return pending;
    final viewerId = context.read<ChatBloc>().state.chat?.chatId;
    if (viewerId == null) return;
    bool current() => context.read<ChatBloc>().state.chat?.chatId == viewerId;
    final delete = context.read<ChatBloc>().deleteMessageForMe;
    final completion = Completer<void>();
    setState(() {
      _messageDeletionAction = completion.future;
    });
    try {
      final confirmed = await confirm(
        context,
        title: deleteFromMailbox
            ? context.l10n.chatDeleteEmail
            : context.l10n.chatDeleteForMe,
        message: deleteFromMailbox
            ? context.l10n.chatDeleteEmailConfirm
            : context.l10n.chatDeleteForMeConfirm,
        confirmLabel: context.l10n.commonDelete,
      );
      if (!mounted || !current() || confirmed != true) return;
      await delete(viewerId: viewerId, selected: message);
      if (!mounted || !current()) return;
      _clearMultiSelection();
      FeedbackSystem.showInfo(context, context.l10n.chatDeletionSuccess);
    } on XmppMessageException {
      if (mounted && current()) {
        FeedbackSystem.showError(context, context.l10n.chatDeletionFailed);
      }
    } on FormatException {
      if (mounted && current()) {
        FeedbackSystem.showError(context, context.l10n.chatDeletionFailed);
      }
    } finally {
      completion.complete();
      if (mounted) setState(() => _messageDeletionAction = null);
    }
  }

  static bool get _debugShowAllComposerBanners => kDebugMode && false;

  static bool get _debugCycleComposerBanners => kDebugMode && false;

  late final AxiPopoverController _emojiPopoverController;
  late Key _inlineComposerKey;
  late _InlineComposerController _inlineComposerController;
  final TextEditingController _recipientInputController =
      TextEditingController();
  final FocusNode _recipientInputFocusNode = FocusNode();
  final _xmppRecipientInputController = TextEditingController();
  final _xmppRecipientInputFocusNode = FocusNode();
  late ScrollController _scrollController;
  final _historyFocusController = AxiCollectionFocusController();
  final _historySeeks = <Object>{};
  Object? _historyScrollTargetRequest;
  ({String chatId, String itemKey})? _replySource;
  ({Message message, String itemKey})? _editSource;
  Object? _composerEditRequest;
  bool _composerHasText = false;

  bool get _composerHasContent => _composerHasText || _quotedDraft != null;
  String _lastSubjectValue = '';
  bool _subjectChangeSuppressed = false;
  bool _collapseLongEmailMessages = false;
  late final _chatAtOpen = widget.initialChat;
  late List<ComposerRecipient> _recipients;
  ComposerRecipient get _pinnedRecipient => _recipients.first;
  RecipientDeliveryMode? _selectedDeliveryMode;

  RecipientDeliveryMode? get _deliveryMode {
    final assigned = RecipientDeliveryMode.forTransports({
      for (final recipient in _recipients)
        ?recipient.target.configuredTransport,
    });
    return _selectedDeliveryMode == RecipientDeliveryMode.mixed
        ? RecipientDeliveryMode.mixed
        : assigned;
  }

  bool get _hasRecipientInput =>
      _recipientInputController.text.trim().isNotEmpty ||
      _xmppRecipientInputController.text.trim().isNotEmpty;
  bool _composerExpanded = false;
  int? _inlineComposerDraftId;
  DraftCausalToken? _inlineComposerDraftCausalToken;
  List<Object?>? _lastSavedInlineDraftSignature;
  bool _savingInlineDraft = false;
  bool _discardingInlineDraft = false;
  final _loadedEmailImageMessageIds = <String>{};
  final _originalEmailContentKeys = <String>{};
  final _expandedEmailQuoteMessageIds = <String>{};
  final _animatedMessageIds = <String>{};
  var _hydratedAnimatedMessages = false;
  final _chatPageStorage = PageStorageBucket();

  var _chatRoute = ChatRouteIndex.main;
  var _previousChatRoute = ChatRouteIndex.main;
  LocalHistoryEntry? _chatRouteHistoryEntry;
  bool _chatCalendarCanHandleBack = false;
  bool _pinnedPanelVisible = false;
  String? _selectedMessageId;
  String? _selectedInlineEmailWebViewExitMessageId;
  String? _lastTappedMessageId;
  String? _previousTappedMessageId;
  String? _pendingWebViewAutoScrollMessageId;
  _WebViewAutoScrollTransition? _pendingWebViewAutoScrollTransition;
  int _pendingWebViewAutoScrollRequestId = 0;
  String? _pendingWebViewCloseFallbackMessageId;
  int? _pendingWebViewCloseFallbackRequestId;
  final _multiSelectedMessageIds = <String>{};
  final _selectedMessageSnapshots = <String, Message>{};
  final _pendingReactionPreviewsByMessageId =
      <String, ({List<ReactionPreview> base, List<ReactionPreview> preview})>{};
  final _unreadDividerKey = GlobalKey();
  final _messageKeys = <String, GlobalKey>{};
  final _mountedTimelineItemIds = <String>{};
  var _activeUnreadDividerScrollRequestId = 0;
  var _completedUnreadDividerScrollRequestId = 0;
  var _unreadDividerEmailReadinessRequestId = 0;
  Set<int> _unreadDividerEmailReadinessTrackedIds = const <int>{};
  var _unreadDividerEmailReadinessChecked = false;
  var _unreadDividerEmailReadinessRecheckToken = 0;
  var _unreadDividerScrollPrepRetryRequestId = 0;
  var _unreadDividerScrollPrepRetryScheduled = false;
  var _initialUnreadDividerAutoScrollSuppressed = false;
  Timer? _chatTimelineLoadingTimer;
  var _chatTimelineLoadingTimedOut = false;
  var _initialEmailViewportWarmupStatus =
      _InitialEmailViewportWarmupStatus.pending;
  Set<String> _initialEmailViewportMessageIds = const <String>{};
  var _initialEmailViewportWarmupRequestId = 0;
  _RenderedHydrationSnapshot? _lastRenderedHydrationSnapshot;
  List<RosterItem>? _cachedRosterItems;
  List<chat_models.Chat>? _cachedChatItems;
  String? _cachedSelfAvatarPath;
  String? _cachedNormalizedXmppSelfJid;
  String? _cachedNormalizedEmailSelfJid;
  Map<String, String> _cachedRosterAvatarPathsByJid = const {};
  Map<String, String> _cachedChatAvatarPathsByJid = const {};
  List<Message>? _cachedItems;
  Map<String, Message>? _cachedQuotedMessagesById;
  List<Message>? _cachedSearchResults;
  bool _cachedSearchFiltering = false;
  Map<String, List<String>>? _cachedAttachmentsByMessageId;
  Map<String, String>? _cachedGroupLeaderByMessageId;
  Map<int, String>? _cachedEmailFullHtmlByDeltaId;
  Map<String, Message> _cachedMessageById = const {};
  List<Message> _cachedFilteredItems = const [];
  Map<String, int> _cachedFilteredItemIndexByStanzaId = const {};
  List<ChatTimelineItem> _cachedTimelineItems = const [];
  Map<String, int> _timelineItemIndexById = const {};
  Map<String, ChatTimelineMeetingEmail> _meetingEmailsBySourceId = const {};
  final _bubbleWidthByMessageId = <String, double>{};
  final _emailWebViewHeightByContentKey =
      <String, ({String messageId, double height})>{};
  final _bubbleRegionRegistry = _BubbleRegionRegistry();
  final _bubbleTopAnchorRegistry = _BubbleRegionRegistry();
  final _meetingCardAnchorRegistry = _BubbleRegionRegistry();
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final _messageListKey = GlobalKey();
  Set<String> _reportedReadThresholdMessageIds = const <String>{};
  Set<String> _exactEmailMessageIds = const <String>{};
  Set<String> _reportedExactEmailMessageIds = const <String>{};
  bool _routeIsCurrent = false;
  var _readThresholdSyncScheduled = false;
  final Object _composerTapRegionGroup = Object();
  final Object _selectionTapRegionGroup = Object();
  double _bottomSectionHeight = 0.0;
  int? _outsideTapPointer;
  Offset? _outsideTapStart;
  var _sendingAttachment = false;
  Future<void>? _inlineSendOperation;
  Future<Contact?>? _recipientAdmission;
  Future<void>? _conversationAccountSelection;

  bool get _inlineSendDispatching => _inlineSendOperation != null;
  bool get _roomReplyEnabled =>
      !_inlineComposerEditingLocked &&
      !_inlineSendDispatching &&
      _composerEditRequest == null;
  Draft? _acceptedInlineSendDraft;
  bool get _inlineComposerEditingLocked =>
      (_inlineSendDispatching && _acceptedInlineSendDraft == null) ||
      _recipientAdmission != null ||
      _conversationAccountSelection != null ||
      _savingInlineDraft ||
      _discardingInlineDraft;
  var _inlineComposerRevision = 0;
  bool _inlineComposerBodyEdited = false;
  String? _inlineComposerError;
  Set<String> _inlineSubmittedStagedPaths = const <String>{};
  late final String _inlineComposerStagingSessionId = const Uuid().v4();
  CancelableCompleter<void>? _inlineAttachmentPreparationCancellation;
  Future<void>? _inlineAttachmentPreparationOperation;
  StreamSubscription<ComposerHandoff>? _composerHandoffSubscription;
  final StreamController<void> _composerSeedConsumptionRequests =
      StreamController<void>();
  late final StreamSubscription<void> _composerSeedConsumptionSubscription;
  RequestStatus _shareRequestStatus = RequestStatus.none;
  Future<void>? _copyOperation;
  Completer<Object?>? _pendingCalendarImportCompleter;
  Message? _quotedDraft;
  MessageTransport? _transportBeforeReplyHandoff;
  Future<void>? _openingMessageDraft;
  List<PendingAttachment> _pendingAttachments = const [];
  Future<void>? _principalContinuation;
  var _handledPendingOpenMessageRequestId = 0;

  bool get _multiSelectActive => false;

  ChatSettingsSnapshot _settingsSnapshotFromState(SettingsState settings) =>
      ChatSettingsSnapshot(
        language: settings.language,
        chatReadReceipts: settings.chatReadReceipts,
        emailReadReceipts: settings.emailReadReceipts,
        autoLoadEmailImages: settings.autoLoadEmailImages,
        autoDownloadImages: settings.autoDownloadImages,
        autoDownloadVideos: settings.autoDownloadVideos,
        autoDownloadDocuments: settings.autoDownloadDocuments,
        autoDownloadArchives: settings.autoDownloadArchives,
      );

  double _outsideTapDragThreshold() =>
      MediaQuery.maybeOf(context)?.gestureSettings.touchSlop ?? kTouchSlop;

  void _dismissTextInputFocus() {
    _inlineComposerController.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _recreateInlineComposer() {
    _inlineComposerKey = UniqueKey();
    _inlineComposerController = _InlineComposerController(
      recipientInputController: _recipientInputController,
      recipientInputFocusNode: _recipientInputFocusNode,
      xmppRecipientInputController: _xmppRecipientInputController,
      xmppRecipientInputFocusNode: _xmppRecipientInputFocusNode,
    );
  }

  void _armOutsideTapDismiss(PointerDownEvent event) {
    if (_selectedMessageId == null) return;
    _outsideTapPointer = event.pointer;
    _outsideTapStart = event.position;
  }

  void _clearOutsideTapTracking() {
    _outsideTapPointer = null;
    _outsideTapStart = null;
  }

  void _handleOutsideTapMove(PointerMoveEvent event) {
    final pointer = _outsideTapPointer;
    final start = _outsideTapStart;
    if (pointer == null || start == null || event.pointer != pointer) {
      return;
    }
    final delta = event.position - start;
    if (delta.distance <= _outsideTapDragThreshold()) {
      return;
    }
    _clearOutsideTapTracking();
  }

  void _handleOutsideTapUp(PointerUpEvent event) {
    final pointer = _outsideTapPointer;
    final start = _outsideTapStart;
    if (pointer == null || start == null || event.pointer != pointer) {
      return;
    }
    _clearOutsideTapTracking();
    unawaited(_clearMessageSelection());
  }

  void _handleOutsideTapCancel(PointerCancelEvent event) {
    if (_outsideTapPointer == null || event.pointer != _outsideTapPointer) {
      return;
    }
    _clearOutsideTapTracking();
  }

  void _toggleEmailQuotedHistory(String messageId) {
    setState(() {
      if (!_expandedEmailQuoteMessageIds.remove(messageId)) {
        _expandedEmailQuoteMessageIds.add(messageId);
      }
    });
  }

  void _handleEmailImagesApproved(String messageId) {
    if (!_loadedEmailImageMessageIds.add(messageId)) return;
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleOriginalEmailContentRequested(
    BuildContext context,
    String contentKey, {
    String? messageId,
    bool restore = true,
  }) async {
    if (_originalEmailContentKeys.contains(contentKey)) {
      if (restore) {
        setState(() => _originalEmailContentKeys.remove(contentKey));
      }
      if (messageId != null) {
        _clearMultiSelection();
        _recordAndArmWebViewAutoScrollTarget(
          messageId,
          previousMessageId: _selectedMessageId,
        );
        await _selectMessage(messageId);
      }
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
    if (!mounted || !context.mounted || confirmed != true) {
      return;
    }
    setState(() {
      _originalEmailContentKeys.add(contentKey);
    });
    if (messageId != null) {
      _clearMultiSelection();
      _recordAndArmWebViewAutoScrollTarget(
        messageId,
        previousMessageId: _selectedMessageId,
      );
      await _selectMessage(messageId);
    }
  }

  void _clearInlineRetryTransportOverride() {}

  void _handleComposerTextChanged(String text) {
    _inlineComposerBodyEdited = true;
    _composerEditRequest = null;
    _clearInlineComposerError();
    final hasText = text.isNotEmpty;
    final chatState = context.read<ChatBloc>().state;
    final settings = context.read<SettingsCubit>().state;
    final trimmedHasText =
        _isEmailComposerWatermarkOnly(
          text: text,
          chatState: chatState,
          settings: settings,
        )
        ? false
        : text.trim().isNotEmpty;
    if (_composerHasText != trimmedHasText && mounted) {
      setState(() {
        _composerHasText = trimmedHasText;
        _clearInlineRetryTransportOverride();
      });
    } else {
      _clearInlineRetryTransportOverride();
    }
    if (!hasText) return;
    final chat = chatState.chat;
    if (chat == null) return;
    if (!(chat.typingIndicatorsEnabled ?? settings.indicateTyping)) {
      return;
    }
    context.read<ChatBloc>().add(const ChatTypingStarted());
  }

  ComposerRecipient _newPinnedRecipient([MessageTransport? transport]) =>
      ComposerRecipient(
        target: Contact.chat(
          chat: _chatAtOpen,
          transport: _chatAtOpen.isXmppRoom
              ? MessageTransport.xmpp
              : transport ?? widget.composerTransport,
        ),
        pinned: true,
      );

  void _replacePinnedTarget(Contact target) {
    _recipients = List.of(_recipients)
      ..[0] = _pinnedRecipient.withTarget(target);
  }

  List<ComposerRecipient> _displayRecipients(chat_models.Chat chat) {
    final pinned = _pinnedRecipient;
    final targetChat = pinned.target.chat;
    if (targetChat == null || targetChat.chatId != chat.chatId) {
      return _recipients;
    }
    final presentation = targetChat.copyWith(
      title: chat.title,
      rosterContact: chat.rosterContact,
      contactDisplayName: chat.contactDisplayName,
      avatarPath: chat.avatarPath,
      contactAvatarPath: chat.contactAvatarPath,
    );
    if (presentation == targetChat) return _recipients;
    return List.of(_recipients)
      ..[0] = pinned.withTarget(
        Contact.chat(
          chat: presentation,
          transport: pinned.target.configuredTransport,
        ),
      );
  }

  Future<bool> _handleRecipientAdded(
    String address, [
    MessageTransport? transport,
  ]) async {
    final target = Contact.address(address: address, transport: transport);
    if (_inlineComposerEditingLocked) return false;
    final revision = _inlineComposerRevision;
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null || chat.isXmppRoom) return false;
    if (transport != null &&
        !RecipientTransportOptions(
          address,
          context.read<SettingsCubit>().state.endpointConfig,
          {transport},
        ).available.contains(transport)) {
      _showSnackbar(context.l10n.conversationAccountUnavailable);
      return false;
    }
    final operation = transport == null
        ? selectRecipientAddress(context, target)
        : canAddRecipientAddress(
            context,
            address,
          ).then((allowed) => allowed ? target : null);
    setState(() {
      _recipientAdmission = operation;
    });
    final Contact? recipient;
    try {
      recipient = await operation;
    } finally {
      if (mounted) {
        setState(() => _recipientAdmission = null);
      } else {
        _recipientAdmission = null;
      }
    }
    if (!mounted ||
        recipient == null ||
        revision != _inlineComposerRevision ||
        context.read<ChatBloc>().state.chat?.chatId != chat.chatId) {
      return false;
    }
    return _applyRecipient(recipient);
  }

  Set<RecipientDeliveryMode> _deliveryModes(
    chat_models.Chat chat,
    ChatState state,
    SettingsState settings,
    String? principal,
  ) {
    final pinned = _recipients
        .where((recipient) => recipient.pinned)
        .singleOrNull;
    final transport = pinned?.target.configuredTransport;
    if (transport == null || chat.type != ChatType.chat) return const {};
    final endpoint = settings.endpointConfig;
    final ownsChat = sameNormalizedAddressValue(chat.accountJid, principal);
    final canMix =
        endpoint.smtpEnabled &&
        endpoint.xmppEnabled &&
        state.emailServiceAvailable &&
        ownsChat;
    final canChangePinned =
        canMix &&
        _quotedDraft == null &&
        state.canReplyByEmail &&
        sameNormalizedAddressValue(
          Contact.chat(
            chat: chat,
            transport: MessageTransport.email,
          ).composeAddress,
          chat.peerJid,
        );
    final canSwitchToXmpp =
        _quotedDraft == null &&
        ownsChat &&
        chat.supportsXmpp &&
        chat.canChooseConversationAccount &&
        !chat.archived;
    return {
      if (endpoint.smtpEnabled &&
          (transport.isEmail ||
              canChangePinned ||
              (canSwitchToXmpp && chat.defaultTransport.isEmail)))
        RecipientDeliveryMode.email,
      if (endpoint.xmppEnabled && (transport.isXmpp || canSwitchToXmpp))
        RecipientDeliveryMode.xmpp,
      if (canMix) RecipientDeliveryMode.mixed,
    };
  }

  void _changeDeliveryMode(RecipientDeliveryMode mode) {
    final transport = mode.transport;
    final pinned = _pinnedRecipient;
    final replacement =
        transport != null && pinned.target.configuredTransport != transport
        ? Contact.chat(chat: _chatAtOpen, transport: transport)
        : null;
    if (replacement != null &&
        exceedsComposeRecipientLimit(
          recipients: _recipients,
          target: replacement,
          replacing: pinned,
        )) {
      _showSnackbar(
        context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
      );
      return;
    }
    setState(() {
      _selectedDeliveryMode = mode;
      if (transport == null) return;
      if (replacement != null) {
        _replacePinnedTarget(replacement);
      }
      _inlineComposerError = null;
      _clearInlineRetryTransportOverride();
    });
    unawaited(
      context.read<SettingsCubit>().rememberConversationDeliveryMode(
        _chatAtOpen.chatId,
        mode,
      ),
    );
  }

  Future<bool> _moveRecipient(
    ComposerRecipient recipient,
    MessageTransport transport,
  ) async {
    final target = recipient.targetForTransport(transport);
    final address = target?.composeAddress;
    if (_inlineComposerEditingLocked ||
        recipient.pinned ||
        !recipient.available ||
        target == null ||
        address == null) {
      return false;
    }
    final revision = _inlineComposerRevision;
    final operation = canAddRecipientAddress(
      context,
      address,
    ).then((allowed) => allowed ? target : null);
    setState(() {
      _recipientAdmission = operation;
    });
    try {
      if (await operation == null ||
          !mounted ||
          revision != _inlineComposerRevision ||
          _inlineSendDispatching) {
        return false;
      }
      final index = _recipients.indexWhere(
        (current) => identical(current, recipient),
      );
      if (index < 0 ||
          _recipients.any(
            (other) =>
                other != recipient && other.matchesComposeAddress(target),
          )) {
        return false;
      }
      if (exceedsComposeRecipientLimit(
        recipients: _recipients,
        target: target,
        replacing: recipient,
      )) {
        _showSnackbar(
          context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
        );
        return false;
      }
      setState(() {
        _recipients = List.of(_recipients)
          ..[index] = recipient.withTarget(target);
        _inlineComposerError = null;
        _clearInlineRetryTransportOverride();
      });
      return true;
    } finally {
      if (mounted && identical(_recipientAdmission, operation)) {
        setState(() => _recipientAdmission = null);
      }
    }
  }

  String? _recipientAddError(Contact target) {
    if (_recipients.conflictingTransportRecipient(target)
        case final existing?) {
      return existing.pinned
          ? context.l10n.recipientProtocolFixed
          : context.l10n.recipientProtocolConflict;
    }
    if (!exceedsComposeRecipientLimit(
      recipients: _recipients,
      target: target,
    )) {
      return null;
    }
    return context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit);
  }

  bool _applyRecipient(Contact target) {
    if (_inlineComposerEditingLocked) return false;
    final addError = _recipientAddError(target);
    if (addError != null) {
      _showInlineComposerError(addError);
      return false;
    }
    final index = _recipients.indexWhere((recipient) {
      return recipient.matchesComposeAddress(target);
    });
    if (index >= 0) {
      final recipient = _recipients[index];
      final updated = List<ComposerRecipient>.from(_recipients)
        ..[index] = recipient.withIncluded(true);
      setState(() {
        _recipients = updated;
        _inlineComposerError = null;
        _clearInlineRetryTransportOverride();
      });
      return true;
    }
    setState(() {
      _recipients = [
        ..._recipients,
        ComposerRecipient(target: target, included: true),
      ];
      _inlineComposerError = null;
      _clearInlineRetryTransportOverride();
    });
    return true;
  }

  void _handleRecipientRemoved(String key) {
    if (_inlineComposerEditingLocked) return;
    final updated = _recipients
        .where((recipient) {
          return recipient.key != key || recipient.isPinned;
        })
        .toList(growable: false);
    if (updated.length == _recipients.length) return;
    setState(() {
      _recipients = updated;
      _inlineComposerError = null;
      _clearInlineRetryTransportOverride();
    });
  }

  Future<bool> _handleRecipientAddedFromChat(chat_models.Chat chat) async {
    final address = chat.defaultTransport.validatedAddress(chat.peerJid);
    return address != null &&
        await _handleRecipientAdded(address, chat.defaultTransport);
  }

  void _updateBottomSectionHeight(Size size) {
    final height = size.height;
    if (!mounted || height == _bottomSectionHeight) {
      return;
    }
    setState(() {
      _bottomSectionHeight = height;
    });
  }

  void _updateMessageBubbleWidth(String messageId, Size size) {
    if (!mounted) {
      return;
    }
    if (_selectedMessageId != messageId) {
      return;
    }
    final width = size.width;
    final previous = _bubbleWidthByMessageId[messageId];
    if (previous != null && (previous - width).abs() < 0.5) {
      return;
    }
    setState(() {
      _bubbleWidthByMessageId[messageId] = width;
    });
  }

  String _emailWebViewHeightCacheKey({
    required Object bubbleContentKey,
    required String html,
    required EmailHtmlContentMode contentMode,
    required bool shouldLoadImages,
    required double baseFontSize,
  }) {
    return [
      bubbleContentKey,
      html.length,
      html.hashCode,
      contentMode.name,
      shouldLoadImages,
      baseFontSize.toStringAsFixed(2),
    ].join('\n');
  }

  double? _emailWebViewHeightFor(String contentKey) =>
      _emailWebViewHeightByContentKey[contentKey]?.height;

  void _updateEmailWebViewHeight({
    required String contentKey,
    required String messageId,
    required double height,
  }) {
    if (height <= 0) {
      return;
    }
    final normalizedHeight = height.ceilToDouble();
    final previous = _emailWebViewHeightByContentKey[contentKey]?.height;
    if (previous != null && (previous - normalizedHeight).abs() < 0.5) {
      return;
    }
    _emailWebViewHeightByContentKey[contentKey] = (
      messageId: messageId,
      height: normalizedHeight,
    );
  }

  void _pruneEmailWebViewHeights(Set<String> availableIds) {
    _emailWebViewHeightByContentKey.removeWhere(
      (_, entry) => !availableIds.contains(entry.messageId),
    );
  }

  List<String> _demoTypingParticipants(ChatState state) {
    if (!kEnableDemoChats) return const [];
    final chat = state.chat;
    if (chat?.type != ChatType.groupChat) return const [];
    final room = state.roomState;
    if (room == null) return const [];
    final participants = room.occupants.values
        .map((occupant) => occupant.realJid ?? occupant.occupantId)
        .whereType<String>()
        .where((jid) => jid.isNotEmpty)
        .toList(growable: false);
    return participants;
  }

  void _appendInlineComposerText(String text) {
    if (text.trim().isEmpty) {
      return;
    }
    var existing = _inlineComposerController.text;
    var footer = _emptyText;
    final chatState = context.read<ChatBloc>().state;
    if (chatState.chat?.defaultTransport.isEmail == true &&
        (chatState.chat?.emailComposerWatermarkEnabled ??
            context
                .read<SettingsCubit>()
                .state
                .emailComposerWatermarkEnabled)) {
      final watermarkSuffix = _emailComposerWatermarkSuffix();
      final legacyWatermarkSuffix = _legacyEmailComposerWatermarkSuffix();
      if (existing == _emailComposerWatermarkLabel()) {
        existing = _emptyText;
        footer = watermarkSuffix;
      } else if (existing.endsWith(legacyWatermarkSuffix)) {
        existing = existing.substring(
          0,
          existing.length - legacyWatermarkSuffix.length,
        );
        footer = watermarkSuffix;
      } else if (existing.endsWith(watermarkSuffix)) {
        existing = existing.substring(
          0,
          existing.length - watermarkSuffix.length,
        );
        footer = watermarkSuffix;
      }
    }
    final String separator = existing.trim().isEmpty
        ? _emptyText
        : _composerShareSeparator;
    final String body = '$existing$separator$text';
    final String nextText = '$body$footer';
    _inlineComposerController.setTextValue(
      TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: body.length),
        composing: TextRange.empty,
      ),
    );
    setState(() {
      _composerHasText =
          _isEmailComposerWatermarkOnly(text: nextText, chatState: chatState)
          ? false
          : nextText.trim().isNotEmpty;
    });
    _inlineComposerController.requestTextFocus();
  }

  bool get _canPrepareAxichatInvitation =>
      !widget.readOnly &&
      !_inlineSendDispatching &&
      !_savingInlineDraft &&
      !_discardingInlineDraft &&
      _conversationAccountSelection == null &&
      !_multiSelectActive;

  void _prepareAxichatInvitation() {
    final state = context.read<ChatBloc>().state;
    final chat = state.chat;
    if (chat == null ||
        !state.canInviteToAxichat ||
        !_canPrepareAxichatInvitation ||
        state.composerSendStatus.isLoading ||
        state.axichatInvitePromptStatus.isLoading) {
      return;
    }
    if (_chatRoute != ChatRouteIndex.main) {
      _setChatRoute(ChatRouteIndex.main);
    }
    final invitation = context.l10n.chatAxichatInviteBody(axichatHomeUrl);
    if (_inlineComposerController.text.contains(invitation)) {
      _inlineComposerController.requestTextFocus();
    } else {
      _appendInlineComposerText(invitation);
    }
    context.read<ChatBloc>().add(
      ChatAxichatInvitePromptDismissed(chatId: chat.chatId),
    );
  }

  void _handleTaskDrop(CalendarDragPayload payload) {
    unawaited(
      _handleAttachmentsDropped(
        context.read<ChatBloc>().state,
        DroppedAttachmentSourceResult(
          sources: <AttachmentImportSource>[
            CalendarTaskAttachmentImportSource(task: payload.snapshot),
          ],
          skippedCount: 0,
        ),
      ),
    );
  }

  void _queueComposerSeedConsumption() {
    if (_composerSeedConsumptionRequests.isClosed) {
      return;
    }
    _composerSeedConsumptionRequests.add(null);
  }

  void _handleComposerHandoff(ComposerHandoff handoff) {
    if (!mounted) {
      return;
    }
    if (context.read<ChatBloc>().state.chat?.chatId != handoff.chatId) {
      return;
    }
    _queueComposerSeedConsumption();
  }

  Future<void> _consumePendingComposerSeeds() async {
    if (!mounted || _sendingAttachment) {
      return;
    }
    final locate = context.read;
    final chat = locate<ChatBloc>().state.chat;
    if (chat == null) {
      return;
    }
    for (final handoff in locate<ComposerHandoffQueue>().pendingFor(
      chat.chatId,
    )) {
      if (!mounted ||
          _sendingAttachment ||
          locate<ChatBloc>().state.chat?.chatId != handoff.chatId) {
        return;
      }
      final consumed = await _consumeComposerHandoff(handoff);
      if (!consumed) {
        return;
      }
    }
  }

  Future<bool> _consumeComposerHandoff(ComposerHandoff handoff) async {
    if (!mounted || _sendingAttachment) {
      return false;
    }
    final locate = context.read;
    final chat = locate<ChatBloc>().state.chat;
    if (chat == null || chat.chatId != handoff.chatId) {
      return false;
    }
    if (handoff.attachments.isEmpty) {
      if (!locate<ComposerHandoffQueue>().take(handoff)) {
        return true;
      }
      _applyComposerHandoff(handoff);
      return true;
    }
    final cancellation = CancelableCompleter<void>();
    final sources = handoff.attachments
        .map(
          (attachment) => LocalFileAttachmentImportSource(
            path: attachment.path,
            fileName: attachment.fileName,
            mimeType: attachment.mimeType,
            sizeBytes: attachment.sizeBytes,
          ),
        )
        .toList(growable: false);
    final preparation = _prepareInlineAttachments(
      chat: chat,
      sources: sources,
      cancellation: cancellation,
      queueShareSeedConsumptionOnCompletion: false,
    );
    final operation = preparation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _inlineAttachmentPreparationCancellation = cancellation;
    _inlineAttachmentPreparationOperation = operation;
    final bool operationResult;
    try {
      operationResult = await preparation;
    } finally {
      if (_inlineAttachmentPreparationOperation == operation) {
        _inlineAttachmentPreparationOperation = null;
      }
      if (identical(_inlineAttachmentPreparationCancellation, cancellation)) {
        _inlineAttachmentPreparationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
    if (cancellation.isCanceled ||
        !mounted ||
        locate<ChatBloc>().state.chat?.chatId != handoff.chatId) {
      return false;
    }
    if (!operationResult) {
      _showSnackbar(context.l10n.chatAttachmentFailed);
      return false;
    }
    if (!locate<ComposerHandoffQueue>().take(handoff)) {
      return true;
    }
    _applyComposerHandoff(handoff);
    return true;
  }

  void _applyComposerHandoff(ComposerHandoff handoff) {
    _appendInlineComposerText(handoff.body);
    if (handoff.subject case final subject?) {
      final existing = _inlineComposerController.subject;
      if (existing.trim().isEmpty) {
        _inlineComposerController.setSubjectText(subject);
      } else if (existing != subject) {
        _appendInlineComposerText(subject);
      }
    }
    final quotedMessage = handoff.quotedMessage;
    if (quotedMessage == null || !mounted) {
      return;
    }
    final source = _timelineItemForMessage(quotedMessage);
    setState(() {
      _quotedDraft = quotedMessage;
      _replySource = source == null
          ? null
          : (chatId: quotedMessage.chatId, itemKey: source.id);
      _editSource = null;
      if (quotedMessage.replyTransportOverride case final transport?
          when !_chatAtOpen.isXmppRoom) {
        _transportBeforeReplyHandoff ??=
            _pinnedRecipient.target.configuredTransport;
        _replacePinnedTarget(
          Contact.chat(chat: _chatAtOpen, transport: transport),
        );
      }
      _clearInlineRetryTransportOverride();
    });
    _inlineComposerController.requestTextFocus();
  }

  List<InlineSpan> _calendarTaskShareMetadata(
    CalendarTask task,
    AppLocalizations l10n,
    TextStyle detailStyle,
  ) {
    final List<InlineSpan> metadata = <InlineSpan>[];
    final String description = task.description?.trim() ?? '';
    if (description.isNotEmpty) {
      metadata.add(TextSpan(text: description, style: detailStyle));
    }
    final String location = task.location?.trim() ?? '';
    if (location.isNotEmpty) {
      metadata.add(
        TextSpan(text: l10n.calendarCopyLocation(location), style: detailStyle),
      );
    }
    final String? scheduleText = _calendarTaskScheduleText(task, l10n);
    if (scheduleText != null && scheduleText.isNotEmpty) {
      metadata.add(TextSpan(text: scheduleText, style: detailStyle));
    }
    return metadata;
  }

  String? _calendarTaskScheduleText(CalendarTask task, AppLocalizations l10n) {
    final DateTime? scheduled = task.scheduledTime;
    if (scheduled == null) {
      return null;
    }
    final DateTime? end =
        task.endDate ??
        (task.duration == null ? null : scheduled.add(task.duration!));
    final String startText = TimeFormatter.formatFriendlyDateTime(
      l10n,
      scheduled,
    );
    if (end == null) {
      return startText;
    }
    final String endText = TimeFormatter.formatFriendlyDateTime(l10n, end);
    if (endText == startText) {
      return startText;
    }
    return l10n.commonRangeLabel(startText, endText);
  }

  Future<void> _openAvailabilityShareViewer({
    required CalendarAvailabilityShare share,
    required bool chatCalendarAvailable,
    required T Function<T>() locate,
    String? requesterJid,
    String? ownerLabel,
    String? chatLabel,
  }) async {
    await showCalendarAvailabilityShareViewer(
      context: context,
      share: share,
      enableChatCalendar: chatCalendarAvailable,
      locate: locate,
      onRequest: null,
      ownerLabel: ownerLabel,
      chatLabel: chatLabel,
    );
  }

  Future<String?> _copyTaskToPersonalCalendar(CalendarTask task) async {
    if (!mounted) {
      return null;
    }
    if (!context.read<CalendarStorageManager>().isAuthStorageReady) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.chatCalendarTaskCopyUnavailableMessage,
      );
      return null;
    }
    if (context.read<CalendarBloc>().state.model.tasks.containsKey(task.id)) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.chatCalendarTaskCopyAlreadyAddedMessage,
      );
      return null;
    }
    if (_pendingCalendarImportCompleter != null ||
        context.read<CalendarBloc>().state.isLoading) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.chatCalendarTaskCopyUnavailableMessage,
      );
      return null;
    }
    final Completer<Object?> completer = Completer<Object?>();
    _pendingCalendarImportCompleter = completer;
    context.read<CalendarBloc>().add(
      CalendarEvent.tasksImported(tasks: <CalendarTask>[task]),
    );
    final Object? result = await completer.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _pendingCalendarImportCompleter = null;
        return null;
      },
    );
    if (!mounted || result is! String) {
      return null;
    }
    return result;
  }

  Future<void> _openCalendarTaskAttachment(
    CalendarTask task, {
    CalendarTask? previewTask,
  }) async {
    if (!mounted) {
      return;
    }
    await showAdaptiveBottomSheet<void>(
      context: context,
      showDragHandle: true,
      dialogMaxWidth: context.sizing.dialogMaxWidth,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) => CalendarTaskViewSheet(
        task: previewTask ?? task,
        onCopyPressed: () async {
          final String? copiedTaskId = await _copyTaskToPersonalCalendar(task);
          if (copiedTaskId != null && sheetContext.mounted) {
            Navigator.of(sheetContext).pop();
          }
        },
      ),
    );
  }

  Future<bool> _copyCriticalPathToPersonalCalendar(
    CalendarModel model,
    String pathId,
    Set<String> taskIds,
  ) async {
    if (!mounted) {
      return false;
    }
    if (!context.read<CalendarStorageManager>().isAuthStorageReady) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.chatCriticalPathCopyUnavailableMessage,
      );
      return false;
    }
    if (_pendingCalendarImportCompleter != null ||
        context.read<CalendarBloc>().state.isLoading) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.chatCriticalPathCopyUnavailableMessage,
      );
      return false;
    }
    final Completer<Object?> completer = Completer<Object?>();
    _pendingCalendarImportCompleter = completer;
    context.read<CalendarBloc>().add(CalendarEvent.modelImported(model: model));
    final Object? result = await completer.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _pendingCalendarImportCompleter = null;
        return null;
      },
    );
    return result is bool ? result : false;
  }

  void _handleCalendarImportStateChanged(BuildContext _, CalendarState state) {
    final Completer<Object?>? completer = _pendingCalendarImportCompleter;
    if (completer == null || completer.isCompleted || state.isLoading) {
      return;
    }
    if (state.importError == null &&
        state.lastImportedTaskIds.isEmpty &&
        state.lastImportedModelChecksum == null) {
      return;
    }
    _pendingCalendarImportCompleter = null;
    if (state.importError != null) {
      completer.complete(null);
      return;
    }
    final String? importedChecksum = state.lastImportedModelChecksum;
    if (importedChecksum != null) {
      completer.complete(
        importedChecksum == context.read<CalendarBloc>().state.model.checksum,
      );
      return;
    }
    if (state.lastImportedTaskIds.isNotEmpty) {
      completer.complete(context.read<CalendarBloc>().id);
      return;
    }
    completer.complete(null);
  }

  Rect? _messageListViewportRect() =>
      _globalLayoutRect(_messageListKey.currentContext);

  Rect? _globalLayoutRect(BuildContext? context) {
    final renderObject = context?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return null;
    }
    final origin = renderObject.localToGlobal(Offset.zero);
    return origin & renderObject.size;
  }

  Set<String> _readThresholdMessageIds(
    ChatState state, {
    bool allowBeforeMessagesLoaded = false,
  }) {
    if ((!state.messagesLoaded && !allowBeforeMessagesLoaded) ||
        !_chatRoute.allowsChatInteraction) {
      return const <String>{};
    }
    final viewportRect = _messageListViewportRect();
    if (viewportRect == null) {
      return const <String>{};
    }
    final thresholdMessages = <({String messageId, int index})>[];
    for (final region in _bubbleRegionRegistry.attachedRegions()) {
      final messageId = region.messageId.trim();
      if (messageId.isEmpty) {
        continue;
      }
      final index =
          _cachedFilteredItemIndexByStanzaId[messageId] ??
          _cachedFilteredItemIndexByStanzaId[region.messageId];
      if (index == null) {
        continue;
      }
      final bubbleRect = region.rect;
      if (bubbleRect.height <= 0) {
        continue;
      }
      final thresholdY = bubbleRect.top + (bubbleRect.height * 0.6);
      if (thresholdY < viewportRect.top || thresholdY > viewportRect.bottom) {
        continue;
      }
      thresholdMessages.add((messageId: messageId, index: index));
    }
    thresholdMessages.sort((left, right) => left.index.compareTo(right.index));
    return Set<String>.unmodifiable(
      thresholdMessages.expand(
        (entry) => _readIdsForMessageRow(entry.messageId),
      ),
    );
  }

  Iterable<String> _readIdsForMessageRow(String messageId) {
    final meetingEmail = _meetingEmailsBySourceId[messageId];
    return meetingEmail == null
        ? [messageId]
        : meetingEmail.messages.map((part) => part.stanzaID);
  }

  void _syncReadThresholdIds() {
    if (!mounted ||
        !widget.active ||
        !_routeIsCurrent ||
        _historySeeks.isNotEmpty) {
      return;
    }
    final chatState = context.read<ChatBloc>().state;
    final loadingTimedOut = _chatTimelineLoadingCapReached;
    if (shouldDeferReadThresholdSyncForTesting(
      messagesLoaded: chatState.messagesLoaded || loadingTimedOut,
      initialTimelineReadinessPending: loadingTimedOut
          ? false
          : _initialTimelineReadinessPending(chatState),
    )) {
      return;
    }
    final nextIds = _readThresholdMessageIds(
      chatState,
      allowBeforeMessagesLoaded: loadingTimedOut,
    );
    _reportReadThresholdIds(nextIds);
  }

  void _reportReadThresholdIds(Set<String> nextIds) {
    if (setEquals(nextIds, _reportedReadThresholdMessageIds) &&
        setEquals(_exactEmailMessageIds, _reportedExactEmailMessageIds)) {
      return;
    }
    _reportedReadThresholdMessageIds = nextIds;
    _reportedExactEmailMessageIds = _exactEmailMessageIds;
    final messageIds = nextIds.toList(growable: false);
    context.read<ChatBloc>().add(
      ChatReadThresholdChanged(
        messageIds,
        exactEmailMessageIds: _exactEmailMessageIds,
      ),
    );
  }

  bool _unreadDividerScrollTargetPending(ChatState state) {
    return state.scrollTargetMessageId ==
            ChatBloc.unreadDividerScrollTargetMessageId &&
        state.scrollTargetRequestId > _completedUnreadDividerScrollRequestId;
  }

  bool _initialUnreadScrollPending(ChatState state) {
    return state.messagesLoaded && _unreadDividerScrollTargetPending(state);
  }

  bool get _chatTimelineLoadingCapReached {
    return _chatTimelineLoadingTimedOut ||
        _initialUnreadDividerAutoScrollSuppressed;
  }

  bool _chatHasEmailBackedMessages(ChatState state) {
    for (final message in state.items) {
      if (message.isEmailBacked) {
        return true;
      }
    }
    return false;
  }

  bool _initialTimelineReadinessPending(ChatState state) {
    return state.messagesLoaded &&
        (state.initialUnreadBootstrapStatus.isLoading ||
            _unreadDividerScrollTargetPending(state) ||
            _initialEmailViewportWarmupApplies(state));
  }

  bool _chatTimelineLoadingOverlayVisibleForState(ChatState state) {
    return _chatTimelineLoadingOverlayVisible(
      messagesLoaded: state.messagesLoaded,
      initialTimelineReadinessPending: _initialTimelineReadinessPending(state),
    );
  }

  void _resetChatTimelineLoadingTimeout({bool notify = true}) {
    _chatTimelineLoadingTimer?.cancel();
    _chatTimelineLoadingTimer = null;
    if (!_chatTimelineLoadingTimedOut) {
      return;
    }
    if (notify && mounted) {
      setState(() {
        _chatTimelineLoadingTimedOut = false;
      });
      return;
    }
    _chatTimelineLoadingTimedOut = false;
  }

  void _syncChatTimelineLoadingOverlayTimeout(ChatState state) {
    if (!_chatTimelineLoadingOverlayVisibleForState(state)) {
      _resetChatTimelineLoadingTimeout();
      return;
    }
    if (_chatTimelineLoadingCapReached || _chatTimelineLoadingTimer != null) {
      return;
    }
    _chatTimelineLoadingTimer = Timer(
      ChatBloc.initialTimelineReadinessTimeout,
      _handleChatTimelineLoadingTimedOut,
    );
  }

  void _handleChatTimelineLoadingTimedOut() {
    _chatTimelineLoadingTimer = null;
    if (!mounted) {
      return;
    }
    final state = context.read<ChatBloc>().state;
    if (!_chatTimelineLoadingOverlayVisibleForState(state)) {
      _resetChatTimelineLoadingTimeout();
      return;
    }
    _resetUnreadDividerEmailReadiness();
    setState(() {
      _chatTimelineLoadingTimedOut = true;
      _initialUnreadDividerAutoScrollSuppressed = true;
    });
    _abandonSuppressedUnreadDividerScroll(state);
    _scheduleReadThresholdSync();
  }

  Set<int> _trackedUnreadDividerEmailDeltaIds(ChatState state) {
    final unreadBoundaryMessageId = state.unreadBoundaryMessageId;
    if (unreadBoundaryMessageId == null) {
      return const <int>{};
    }
    int? boundaryIndex;
    for (var index = 0; index < state.items.length; index += 1) {
      if (state.items[index].stanzaID == unreadBoundaryMessageId) {
        boundaryIndex = index;
        break;
      }
    }
    if (boundaryIndex == null) {
      return const <int>{};
    }
    String messageKey(Message message) => message.stanzaID;
    String? emailHtml(Message message) => EmailTimelineBody.resolvedHtmlFor(
      message: message,
      fullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
      bodies: state.emailTimelineBodies,
    );
    final rfcEmailGroupsByMessageId = buildRfcEmailGroupsByMessageId(
      messages: state.items,
      attachmentsForMessage: (message) =>
          state.attachmentMetadataIdsByMessageId[messageKey(message)] ??
          const <String>[],
      bodyTextForMessage: (message) => EmailTimelineBody.rfcBodyTextFor(
        message: message,
        resolvedHtmlBody: emailHtml(message),
        bodies: state.emailTimelineBodies,
      ),
      htmlForMessage: emailHtml,
      isAuthoritativeBody: (message) => message.hasRfc822BodyContent,
      requireMeaningfulBody: false,
    );
    final trackedMessageIds = <String>{};
    final groupLeaderIds = <String>{};
    final rfcGroupLeaderMessageIds = <String>{};
    void addTrackedMessage(Message message) {
      trackedMessageIds.add(message.stanzaID);
      final leaderId =
          state.attachmentGroupLeaderByMessageId[messageKey(message)];
      if (leaderId != null) {
        groupLeaderIds.add(leaderId);
      }
      final group = rfcEmailGroupsByMessageId[message.stanzaID];
      final groupLeaderMessageId = group?.leader.stanzaID;
      if (groupLeaderMessageId != null && groupLeaderMessageId.isNotEmpty) {
        rfcGroupLeaderMessageIds.add(groupLeaderMessageId);
      }
    }

    for (var index = 0; index <= boundaryIndex; index += 1) {
      addTrackedMessage(state.items[index]);
    }
    if (groupLeaderIds.isNotEmpty || rfcGroupLeaderMessageIds.isNotEmpty) {
      for (final message in state.items) {
        final leaderId =
            state.attachmentGroupLeaderByMessageId[messageKey(message)];
        final group = rfcEmailGroupsByMessageId[message.stanzaID];
        final groupLeaderMessageId = group?.leader.stanzaID;
        if ((leaderId != null && groupLeaderIds.contains(leaderId)) ||
            (groupLeaderMessageId != null &&
                rfcGroupLeaderMessageIds.contains(groupLeaderMessageId))) {
          addTrackedMessage(message);
        }
      }
    }
    final deltaIds = <int>{};
    for (final message in state.items) {
      final deltaMessageId = message.deltaMsgId;
      if (trackedMessageIds.contains(message.stanzaID) &&
          message.isEmailBacked &&
          deltaMessageId != null &&
          deltaMessageId > 0) {
        deltaIds.add(deltaMessageId);
      }
    }
    return Set<int>.unmodifiable(deltaIds);
  }

  bool _cachedTimelineContainsUnreadDivider() {
    return _hasCachedTimelineItem(ChatBloc.unreadDividerScrollTargetMessageId);
  }

  void _resetUnreadDividerEmailReadiness() {
    _unreadDividerEmailReadinessRequestId = 0;
    _unreadDividerEmailReadinessTrackedIds = const <int>{};
    _unreadDividerEmailReadinessChecked = false;
    _unreadDividerEmailReadinessRecheckToken += 1;
    _unreadDividerScrollPrepRetryRequestId = 0;
    _unreadDividerScrollPrepRetryScheduled = false;
  }

  void _scheduleUnreadDividerEmailReadinessRecheck({
    required int requestId,
    required Set<int> trackedIds,
  }) {
    if (_unreadDividerEmailReadinessRequestId == requestId &&
        setEquals(_unreadDividerEmailReadinessTrackedIds, trackedIds) &&
        _unreadDividerEmailReadinessChecked) {
      return;
    }
    _unreadDividerEmailReadinessRequestId = requestId;
    _unreadDividerEmailReadinessTrackedIds = trackedIds;
    _unreadDividerEmailReadinessChecked = false;
    final token = _unreadDividerEmailReadinessRecheckToken + 1;
    _unreadDividerEmailReadinessRecheckToken = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _unreadDividerEmailReadinessRecheckToken) {
        return;
      }
      if (_unreadDividerEmailReadinessRequestId != requestId ||
          !setEquals(_unreadDividerEmailReadinessTrackedIds, trackedIds)) {
        return;
      }
      _unreadDividerEmailReadinessChecked = true;
      _handlePendingUnreadDividerScroll(context.read<ChatBloc>().state);
    });
  }

  bool _unreadDividerEmailReadinessReady(ChatState state, Set<int> trackedIds) {
    if (trackedIds.isEmpty) {
      return true;
    }
    final requestId = state.scrollTargetRequestId;
    if (_unreadDividerEmailReadinessRequestId != requestId ||
        !setEquals(_unreadDividerEmailReadinessTrackedIds, trackedIds)) {
      _scheduleUnreadDividerEmailReadinessRecheck(
        requestId: requestId,
        trackedIds: trackedIds,
      );
      return false;
    }
    return _unreadDividerEmailReadinessChecked;
  }

  bool _trackedUnreadDividerEmailHtmlDerivationsCached(
    ChatState state,
    Set<int> trackedIds,
  ) {
    for (final message in state.items) {
      final deltaMessageId = message.deltaMsgId;
      if (deltaMessageId == null || !trackedIds.contains(deltaMessageId)) {
        continue;
      }
      if (!_usesStoredEmailFallback(message) &&
          !_emailHtmlDerivationCached(message.htmlBody)) {
        return false;
      }
    }
    return true;
  }

  bool _timelineMessageItemMounted(ChatTimelineMessageItem item) {
    return _mountedTimelineItemIds.contains(item.id);
  }

  bool _emailHtmlDerivationCached(String? html) {
    final normalizedHtml = HtmlContentCodec.normalizeHtml(html);
    if (normalizedHtml == null) {
      return true;
    }
    return emailHtmlDerivationForBody(normalizedHtml, deriveIfMissing: false) !=
        null;
  }

  EmailHtmlDerivation? _timelineHtmlDerivation(
    String? normalizedHtml,
    EmailHtmlDerivation? originalHtmlDerivation,
  ) => normalizedHtml == null
      ? null
      : originalHtmlDerivation ??
            emailHtmlDerivationForBody(normalizedHtml, deriveIfMissing: false);

  bool _emailMessageHtmlDerivationsCached({
    required Message? message,
    required String? resolvedHtmlBody,
  }) {
    if (!_emailHtmlDerivationCached(resolvedHtmlBody)) {
      return false;
    }
    if (message == null) {
      return true;
    }
    if (!_emailHtmlDerivationCached(message.htmlBody)) {
      return false;
    }
    return true;
  }

  bool _usesStoredEmailFallback(Message message) =>
      message.rfc822BodyContentUnavailable &&
      message.hasCurrentEmailBodyProjection;

  bool _timelineEmailItemReady({
    required ChatTimelineMessageItem item,
    required ChatState state,
    required bool requireTimelineBodies,
  }) {
    if (item.isEmailFullMessageLoading) return false;

    bool bodyReady(
      Message? message,
      String? resolvedHtmlBody,
      EmailHtmlDerivation? originalHtmlDerivation,
    ) {
      if (originalHtmlDerivation == null &&
          (message == null || !_usesStoredEmailFallback(message)) &&
          !_emailMessageHtmlDerivationsCached(
            message: message,
            resolvedHtmlBody: resolvedHtmlBody,
          )) {
        return false;
      }
      if (!requireTimelineBodies ||
          message == null ||
          !EmailTimelineBody.canProjectSource(message) ||
          !EmailTimelineBody.canTranslate(message.body, resolvedHtmlBody)) {
        return true;
      }
      return state.emailTimelineBodies[message.stanzaID]?.matchesSource(
            message,
            state.emailFullHtmlByDeltaId[message.deltaMsgId],
          ) ==
          true;
    }

    if (item.emailBodyBlocks.isNotEmpty) {
      return item.emailBodyBlocks.every(
        (block) => bodyReady(
          _cachedMessageById[block.sourceMessageId],
          block.resolvedHtmlBody,
          block.originalHtmlDerivation,
        ),
      );
    }
    if (item.emailRfcGroupKey != null && !item.isEmailRfcGroupLeader) {
      return true;
    }
    return bodyReady(
      item.messageModel,
      item.resolvedHtmlBody,
      item.originalHtmlDerivation,
    );
  }

  bool _emailTimelineLayoutReady(ChatState state, {int? unreadDividerIndex}) {
    final viewport = _messageListViewportRect();
    if (viewport == null) return false;
    var hasMountedMessageItems = false;
    for (final id in _mountedTimelineItemIds) {
      final index = _timelineItemIndexById[id];
      if (index == null) continue;
      final item = _cachedTimelineItems[index];
      if (item is! ChatTimelineMessageItem) continue;
      hasMountedMessageItems = true;
      if (!item.isEmailMessage) continue;
      final row = _globalLayoutRect(
        _messageKeys[item.messageModel.stanzaID]?.currentContext,
      );
      if (row != null &&
          (row.overlaps(viewport) ||
              unreadDividerIndex != null && index < unreadDividerIndex) &&
          !_timelineEmailItemReady(
            item: item,
            state: state,
            requireTimelineBodies: unreadDividerIndex != null,
          )) {
        return false;
      }
    }
    return hasMountedMessageItems ||
        state.items.isEmpty ||
        (_cachedTimelineItems.isNotEmpty &&
            !_cachedTimelineItems.any(
              (item) => item is ChatTimelineMessageItem,
            ));
  }

  void _syncInitialEmailViewportWarmup(ChatState state) {
    if (!_initialEmailViewportWarmupApplies(state)) {
      _syncChatTimelineLoadingOverlayTimeout(state);
      return;
    }
    if (!_emailTimelineLayoutReady(state)) {
      if (_initialEmailViewportWarmupStatus !=
          _InitialEmailViewportWarmupStatus.warming) {
        setState(() {
          _initialEmailViewportWarmupStatus =
              _InitialEmailViewportWarmupStatus.warming;
        });
      }
      _syncChatTimelineLoadingOverlayTimeout(state);
      return;
    }
    setState(() {
      _initialEmailViewportWarmupStatus =
          _InitialEmailViewportWarmupStatus.warmed;
    });
    _syncChatTimelineLoadingOverlayTimeout(state);
    _scheduleReadThresholdSync();
  }

  Set<String> _visibleEmailMessageIdsForInitialReadiness(
    List<Message> renderedMessages,
  ) {
    final ids = <String>{};
    for (final message in renderedMessages) {
      if (message.isEmailBacked) {
        ids.add(message.stanzaID);
      }
    }
    return Set<String>.unmodifiable(ids);
  }

  List<Message> _renderedEmailHydrationMessages(
    List<Message> renderedMessages,
    ChatState state,
  ) {
    final messagesByMessageId = <String, Message>{
      for (final message in state.items) message.stanzaID: message,
    };
    final messagesById = <String, Message>{};
    void addMessage(Message? message) {
      if (message == null) {
        return;
      }
      messagesById[message.stanzaID] = message;
    }

    for (final message in renderedMessages) {
      addMessage(message);
    }
    for (final item in _cachedTimelineItems) {
      if (item is! ChatTimelineMessageItem ||
          !_timelineMessageItemMounted(item)) {
        continue;
      }
      addMessage(item.messageModel);
      for (final block in item.emailBodyBlocks) {
        addMessage(messagesByMessageId[block.sourceMessageId]);
      }
    }
    return List<Message>.unmodifiable(messagesById.values);
  }

  _RenderedHydrationSnapshot _renderedHydrationSnapshot(
    List<Message> renderedMessages,
    ChatState state,
  ) {
    return _RenderedHydrationSnapshot(
      emailServiceAvailable: state.emailServiceAvailable,
      emailFullHtmlUnavailableCount: state.emailFullHtmlUnavailable.length,
      emailQuotedTextUnavailableCount: state.emailQuotedTextUnavailable.length,
      messages: List<_RenderedMessageHydrationSnapshot>.unmodifiable(
        renderedMessages.map(_RenderedMessageHydrationSnapshot.fromMessage),
      ),
    );
  }

  void _handleRenderedMessagesChanged(
    List<Message> renderedMessages, {
    required T Function<T>() locate,
  }) {
    if (renderedMessages.isEmpty) {
      return;
    }
    final chatBloc = locate<ChatBloc>();
    final chatState = chatBloc.state;
    final hydrationMessages = _renderedEmailHydrationMessages(
      renderedMessages,
      chatState,
    );
    final hydrationSnapshot = _renderedHydrationSnapshot(
      hydrationMessages,
      chatState,
    );
    if (hydrationSnapshot != _lastRenderedHydrationSnapshot) {
      _lastRenderedHydrationSnapshot = hydrationSnapshot;
      chatBloc.add(ChatRenderedMessagesHydrationRequested(hydrationMessages));
    }
    if (_initialUnreadScrollPending(chatState)) {
      _handlePendingUnreadDividerScroll(chatState);
      return;
    }
    if (!_initialEmailViewportWarmupApplies(chatState)) {
      return;
    }
    final visibleEmailMessageIds = _visibleEmailMessageIdsForInitialReadiness(
      hydrationMessages,
    );
    if (_initialEmailViewportWarmupStatus ==
            _InitialEmailViewportWarmupStatus.warming &&
        setEquals(visibleEmailMessageIds, _initialEmailViewportMessageIds)) {
      return;
    }
    final requestId = _initialEmailViewportWarmupRequestId + 1;
    _initialEmailViewportWarmupRequestId = requestId;
    _initialEmailViewportWarmupStatus =
        _InitialEmailViewportWarmupStatus.warming;
    _initialEmailViewportMessageIds = visibleEmailMessageIds;
    unawaited(_completeInitialEmailViewportWarmup(requestId));
  }

  bool _initialEmailViewportWarmupApplies(ChatState state) {
    return state.messagesLoaded &&
        !_unreadDividerScrollTargetPending(state) &&
        _chatHasEmailBackedMessages(state) &&
        _initialEmailViewportWarmupStatus !=
            _InitialEmailViewportWarmupStatus.warmed;
  }

  Future<void> _completeInitialEmailViewportWarmup(int requestId) async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted || requestId != _initialEmailViewportWarmupRequestId) {
      return;
    }
    _syncInitialEmailViewportWarmup(context.read<ChatBloc>().state);
  }

  void _handlePendingUnreadDividerScroll(ChatState state) {
    if (!_initialUnreadScrollPending(state) ||
        state.scrollTargetRequestId == _activeUnreadDividerScrollRequestId) {
      return;
    }
    if (_initialUnreadDividerAutoScrollSuppressed) {
      _abandonSuppressedUnreadDividerScroll(state);
      return;
    }
    final trackedIds = _trackedUnreadDividerEmailDeltaIds(state);
    if (!_cachedTimelineContainsUnreadDivider()) {
      if (!state.initialUnreadBootstrapStatus.isLoading) {
        _retryOrAbandonUnreadDividerScrollRequest(state.scrollTargetRequestId);
      }
      return;
    }
    if (!_unreadDividerEmailReadinessReady(state, trackedIds)) {
      return;
    }
    if (trackedIds.any(state.emailFullMessageLoading.contains)) {
      return;
    }
    if (!_trackedUnreadDividerEmailHtmlDerivationsCached(state, trackedIds)) {
      return;
    }
    _unreadDividerScrollPrepRetryRequestId = 0;
    _unreadDividerScrollPrepRetryScheduled = false;
    _activeUnreadDividerScrollRequestId = state.scrollTargetRequestId;
    unawaited(
      _handleUnreadBoundaryScrollRequest(
        requestId: state.scrollTargetRequestId,
      ),
    );
  }

  void _abandonSuppressedUnreadDividerScroll(ChatState state) {
    if (!_initialUnreadDividerAutoScrollSuppressed ||
        !_unreadDividerScrollTargetPending(state)) {
      return;
    }
    final requestId = state.scrollTargetRequestId;
    if (_activeUnreadDividerScrollRequestId == requestId) {
      _activeUnreadDividerScrollRequestId = 0;
    }
    _unreadDividerScrollPrepRetryRequestId = 0;
    _unreadDividerScrollPrepRetryScheduled = false;
    context.read<ChatBloc>().add(ChatUnreadDividerScrollAbandoned(requestId));
  }

  void _completeUnreadDividerScrollRequest(int requestId) {
    if (_activeUnreadDividerScrollRequestId == requestId) {
      _activeUnreadDividerScrollRequestId = 0;
    }
    if (requestId <= _completedUnreadDividerScrollRequestId) {
      return;
    }
    if (!mounted) {
      _completedUnreadDividerScrollRequestId = requestId;
      return;
    }
    setState(() {
      _completedUnreadDividerScrollRequestId = math.max(
        _completedUnreadDividerScrollRequestId,
        requestId,
      );
    });
    _resetUnreadDividerEmailReadiness();
    context.read<ChatBloc>().add(ChatUnreadDividerScrollCompleted(requestId));
    _scheduleReadThresholdSync();
  }

  void _retryOrAbandonUnreadDividerScrollRequest(int requestId) {
    if (!mounted) {
      return;
    }
    if (_initialUnreadDividerAutoScrollSuppressed) {
      context.read<ChatBloc>().add(ChatUnreadDividerScrollAbandoned(requestId));
      return;
    }
    if (_unreadDividerScrollPrepRetryRequestId != requestId) {
      _unreadDividerScrollPrepRetryRequestId = requestId;
      _unreadDividerScrollPrepRetryScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _unreadDividerScrollPrepRetryRequestId != requestId ||
            !_unreadDividerScrollPrepRetryScheduled) {
          return;
        }
        _unreadDividerScrollPrepRetryScheduled = false;
        _handlePendingUnreadDividerScroll(context.read<ChatBloc>().state);
      });
      return;
    }
    if (_unreadDividerScrollPrepRetryScheduled) {
      return;
    }
    context.read<ChatBloc>().add(ChatUnreadDividerScrollAbandoned(requestId));
  }

  void _refreshReadVisibility() {
    final visible =
        widget.active && _routeIsCurrent && _chatRoute.allowsChatInteraction;
    context.read<ChatBloc>().add(ChatReadVisibilityChanged(visible: visible));
    if (visible) {
      _scheduleReadThresholdSync();
    } else {
      _reportReadThresholdIds(const {});
    }
  }

  void _scheduleReadThresholdSync() {
    if (!mounted || _readThresholdSyncScheduled) {
      return;
    }
    _readThresholdSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readThresholdSyncScheduled = false;
      if (!mounted) {
        return;
      }
      _syncReadThresholdIds();
    });
  }

  String? _resolveAvailabilityOwnerLabel({
    required String? ownerJid,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
    required String selfLabel,
  }) {
    final String? trimmedOwner = ownerJid?.trim();
    if (trimmedOwner == null || trimmedOwner.isEmpty) {
      return null;
    }
    final String? normalizedOwner = normalizedAddressKey(trimmedOwner);
    if (normalizedOwner == null) {
      return trimmedOwner;
    }
    if (normalizedOwner == normalizedXmppSelfJid ||
        normalizedOwner == normalizedEmailSelfJid) {
      return selfLabel;
    }
    return trimmedOwner;
  }

  bool _isRoomBootstrapInProgress(ChatState state) {
    if (state.xmppConnectionState != ConnectionState.connected) {
      return false;
    }
    final roomState = state.roomState;
    if (roomState == null) {
      return true;
    }
    return roomState.isBootstrapPending;
  }

  RoomState? _roomJoinFailureState(ChatState state) {
    final roomState = state.roomState;
    if (roomState == null) {
      return null;
    }
    if (roomState.hasJoinError || roomState.hasTerminalExit) {
      return roomState;
    }
    return null;
  }

  bool _isQuotedMessageFromSelf({
    required Message quotedMessage,
    required bool isGroupChat,
    required RoomState? roomState,
    required String? accountJid,
  }) {
    if (isGroupChat) {
      return isMucSelfMessage(
        message: quotedMessage,
        roomState: roomState,
        selfJid: accountJid,
      );
    }
    return quotedMessage.isFromAccount(accountJid);
  }

  String _quotedSenderLabel({
    required Message quotedMessage,
    required bool isGroupChat,
    required RoomState? roomState,
    required String? chatDisplayName,
    required AppLocalizations l10n,
  }) {
    if (isGroupChat) {
      final nick = roomState?.senderNick(quotedMessage.senderJid);
      final normalizedNick = nick?.trim() ?? _emptyText;
      if (normalizedNick.isNotEmpty) {
        return normalizedNick;
      }
    } else {
      final displayName = chatDisplayName?.trim() ?? _emptyText;
      if (displayName.isNotEmpty) {
        return displayName;
      }
    }
    final senderFallback = quotedMessage.senderJid.trim();
    if (senderFallback.isNotEmpty) {
      return senderFallback;
    }
    return l10n.commonUnknownLabel;
  }

  void _appendErrorBubbleContent({
    required BuildContext context,
    required bool showErrorLabel,
    required Object bubbleContentKey,
    required String messageText,
    required Color textColor,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
  }) {
    bubbleTextChildren.addAll([
      if (showErrorLabel)
        Text(
          context.l10n.chatErrorLabel,
          style: context.designMode.isRefined
              ? context.textTheme.destructiveAction
              : context.textTheme.small.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
        ),
      _ParsedMessageBody(
        contentKey: bubbleContentKey,
        text: messageText,
        baseStyle: baseTextStyle,
        linkStyle: linkStyle,
        details: messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        onLinkTap: _handleLinkTap,
        onLinkLongPress: _handleLinkTap,
      ),
    ]);
  }

  void _appendInviteBubbleContent({
    required BuildContext context,
    required ChatTimelineMessageItem timelineMessageItem,
    required bool alignRight,
    required Message messageModel,
    required String? selfXmppJid,
    required Object bubbleContentKey,
    required TextStyle baseTextStyle,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
    required _MessageBubbleExtraAdder addExtra,
  }) {
    final inviteActionFallbackLabel =
        context.l10n.chatInviteActionFallbackLabel;
    final inviteLabel = timelineMessageItem.inviteLabel;
    final inviteActionLabel =
        timelineMessageItem.inviteActionLabel.trim().isNotEmpty
        ? timelineMessageItem.inviteActionLabel
        : inviteActionFallbackLabel;
    final inviteRoomName = timelineMessageItem.inviteRoomName?.trim() ?? '';
    final inviteRoom = timelineMessageItem.inviteRoom?.trim() ?? '';
    final inviteActionEnabled = timelineMessageItem.inviteJoinActionEnabled;
    final inviteCardLabel =
        timelineMessageItem.inviteAccepted || timelineMessageItem.inviteRevoked
        ? inviteLabel
        : inviteRoomName.isNotEmpty
        ? inviteRoomName
        : inviteRoom.isNotEmpty
        ? inviteRoom
        : inviteLabel;
    final inviteCardDetail =
        timelineMessageItem.inviteAccepted || timelineMessageItem.inviteRevoked
        ? inviteRoomName.isNotEmpty
              ? inviteRoomName
              : inviteRoom
        : inviteRoom.isNotEmpty
        ? inviteRoom
        : inviteLabel;
    final inviteCardShape = _attachmentSurfaceShape(
      context: context,
      alignRight: alignRight,
      chainedPrevious: bubbleTextChildren.isNotEmpty,
      chainedNext: false,
    );
    if (!timelineMessageItem.inviteAccepted &&
        !timelineMessageItem.inviteRevoked) {
      bubbleTextChildren.add(
        DynamicInlineText(
          key: ValueKey<Object>(bubbleContentKey),
          text: TextSpan(text: inviteLabel, style: baseTextStyle),
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          onLinkTap: _handleLinkTap,
          onLinkLongPress: _handleLinkTap,
        ),
      );
    }
    addExtra(
      _InviteAttachmentCard(
        shape: inviteCardShape,
        enabled: inviteActionEnabled,
        accepted: timelineMessageItem.inviteAccepted,
        revoked: timelineMessageItem.inviteRevoked,
        label: inviteCardLabel,
        detailLabel: inviteCardDetail,
        actionLabel: inviteActionLabel,
        onPressed: () => _handleInviteTap(messageModel, selfJid: selfXmppJid),
      ),
      shape: inviteCardShape,
      spacing: context.spacing.s,
    );
  }

  void _appendAttachmentBubbleExtras({
    required BuildContext context,
    required List<String> attachmentIds,
    required bool hasBubbleAnchor,
    required bool chainsFromPreviousMessage,
    required bool chainsIntoNextMessage,
    required bool isSelfBubble,
    required bool alignRight,
    required bool isEmailChat,
    required bool attachmentsBlockedForChat,
    required String? renderedMeetingAttachmentId,
    required String sourceText,
    required Message messageModel,
    required ChatState state,
    required Object bubbleContentKey,
    required List<InlineSpan> surfaceDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required _MessageBubbleExtraAdder addExtra,
    Map<String, Message>? attachmentSources,
  }) {
    final settings = context.watch<SettingsCubit>().state;
    final locate = context.read;
    final visibleAttachmentIds = renderedMeetingAttachmentId == null
        ? attachmentIds
        : attachmentIds
              .where(
                (attachmentId) => attachmentId != renderedMeetingAttachmentId,
              )
              .toList(growable: false);
    for (var index = 0; index < visibleAttachmentIds.length; index += 1) {
      final attachmentId = visibleAttachmentIds[index];
      final attachmentMessage = attachmentSources == null
          ? messageModel
          : attachmentSources[attachmentId]!;
      final downloadResolution = resolveAttachmentDownloadResolution(
        message: attachmentMessage,
        metadataId: attachmentId,
        chat: state.chat,
        isEmailChat: isEmailChat,
      );
      final metadata = _metadataFor(state: state, metadataId: attachmentId);
      final chat = state.chat;
      final restriction = attachmentDownloadRestriction(
        chat,
        attachmentMessage,
        blocked: downloadResolution == AttachmentDownloadResolution.attachment
            ? attachmentsBlockedForChat
            : context.select<BlocklistCubit?, bool?>(
                (bloc) =>
                    bloc?.state.blocksEmailContent(chat, attachmentMessage),
              ),
        l10n: context.l10n,
      );
      final needsImagePermission =
          downloadResolution.needsEmailImagePermission(metadata) &&
          !isSelfBubble &&
          !_emailRemoteContentAllowed(state, settings) &&
          !_loadedEmailImageMessageIds.contains(attachmentMessage.stanzaID);
      final allowAttachment = restriction == null && !needsImagePermission;
      final downloadDelegate = AttachmentDownloadDelegate(() async {
        if (locate<ChatBloc>().state.chat?.chatId != attachmentMessage.chatId) {
          return false;
        }
        if (downloadResolution.usesFullEmailDownload) {
          return locate<ChatBloc>().downloadFullEmailMessage(attachmentMessage);
        }
        return locate<ChatBloc>().downloadInboundAttachment(
          metadataId: attachmentId,
          messageId: attachmentMessage.stanzaID,
          chatId: attachmentMessage.chatId,
        );
      });
      final metadataReloadDelegate = AttachmentMetadataReloadDelegate(
        () => context.read<ChatBloc>().reloadFileMetadata(attachmentId),
      );
      final hasAttachmentAbove =
          index > 0 ||
          renderedMeetingAttachmentId != null ||
          hasBubbleAnchor ||
          chainsFromPreviousMessage;
      final hasAttachmentBelow =
          index < visibleAttachmentIds.length - 1 ||
          (chainsIntoNextMessage && index == visibleAttachmentIds.length - 1);
      final attachmentShape = _attachmentSurfaceShape(
        context: context,
        alignRight: alignRight,
        chainedPrevious: hasAttachmentAbove,
        chainedNext: hasAttachmentBelow,
      );
      final attachmentDetails = index == visibleAttachmentIds.length - 1
          ? surfaceDetails
          : const <InlineSpan>[];
      final attachmentPreview = ChatAttachmentPreview(
        key: ValueKey<String>(
          '$bubbleContentKey-attachment-preview-$attachmentId',
        ),
        metadata: metadata,
        metadataPending: _metadataPending(
          state: state,
          metadataId: attachmentId,
        ),
        allowed: allowAttachment,
        downloadDelegate: downloadDelegate,
        metadataReloadDelegate: metadataReloadDelegate,
        restrictionReason: restriction,
        imagePermission: restriction == null && needsImagePermission
            ? AttachmentImagePermission(
                onShowOnce: () =>
                    _handleEmailImagesApproved(attachmentMessage.stanzaID),
                onAlwaysShow:
                    metadata?.canRememberRemoteImagePermission == true &&
                        chat?.canRememberEmailImagesFor(attachmentMessage) ==
                            true
                    ? () => locate<ChatBloc>().allowSenderImages(
                        attachmentMessage,
                      )
                    : null,
              )
            : null,
        surfaceShape: attachmentShape,
        messageDetails: attachmentDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
      );
      final String meetingSourceMessageId = messageModel.stanzaID;
      addExtra(
        attachmentSources == null &&
                messageModel.deltaAccountId != null &&
                metadata?.hasDeclaredMimeType('text/calendar') == true
            ? MeetingSourceMessageCard(
                chatId: messageModel.chatId,
                deltaAccountId: messageModel.deltaAccountId!,
                sourceMessageId: meetingSourceMessageId,
                attachmentId: attachmentId,
                actionsEnabled: !widget.readOnly,
                sourceText: sourceText,
                onOpen: (meeting) => showMeetingDetailsPage(
                  context,
                  meeting: meeting,
                  openedFromChat: true,
                ),
                fallback: attachmentPreview,
                messageFooter: attachmentDetails.isEmpty
                    ? null
                    : ChatInlineDetails(
                        details: attachmentDetails,
                        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                      ),
              )
            : attachmentPreview,
        shape: attachmentShape,
        spacing: context.spacing.s,
        key: ValueKey<String>(
          '$bubbleContentKey-attachment-extra-$attachmentId',
        ),
      );
    }
  }

  bool _emailRemoteContentAllowed(ChatState state, SettingsState settings) =>
      state.chat?.allowsEmailRemoteImages(
        globalEnabled: settings.autoLoadEmailImages,
      ) ==
      true;

  void _appendMessageSubjectBanner({
    required BuildContext context,
    required String subjectText,
    required Color textColor,
    required List<Widget> bubbleTextChildren,
  }) {
    final textTheme = context.textTheme;
    final baseSubjectStyle = textTheme.small;
    final subjectStyle = baseSubjectStyle.copyWith(
      color: textColor,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final subjectPainter = TextPainter(
      text: TextSpan(text: subjectText, style: subjectStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
    )..layout();
    bubbleTextChildren.add(Text(subjectText, style: subjectStyle));
    bubbleTextChildren.add(
      Padding(
        padding: EdgeInsets.zero,
        child: DecoratedBox(
          decoration: BoxDecoration(color: context.colorScheme.border),
          child: SizedBox(
            height: context.borderSide.width,
            width: subjectPainter.width,
          ),
        ),
      ),
    );
  }

  EmailActionButtonRow? _emailActionButtonRow({
    required VoidCallback? onLoadImages,
    required Future<bool> Function()? onAlwaysLoadImages,
    required EmailOriginalContentAction originalContentAction,
    required Future<void> Function()? onViewOriginal,
  }) {
    if (onLoadImages == null &&
        onAlwaysLoadImages == null &&
        !originalContentAction.isVisible) {
      return null;
    }
    return EmailActionButtonRow(
      onLoadImages: onLoadImages,
      onAlwaysLoadImages: onAlwaysLoadImages,
      originalContentAction: originalContentAction,
      onViewOriginal: onViewOriginal,
    );
  }

  void _appendEmailActionButtonRow({
    required List<Widget> bubbleTextChildren,
    required EdgeInsets padding,
    required VoidCallback? onLoadImages,
    required Future<bool> Function()? onAlwaysLoadImages,
    required EmailOriginalContentAction originalContentAction,
    required Future<void> Function()? onViewOriginal,
  }) {
    final actionRow = _emailActionButtonRow(
      onLoadImages: onLoadImages,
      onAlwaysLoadImages: onAlwaysLoadImages,
      originalContentAction: originalContentAction,
      onViewOriginal: onViewOriginal,
    );
    if (actionRow == null) {
      return;
    }
    bubbleTextChildren.add(Padding(padding: padding, child: actionRow));
  }

  void _appendCollapsedEmailPreviewBubbleContent({
    required BuildContext context,
    required String collapsedEmailPreviewText,
    required TextStyle linkStyle,
    required TextStyle baseTextStyle,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
    String? quotedTextHtml,
    VoidCallback? onViewFullEmail,
  }) {
    final footer = messageDetails.isEmpty
        ? null
        : ChatInlineDetails(
            details: messageDetails,
            detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          );
    bubbleTextChildren.add(
      ChatMessageFooterColumn(
        spacing: context.spacing.xs,
        footer: quotedTextHtml == null ? footer : null,
        children: [
          Text(
            collapsedEmailPreviewText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: baseTextStyle,
          ),
          if (onViewFullEmail != null)
            AxiButton.ghost(
              size: AxiButtonSize.sm,
              foregroundColor: linkStyle.color,
              onPressed: onViewFullEmail,
              child: Text(context.l10n.chatEmailWebViewTipTitle),
            ),
          if (quotedTextHtml != null)
            _MessageHtmlBody(
              html: quotedTextHtml,
              exceededBudget: false,
              textStyle: baseTextStyle,
              textColor: baseTextStyle.color ?? context.colorScheme.foreground,
              linkColor: linkStyle.color ?? context.colorScheme.primary,
              shouldLoadImages: false,
              collapseQuotes: true,
              showQuoteControlsOnly: true,
              onLinkTap: _handleLinkTap,
            ),
          if (quotedTextHtml != null) ?footer,
        ],
      ),
    );
  }

  void _appendInlineEmailHtmlBubbleContent({
    required BuildContext context,
    required bool isSelfBubble,
    required bool isSingleSelection,
    required bool autoLoadEmailImages,
    required Message sourceMessage,
    required String? rawHtmlBody,
    required String normalizedHtmlBody,
    required String? normalizedHtmlText,
    required EmailHtmlDerivation emailDerivation,
    required String preparedHtmlBody,
    required String timelineMessageId,
    required String? sourceMessageId,
    required String originalContentKey,
    required Object bubbleContentKey,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required Color bubbleColor,
    required Color textColor,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
    bool collapseQuotes = false,
  }) {
    final chat = context.read<ChatBloc>().state.chat;
    final blocked = context.select<BlocklistCubit?, bool>(
      (bloc) => bloc?.state.blocksEmailContent(chat, sourceMessage) != false,
    );
    final canShow =
        !widget.readOnly &&
        !blocked &&
        chat?.canShowEmailImagesFor(sourceMessage) == true;
    final shouldLoadImagesInWebView =
        canShow &&
        (autoLoadEmailImages ||
            (sourceMessageId != null &&
                _loadedEmailImageMessageIds.contains(sourceMessageId)));
    final originalContentApproved = _originalEmailContentKeys.contains(
      originalContentKey,
    );
    final emailHtmlContentMode =
        emailDerivation.containsBlockedWebViewContent && originalContentApproved
        ? EmailHtmlContentMode.originalPassive
        : EmailHtmlContentMode.safe;
    final loadMessageId = sourceMessageId;
    void revealImages() {
      _clearMultiSelection();
      _recordAndArmWebViewAutoScrollTarget(
        timelineMessageId,
        previousMessageId: _selectedMessageId,
      );
      if (_selectedMessageId != timelineMessageId) {
        unawaited(_selectMessage(timelineMessageId));
      }
    }

    final onLoadRequested = loadMessageId == null || !canShow
        ? null
        : () {
            _handleEmailImagesApproved(loadMessageId);
            revealImages();
          };
    final emailFallbackText = normalizedHtmlText?.isNotEmpty == true
        ? normalizedHtmlText
        : null;
    final shouldRenderPreparedHtmlBody =
        !emailPlainTextBubbleExperiment &&
        preparedHtmlBody.trim().isNotEmpty &&
        _emailHtmlHasVisibleTimelineContent(
          normalizedHtmlText: normalizedHtmlText,
          derivation: emailDerivation,
        );
    final shouldRenderOriginalHtmlBody =
        shouldRenderSelectedOriginalEmailHtmlBodyForTesting(
          isSingleSelection: isSingleSelection,
          containsBlockedHtmlContent:
              emailDerivation.containsBlockedWebViewContent,
          originalContentApproved: originalContentApproved,
          normalizedHtmlBody: normalizedHtmlBody,
        );
    final hasRemoteHtmlImages = shouldRenderOriginalHtmlBody
        ? emailDerivation.containsOriginalRemoteImages
        : emailDerivation.containsRemoteImages;
    final shouldRenderSelectedHtmlBody =
        isSingleSelection && normalizedHtmlBody.trim().isNotEmpty;
    final displayedHtml = shouldRenderOriginalHtmlBody && rawHtmlBody != null
        ? rawHtmlBody
        : normalizedHtmlBody;
    final displayedPreparedHtml = shouldRenderOriginalHtmlBody
        ? emailDerivation.preparedFlutterHtml
        : preparedHtmlBody;
    final shouldRenderHtmlBody =
        shouldRenderPreparedHtmlBody ||
        shouldRenderOriginalHtmlBody ||
        shouldRenderSelectedHtmlBody;
    if (preparedHtmlBody.trim().isNotEmpty) {
      logEmailHtmlStages(
        contentKey: bubbleContentKey,
        stages: {
          'raw': rawHtmlBody,
          'normalized': normalizedHtmlBody,
          'prepared-flutter-html': preparedHtmlBody,
        },
      );
    }
    final shouldRenderSelectedInlineEmailWebView =
        shouldUseSelectedInlineEmailWebViewForTesting(
          isSingleSelection: isSingleSelection,
          shouldRenderHtmlBody: shouldRenderHtmlBody,
        );
    final shouldShowLoadImagesButton = shouldShowEmailImageLoadButtonForTesting(
      shouldRenderHtmlBody: shouldRenderHtmlBody,
      hasRemoteHtmlImages: hasRemoteHtmlImages,
      shouldLoadImages: shouldLoadImagesInWebView,
      hasLoadCallback: onLoadRequested != null,
    );
    final originalContentAction = emailOriginalContentActionForTesting(
      containsBlockedHtmlContent: emailDerivation.containsBlockedWebViewContent,
      originalContentVisible: shouldRenderOriginalHtmlBody,
    );

    final onViewOriginal = originalContentAction.isVisible
        ? () => _handleOriginalEmailContentRequested(
            context,
            originalContentKey,
            messageId: timelineMessageId,
            restore: originalContentAction.isActive,
          )
        : null;

    if (!shouldRenderHtmlBody &&
        emailFallbackText != null &&
        emailFallbackText.isNotEmpty) {
      bubbleTextChildren.add(
        _ParsedMessageBody(
          contentKey: '${bubbleContentKey}_email',
          text: emailFallbackText,
          baseStyle: baseTextStyle,
          linkStyle: linkStyle,
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          onLinkTap: _handleLinkTap,
          onLinkLongPress: _handleLinkTap,
        ),
      );
    }
    if (shouldRenderHtmlBody) {
      final linkColor =
          linkStyle.color ??
          (isSelfBubble
              ? context.colorScheme.primaryForeground
              : context.colorScheme.primary);
      final webViewBaseFontSize =
          baseTextStyle.fontSize ??
          context.textTheme.small.fontSize ??
          context.sizing.menuItemIconSize;
      final webViewHeightCacheKey = _emailWebViewHeightCacheKey(
        bubbleContentKey: bubbleContentKey,
        html: displayedHtml,
        contentMode: emailHtmlContentMode,
        shouldLoadImages: shouldLoadImagesInWebView,
        baseFontSize: webViewBaseFontSize,
      );
      _appendEmailActionButtonRow(
        bubbleTextChildren: bubbleTextChildren,
        padding: EdgeInsets.only(bottom: context.spacing.xs),
        onLoadImages: shouldShowLoadImagesButton ? onLoadRequested : null,
        onAlwaysLoadImages:
            shouldRenderHtmlBody &&
                hasRemoteHtmlImages &&
                canShow &&
                !autoLoadEmailImages &&
                chat?.canRememberEmailImagesFor(sourceMessage) == true
            ? () {
                final save = context.read<ChatBloc>().allowSenderImages(
                  sourceMessage,
                );
                revealImages();
                return save;
              }
            : null,
        originalContentAction: originalContentAction,
        onViewOriginal: onViewOriginal,
      );
      final footer = messageDetails.isEmpty
          ? null
          : ChatInlineDetails(
              details: messageDetails,
              detailOpticalOffsetFactors: detailOpticalOffsetFactors,
            );
      bubbleTextChildren.add(
        shouldRenderSelectedInlineEmailWebView
            ? _MessageHtmlWebViewBody(
                key: ValueKey<String>('${bubbleContentKey}_webview'),
                html: displayedHtml,
                loadingHtml: displayedPreparedHtml,
                exceededBudget: emailDerivation.exceededBudget,
                rawHtml: rawHtmlBody,
                diagnosticContentKey: '${bubbleContentKey}_selected_webview',
                textStyle: baseTextStyle,
                backgroundColor: bubbleColor,
                textColor: textColor,
                linkColor: linkColor,
                baseFontSize: webViewBaseFontSize,
                shouldLoadImages: shouldLoadImagesInWebView,
                contentMode: emailHtmlContentMode,
                initialContentHeight: _emailWebViewHeightFor(
                  webViewHeightCacheKey,
                ),
                onLinkTap: _handleLinkTap,
                onContentHeightChanged: (height) => _updateEmailWebViewHeight(
                  contentKey: webViewHeightCacheKey,
                  messageId: timelineMessageId,
                  height: height,
                ),
                paintContent:
                    _selectedInlineEmailWebViewExitMessageId !=
                    timelineMessageId,
              )
            : _MessageHtmlBody(
                key: ValueKey<Object>(bubbleContentKey),
                footer: footer,
                html: displayedPreparedHtml,
                exceededBudget: emailDerivation.exceededBudget,
                textStyle: baseTextStyle,
                textColor: textColor,
                linkColor: linkColor,
                shouldLoadImages: false,
                collapseQuotes: collapseQuotes,
                onLinkTap: _handleLinkTap,
              ),
      );
      if (shouldRenderSelectedInlineEmailWebView && footer != null) {
        bubbleTextChildren.add(
          Padding(
            padding: EdgeInsets.only(top: context.spacing.xs),
            child: footer,
          ),
        );
      }
    }
  }

  void _appendGroupedEmailBodyBubbleContent({
    required BuildContext context,
    required bool isSelfBubble,
    required bool isSingleSelection,
    required bool autoLoadEmailImages,
    required Message sourceMessage,
    required ChatTimelineMeetingEmail? meetingEmail,
    required String timelineMessageId,
    required Object bubbleContentKey,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required Color bubbleColor,
    required Color textColor,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
    required List<ChatTimelineEmailBodyBlock> emailBodyBlocks,
  }) {
    final visibleBlocks = emailBodyBlocks
        .where(
          (block) =>
              block.plainText.trim().isNotEmpty ||
              HtmlContentCodec.normalizeHtml(block.resolvedHtmlBody) != null,
        )
        .toList(growable: false);
    final selected =
        isSingleSelection ||
        _multiSelectedMessageIds.contains(timelineMessageId);
    final quotedHistoryExpanded =
        selected || _expandedEmailQuoteMessageIds.contains(timelineMessageId);
    var showQuoteToggle = false;
    for (var index = 0; index < visibleBlocks.length; index += 1) {
      final block = visibleBlocks[index];
      final collapsibleBody = selected ? null : block.emailDisplayBody;
      final quotedPreparedHtml = collapsibleBody?.quotedPreparedHtml;
      if (index > 0) {
        bubbleTextChildren.add(SizedBox(height: context.spacing.s));
      }
      final blockOriginalContentKey = _emailOriginalContentKeyForBlock(block);
      final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(
        block.resolvedHtmlBody,
      );
      final emailDerivation = _timelineHtmlDerivation(
        normalizedHtmlBody,
        block.originalHtmlDerivation,
      );
      final visibleSanitizedHtmlText = emailDerivation?.visibleBodyText;
      final normalizedHtmlText = visibleSanitizedHtmlText;
      final blockText = quotedHistoryExpanded
          ? (block.emailDisplayBody?.originalText ?? block.plainText)
          : (block.emailDisplayBody?.text ?? block.plainText);
      final renderedText = blockText.trim().isNotEmpty
          ? blockText
          : (visibleSanitizedHtmlText ?? _emptyText);
      final shouldRenderHtmlBody =
          (!emailPlainTextBubbleExperiment || isSingleSelection) &&
          normalizedHtmlBody != null &&
          emailDerivation != null &&
          (isSingleSelection ||
              HtmlContentCodec.shouldRenderRichEmailHtml(
                normalizedHtmlBody: normalizedHtmlBody,
                normalizedHtmlText: normalizedHtmlText,
                renderedText:
                    block.emailDisplayBody?.originalText ?? renderedText,
                derivation: emailDerivation,
              ));
      showQuoteToggle =
          showQuoteToggle ||
          (!shouldRenderHtmlBody &&
              collapsibleBody?.needsPlainQuoteToggle == true);
      final blockDetails = !showQuoteToggle && index == visibleBlocks.length - 1
          ? messageDetails
          : const <InlineSpan>[];
      final displayMessageText = !selected && quotedHistoryExpanded
          ? (block.emailDisplayBody?.expandedText ?? renderedText)
          : renderedText;
      if (shouldRenderHtmlBody) {
        final bodySource = meetingEmail == null
            ? sourceMessage
            : meetingEmail.messages
                  .where((part) => part.stanzaID == block.sourceMessageId)
                  .singleOrNull;
        if (bodySource == null) continue;
        _appendInlineEmailHtmlBubbleContent(
          context: context,
          isSelfBubble: isSelfBubble,
          isSingleSelection: isSingleSelection,
          autoLoadEmailImages: autoLoadEmailImages,
          sourceMessage: bodySource,
          rawHtmlBody: block.resolvedHtmlBody,
          normalizedHtmlBody:
              block.emailDisplayBody?.selectedDisplayHtml ?? normalizedHtmlBody,
          normalizedHtmlText: block.emailDisplayBody == null
              ? visibleSanitizedHtmlText
              : displayMessageText,
          emailDerivation: emailDerivation,
          preparedHtmlBody:
              quotedPreparedHtml ??
              collapsibleBody?.preparedHtml ??
              emailDerivation.preparedFlutterHtml,
          collapseQuotes: quotedPreparedHtml != null,
          timelineMessageId: timelineMessageId,
          sourceMessageId: block.sourceMessageId,
          originalContentKey: blockOriginalContentKey,
          bubbleContentKey:
              '${bubbleContentKey}_email_block_${block.sourceMessageId}',
          baseTextStyle: baseTextStyle,
          linkStyle: linkStyle,
          bubbleColor: bubbleColor,
          textColor: textColor,
          messageDetails: blockDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          bubbleTextChildren: bubbleTextChildren,
        );
      } else {
        _appendTextBodyBubbleContent(
          context: context,
          bubbleContentKey:
              '${bubbleContentKey}_email_block_${block.sourceMessageId}',
          displayMessageText: displayMessageText,
          trimmedDisplayMessageText: displayMessageText.trim(),
          quotedPreparedHtml: collapsibleBody?.quotedTextHtml,
          baseTextStyle: baseTextStyle,
          linkStyle: linkStyle,
          messageDetails: blockDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          bubbleTextChildren: bubbleTextChildren,
        );
      }
    }
    if (showQuoteToggle) {
      bubbleTextChildren.add(
        EmailQuotedHistoryToggle(
          expanded: quotedHistoryExpanded,
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          foregroundColor: linkStyle.color,
          onPressed: () => _toggleEmailQuotedHistory(timelineMessageId),
        ),
      );
    }
  }

  void _appendTextBodyBubbleContent({
    required BuildContext context,
    required Object bubbleContentKey,
    required String displayMessageText,
    required String trimmedDisplayMessageText,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required List<InlineSpan> messageDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<Widget> bubbleTextChildren,
    String? quotedPreparedHtml,
  }) {
    if (quotedPreparedHtml != null) {
      bubbleTextChildren.add(
        _MessageHtmlBody(
          key: ValueKey<Object>(bubbleContentKey),
          footer: messageDetails.isEmpty
              ? null
              : ChatInlineDetails(
                  details: messageDetails,
                  detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                ),
          html: quotedPreparedHtml,
          exceededBudget: false,
          textStyle: baseTextStyle,
          textColor: baseTextStyle.color ?? context.colorScheme.foreground,
          linkColor: linkStyle.color ?? context.colorScheme.primary,
          shouldLoadImages: false,
          collapseQuotes: true,
          onLinkTap: _handleLinkTap,
        ),
      );
      return;
    } else if (trimmedDisplayMessageText.isNotEmpty) {
      bubbleTextChildren.add(
        _ParsedMessageBody(
          contentKey: bubbleContentKey,
          text: displayMessageText,
          baseStyle: baseTextStyle,
          linkStyle: linkStyle,
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          onLinkTap: _handleLinkTap,
          onLinkLongPress: _handleLinkTap,
        ),
      );
      return;
    }
    if (messageDetails.isEmpty) return;
    bubbleTextChildren.add(
      Padding(
        padding: EdgeInsets.only(top: context.spacing.xs),
        child: ChatInlineDetails(
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        ),
      ),
    );
  }

  ({bool hideFragmentText, bool hideAvailabilityText, bool hideTaskText})
  _appendCalendarBubbleExtras({
    required BuildContext context,
    required chat_models.Chat? chatEntity,
    required Message messageModel,
    required RoomState? roomState,
    required String trimmedRenderedText,
    required String? availabilityActorId,
    required Map<String, String> availabilityShareOwnersById,
    required CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
    required bool personalCalendarAvailable,
    required bool chatCalendarAvailable,
    required bool meetingActionsEnabled,
    required CalendarTask? calendarTaskIcs,
    required CalendarFragment? displayFragment,
    required CalendarAvailabilityMessage? availabilityMessage,
    required bool isSelfBubble,
    required TextStyle surfaceDetailStyle,
    required List<InlineSpan> surfaceDetails,
    required _MessageBubbleExtraAdder addExtra,
  }) {
    final String meetingSourceMessageId = messageModel.stanzaID;
    final String? meetingSourceAttachmentId = messageModel.fileMetadataID;
    final int? meetingDeltaAccountId = messageModel.deltaAccountId;
    final taskShareText = calendarTaskIcs?.toShareText(context.l10n).trim();
    final fragmentFallbackText = displayFragment == null
        ? null
        : CalendarFragmentFormatter(
            context.l10n,
          ).describe(displayFragment).trim();
    final hideFragmentText =
        fragmentFallbackText != null &&
        fragmentFallbackText.isNotEmpty &&
        fragmentFallbackText == trimmedRenderedText;
    final hideAvailabilityText =
        availabilityMessage != null && messageModel.error.isNone;
    final hideTaskText =
        taskShareText != null && taskShareText == trimmedRenderedText;
    final shareMetadataDetails = hideTaskText && calendarTaskIcs != null
        ? _calendarTaskShareMetadata(
            calendarTaskIcs,
            context.l10n,
            surfaceDetailStyle,
          )
        : _emptyInlineSpans;
    final fragmentFooterDetails = hideFragmentText
        ? surfaceDetails
        : _emptyInlineSpans;
    final availabilityFooterDetails = hideAvailabilityText
        ? surfaceDetails
        : _emptyInlineSpans;
    final taskFooterDetails = hideTaskText
        ? <InlineSpan>[...surfaceDetails, ...shareMetadataDetails]
        : _emptyInlineSpans;
    CalendarAvailabilityShare? availabilityShare;
    String? availabilityShareRequesterJid;

    bool availabilityActorMatchesClaimedJid(String claimedJid) {
      final currentActor = availabilityActorId;
      if (currentActor == null) {
        return false;
      }
      if (messageModel.effectiveSenderRealJid != null ||
          messageModel.isMucOccupantSender) {
        return messageModel.senderMatchesClaimedJid(claimedJid);
      }
      return sameBareAddress(currentActor, claimedJid);
    }

    final calendarMessageCardShape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(context.spacing.m)),
    );
    if (availabilityMessage != null) {
      availabilityMessage.map(
        share: (value) {
          final isOwner = availabilityActorMatchesClaimedJid(
            value.share.overlay.owner,
          );
          availabilityShare = value.share;
          availabilityShareRequesterJid = isOwner ? null : availabilityActorId;
        },
        request: (_) {},
        response: (_) {},
      );
    }
    if (availabilityMessage != null) {
      addExtra(
        Builder(
          builder: (context) {
            final resolvedShare = availabilityShare;
            final resolvedOwnerLabel = _resolveAvailabilityOwnerLabel(
              ownerJid: resolvedShare?.overlay.owner,
              normalizedXmppSelfJid: normalizedXmppSelfJid,
              normalizedEmailSelfJid: normalizedEmailSelfJid,
              selfLabel: context.l10n.chatSenderYou,
            );
            final resolvedOnOpen = resolvedShare == null
                ? null
                : () => _openAvailabilityShareViewer(
                    share: resolvedShare,
                    requesterJid: availabilityShareRequesterJid,
                    chatCalendarAvailable: chatCalendarAvailable,
                    locate: context.read,
                    ownerLabel: resolvedOwnerLabel,
                    chatLabel: chatEntity?.localizedDisplayName(context.l10n),
                  );
            return CalendarAvailabilityMessageCard(
              message: availabilityMessage,
              footerDetails: availabilityFooterDetails,
              onOpen: resolvedOnOpen,
            );
          },
        ),
        shape: calendarMessageCardShape,
        spacing: context.spacing.s,
      );
    } else if (calendarTaskIcs != null) {
      final previewTask =
          messageModel.calendarTaskIcsMessage?.previewTask ?? calendarTaskIcs;
      final taskCard = CalendarFragmentCard(
        fragment: CalendarFragment.task(task: previewTask),
        footerDetails: taskFooterDetails,
        onTap: () => _openCalendarTaskAttachment(
          calendarTaskIcs,
          previewTask: previewTask,
        ),
      );
      addExtra(
        meetingSourceAttachmentId == null || meetingDeltaAccountId == null
            ? taskCard
            : MeetingSourceMessageCard(
                chatId: messageModel.chatId,
                deltaAccountId: meetingDeltaAccountId,
                sourceMessageId: meetingSourceMessageId,
                attachmentId: meetingSourceAttachmentId,
                actionsEnabled: meetingActionsEnabled,
                sourceText: trimmedRenderedText,
                onOpen: (meeting) => showMeetingDetailsPage(
                  context,
                  meeting: meeting,
                  openedFromChat: true,
                ),
                fallback: taskCard,
                messageFooter: taskFooterDetails.isEmpty
                    ? null
                    : ChatInlineDetails(details: taskFooterDetails),
              ),
        shape: calendarMessageCardShape,
        spacing: context.spacing.s,
      );
    } else if (displayFragment != null) {
      final fragmentCard = displayFragment.maybeMap(
        criticalPath: (value) => ChatCalendarCriticalPathCard(
          path: value.path,
          tasks: value.tasks,
          footerDetails: fragmentFooterDetails,
          canAddToPersonal: personalCalendarAvailable,
          canAddToChat: chatCalendarAvailable,
          onCopyToPersonalCalendar: personalCalendarAvailable
              ? _copyCriticalPathToPersonalCalendar
              : null,
        ),
        orElse: () => CalendarFragmentCard(
          fragment: displayFragment,
          footerDetails: fragmentFooterDetails,
        ),
      );
      addExtra(
        meetingSourceAttachmentId == null || meetingDeltaAccountId == null
            ? fragmentCard
            : MeetingSourceMessageCard(
                chatId: messageModel.chatId,
                deltaAccountId: meetingDeltaAccountId,
                sourceMessageId: meetingSourceMessageId,
                attachmentId: meetingSourceAttachmentId,
                actionsEnabled: meetingActionsEnabled,
                sourceText: trimmedRenderedText,
                onOpen: (meeting) => showMeetingDetailsPage(
                  context,
                  meeting: meeting,
                  openedFromChat: true,
                ),
                fallback: fragmentCard,
                messageFooter: fragmentFooterDetails.isEmpty
                    ? null
                    : ChatInlineDetails(details: fragmentFooterDetails),
              ),
        shape: calendarMessageCardShape,
        spacing: context.spacing.s,
      );
    }
    return (
      hideFragmentText: hideFragmentText,
      hideAvailabilityText: hideAvailabilityText,
      hideTaskText: hideTaskText,
    );
  }

  String? _generatedMeetingTimelineNote(
    BuildContext context,
    ChatTimelineMessageItem item,
  ) {
    final meeting = item.meetingEmail;
    final attachmentId = meeting?.calendarAttachmentIds.singleOrNull;
    if (meeting == null ||
        attachmentId == null ||
        item.error.isNotNone ||
        !sameNormalizedAddressValue(
          meeting.source.senderJid,
          meeting.mailbox,
        ) ||
        item.resolvedHtmlBody != null ||
        item.emailBodyBlocks.length > 1) {
      return null;
    }
    final block = item.emailBodyBlocks.singleOrNull;
    if (block?.resolvedHtmlBody != null) return null;
    final attachment = meeting.attachmentSources[attachmentId]!;
    final source = context.select<MeetingBloc?, MeetingMessage?>(
      (bloc) => bloc?.state
          .messagesForSource(
            chatId: attachment.chatId,
            deltaAccountId: attachment.requiredDeltaAccountId,
            messageId: attachment.stanzaID,
            attachmentId: attachmentId,
          )
          .singleOrNull
          ?.message,
    );
    if (source == null) return null;
    return meetingInvitationTimelineNote(
      context,
      source: source,
      body: block == null
          ? item.emailDisplayBody?.originalText ?? item.renderedText
          : block.emailDisplayBody?.originalText ?? block.plainText,
    );
  }

  bool _appendRegularTimelineMessageBubbleContent({
    required BuildContext context,
    required ChatState state,
    required ChatTimelineMessageItem timelineMessageItem,
    required bool isSelfBubble,
    required bool isEmailMessage,
    required bool isSingleSelection,
    required bool isWelcomeChat,
    required String? availabilityActorId,
    required Map<String, String> availabilityShareOwnersById,
    required CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
    required bool personalCalendarAvailable,
    required bool chatCalendarAvailable,
    required bool meetingActionsEnabled,
    required Object bubbleContentKey,
    required Color bubbleColor,
    required Color textColor,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required TextStyle surfaceDetailStyle,
    required TextStyle extraStyle,
    required List<InlineSpan> messageDetails,
    required List<InlineSpan> surfaceDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required _MessageBubbleExtraAdder addExtra,
    required List<String> attachmentIds,
    required List<Widget> bubbleTextChildren,
    String? meetingNote,
  }) {
    final messageModel = timelineMessageItem.messageModel;
    final meetingEmail = timelineMessageItem.meetingEmail;
    final displayFragment = timelineMessageItem.calendarFragment;
    final calendarTaskIcs = timelineMessageItem.calendarTaskIcs;
    final availabilityMessage = timelineMessageItem.availabilityMessage;
    final subjectText = timelineMessageItem.subjectLabel?.trim() ?? _emptyText;
    final showSubjectBanner =
        meetingEmail == null &&
        timelineMessageItem.showSubject &&
        subjectText.isNotEmpty;
    if (showSubjectBanner) {
      _appendMessageSubjectBanner(
        context: context,
        subjectText: subjectText,
        textColor: textColor,
        bubbleTextChildren: bubbleTextChildren,
      );
    }
    final selected =
        isSingleSelection ||
        _multiSelectedMessageIds.contains(messageModel.stanzaID);
    final quotedHistoryExpanded =
        selected ||
        _expandedEmailQuoteMessageIds.contains(messageModel.stanzaID);
    final collapsibleBody = selected || meetingNote != null
        ? null
        : timelineMessageItem.emailDisplayBody;
    final quotedPreparedHtml = collapsibleBody?.quotedPreparedHtml;
    final rawRenderedText =
        meetingNote ??
        (quotedHistoryExpanded
            ? (timelineMessageItem.emailDisplayBody?.originalText ??
                  timelineMessageItem.renderedText)
            : timelineMessageItem.renderedText);
    final groupedEmailBodyBlocks = meetingNote == null
        ? timelineMessageItem.emailBodyBlocks
        : const <ChatTimelineEmailBodyBlock>[];
    final messageText =
        isEmailMessage && timelineMessageItem.emailDisplayBody == null
        ? messageModel.emailBodyDisplayText(rawRenderedText)
        : rawRenderedText;
    final trimmedRenderedText = messageText.trim();
    final suppressSourceHtml =
        (timelineMessageItem.emailRfcGroupKey != null &&
            !timelineMessageItem.isEmailRfcGroupLeader) ||
        (meetingEmail != null &&
            messageModel.hasGeneratedEmailAttachmentCaption);
    final resolvedHtmlBody = isWelcomeChat || suppressSourceHtml
        ? null
        : timelineMessageItem.resolvedHtmlBody ??
              resolvedEmailHtmlBodyForMessage(
                message: messageModel,
                emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
                deriveHtmlIfMissing: false,
              );
    final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(resolvedHtmlBody);
    final emailDerivation = _timelineHtmlDerivation(
      normalizedHtmlBody,
      timelineMessageItem.originalHtmlDerivation,
    );
    final originalEmailContentKey = isEmailMessage
        ? _emailOriginalContentKeyForMessage(messageModel)
        : null;
    final originalEmailContentApproved =
        originalEmailContentKey != null &&
        _originalEmailContentKeys.contains(originalEmailContentKey);
    final visibleSanitizedHtmlText = emailDerivation?.visibleBodyText;
    final normalizedHtmlText = visibleSanitizedHtmlText;
    final hasVisibleEmailHtmlContent =
        emailDerivation != null &&
        _emailHtmlHasVisibleTimelineContent(
          normalizedHtmlText: visibleSanitizedHtmlText,
          derivation: emailDerivation,
        );
    final displayMessageText =
        meetingNote ??
        (!selected && quotedHistoryExpanded
            ? (timelineMessageItem.emailDisplayBody?.expandedText ??
                  messageText)
            : messageText);
    final trimmedDisplayMessageText = displayMessageText.trim();
    final textBubbleMessageText =
        isEmailMessage && trimmedDisplayMessageText.isEmpty
        ? (visibleSanitizedHtmlText?.isNotEmpty == true
              ? visibleSanitizedHtmlText!
              : displayMessageText)
        : displayMessageText;
    final trimmedTextBubbleMessageText = textBubbleMessageText.trim();
    final calendarExtras = meetingEmail == null
        ? _appendCalendarBubbleExtras(
            context: context,
            chatEntity: state.chat,
            messageModel: messageModel,
            roomState: state.roomState,
            trimmedRenderedText: trimmedRenderedText,
            availabilityActorId: availabilityActorId,
            availabilityShareOwnersById: availabilityShareOwnersById,
            availabilityCoordinator: availabilityCoordinator,
            normalizedXmppSelfJid: normalizedXmppSelfJid,
            normalizedEmailSelfJid: normalizedEmailSelfJid,
            personalCalendarAvailable: personalCalendarAvailable,
            chatCalendarAvailable: chatCalendarAvailable,
            meetingActionsEnabled: meetingActionsEnabled,
            calendarTaskIcs: calendarTaskIcs,
            displayFragment: displayFragment,
            availabilityMessage: availabilityMessage,
            isSelfBubble: isSelfBubble,
            surfaceDetailStyle: surfaceDetailStyle,
            surfaceDetails: surfaceDetails,
            addExtra: addExtra,
          )
        : null;
    final shouldRenderTextContent =
        calendarExtras == null ||
        !(calendarExtras.hideFragmentText ||
            calendarExtras.hideAvailabilityText ||
            calendarExtras.hideTaskText);
    final shouldRenderSelectedOriginalEmailHtmlBody =
        shouldRenderSelectedOriginalEmailHtmlBodyForTesting(
          isSingleSelection: isSingleSelection,
          containsBlockedHtmlContent:
              emailDerivation?.containsBlockedWebViewContent == true,
          originalContentApproved: originalEmailContentApproved,
          normalizedHtmlBody: normalizedHtmlBody,
        );
    final showsAttachmentOnlySurface =
        collapsibleBody?.quotedTextHtml == null &&
        collapsibleBody?.needsPlainQuoteToggle != true &&
        shouldShowAttachmentOnlyEmailSurfaceForTesting(
          shouldRenderTextContent: shouldRenderTextContent,
          isSingleSelection: isSingleSelection,
          trimmedDisplayMessageText: trimmedDisplayMessageText,
          hasVisibleEmailHtmlContent: hasVisibleEmailHtmlContent,
          shouldRenderSelectedOriginalHtmlBody:
              shouldRenderSelectedOriginalEmailHtmlBody,
          hasAttachments: attachmentIds.isNotEmpty,
        );
    final fullEmailPreviewText = displayMessageText.trim().isNotEmpty
        ? displayMessageText.trim()
        : (visibleSanitizedHtmlText?.trim() ?? _emptyText);
    final collapsedEmailPreviewText =
        ChatSubjectCodec.collapsedEmailPreviewText(fullEmailPreviewText);
    final calendarAttachmentIds = attachmentIds.where(
      (id) =>
          state.fileMetadataById[id]?.hasDeclaredMimeType('text/calendar') ==
          true,
    );
    final deltaAccountId = messageModel.deltaAccountId;
    final hasMeetingCard =
        meetingEmail == null &&
        deltaAccountId != null &&
        calendarAttachmentIds.isNotEmpty &&
        context.select<MeetingBloc?, bool>(
          (bloc) => calendarAttachmentIds.any(
            (attachmentId) =>
                bloc?.state
                    .messagesForSource(
                      chatId: messageModel.chatId,
                      deltaAccountId: deltaAccountId,
                      messageId: messageModel.stanzaID,
                      attachmentId: attachmentId,
                    )
                    .isNotEmpty ==
                true,
          ),
        );
    final shouldCollapseEmailPreview =
        (_collapseLongEmailMessages || hasMeetingCard) &&
        isEmailMessage &&
        shouldRenderTextContent &&
        !showsAttachmentOnlySurface &&
        !isSingleSelection &&
        !quotedHistoryExpanded &&
        collapsedEmailPreviewText.isNotEmpty &&
        collapsedEmailPreviewText != fullEmailPreviewText;
    final shouldPreferRichEmailHtml =
        isEmailMessage &&
        emailDerivation != null &&
        HtmlContentCodec.shouldRenderRichEmailHtml(
          normalizedHtmlBody: normalizedHtmlBody,
          normalizedHtmlText: normalizedHtmlText,
          renderedText:
              timelineMessageItem.emailDisplayBody?.originalText ?? messageText,
          derivation: emailDerivation,
        );
    final hasEmailHtmlBody = isEmailMessage && normalizedHtmlBody != null;
    final hasRichEmailHtmlBody =
        hasEmailHtmlBody &&
        hasVisibleEmailHtmlContent &&
        shouldPreferRichEmailHtml;
    final defaultShowsInlineEmailHtmlBody =
        shouldRenderTextContent &&
        !showsAttachmentOnlySurface &&
        hasRichEmailHtmlBody;
    final shouldRenderInlineEmailHtmlBody =
        shouldRenderInlineEmailHtmlBodyForTesting(
          hasEmailHtmlBody: hasEmailHtmlBody,
          shouldRenderTextContent: shouldRenderTextContent,
          showsAttachmentOnlySurface: showsAttachmentOnlySurface,
          hasVisibleEmailHtmlContent: hasVisibleEmailHtmlContent,
          defaultShowsInlineEmailHtmlBody: defaultShowsInlineEmailHtmlBody,
          isSingleSelection: isSingleSelection,
          shouldRenderSelectedOriginalHtmlBody:
              shouldRenderSelectedOriginalEmailHtmlBody,
        );
    final autoLoadEmailImages =
        !messageModel.providerSpam &&
        state.chat?.allowsEmailRemoteImages(
              globalEnabled: context
                  .watch<SettingsCubit>()
                  .state
                  .autoLoadEmailImages,
            ) ==
            true;
    final usesInlineHtml =
        (!emailPlainTextBubbleExperiment || isSingleSelection) &&
        !shouldCollapseEmailPreview &&
        shouldRenderInlineEmailHtmlBody &&
        normalizedHtmlBody != null &&
        originalEmailContentKey != null;
    final showQuoteToggle =
        !usesInlineHtml &&
        groupedEmailBodyBlocks.isEmpty &&
        shouldRenderTextContent &&
        collapsibleBody?.needsPlainQuoteToggle == true;
    if (groupedEmailBodyBlocks.isNotEmpty) {
      _appendGroupedEmailBodyBubbleContent(
        sourceMessage: messageModel,
        meetingEmail: meetingEmail,
        context: context,
        isSelfBubble: isSelfBubble,
        isSingleSelection: isSingleSelection,
        autoLoadEmailImages: autoLoadEmailImages,
        timelineMessageId: messageModel.stanzaID,
        bubbleContentKey: bubbleContentKey,
        baseTextStyle: baseTextStyle,
        linkStyle: linkStyle,
        bubbleColor: bubbleColor,
        textColor: textColor,
        messageDetails: messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        bubbleTextChildren: bubbleTextChildren,
        emailBodyBlocks: groupedEmailBodyBlocks,
      );
    } else if (shouldCollapseEmailPreview) {
      _appendCollapsedEmailPreviewBubbleContent(
        context: context,
        collapsedEmailPreviewText: collapsedEmailPreviewText,
        quotedTextHtml: collapsibleBody?.quotedTextHtml,
        onViewFullEmail: hasMeetingCard
            ? () => _selectMessage(messageModel.stanzaID)
            : null,
        linkStyle: linkStyle,
        baseTextStyle: baseTextStyle,
        messageDetails: showQuoteToggle ? const [] : messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        bubbleTextChildren: bubbleTextChildren,
      );
    } else if (usesInlineHtml) {
      final inlineEmailDerivation = emailDerivation;
      if (inlineEmailDerivation != null) {
        _appendInlineEmailHtmlBubbleContent(
          context: context,
          isSelfBubble: isSelfBubble,
          isSingleSelection: isSingleSelection,
          autoLoadEmailImages: autoLoadEmailImages,
          sourceMessage: messageModel,
          rawHtmlBody: resolvedHtmlBody,
          normalizedHtmlBody:
              timelineMessageItem.emailDisplayBody?.selectedDisplayHtml ??
              normalizedHtmlBody,
          normalizedHtmlText: timelineMessageItem.emailDisplayBody == null
              ? visibleSanitizedHtmlText
              : displayMessageText,
          emailDerivation: inlineEmailDerivation,
          preparedHtmlBody:
              quotedPreparedHtml ??
              collapsibleBody?.preparedHtml ??
              inlineEmailDerivation.preparedFlutterHtml,
          collapseQuotes: quotedPreparedHtml != null,
          timelineMessageId: messageModel.stanzaID,
          sourceMessageId: messageModel.stanzaID,
          originalContentKey: originalEmailContentKey,
          bubbleContentKey: bubbleContentKey,
          baseTextStyle: baseTextStyle,
          linkStyle: linkStyle,
          bubbleColor: bubbleColor,
          textColor: textColor,
          messageDetails: showQuoteToggle ? const [] : messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          bubbleTextChildren: bubbleTextChildren,
        );
      }
    } else if (shouldRenderTextContent && !showsAttachmentOnlySurface) {
      _appendTextBodyBubbleContent(
        context: context,
        bubbleContentKey: bubbleContentKey,
        displayMessageText: textBubbleMessageText,
        trimmedDisplayMessageText: trimmedTextBubbleMessageText,
        quotedPreparedHtml: collapsibleBody?.quotedTextHtml,
        baseTextStyle: baseTextStyle,
        linkStyle: linkStyle,
        messageDetails: showQuoteToggle ? const [] : messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        bubbleTextChildren: bubbleTextChildren,
      );
    }
    if (showQuoteToggle) {
      bubbleTextChildren.add(
        EmailQuotedHistoryToggle(
          expanded: quotedHistoryExpanded,
          details: messageDetails,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          foregroundColor: linkStyle.color,
          onPressed: () => _toggleEmailQuotedHistory(messageModel.stanzaID),
        ),
      );
    }
    if (!timelineMessageItem.retracted &&
        timelineMessageItem.isEmailFullMessageLoading &&
        (bubbleTextChildren.isNotEmpty || !showsAttachmentOnlySurface)) {
      if (bubbleTextChildren.isNotEmpty) {
        bubbleTextChildren.add(SizedBox(height: context.spacing.xs));
      }
      bubbleTextChildren.add(AxiProgressIndicator(color: textColor));
    }
    if (timelineMessageItem.retracted) {
      bubbleTextChildren.add(
        Text(context.l10n.chatMessageRetracted, style: extraStyle),
      );
    } else if (timelineMessageItem.edited) {
      bubbleTextChildren.add(
        Text(context.l10n.chatMessageEdited, style: extraStyle),
      );
    }
    return showsAttachmentOnlySurface && groupedEmailBodyBlocks.isEmpty;
  }

  ({
    String detailId,
    TextStyle extraStyle,
    bool self,
    double bubbleMaxWidth,
    bool isError,
    Color bubbleColor,
    Color borderColor,
    Color textColor,
    TextStyle baseTextStyle,
    TextStyle linkStyle,
    bool isEmailMessage,
    String messageText,
    TextStyle surfaceDetailStyle,
    List<InlineSpan> messageDetails,
    Map<int, double> detailOpticalOffsetFactors,
    List<InlineSpan> surfaceDetails,
  })
  _resolveTimelineMessageViewData({
    required BuildContext context,
    required ChatTimelineMessageItem timelineMessageItem,
    required bool isPinned,
    required bool isImportant,
    required double inboundMessageRowMaxWidth,
    required double outboundMessageRowMaxWidth,
    required double messageFontSize,
  }) {
    final colors = context.colorScheme;
    final chatTokens = context.chatTheme;
    final messageStatus = switch (timelineMessageItem.delivery) {
      ChatTimelineMessageDelivery.none => MessageStatus.none,
      ChatTimelineMessageDelivery.pending => MessageStatus.pending,
      ChatTimelineMessageDelivery.sent => MessageStatus.sent,
      ChatTimelineMessageDelivery.received => MessageStatus.received,
      ChatTimelineMessageDelivery.read => MessageStatus.read,
      ChatTimelineMessageDelivery.failed => MessageStatus.failed,
    };
    final detailId = timelineMessageItem.id;
    final self = timelineMessageItem.isSelf;
    final bubbleMaxWidth = self
        ? outboundMessageRowMaxWidth
        : inboundMessageRowMaxWidth;
    final isError = timelineMessageItem.messageModel.hasTimelineError;
    final extraStyle = context.designMode.isRefined
        ? self && !isError
              ? context.textTheme.messageAnnotationOnAccent
              : context.textTheme.messageAnnotation
        : context.textTheme.muted.copyWith(fontStyle: FontStyle.italic);
    final bubbleColor = isError && context.designMode.isRefined
        ? colors.card
        : isError
        ? colors.destructive
        : self
        ? colors.primary
        : colors.card;
    final borderColor = isError && context.designMode.isRefined
        ? colors.destructive
        : self || isError
        ? Colors.transparent
        : chatTokens.recvEdge;
    final textColor = isError && context.designMode.isRefined
        ? colors.foreground
        : isError
        ? colors.destructiveForeground
        : self
        ? colors.primaryForeground
        : colors.foreground;
    final selectionFontDelta =
        !_multiSelectActive && _selectedMessageId == detailId
        ? context.sizing.progressIndicatorStrokeWidth
        : 0.0;
    final baseTextStyle = context.textTheme.small.copyWith(
      color: textColor,
      fontSize: messageFontSize + selectionFontDelta,
      height: context.designMode.isRefined
          ? context.textTheme.body.height
          : 1.3,
    );
    final linkStyle = baseTextStyle.copyWith(
      color: self && !(isError && context.designMode.isRefined)
          ? colors.primaryForeground
          : colors.primary,
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );
    final isEmailMessage = timelineMessageItem.isEmailMessage;
    final transportIconData = isEmailMessage
        ? LucideIcons.mail
        : LucideIcons.messageCircle;
    final messageText = isEmailMessage
        ? timelineMessageItem.messageModel.emailBodyDisplayText(
            timelineMessageItem.renderedText,
          )
        : timelineMessageItem.renderedText;
    final detailStyle =
        (context.designMode.isRefined
                ? context.textTheme.metadata
                : context.textTheme.muted)
            .copyWith(
              color: textColor,
              height: context.designMode.isRefined
                  ? context.textTheme.metadata.height
                  : 1.0,
              textBaseline: TextBaseline.alphabetic,
            );
    final surfaceDetailStyle = detailStyle.copyWith(color: colors.foreground);

    TextSpan iconDetailSpan(
      IconData icon,
      Color color, {
      required TextStyle baseStyle,
      String? semanticsLabel,
    }) => TextSpan(
      text: String.fromCharCode(icon.codePoint),
      semanticsLabel: semanticsLabel ?? '',
      style: baseStyle.copyWith(
        color: color,
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
      ),
    );

    final timeLabel =
        '${timelineMessageItem.createdAt.hour.toString().padLeft(2, '0')}:'
        '${timelineMessageItem.createdAt.minute.toString().padLeft(2, '0')}';
    final time = TextSpan(text: timeLabel, style: detailStyle);
    final surfaceTime = TextSpan(text: timeLabel, style: surfaceDetailStyle);
    final statusIcon = messageStatus.icon;
    final status = iconDetailSpan(
      statusIcon,
      textColor,
      baseStyle: detailStyle,
    );
    final surfaceStatus = iconDetailSpan(
      statusIcon,
      colors.foreground,
      baseStyle: surfaceDetailStyle,
    );
    final transportDetail = iconDetailSpan(
      transportIconData,
      textColor,
      baseStyle: detailStyle,
    );
    final surfaceTransportDetail = iconDetailSpan(
      transportIconData,
      colors.foreground,
      baseStyle: surfaceDetailStyle,
    );
    final unexpectedPlaintext = context.select<ChatBloc, bool>(
      (bloc) =>
          bloc.state.isUnexpectedPlaintext(timelineMessageItem.messageModel),
    );
    final encryptionDetail =
        timelineMessageItem.messageModel.encryptionProtocol.isNotNone
        ? iconDetailSpan(LucideIcons.lock, textColor, baseStyle: detailStyle)
        : unexpectedPlaintext
        ? iconDetailSpan(
            LucideIcons.lockOpen,
            colors.destructive,
            baseStyle: detailStyle,
            semanticsLabel: context.l10n.chatMessageUnencrypted,
          )
        : null;
    final surfaceEncryptionDetail =
        timelineMessageItem.messageModel.encryptionProtocol.isNotNone
        ? iconDetailSpan(
            LucideIcons.lock,
            colors.foreground,
            baseStyle: surfaceDetailStyle,
          )
        : unexpectedPlaintext
        ? iconDetailSpan(
            LucideIcons.lockOpen,
            colors.destructive,
            baseStyle: surfaceDetailStyle,
            semanticsLabel: context.l10n.chatMessageUnencrypted,
          )
        : null;
    final trusted = timelineMessageItem.trusted;
    final verified = context.select<ChatBloc, bool>(
      (bloc) => bloc.state.isMessageVerified(timelineMessageItem.messageModel),
    );
    final verification = isEmailMessage
        ? (trusted == null
              ? null
              : iconDetailSpan(
                  trusted.toShieldIcon,
                  trusted ? axiGreen : colors.destructive,
                  baseStyle: detailStyle,
                ))
        : (verified
              ? iconDetailSpan(
                  LucideIcons.shieldCheck,
                  axiGreen,
                  baseStyle: detailStyle,
                )
              : null);
    final surfaceVerification = isEmailMessage
        ? (trusted == null
              ? null
              : iconDetailSpan(
                  trusted.toShieldIcon,
                  trusted ? axiGreen : colors.destructive,
                  baseStyle: surfaceDetailStyle,
                ))
        : (verified
              ? iconDetailSpan(
                  LucideIcons.shieldCheck,
                  axiGreen,
                  baseStyle: surfaceDetailStyle,
                )
              : null);
    final pinnedDetail = isPinned
        ? iconDetailSpan(LucideIcons.pin, textColor, baseStyle: detailStyle)
        : null;
    final importantDetail = isImportant
        ? iconDetailSpan(Icons.star_rounded, textColor, baseStyle: detailStyle)
        : null;
    final surfacePinnedDetail = isPinned
        ? iconDetailSpan(
            LucideIcons.pin,
            colors.foreground,
            baseStyle: surfaceDetailStyle,
          )
        : null;
    final surfaceImportantDetail = isImportant
        ? iconDetailSpan(
            Icons.star_rounded,
            colors.foreground,
            baseStyle: surfaceDetailStyle,
          )
        : null;
    final messageDetails = <InlineSpan>[
      time,
      transportDetail,
      ?encryptionDetail,
      ?pinnedDetail,
      ?importantDetail,
      ?verification,
      if (self) status,
    ];
    final detailOpticalOffsetFactors = isEmailMessage
        ? const <int, double>{0: -0.08, 1: 0.08}
        : const <int, double>{0: -0.08};
    final surfaceDetails = <InlineSpan>[
      surfaceTime,
      surfaceTransportDetail,
      ?surfaceEncryptionDetail,
      ?surfacePinnedDetail,
      ?surfaceImportantDetail,
      ?surfaceVerification,
      if (self) surfaceStatus,
    ];
    return (
      detailId: detailId,
      extraStyle: extraStyle,
      self: self,
      bubbleMaxWidth: bubbleMaxWidth,
      isError: isError,
      bubbleColor: bubbleColor,
      borderColor: borderColor,
      textColor: textColor,
      baseTextStyle: baseTextStyle,
      linkStyle: linkStyle,
      isEmailMessage: isEmailMessage,
      messageText: messageText,
      surfaceDetailStyle: surfaceDetailStyle,
      messageDetails: messageDetails,
      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
      surfaceDetails: surfaceDetails,
    );
  }

  ({
    List<ReactionPreview> reactions,
    List<chat_models.Chat> recipientCutoutParticipants,
    List<String> attachmentIds,
    bool canReact,
    bool requiresMucReference,
    bool loadingMucReference,
    bool isSingleSelection,
    bool isMultiSelection,
    bool isSelected,
    bool showCompactReactions,
    bool isInviteMessage,
    bool isInviteRevocationMessage,
    bool inviteRevoked,
    bool showRecipientCutout,
  })
  _resolveTimelineMessageInteractionData({
    required ChatState state,
    required ChatTimelineMessageItem timelineMessageItem,
    required Message messageModel,
    required bool isEmailChat,
    required bool isGroupChat,
    required String? selfXmppJid,
    required String? myOccupantJid,
  }) {
    final reactions = timelineMessageItem.reactions;
    final recipientCutoutParticipants = timelineMessageItem.shareParticipants;
    final attachmentIds = timelineMessageItem.attachmentIds;
    final chatDefaultTransport = isEmailChat
        ? MessageTransport.email
        : MessageTransport.xmpp;
    final messageUsesEmailBackedProtocol = messageModel.isEmailBacked;
    final canReact = messageModel.canSendXmppReaction(
      chatDefaultTransport: chatDefaultTransport,
    );
    final requiresMucReference = messageModel.awaitsMucReference(
      isGroupChat: isGroupChat,
      isEmailBacked: messageUsesEmailBackedProtocol,
    );
    final loadingMucReference = messageModel.waitsForOwnMucReference(
      isGroupChat: isGroupChat,
      isEmailBacked: messageUsesEmailBackedProtocol,
      selfJid: selfXmppJid,
      myOccupantJid: myOccupantJid,
    );
    final isSingleSelection =
        !_multiSelectActive && _selectedMessageId == messageModel.stanzaID;
    final isMultiSelection =
        _multiSelectActive &&
        _multiSelectedMessageIds.contains(messageModel.stanzaID);
    final isSelected = isSingleSelection || isMultiSelection;
    final showCompactReactions = reactions.isNotEmpty;
    final isInviteMessage = timelineMessageItem.isInvite;
    final isInviteRevocationMessage = timelineMessageItem.isInviteRevocation;
    final inviteRevoked = timelineMessageItem.inviteRevoked;
    final showRecipientCutout =
        !showCompactReactions &&
        isEmailChat &&
        recipientCutoutParticipants.length > 1;
    return (
      reactions: reactions,
      recipientCutoutParticipants: recipientCutoutParticipants,
      attachmentIds: attachmentIds,
      canReact: canReact,
      requiresMucReference: requiresMucReference,
      loadingMucReference: loadingMucReference,
      isSingleSelection: isSingleSelection,
      isMultiSelection: isMultiSelection,
      isSelected: isSelected,
      showCompactReactions: showCompactReactions,
      isInviteMessage: isInviteMessage,
      isInviteRevocationMessage: isInviteRevocationMessage,
      inviteRevoked: inviteRevoked,
      showRecipientCutout: showRecipientCutout,
    );
  }

  ({
    Object bubbleContentKey,
    List<Widget> bubbleTextChildren,
    List<Widget> bubbleExtraChildren,
  })
  _composeTimelineMessageBubbleContent({
    required BuildContext context,
    required ChatState state,
    required Object detailId,
    required ChatTimelineMessageItem timelineMessageItem,
    required Message messageModel,
    required String messageText,
    required bool self,
    required bool isError,
    required bool isInviteMessage,
    required bool isInviteRevocationMessage,
    required bool inviteRevoked,
    required bool isEmailMessage,
    required bool isEmailChat,
    required bool isSingleSelection,
    required bool isWelcomeChat,
    required bool attachmentsBlockedForChat,
    required bool showCompactReactions,
    required bool showRecipientCutout,
    required String? availabilityActorId,
    required Map<String, String> availabilityShareOwnersById,
    required CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
    required bool personalCalendarAvailable,
    required bool chatCalendarAvailable,
    required String? selfXmppJid,
    required Color bubbleColor,
    required Color textColor,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required TextStyle surfaceDetailStyle,
    required TextStyle extraStyle,
    required List<InlineSpan> messageDetails,
    required List<InlineSpan> surfaceDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<String> attachmentIds,
    required bool chainsFromPreviousMessage,
    required bool chainsIntoNextMessage,
  }) {
    final alignRight = context
        .watch<SettingsCubit>()
        .state
        .messageAlignment
        .alignsRight(isSelf: self);
    final bubbleContentKey = detailId;
    final bubbleTextChildren = <Widget>[];
    final bubbleExtraChildren = <Widget>[];
    var extraItemCount = 0;
    var extraGapCount = 0;
    final extraSpacing = context.spacing.xs;

    void addExtra(
      Widget child, {
      required ShapeBorder shape,
      double? spacing,
      Key? key,
    }) {
      final extraGap = spacing ?? extraSpacing;
      final extraKey =
          key ?? ValueKey('$bubbleContentKey-extra-item-$extraItemCount');
      extraItemCount += 1;
      final extraChild = _MessageExtraItem(
        key: extraKey,
        shape: shape,
        onLongPress: null,
        onSecondaryTapUp: null,
        child: child,
      );
      if (bubbleExtraChildren.isNotEmpty) {
        final gapKey = ValueKey('$bubbleContentKey-extra-gap-$extraGapCount');
        extraGapCount += 1;
        bubbleExtraChildren
          ..add(_MessageExtraGap(key: gapKey, height: extraGap))
          ..add(extraChild);
        return;
      }
      if (bubbleTextChildren.isNotEmpty && extraGap > 0) {
        final gapKey = ValueKey('$bubbleContentKey-extra-gap-$extraGapCount');
        extraGapCount += 1;
        bubbleExtraChildren.add(
          _MessageExtraGap(key: gapKey, height: extraGap),
        );
      }
      bubbleExtraChildren.add(extraChild);
    }

    final meetingEmail = timelineMessageItem.meetingEmail;
    final meetingNote = _generatedMeetingTimelineNote(
      context,
      timelineMessageItem,
    );
    var attachmentOwnsDetails = false;
    if (meetingEmail == null && messageModel.error.isNotNone) {
      final l10n = context.l10n;
      final deliveryExplanation =
          self &&
              timelineMessageItem.delivery == ChatTimelineMessageDelivery.failed
          ? _deliveryFailureExplanation(
              messageModel,
              chat: state.chat,
              isEmail: isEmailMessage,
              endpoint: context.watch<SettingsCubit>().state.endpointConfig,
              l10n: l10n,
            )
          : null;
      final String errorText;
      if (deliveryExplanation == null) {
        errorText = messageText;
      } else {
        final label = isEmailMessage
            ? l10n.chatEmailDeliveryFailed
            : l10n.chatXmppDeliveryFailed;
        final body = messageModel.readableText;
        errorText = body.isEmpty
            ? label
            : l10n.chatMessageErrorWithBody(label, body);
      }
      _appendErrorBubbleContent(
        context: context,
        showErrorLabel: isError && deliveryExplanation == null,
        bubbleContentKey: bubbleContentKey,
        messageText: errorText,
        textColor: textColor,
        baseTextStyle: baseTextStyle,
        linkStyle: linkStyle,
        messageDetails: messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        bubbleTextChildren: bubbleTextChildren,
      );
      final explanation =
          deliveryExplanation ??
          (isEmailMessage
              ? null
              : messageModel.error.encryptionExplanation(l10n));
      if (explanation != null) {
        bubbleTextChildren.add(
          _ChatMessageExplanation(
            key: ValueKey((
              messageModel.chatId,
              messageModel.stanzaID,
              messageModel.error,
            )),
            explanation: explanation,
            foregroundColor: textColor,
          ),
        );
      }
      if (!widget.readOnly &&
          !isEmailMessage &&
          (state.canRepairMessageEncryption(messageModel) ||
              state.canRetryFailedEncryptionMessage(messageModel))) {
        bubbleTextChildren.add(_ChatEncryptionRecovery(message: messageModel));
      }
    } else if (meetingEmail == null &&
        (isInviteMessage || isInviteRevocationMessage)) {
      _appendInviteBubbleContent(
        context: context,
        timelineMessageItem: timelineMessageItem,
        alignRight: alignRight,
        messageModel: messageModel,
        selfXmppJid: selfXmppJid,
        bubbleContentKey: bubbleContentKey,
        baseTextStyle: baseTextStyle,
        messageDetails: messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        bubbleTextChildren: bubbleTextChildren,
        addExtra: addExtra,
      );
    } else {
      attachmentOwnsDetails = _appendRegularTimelineMessageBubbleContent(
        context: context,
        state: state,
        timelineMessageItem: timelineMessageItem,
        isSelfBubble: self,
        isEmailMessage: isEmailMessage,
        isSingleSelection: isSingleSelection,
        isWelcomeChat: isWelcomeChat,
        availabilityActorId: availabilityActorId,
        availabilityShareOwnersById: availabilityShareOwnersById,
        availabilityCoordinator: availabilityCoordinator,
        normalizedXmppSelfJid: normalizedXmppSelfJid,
        normalizedEmailSelfJid: normalizedEmailSelfJid,
        personalCalendarAvailable: personalCalendarAvailable,
        chatCalendarAvailable: chatCalendarAvailable,
        meetingActionsEnabled: !widget.readOnly,
        bubbleContentKey: bubbleContentKey,
        bubbleColor: bubbleColor,
        textColor: textColor,
        baseTextStyle: baseTextStyle,
        linkStyle: linkStyle,
        surfaceDetailStyle: surfaceDetailStyle,
        extraStyle: extraStyle,
        messageDetails: meetingEmail == null ? messageDetails : const [],
        surfaceDetails: surfaceDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        addExtra: addExtra,
        attachmentIds: attachmentIds,
        bubbleTextChildren: bubbleTextChildren,
        meetingNote: meetingNote,
      );
    }

    final hasBubbleText = bubbleTextChildren.isNotEmpty;
    if (meetingEmail != null) {
      final shape = _attachmentSurfaceShape(
        context: context,
        alignRight: alignRight,
        chainedPrevious: hasBubbleText || chainsFromPreviousMessage,
        chainedNext: attachmentIds.isNotEmpty || chainsIntoNextMessage,
      );
      for (final attachmentId in meetingEmail.calendarAttachmentIds) {
        final source = meetingEmail.attachmentSources[attachmentId]!;
        final card = MeetingSourceMessageCard(
          chatId: source.chatId,
          deltaAccountId: source.requiredDeltaAccountId,
          sourceMessageId: source.stanzaID,
          attachmentId: attachmentId,
          fallback: const SizedBox.shrink(),
          actionsEnabled: !widget.readOnly,
          sourceText: hasBubbleText ? meetingNote ?? messageText : '',
          onOpen: (meeting) => showMeetingDetailsPage(
            context,
            meeting: meeting,
            openedFromChat: true,
          ),
          messageFooter: attachmentId == meetingEmail.calendarAttachmentIds.last
              ? _MeetingTimelineFooter(
                  email: meetingEmail,
                  details: surfaceDetails,
                  detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                )
              : null,
        );
        addExtra(
          meetingEmail.calendarAttachmentIds.any(
                (otherId) =>
                    otherId != attachmentId &&
                    meetingEmail.attachmentSources[otherId]?.stanzaID ==
                        source.stanzaID,
              )
              ? card
              : _MessageBubbleRegion(
                  messageId: source.stanzaID,
                  registry: _meetingCardAnchorRegistry,
                  child: card,
                ),
          shape: shape,
        );
      }
    }
    if (attachmentIds.isNotEmpty) {
      final hasBubbleAnchor =
          meetingEmail != null ||
          hasBubbleText ||
          showCompactReactions ||
          showRecipientCutout;
      _appendAttachmentBubbleExtras(
        context: context,
        attachmentIds: attachmentIds,
        hasBubbleAnchor: hasBubbleAnchor,
        chainsFromPreviousMessage: chainsFromPreviousMessage,
        chainsIntoNextMessage: chainsIntoNextMessage,
        isSelfBubble: self,
        alignRight: alignRight,
        isEmailChat: isEmailChat,
        attachmentsBlockedForChat: attachmentsBlockedForChat,
        renderedMeetingAttachmentId:
            meetingEmail == null &&
                (timelineMessageItem.calendarTaskIcs != null ||
                    timelineMessageItem.calendarFragment != null)
            ? messageModel.fileMetadataID
            : null,
        sourceText:
            (isEmailMessage
                    ? messageModel.emailBodyDisplayText(messageText)
                    : messageText)
                .trim(),
        messageModel: messageModel,
        state: state,
        bubbleContentKey: bubbleContentKey,
        surfaceDetails: meetingEmail == null && attachmentOwnsDetails
            ? surfaceDetails
            : const [],
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        addExtra: addExtra,
        attachmentSources: meetingEmail?.attachmentSources,
      );
    }

    return (
      bubbleContentKey: bubbleContentKey,
      bubbleTextChildren: bubbleTextChildren,
      bubbleExtraChildren: bubbleExtraChildren,
    );
  }

  String? _resolvedDirectChatDisplayName({
    required chat_models.Chat? chat,
    required ChatsState? chatsState,
  }) {
    final currentDisplayName = chat?.localizedDisplayName(context.l10n).trim();
    if (currentDisplayName != null && currentDisplayName.isNotEmpty) {
      return currentDisplayName;
    }
    final chatId = chat?.chatId ?? chatsState?.openJid;
    if (chatId == null || chatId.isEmpty) {
      return null;
    }
    for (final item in chatsState?.items ?? const <chat_models.Chat>[]) {
      if (item.chatId != chatId) {
        continue;
      }
      final displayName = item.localizedDisplayName(context.l10n).trim();
      if (displayName.isNotEmpty) {
        return displayName;
      }
    }
    return null;
  }

  void _toggleSettingsPanel() {
    if (!mounted) return;
    if (_chatRoute.isSettings) {
      _setChatRoute(ChatRouteIndex.main);
      return;
    }
    _setChatRoute(ChatRouteIndex.settings);
  }

  void _handleReplyRequested(Message message, {bool replyAll = false}) {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null ||
        _timelineItemForMessage(message) == null &&
            chat.chatId != message.chatId) {
      return;
    }
    unawaited(
      _openIndependentDraft(
        () => _openReplyDraft(message, chat: chat, replyAll: replyAll),
      ),
    );
  }

  Future<void> _openIndependentDraft(Future<void> Function() open) async {
    if (_openingMessageDraft != null) return;
    final operation = open();
    setState(() {
      _openingMessageDraft = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _openingMessageDraft = null);
    }
  }

  Future<void> _continueFromLinkedChat(String chatId) {
    final pending = _principalContinuation;
    if (pending != null) return pending;
    if (_inlineSendOperation != null ||
        context.read<ChatBloc>().state.composerSendStatus.isLoading) {
      return Future<void>.value();
    }
    final operation = _performPrincipalContinuation(chatId);
    setState(() {
      _principalContinuation = operation;
    });
    return operation.whenComplete(() {
      if (mounted && identical(_principalContinuation, operation)) {
        setState(() => _principalContinuation = null);
      }
    });
  }

  Future<void> _performPrincipalContinuation(String chatId) async {
    final locate = context.read;
    ComposerHandoff? handoff;
    try {
      final principalChatId = await locate<ChatsCubit>().ensurePrincipalChatFor(
        chatId,
      );
      if (!mounted || locate<ChatBloc>().state.chat?.chatId != chatId) return;
      final recipients = _recipients.includedRecipients.toList(growable: false);
      if (_pendingAttachments.isNotEmpty ||
          (recipients.isNotEmpty &&
              (recipients.length != 1 ||
                  !recipients.single.target.matchesChatId(chatId)))) {
        if (!await _handleInlineComposerCloseRequest(
          locate<ChatBloc>().state,
        )) {
          return;
        }
        if (!mounted) return;
      }
      final quotedMessage = _quotedDraft;
      var body = _normalizedInlineDraftBody(
        text: _inlineComposerController.text,
        chatState: locate<ChatBloc>().state,
      );
      if (quotedMessage != null && !quotedMessage.isEmailBacked) {
        final quoteBody = quotedMessage.body;
        if (quoteBody != null && quoteBody.isNotEmpty) {
          body = '> ${quoteBody.replaceAll('\n', '\n> ')}\n\n$body';
        }
      }
      handoff = locate<ComposerHandoffQueue>().enqueue(
        chatId: principalChatId,
        body: body,
        subject: _inlineComposerController.subject,
        attachments: const <Attachment>[],
        quotedMessage: quotedMessage?.isEmailBacked == true
            ? quotedMessage
            : null,
      );
      await locate<ChatsCubit>().openChat(
        jid: principalChatId,
        route: ChatRouteIndex.main,
      );
    } on XmppException catch (error) {
      if (error is! XmppMessageException &&
          error is! XmppAbortedException &&
          error is! XmppDisconnectedException) {
        rethrow;
      }
      if (!mounted) return;
      if (handoff != null &&
          locate<ChatsCubit>().state.openJid != handoff.chatId) {
        locate<ComposerHandoffQueue>().take(handoff);
      }
      _showSnackbar(context.l10n.chatLinkedContinueFailed);
    }
  }

  bool Function() _draftLaunchSurface() {
    final route = ModalRoute.of(context);
    final windows = context.read<ComposeWindowCubit?>();
    int? activeSession() => windows?.state.windows
        .where((entry) => !entry.isMinimized)
        .lastOrNull
        ?.session;
    final session = activeSession();
    return () =>
        widget.active &&
        route?.isCurrent != false &&
        activeSession() == session;
  }

  Future<void> _openReplyDraft(
    Message message, {
    required chat_models.Chat chat,
    required bool replyAll,
  }) async {
    final locate = context.read;
    final sourceItemKey = _timelineItemForMessage(message)?.id;
    final surface = _draftLaunchSurface();
    bool isCurrent() =>
        widget.active &&
        locate<ChatBloc>().state.chat?.chatId == chat.chatId &&
        locate<ChatBloc>().state.chat?.accountJid == chat.accountJid;
    try {
      final quoted = await locate<ChatBloc>()
          .resolveReplyTargetForMessageAsync(message)
          .timeout(const Duration(seconds: 15));
      if (!mounted || !surface() || !isCurrent()) return;
      if (chat.isXmppRoom) {
        if (quoted.chatId != chat.chatId ||
            quoted.retracted ||
            chat.isDetachedArchive ||
            DraftQuoteTarget.fromMessage(message: quoted, owningChat: chat) ==
                null) {
          throw const FormatException('Reply source is unavailable.');
        }
        if (widget.readOnly || replyAll || !_roomReplyEnabled) {
          return;
        }
        if (!_chatRoute.isMain) _returnToMainRoute();
        if (_multiSelectActive) _clearMultiSelection();
      } else {
        final seed = await prepareMessageReplyDraft(
          context,
          message: quoted,
          chat: chat,
          replyAll: replyAll,
        );
        if (!mounted || !surface() || !isCurrent()) return;
        if (replyAll ||
            _inlineComposerEditingLocked ||
            _inlineSendDispatching ||
            widget.readOnly ||
            !_chatRoute.isMain ||
            !_inlineComposerController.hasEditableField ||
            _multiSelectActive ||
            _hasRecipientInput ||
            _composerEditRequest != null ||
            !seed.matchesReplyRecipients(chat, _recipients)) {
          openComposeDraft(
            context,
            seed: seed,
            onReturnToSource: sourceItemKey == null
                ? null
                : () async =>
                      mounted &&
                      isCurrent() &&
                      await _returnToHistoryItem(sourceItemKey),
          );
          return;
        }
      }
      setState(() {
        _quotedDraft = quoted;
        _editSource = null;
        _replySource = sourceItemKey == null
            ? null
            : (chatId: chat.chatId, itemKey: sourceItemKey);
        _clearInlineRetryTransportOverride();
      });
      _inlineComposerController.requestTextFocus();
    } on Exception catch (error) {
      if (error is! FormatException &&
          error is! TimeoutException &&
          error is! EmailServiceException &&
          error is! XmppException) {
        rethrow;
      }
      if (mounted && surface() && isCurrent()) {
        FeedbackSystem.showError(
          context,
          message.isEmailBacked
              ? context.l10n.chatReplyAllUnavailable
              : context.l10n.chatComposerDraftRecipientsUnavailable,
        );
      }
    }
  }

  void _clearQuotedDraft() {
    _quotedDraft = null;
    if (_transportBeforeReplyHandoff case final transport?) {
      _transportBeforeReplyHandoff = null;
      _replacePinnedTarget(
        Contact.chat(chat: _chatAtOpen, transport: transport),
      );
    }
    _replySource = null;
    _composerEditRequest = null;
    _clearInlineRetryTransportOverride();
  }

  void _handleTimelineBubbleTap(Message message) {
    if (widget.readOnly) return;
    if (_inlineComposerController.hasInputFocus) {
      _inlineComposerController.unfocus();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _recordAndArmWebViewAutoScrollTarget(
      message.stanzaID,
      previousMessageId: _selectedMessageId,
    );
    _logTappedMessageHtml(message);
    unawaited(_toggleMessageSelection(message));
  }

  ChatTimelineMessageItem? _timelineItemForMessage(Message message) {
    for (final item in _cachedTimelineItems) {
      if (item is ChatTimelineMessageItem &&
          item.messageModel.chatId == message.chatId &&
          item.messageModel.stanzaID == message.stanzaID) {
        return item;
      }
    }
    return null;
  }

  void _logTappedMessageHtml(Message message) {
    if (!kDebugMode && !emailHtmlTapLoggingEnabled) {
      return;
    }
    final locate = context.read;
    final chatState = locate<ChatBloc>().state;
    final timelineItem = _timelineItemForMessage(message);
    final stages = <String, String?>{};
    final baseFontSize =
        context.textTheme.small.fontSize ?? context.sizing.menuItemIconSize;
    final themeStyle = buildEmailWebViewThemeStyle(
      brightness: context.brightness,
      backgroundColor: context.colorScheme.card,
      baseFontSize: baseFontSize,
    );

    void addStages({
      required String prefix,
      required String? html,
      required bool shouldLoadImages,
    }) {
      final normalizedHtml = HtmlContentCodec.normalizeHtml(html);
      if (normalizedHtml == null) {
        return;
      }
      final emailDerivation = emailHtmlDerivationForBody(
        normalizedHtml,
        deriveIfMissing: false,
      );
      stages['$prefix.raw'] = html;
      stages['$prefix.normalized'] = normalizedHtml;
      stages['$prefix.prepared-flutter-html'] =
          emailDerivation?.preparedFlutterHtml;
      try {
        stages['$prefix.webview-prepared-shell'] = buildEmailHtmlDataForWebView(
          html: normalizedHtml,
          allowRemoteImages: shouldLoadImages,
          themeStyle: themeStyle,
          contentMode: EmailHtmlContentMode.safe,
        );
      } on Exception catch (error) {
        stages['$prefix.webview-prepared-shell'] =
            '<webview-prep-failed type=${error.runtimeType}>';
      }
    }

    final resolvedHtmlBody =
        timelineItem?.resolvedHtmlBody ??
        resolvedEmailHtmlBodyForMessage(
          message: message,
          emailFullHtmlByDeltaId: chatState.emailFullHtmlByDeltaId,
          deriveHtmlIfMissing: false,
        );
    final messageDatabaseId = message.stanzaID;
    addStages(
      prefix: 'message',
      html: resolvedHtmlBody,
      shouldLoadImages: _loadedEmailImageMessageIds.contains(messageDatabaseId),
    );
    for (final block in timelineItem?.emailBodyBlocks ?? const []) {
      addStages(
        prefix: 'email-block-${block.sourceMessageId}',
        html: block.resolvedHtmlBody,
        shouldLoadImages: _loadedEmailImageMessageIds.contains(
          block.sourceMessageId,
        ),
      );
    }
    if (stages.isEmpty) {
      return;
    }
    logEmailHtmlStages(
      contentKey: (
        source: 'bubble-tap',
        messageId: message.stanzaID,
        deltaMsgId: message.deltaMsgId,
      ),
      stages: stages,
      dedupe: false,
      force: true,
    );
  }

  void _handleMessageResendRequested(
    Message message, {
    required chat_models.Chat? chat,
  }) {
    if (chat == null) {
      return;
    }
    context.read<ChatBloc>().add(ChatMessageResendRequested(message: message));
  }

  Future<void> _handleAddToFolderRequested(
    Message message, {
    required chat_models.Chat? chat,
  }) async {
    if (chat == null) {
      return;
    }
    await showAddToFolderSheet(context, message: message, chat: chat);
  }

  void _handlePinToggleRequested(
    Message message, {
    required bool pin,
    required chat_models.Chat? chat,
    required RoomState? roomState,
  }) {
    if (chat == null) {
      return;
    }
    context.read<ChatBloc>().add(
      ChatMessagePinRequested(
        message: message,
        pin: pin,
        chat: chat,
        roomState: roomState,
      ),
    );
  }

  Future<void> _handleInviteRevocationRequested(Message message) async {
    if (!widget.active || ModalRoute.of(context)?.isCurrent != true) return;
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null || message.chatId != chat.chatId) return;
    final data = message.pseudoMessageData;
    final rawRoom = data?['roomJid'];
    final rawInvitee = data?['invitee'];
    final token = data?['token'];
    final roomJid = rawRoom is String ? validatedMucRoomAddress(rawRoom) : null;
    final invitee = rawInvitee is String
        ? validatedBareAddress(rawInvitee)
        : null;
    if (roomJid == null ||
        invitee == null ||
        token is! String ||
        token.trim().isEmpty) {
      _showSnackbar(context.l10n.chatInviteRevokeFailed);
      return;
    }
    final rawRoomName = data?['roomName'];
    final roomName = rawRoomName is String && rawRoomName.trim().isNotEmpty
        ? rawRoomName.trim()
        : context.l10n.chatInviteRoomFallbackLabel;
    await showFadeScaleDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RoomInviteDialog.revoke(
        roomName: roomName,
        invitee: invitee,
        onRevoke: () {
          if (!mounted ||
              !widget.active ||
              context.read<ChatBloc>().state.chat?.chatId != message.chatId) {
            return Future<bool>.value(false);
          }
          final completer = Completer<bool>();
          context.read<ChatBloc>().add(
            ChatInviteRevocationRequested(
              message: message,
              completer: completer,
            ),
          );
          return completer.future;
        },
      ),
    );
  }

  void _setViewFilter(MessageTimelineFilter filter) {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null) {
      return;
    }
    context.read<ChatBloc>().add(
      ChatViewFilterChanged(filter: filter, chatId: chat.chatId),
    );
  }

  void _setNotificationBehavior(ChatNotificationBehavior? behavior) {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null) {
      return;
    }
    context.read<ChatBloc>().add(
      ChatNotificationBehaviorChanged(chat: chat, behavior: behavior),
    );
  }

  Future<void> _showMembers({bool refreshMembership = true}) async {
    final locate = context.read;
    final chatId = locate<ChatBloc>().state.chat?.chatId;
    if (chatId == null) return;
    if (refreshMembership) {
      locate<ChatBloc>().add(const ChatRoomMembersOpened());
    }
    final navigator = Navigator.of(context);
    final sizing = context.sizing;
    final colors = context.colorScheme;
    final motion = context.motion;
    final scrimBase = context.brightness == Brightness.dark
        ? colors.background
        : colors.foreground;
    final shadThemeData = ShadTheme.of(context);
    final scrimColor = scrimBase.withValues(
      alpha: motion.tapFocusAlpha + motion.tapHoverAlpha,
    );
    await showGeneralDialog(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: context.l10n.chatRoomMembers,
      barrierColor: scrimColor,
      transitionDuration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      pageBuilder: (context, animation, secondaryAnimation) {
        return ShadTheme(
          data: shadThemeData,
          child: SafeArea(
            child: Align(
              alignment: Alignment.centerRight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (!mounted) {
                    return AxiModalFocusScope(
                      semanticsLabel: context.l10n.chatRoomMembers,
                      child: AxiDialog(
                        title: Text(context.l10n.chatRoomMembers),
                        child: AxiErrorText(
                          context.l10n.messageErrorServiceUnavailable,
                        ),
                      ),
                    );
                  }
                  final drawerWidth = math.min(
                    constraints.maxWidth,
                    sizing.dialogMaxWidth,
                  );
                  return SizedBox(
                    width: drawerWidth,
                    height: constraints.maxHeight,
                    child: MultiBlocProvider(
                      providers: [
                        BlocProvider.value(value: locate<ChatBloc>()),
                        BlocProvider.value(value: locate<ChatsCubit>()),
                        BlocProvider.value(value: locate<RosterCubit>()),
                        BlocProvider.value(value: locate<ProfileCubit>()),
                        BlocProvider.value(value: locate<SettingsCubit>()),
                      ],
                      child: RepositoryProvider<XmppService>.value(
                        value: locate<XmppService>(),
                        child: AxiModalFocusScope(
                          semanticsLabel: context.l10n.chatRoomMembers,
                          child: KeyboardPopScope(
                            child: Builder(
                              builder: (context) => _RoomMembersDrawerContent(
                                chatId: chatId,
                                onInvite: (jid) {
                                  if (!mounted || !context.mounted) {
                                    return Future<ChatMessageKey?>.value(
                                      ChatMessageKey.chatInviteSendFailed,
                                    );
                                  }
                                  final locate = context.read;
                                  final chatState = locate<ChatBloc>().state;
                                  final chat = chatState.chat;
                                  if (chat == null || chat.chatId != chatId) {
                                    return Future<ChatMessageKey?>.value(
                                      ChatMessageKey.chatInviteSendFailed,
                                    );
                                  }
                                  final completer =
                                      Completer<ChatMessageKey?>();
                                  locate<ChatBloc>().add(
                                    ChatInviteRequested(
                                      jid,
                                      chat: chat,
                                      roomState: chatState.roomState,
                                      completer: completer,
                                    ),
                                  );
                                  return completer.future;
                                },
                                onAction: (occupantId, action, actionLabel) {
                                  if (!mounted || !context.mounted) {
                                    return Future<ChatMessageKey?>.value(
                                      ChatMessageKey.chatModerationFailed,
                                    );
                                  }
                                  final locate = context.read;
                                  final chatState = locate<ChatBloc>().state;
                                  final chat = chatState.chat;
                                  if (chat == null || chat.chatId != chatId) {
                                    return Future<ChatMessageKey?>.value(
                                      ChatMessageKey.chatModerationFailed,
                                    );
                                  }
                                  final completer =
                                      Completer<ChatMessageKey?>();
                                  locate<ChatBloc>().add(
                                    ChatModerationActionRequested(
                                      occupantId: occupantId,
                                      action: action,
                                      actionLabel: actionLabel,
                                      chat: chat,
                                      roomState: chatState.roomState,
                                      completer: completer,
                                    ),
                                  );
                                  return completer.future;
                                },
                                onOpenDirectChat: (jid) async {
                                  if (!mounted || !context.mounted) {
                                    return false;
                                  }
                                  final locate = context.read;
                                  final normalizedJid = jid.trim();
                                  var opened = false;
                                  try {
                                    await locate<ChatsCubit>().openChat(
                                      jid: jid,
                                    );
                                    opened = true;
                                  } on XmppException {
                                    if (!context.mounted) return false;
                                    opened =
                                        locate<ChatsCubit>().state.openJid
                                            ?.trim() ==
                                        normalizedJid;
                                  }
                                  if (!opened) {
                                    return false;
                                  }
                                  if (!context.mounted ||
                                      ModalRoute.of(context)?.isCurrent !=
                                          true) {
                                    return true;
                                  }
                                  navigator.pop();
                                  return true;
                                },
                                onChangeNickname: (nick) {
                                  if (!mounted || !context.mounted) {
                                    return Future<ChatMessageKey?>.value(
                                      ChatMessageKey.chatNicknameUpdateFailed,
                                    );
                                  }
                                  final locate = context.read;
                                  final chatState = locate<ChatBloc>().state;
                                  final chat = chatState.chat;
                                  if (chat == null || chat.chatId != chatId) {
                                    return Future.value(
                                      ChatMessageKey.chatNicknameUpdateFailed,
                                    );
                                  }
                                  final completer =
                                      Completer<ChatMessageKey?>();
                                  locate<ChatBloc>().add(
                                    ChatNicknameChangeRequested(
                                      chatId: chat.chatId,
                                      nickname: nick,
                                      completer: completer,
                                    ),
                                  );
                                  return completer.future;
                                },
                                onLeaveRoom: () async {
                                  if (!mounted || !context.mounted) {
                                    throw XmppMessageException();
                                  }
                                  final drawerLocate = context.read;
                                  final chatState =
                                      drawerLocate<ChatBloc>().state;
                                  final chat = chatState.chat;
                                  if (chat == null || chat.chatId != chatId) {
                                    throw XmppMessageException();
                                  }
                                  final completer = Completer<void>();
                                  drawerLocate<ChatBloc>().add(
                                    ChatLeaveRoomRequested(
                                      chatId: chat.chatId,
                                      completer: completer,
                                    ),
                                  );
                                  await completer.future;
                                  if (!context.mounted ||
                                      ModalRoute.of(context)?.isCurrent !=
                                          true) {
                                    return;
                                  }
                                  navigator.pop();
                                  if (mounted &&
                                      locate<ChatsCubit>().state.openJid ==
                                          chat.chatId) {
                                    await locate<ChatsCubit>().popChat();
                                  }
                                },
                                onDestroyRoom: () async {
                                  if (!mounted || !context.mounted) {
                                    throw XmppMessageException();
                                  }
                                  final drawerLocate = context.read;
                                  final chatState =
                                      drawerLocate<ChatBloc>().state;
                                  final chat = chatState.chat;
                                  if (chat == null || chat.chatId != chatId) {
                                    throw XmppMessageException();
                                  }
                                  final completer = Completer<void>();
                                  drawerLocate<ChatBloc>().add(
                                    ChatDestroyRoomRequested(
                                      chatId: chat.chatId,
                                      completer: completer,
                                    ),
                                  );
                                  await completer.future;
                                  if (!context.mounted ||
                                      ModalRoute.of(context)?.isCurrent !=
                                          true) {
                                    return;
                                  }
                                  navigator.pop();
                                  if (mounted &&
                                      locate<ChatsCubit>().state.openJid ==
                                          chat.chatId) {
                                    await locate<ChatsCubit>().popChat();
                                  }
                                },
                                onClose: navigator.pop,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  Future<void> _promptContactRename() async {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null || chat.type != ChatType.chat) {
      return;
    }
    final l10n = context.l10n;
    await showContactRenameDialog(
      synced: chat.rosterContact != null,
      context: context,
      initialValue: chat.localizedDisplayName(l10n),
      onSave: (value) async {
        if (!mounted ||
            context.read<ChatBloc>().state.chat?.chatId != chat.chatId) {
          return false;
        }
        final completer = Completer<bool>();
        context.read<ChatBloc>().add(
          ChatContactRenameRequested(
            value,
            chat: chat,
            successMessage: l10n.chatContactRenameSuccess,
            failureMessage: l10n.chatContactRenameFailure,
            completer: completer,
          ),
        );
        return completer.future;
      },
    );
  }

  void _handleSubjectChanged(String text) {
    if (_subjectChangeSuppressed) {
      return;
    }
    if (_lastSubjectValue == text) {
      return;
    }
    _lastSubjectValue = text;
    _composerEditRequest = null;
    _clearInlineComposerError();
    if (mounted) {
      setState(_clearInlineRetryTransportOverride);
    }
  }

  void _hydrateAnimatedMessages(List<Message> messages) {
    _animatedMessageIds
      ..clear()
      ..addAll(
        messages
            .map((message) => message.stanzaID.trim())
            .where((id) => id.isNotEmpty),
      );
    _hydratedAnimatedMessages = true;
  }

  bool _shouldAnimateMessage(Message message) {
    if (!_hydratedAnimatedMessages) {
      return false;
    }
    final messageId = message.stanzaID.trim();
    if (messageId.isEmpty) {
      return false;
    }
    if (_animatedMessageIds.contains(messageId)) {
      return false;
    }
    _animatedMessageIds.add(messageId);
    return true;
  }

  void _ensureRecipientBarHeightCleared() {}

  FileMetadataData? _metadataFor({
    required ChatState state,
    required String metadataId,
  }) {
    return state.fileMetadataById[metadataId];
  }

  bool _metadataPending({
    required ChatState state,
    required String metadataId,
  }) {
    return !state.fileMetadataById.containsKey(metadataId);
  }

  bool _hasEmailRecipient(List<ComposerRecipient> recipients) =>
      recipients.hasEmailComposeHint;

  bool _isEmailComposerActive({
    required ChatState chatState,
    required Message? quotedMessage,
    List<ComposerRecipient>? recipients,
  }) {
    return _hasEmailRecipient(recipients ?? _recipients);
  }

  int _emailRecipientCountForSend({
    required ChatState chatState,
    required chat_models.Chat chat,
    required List<ComposerRecipient> recipients,
    required Message? quotedMessage,
  }) {
    return recipients.includedRecipients.emailRecipients.length;
  }

  String _emailComposerWatermarkLabel() {
    return context.l10n.chatComposerEmailWatermark;
  }

  String _emailComposerWatermarkSuffix() {
    return '\n${_emailComposerWatermarkLabel()}';
  }

  String _legacyEmailComposerWatermarkSuffix() {
    return '\n\n${_emailComposerWatermarkLabel()}';
  }

  bool _isDemoModeActive() {
    if (!kEnableDemoChats) {
      return false;
    }
    return context.read<XmppService>().demoOfflineMode;
  }

  bool _isEmailComposerWatermarkOnly({
    required String text,
    required ChatState chatState,
    SettingsState? settings,
  }) {
    final settingsState = settings ?? context.read<SettingsCubit>().state;
    final isEmailComposer = chatState.chat?.defaultTransport.isEmail ?? false;
    final watermarkEnabled =
        chatState.chat?.emailComposerWatermarkEnabled ??
        settingsState.emailComposerWatermarkEnabled;
    if (!isEmailComposer || !watermarkEnabled) {
      return false;
    }
    final watermarkLabel = _emailComposerWatermarkLabel();
    final watermarkSuffix = _emailComposerWatermarkSuffix();
    final legacyWatermarkSuffix = _legacyEmailComposerWatermarkSuffix();
    return text == watermarkLabel ||
        text == watermarkSuffix ||
        text == legacyWatermarkSuffix;
  }

  String _normalizedInlineDraftBody({
    required String text,
    required ChatState chatState,
  }) {
    if (_isEmailComposerWatermarkOnly(text: text, chatState: chatState)) {
      return _emptyText;
    }
    return text;
  }

  void _syncEmailComposerWatermark({
    required ChatState chatState,
    SettingsState? settings,
  }) {
    if (_inlineComposerBodyEdited || _isDemoModeActive()) return;
    final settingsState = settings ?? context.read<SettingsCubit>().state;
    final currentText = _inlineComposerController.text;
    final watermarkLabel = _emailComposerWatermarkLabel();
    final watermarkSuffix = _emailComposerWatermarkSuffix();
    final legacyWatermarkSuffix = _legacyEmailComposerWatermarkSuffix();
    final isEmailComposer = chatState.chat?.defaultTransport.isEmail ?? false;
    final watermarkEnabled =
        chatState.chat?.emailComposerWatermarkEnabled ??
        settingsState.emailComposerWatermarkEnabled;
    if (!isEmailComposer || !watermarkEnabled) {
      if (currentText == watermarkLabel ||
          currentText == watermarkSuffix ||
          currentText == legacyWatermarkSuffix) {
        _inlineComposerController.setTextValue(
          const TextEditingValue(
            text: _emptyText,
            selection: TextSelection.collapsed(offset: 0),
            composing: TextRange.empty,
          ),
          notify: false,
        );
      }
      return;
    }
    if (currentText == legacyWatermarkSuffix) {
      _inlineComposerController.setTextValue(
        TextEditingValue(
          text: watermarkSuffix,
          selection: const TextSelection.collapsed(offset: 0),
          composing: TextRange.empty,
        ),
        notify: false,
      );
      return;
    }
    if (currentText == watermarkSuffix) {
      return;
    }
    if (currentText == watermarkLabel) {
      _inlineComposerController.setTextValue(
        TextEditingValue(
          text: watermarkSuffix,
          selection: const TextSelection.collapsed(offset: 0),
          composing: TextRange.empty,
        ),
        notify: false,
      );
      return;
    }
    if (currentText.isNotEmpty) return;
    _inlineComposerController.setTextValue(
      TextEditingValue(
        text: watermarkSuffix,
        selection: TextSelection.collapsed(offset: 0),
        composing: TextRange.empty,
      ),
      notify: false,
    );
  }

  bool _resolveComposerSendOnEnter({
    required ChatState chatState,
    required Message? quotedMessage,
    required List<ComposerRecipient> recipients,
    required SettingsState settings,
  }) {
    final hasEmail = recipients.includedRecipients.hasEmailRecipients;
    final hasXmpp = recipients.includedRecipients.hasXmppRecipients;
    if (hasEmail && hasXmpp) {
      return settings.chatSendOnEnter && settings.emailSendOnEnter;
    }
    if (hasEmail) {
      return settings.emailSendOnEnter;
    }
    return settings.chatSendOnEnter;
  }

  List<BlocklistEntry> _resolveBlocklistEntries(BuildContext context) {
    final List<BlocklistEntry>? cachedEntries = context
        .select<BlocklistCubit, List<BlocklistEntry>?>(
          (cubit) =>
              cubit[BlocklistCubit.blocklistItemsCacheKey]
                  as List<BlocklistEntry>?,
        );
    final BlocklistState blocklistState = context.watch<BlocklistCubit>().state;
    final List<BlocklistEntry>? resolvedEntries = switch (blocklistState) {
      BlocklistAvailable state => state.items ?? cachedEntries,
      _ => cachedEntries,
    };
    return resolvedEntries ?? _emptyBlocklistEntries;
  }

  BlocklistEntry? _resolveChatBlocklistEntry({
    required chat_models.Chat chat,
    required List<BlocklistEntry> entries,
    required bool canManageBlock,
  }) => blocklistEntryForChat(
    chat: chat,
    entries: entries,
    canManageBlock: canManageBlock,
  );

  String? _resolveChatBlockAddress({required chat_models.Chat chat}) {
    if (chat.isDetachedArchive && chat.peerJid == null) return null;
    if (chat.defaultTransport.isEmail) {
      final candidate = chat.antiAbuseTargetAddress.trim();
      if (candidate.isEmpty) {
        return null;
      }
      return candidate;
    }
    final String jid = chat.peerJid?.trim() ?? _emptyText;
    return jid.isEmpty ? null : jid;
  }

  Future<void> _handleLinkTap(String url) async {
    if (!mounted) return;
    final l10n = context.l10n;
    final report = assessLinkSafety(raw: url, kind: LinkSafetyKind.message);
    if (report == null || !report.isSafe) {
      _showSnackbar(l10n.chatInvalidLink(url.trim()));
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
      _showSnackbar(l10n.chatUnableToOpenHost(report.displayHost));
    }
  }

  void _showSnackbar(String message, {bool keepVisibleAcrossRoutes = false}) {
    if (!mounted) return;
    final surroundingMessenger = ScaffoldMessenger.maybeOf(context);
    final chatMessenger = _scaffoldMessengerKey.currentState;
    final messenger = keepVisibleAcrossRoutes
        ? surroundingMessenger ?? chatMessenger
        : chatMessenger ?? surroundingMessenger;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AxiSnackBar(
          content: Text(message),
          duration: context.motion.shortSnackBarDuration,
        ),
      );
  }

  void _showInlineComposerError(String message) {
    if (!mounted) return;
    setState(() => _inlineComposerError = message);
  }

  void _clearInlineComposerError() {
    if (!mounted || _inlineComposerError == null) return;
    setState(() => _inlineComposerError = null);
  }

  Future<void> _awaitInlineAttachmentPreparationIfNeeded() async {
    final operation = _inlineAttachmentPreparationOperation;
    if (operation == null) {
      return;
    }
    await operation;
  }

  void _cancelInlineAttachmentPreparation() {
    final cancellation = _inlineAttachmentPreparationCancellation;
    _inlineAttachmentPreparationCancellation = null;
    if (cancellation != null) {
      cancellation.operation.cancel();
    }
  }

  Future<void> _deleteInlineStagedAttachments(
    Iterable<PendingAttachment> attachments,
  ) async {
    for (final pending in attachments) {
      final staged = pending.stagedAttachment;
      if (staged == null) {
        continue;
      }
      await deleteComposerStagedAttachment(staged);
    }
  }

  Set<String> _stagedPathsForPendingAttachments(
    Iterable<PendingAttachment> attachments,
  ) {
    return attachments
        .map((pending) => pending.stagedAttachment?.path)
        .whereType<String>()
        .toSet();
  }

  List<PendingAttachment> _unsubmittedInlinePendingAttachments() {
    return _pendingAttachments
        .where((pending) {
          final stagedPath = pending.stagedAttachment?.path;
          return stagedPath == null ||
              !_inlineSubmittedStagedPaths.contains(stagedPath);
        })
        .toList(growable: false);
  }

  void _markInlineAttachmentsSubmittedForSend(
    Iterable<PendingAttachment> attachments,
  ) {
    final stagedPaths = _stagedPathsForPendingAttachments(attachments);
    if (stagedPaths.isEmpty) {
      return;
    }
    _inlineSubmittedStagedPaths = {
      ..._inlineSubmittedStagedPaths,
      ...stagedPaths,
    };
  }

  void _releaseInlineAttachmentsSubmittedForSend(
    Iterable<PendingAttachment> attachments,
  ) {
    final stagedPaths = _stagedPathsForPendingAttachments(attachments);
    if (stagedPaths.isEmpty || _inlineSubmittedStagedPaths.isEmpty) {
      return;
    }
    _inlineSubmittedStagedPaths = {
      for (final path in _inlineSubmittedStagedPaths)
        if (!stagedPaths.contains(path)) path,
    };
  }

  Future<void> _handleSendMessage({
    required ChatState chatState,
    required bool composerHadInputFocus,
  }) {
    _clearInlineComposerError();
    if (!_requireResolvedRecipientInput()) {
      return Future<void>.value();
    }
    if (_inlineSendOperation != null ||
        _principalContinuation != null ||
        _inlineComposerEditingLocked) {
      return Future<void>.value();
    }
    final composerWasExpanded = _composerExpanded;
    _composerEditRequest = null;
    _emojiPopoverController.hide(restoreFocus: false);
    final operation = _handleSendMessageUnlocked(
      chatState: chatState,
      composerHadInputFocus: composerHadInputFocus,
      restoreComposerExpanded: composerWasExpanded,
    );
    setState(() {
      _inlineSendOperation = operation;
      _acceptedInlineSendDraft = null;
    });
    return operation.whenComplete(() {
      if (mounted && identical(_inlineSendOperation, operation)) {
        setState(() {
          _inlineSendOperation = null;
          _acceptedInlineSendDraft = null;
        });
      }
    });
  }

  Future<void> _handleSendMessageUnlocked({
    required ChatState chatState,
    required bool composerHadInputFocus,
    required bool restoreComposerExpanded,
  }) async {
    final l10n = context.l10n;
    final locate = context.read;
    final reportSendFailure = ComposeSourceScope.sendFailureReporterOf(context);
    final sendRevision = _inlineComposerRevision;
    final sendOrigin = FocusScope.of(context).focusedControlInTree;
    final submittedSignature = _currentInlineDraftSignature(chatState);
    final rawComposerText = _inlineComposerController.text;
    final rawText =
        _isEmailComposerWatermarkOnly(
          text: rawComposerText,
          chatState: chatState,
        )
        ? _emptyText
        : rawComposerText.trim();
    final String resolvedText = rawText;
    final pendingAttachments = List<PendingAttachment>.from(
      _pendingAttachments,
    );
    if (pendingAttachments.any(
      (attachment) => attachment.status != PendingAttachmentStatus.queued,
    )) {
      _showInlineComposerError(l10n.chatAttachmentFailed);
      return;
    }
    final hasPreparingAttachments = pendingAttachments.any(
      (attachment) => attachment.isPreparing,
    );
    final queuedAttachments = pendingAttachments
        .where(
          (attachment) =>
              attachment.status == PendingAttachmentStatus.queued &&
              !attachment.isPreparing,
        )
        .toList();
    final hasQueuedAttachments = queuedAttachments.isNotEmpty;
    final bool hasSubject = _inlineComposerController.subject.trim().isNotEmpty;
    final bool hasQuotedDraft = _quotedDraft != null;
    final canSend =
        !hasPreparingAttachments &&
        (resolvedText.isNotEmpty ||
            hasQueuedAttachments ||
            hasSubject ||
            hasQuotedDraft);
    if (!canSend) return;
    final chat = chatState.chat;
    if (chat == null) {
      return;
    }
    if (chatState.composerSendStatus.isLoading) {
      return;
    }
    final submittedQuote = _quotedDraft;
    final sendRecipients = _recipients.includedRecipients;
    if (_emailRecipientCountForSend(
          chatState: chatState,
          chat: chat,
          recipients: sendRecipients,
          quotedMessage: submittedQuote,
        ) >
        composeRecipientLimit) {
      _showInlineComposerError(
        context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
      );
      return;
    }
    final submittedSubject = _inlineComposerController.subject;
    final shouldSend = await _confirmEmailSendIfNeeded(
      recipients: sendRecipients,
      body: resolvedText,
      attachmentNames: queuedAttachments
          .map((pending) => pending.attachment.fileName)
          .toList(growable: false),
    );
    if (!shouldSend ||
        !mounted ||
        _inlineComposerRevision != sendRevision ||
        context.read<ChatBloc>().chatId != chat.chatId) {
      return;
    }
    if (!_requireResolvedRecipientInput()) return;
    if (!_sameInlineDraftSignature(
      submittedSignature,
      _currentInlineDraftSignature(chatState),
    )) {
      _showInlineComposerError(l10n.chatComposerSendFailed);
      return;
    }
    final inlineComposerDraftId = _inlineComposerDraftId;
    final inlineComposerDraftCausalToken = _inlineComposerDraftCausalToken;
    final chatId = chat.chatId;
    _markInlineAttachmentsSubmittedForSend(pendingAttachments);
    final completer = Completer<ChatSendOutcome>();
    final accepted = Completer<Draft?>();
    locate<ChatBloc>().add(
      ChatMessageSent(
        chatId: chat.chatId,
        text: resolvedText,
        recipients: sendRecipients,
        pendingAttachments: pendingAttachments,
        subject: submittedSubject,
        quotedDraft: submittedQuote,
        roomState: chatState.roomState,
        draftId: inlineComposerDraftId,
        draftCausalToken: inlineComposerDraftCausalToken,
        completer: completer,
        accepted: accepted,
      ),
    );
    final ChatSendOutcome outcome;
    final Draft? acceptedDraft;
    try {
      acceptedDraft = await accepted.future;
      if (acceptedDraft != null &&
          mounted &&
          context.read<ChatBloc>().chatId == chatId &&
          _inlineComposerRevision == sendRevision) {
        setState(() => _acceptedInlineSendDraft = acceptedDraft);
        _resetInlineComposer(
          clearInlineComposerDraftId: true,
          requestFocus:
              composerHadInputFocus &&
              sendOrigin != null &&
              sendOrigin.focusedControlInTree == sendOrigin,
          composerExpandedAfterReset: restoreComposerExpanded,
        );
      }
      outcome = await completer.future;
    } finally {
      _releaseInlineAttachmentsSubmittedForSend(pendingAttachments);
    }
    final details = sendRecipients.sendFailureDetails(
      outcome.recipientOutcomes,
      l10n,
    );
    final reason = outcome.message ?? ChatMessageKey.chatComposerSendFailed;
    final failureFeedback = [
      ?details,
      if (details == null || reason != ChatMessageKey.chatComposerSendFailed)
        reason.label(l10n),
      if (outcome.resendMayDuplicate) l10n.chatComposerPartialSendWarning,
    ].join('\n');
    if (acceptedDraft != null) {
      if (!outcome.completed || outcome.remainingDraft != null) {
        reportSendFailure?.call(
          acceptedDraft.id,
          acceptedDraft.draftSyncId,
          outcome.completed ? l10n.draftSentClearFailed : failureFeedback,
        );
      }
      await _deleteInlineStagedAttachments(outcome.pendingAttachments);
      return;
    }
    if (!mounted ||
        context.read<ChatBloc>().chatId != chatId ||
        _inlineComposerRevision != sendRevision) {
      await _deleteInlineStagedAttachments(outcome.pendingAttachments);
      return;
    }
    setState(() {
      _pendingAttachments = outcome.pendingAttachments;
      if (!outcome.completed &&
          (details != null ||
              outcome.resendMayDuplicate ||
              context.read<ChatBloc>().state.composerError != reason)) {
        _inlineComposerError = failureFeedback;
      }
    });
    if (outcome.completed) {
      if (outcome.remainingDraft != null) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.draftSentClearFailed),
        );
      }
      await _handleInlineComposerSendComplete(
        preserveTextInputFocus: composerHadInputFocus,
        restoreComposerExpanded: restoreComposerExpanded,
      );
      return;
    }
    if (!outcome.completed) {
      final remainingDraft = outcome.remainingDraft;
      if (remainingDraft != null) {
        _inlineComposerDraftId = remainingDraft.id;
        _inlineComposerDraftCausalToken = remainingDraft.causalToken!;
      }
      if (outcome.draftCheckpoint case final checkpoint?) {
        _lastSavedInlineDraftSignature = checkpoint.recipientsSaved
            ? submittedSignature
            : null;
      }
      if (remainingDraft != null) {
        final draftId = remainingDraft.id;
        final draftSyncId = remainingDraft.draftSyncId;
        reportSendFailure?.call(
          draftId,
          draftSyncId,
          failureFeedback,
          revealEditor: () {
            if (!mounted ||
                context.read<ChatBloc>().chatId != chatId ||
                _inlineComposerDraftId != draftId ||
                _inlineComposerDraftCausalToken?.draftId != draftSyncId) {
              return false;
            }
            _expandEmailComposer();
            _inlineComposerController.requestTextFocus();
            return true;
          },
        );
      }
    }
  }

  Future<bool> _confirmEmailSendIfNeeded({
    required List<ComposerRecipient> recipients,
    required String body,
    required List<String> attachmentNames,
  }) async {
    if (!_hasEmailRecipient(recipients) ||
        !context.read<SettingsCubit>().state.emailSendConfirmationEnabled) {
      return true;
    }
    final draftRecipients =
        recipients.includedRecipients.visibleRecipientAddresses;
    final decision = await confirmEmailSend(
      context,
      requestFocus:
          EnvScope.of(context).isDesktopPlatform ||
          FocusManager.instance.highlightMode ==
              FocusHighlightMode.traditional ||
          !FocusManager.instance.isTextInputFocused,
      recipients: draftRecipients,
      body: body,
      attachmentNames: attachmentNames,
    );
    if (!mounted || decision == null || !decision.confirmed) {
      return false;
    }
    if (decision.dontShowAgain) {
      final setConfirmation = context
          .read<SettingsCubit>()
          .setEmailSendConfirmation;
      unawaited(
        fireAndForget(
          () => setConfirmation(false),
          operationName: 'Chat.disableEmailSendConfirmation',
        ),
      );
    }
    return true;
  }

  bool _requireResolvedRecipientInput() {
    if (!_hasRecipientInput) {
      return true;
    }
    _showInlineComposerError(context.l10n.composerPendingRecipientRequired);
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      _recipientInputController.text.trim().isNotEmpty
          ? _recipientInputFocusNode
          : _xmppRecipientInputFocusNode,
    );
    return false;
  }

  Future<void> _openExternalMailboxSettings(String accountJid) async {
    final locate = context.read;
    await showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showCloseButton: true,
      builder: (sheetContext) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: locate<AuthenticationCubit>()),
          BlocProvider.value(value: locate<ProfileCubit>()),
        ],
        child: SizedBox(
          height:
              MediaQuery.sizeOf(sheetContext).height *
              sheetContext.sizing.dialogMaxHeightFraction,
          width: sheetContext.sizing.dialogMaxWidth,
          child: SingleChildScrollView(
            child: ExternalEmailAccountsPage(initialAddress: accountJid),
          ),
        ),
      ),
    );
  }

  Future<void> _selectConversationAccount([
    ConversationAccountPicker? picker,
  ]) async {
    final pending = _conversationAccountSelection;
    if (pending != null) return pending;
    if (_inlineComposerEditingLocked || _inlineSendDispatching) return;
    final operation = _performConversationAccountSelection(picker);
    setState(() {
      _conversationAccountSelection = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) {
        setState(() => _conversationAccountSelection = null);
      } else {
        _conversationAccountSelection = null;
      }
    }
  }

  Future<void> _performConversationAccountSelection(
    ConversationAccountPicker? picker,
  ) async {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null || !chat.canChooseConversationAccount) return;
    final selected = await selectChatAccount(
      context,
      chat: chat,
      composerTransport: widget.composerTransport,
      accountPicker: picker,
    );
    if (!mounted || selected == null) return;
    final destination = selected.chat;
    if (destination == null || destination.chatId == chat.chatId) return;
    final state = context.read<ChatBloc>().state;
    if (state.chat?.chatId != chat.chatId) return;
    if (!await _handleInlineComposerCloseRequest(state)) return;
    if (!mounted) return;
    await context.read<ChatsCubit>().openChat(
      jid: destination.chatId,
      composerTransport: selected.configuredTransport,
    );
  }

  Future<bool> _saveComposerAsDraft() async {
    _clearInlineComposerError();
    if (!_recipients.canSaveDraft) return false;
    if (!_requireResolvedRecipientInput()) {
      return false;
    }
    final l10n = context.l10n;
    await _awaitInlineAttachmentPreparationIfNeeded();
    if (!mounted) {
      return false;
    }
    if (!_requireResolvedRecipientInput()) return false;
    final chatState = context.read<ChatBloc>().state;
    final chat = chatState.chat;
    if (chat == null) {
      _showInlineComposerError(l10n.chatDraftUnavailable);
      return false;
    }
    final body = _normalizedInlineDraftBody(
      text: _inlineComposerController.text,
      chatState: chatState,
    );
    final subject = _inlineComposerController.subject;
    final trimmedSubject = subject.trim();
    final pendingAttachments = List<PendingAttachment>.from(
      _pendingAttachments,
    );
    final attachments = pendingAttachments
        .map((pending) => pending.attachment)
        .toList();
    if (pendingAttachments.any((pending) => pending.isPreparing)) {
      _showInlineComposerError(l10n.chatAttachmentFailed);
      return false;
    }
    final quotedDraft = _quotedDraft;
    final quoteTarget = quotedDraft == null
        ? null
        : await context.read<ChatBloc>().draftQuoteTargetForMessage(
            quotedDraft,
          );
    if (!mounted) return false;
    if (quotedDraft != null && quoteTarget == null) {
      _showInlineComposerError(context.l10n.chatDraftUnavailable);
      return false;
    }
    final recipients = _recipients.includedRecipients.recipientKeys;
    final draftRecipients = _recipients.draftRecipientSelections();
    final allowRecipientOnlyDraft = recipients.length - 1 > 0;
    if (body.trim().isEmpty &&
        trimmedSubject.isEmpty &&
        attachments.isEmpty &&
        quoteTarget == null) {
      if (!allowRecipientOnlyDraft) {
        _showInlineComposerError(l10n.chatDraftMissingContent);
        return false;
      }
    }
    final attemptedSignature = _currentInlineDraftSignature(chatState);
    try {
      final draft = await context.read<DraftCubit>().saveDraft(
        id: _inlineComposerDraftId,
        baseCausalToken: _inlineComposerDraftCausalToken,
        recipients: draftRecipients,
        body: body,
        subject: trimmedSubject.isEmpty ? null : subject,
        quoteTarget: quoteTarget,
        attachments: attachments,
      );
      _inlineComposerDraftId = draft.id;
      _inlineComposerDraftCausalToken = draft.causalToken!;
      if (!mounted) {
        return false;
      }
      setState(() {
        _lastSavedInlineDraftSignature = attemptedSignature;
      });
      _showSnackbar(l10n.draftSaved, keepVisibleAcrossRoutes: true);
      return true;
    } on XmppException {
      if (!mounted) {
        return false;
      }
      _showInlineComposerError(l10n.chatDraftSaveFailed);
      return false;
    } on ComposerAttachmentStagingException {
      if (!mounted) {
        return false;
      }
      _showInlineComposerError(l10n.chatDraftSaveFailed);
      return false;
    } on FileSystemException {
      if (!mounted) {
        return false;
      }
      _showInlineComposerError(l10n.chatDraftSaveFailed);
      return false;
    } on DraftMutationException catch (error) {
      if (!mounted) {
        return false;
      }
      _showInlineComposerError(
        error == DraftMutationException.sendInProgress
            ? l10n.draftSendInProgress
            : l10n.draftConflictChanged,
      );
      return false;
    }
  }

  Future<void> _handleInlineComposerSavePressed() async {
    if (_inlineComposerEditingLocked) {
      return;
    }
    setState(() {
      _savingInlineDraft = true;
    });
    try {
      await _saveComposerAsDraft();
    } finally {
      if (mounted) {
        setState(() {
          _savingInlineDraft = false;
        });
      }
    }
  }

  Future<void> _handleInlineComposerDiscardPressed() async {
    if (_inlineComposerEditingLocked) {
      return;
    }
    setState(() {
      _discardingInlineDraft = true;
    });
    try {
      await _discardInlineComposer();
    } on XmppException {
      if (mounted) {
        _showInlineComposerError(context.l10n.draftDiscardFailed);
      }
    } finally {
      if (mounted) {
        setState(() {
          _discardingInlineDraft = false;
        });
      }
    }
  }

  void _expandEmailComposer() {
    if (!mounted || _composerExpanded) {
      return;
    }
    _dismissTextInputFocus();
    setState(() {
      _composerExpanded = true;
    });
  }

  void _minimizeEmailComposer() {
    if (!_requireResolvedRecipientInput()) {
      return;
    }
    if (!mounted || !_composerExpanded) {
      return;
    }
    setState(() {
      _composerExpanded = false;
    });
    _inlineComposerController.requestTextFocus();
  }

  void _clearInlineComposerControllers() {
    _recipientInputController.clear();
    _xmppRecipientInputController.clear();
    _subjectChangeSuppressed = true;
    _inlineComposerController.clear();
    _lastSubjectValue = _emptyText;
    _subjectChangeSuppressed = false;
  }

  void _clearInlineComposerState({
    required bool clearInlineComposerDraftId,
    bool composerExpandedAfterClear = false,
  }) {
    _cancelInlineAttachmentPreparation();
    _inlineComposerRevision += 1;
    _inlineComposerBodyEdited = false;
    _inlineComposerError = null;
    unawaited(
      _deleteInlineStagedAttachments(_unsubmittedInlinePendingAttachments()),
    );
    _composerHasText = false;
    _editSource = null;
    _clearQuotedDraft();
    _recipients = [
      _selectedDeliveryMode == null ? _newPinnedRecipient() : _pinnedRecipient,
    ];
    _pendingAttachments = const [];
    _composerExpanded = composerExpandedAfterClear;
    _savingInlineDraft = false;
    _discardingInlineDraft = false;
    if (clearInlineComposerDraftId) {
      _inlineComposerDraftId = null;
      _inlineComposerDraftCausalToken = null;
      _lastSavedInlineDraftSignature = null;
    }
  }

  void _resetInlineComposer({
    required bool clearInlineComposerDraftId,
    bool requestFocus = false,
    bool composerExpandedAfterReset = false,
  }) {
    _clearInlineComposerControllers();
    if (!mounted) return;
    setState(() {
      _clearInlineComposerState(
        clearInlineComposerDraftId: clearInlineComposerDraftId,
        composerExpandedAfterClear: composerExpandedAfterReset,
      );
    });
    _syncEmailComposerWatermark(chatState: context.read<ChatBloc>().state);
    if (requestFocus) {
      _inlineComposerController.requestTextFocus();
    }
  }

  List<Object?> _currentInlineDraftSignature(ChatState chatState) {
    final chat = chatState.chat;
    final resolvedRecipients = chat == null
        ? const <String>[]
        : _recipients.includedRecipients.recipientKeys;
    final visibleRecipients = _recipients.includedRecipients
        .map((recipient) => recipient.target.key)
        .toList(growable: false);
    final recipientTransportSignatures =
        _recipients.includedRecipients.recipientTransportSignatures;
    String? quotedDraftIdentity;
    if (chat?.type == ChatType.groupChat) {
      quotedDraftIdentity = _quotedDraft?.trimmedMucStanzaId;
    } else {
      final originId = _quotedDraft?.trimmedOriginId;
      if (originId != null) {
        quotedDraftIdentity = originId;
      } else {
        quotedDraftIdentity = _quotedDraft?.trimmedStanzaId;
      }
    }
    return List<Object?>.unmodifiable(<Object?>[
      _normalizedInlineDraftBody(
        text: _inlineComposerController.text,
        chatState: chatState,
      ),
      _inlineComposerController.subject,
      quotedDraftIdentity,
      ...visibleRecipients,
      ...recipientTransportSignatures,
      ...resolvedRecipients,
      ..._pendingAttachments.map(_inlineAttachmentSignature),
    ]);
  }

  bool _sameInlineDraftSignature(List<Object?> first, List<Object?> second) =>
      listEquals(first, second);

  Object _inlineAttachmentSignature(PendingAttachment pending) {
    final attachment = pending.attachment;
    final metadataId = attachment.metadataId;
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

  bool _hasInlineComposerDraftContent(ChatState chatState) {
    if (_hasRecipientInput) {
      return true;
    }
    final chat = chatState.chat;
    if (chat == null) {
      return false;
    }
    final body = _normalizedInlineDraftBody(
      text: _inlineComposerController.text,
      chatState: chatState,
    );
    final subject = _inlineComposerController.subject.trim();
    final allowRecipientOnlyDraft =
        _recipients.includedRecipients.length - 1 > 0;
    return allowRecipientOnlyDraft ||
        body.trim().isNotEmpty ||
        subject.isNotEmpty ||
        _quotedDraft != null ||
        _pendingAttachments.isNotEmpty;
  }

  String? _inlineComposerSendBlocker({
    required ChatState chatState,
    required SettingsState settings,
  }) {
    final activeRecipients = _recipients.includedRecipients;
    final emailRecipientsUnavailable =
        !settings.endpointConfig.smtpEnabled &&
        _isEmailComposerActive(
          chatState: chatState,
          quotedMessage: _quotedDraft,
          recipients: activeRecipients,
        );
    if (emailRecipientsUnavailable) {
      return context.l10n.chatComposerEmailRecipientUnavailable;
    }
    if (activeRecipients.isEmpty) {
      return context.l10n.draftNoRecipients;
    }
    final chat = chatState.chat;
    if (chat != null &&
        _emailRecipientCountForSend(
              chatState: chatState,
              chat: chat,
              recipients: activeRecipients,
              quotedMessage: _quotedDraft,
            ) >
            composeRecipientLimit) {
      return context.l10n.fanOutErrorTooManyRecipients(composeRecipientLimit);
    }
    final body = _normalizedInlineDraftBody(
      text: _inlineComposerController.text,
      chatState: chatState,
    );
    final subject = _inlineComposerController.subject.trim();
    final hasQueuedAttachments = _pendingAttachments.any(
      (pending) =>
          pending.status == PendingAttachmentStatus.queued &&
          !pending.isPreparing,
    );
    if (body.trim().isEmpty &&
        subject.isEmpty &&
        !hasQueuedAttachments &&
        _quotedDraft == null) {
      return context.l10n.draftValidationNoContent;
    }
    return null;
  }

  Future<_InlineComposerCloseAction?> _confirmInlineComposerClose() {
    final l10n = context.l10n;
    return showFadeScaleDialog<_InlineComposerCloseAction>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        var saving = false;
        final route = ModalRoute.of(dialogContext);
        final navigator = Navigator.of(dialogContext);
        void close(_InlineComposerCloseAction result) {
          if (route == null || !route.isActive) return;
          if (route.isCurrent) {
            navigator.pop(result);
          } else {
            navigator.removeRoute(route, result);
          }
        }

        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> handleSave() async {
              if (saving) {
                return;
              }
              setState(() {
                saving = true;
              });
              final saved = await _saveComposerAsDraft();
              if (!dialogContext.mounted) {
                return;
              }
              if (saved) {
                close(_InlineComposerCloseAction.save);
                return;
              }
              setState(() {
                saving = false;
              });
            }

            return AxiDialog(
              canPop: !saving,
              constraints: BoxConstraints(
                maxWidth: dialogContext.sizing.dialogMaxWidth,
              ),
              title: Text(
                l10n.draftUnsavedChangesTitle,
                style: dialogContext.modalHeaderTextStyle,
              ),
              actions: [
                AxiButton(
                  variant: dialogContext.designMode.isRefined
                      ? AxiButtonVariant.destructiveGhost
                      : AxiButtonVariant.destructive,
                  onPressed: saving
                      ? null
                      : () => close(_InlineComposerCloseAction.discard),
                  child: Text(l10n.draftDiscard),
                ),
                if (!dialogContext.designMode.isRefined) const Spacer(),
                AxiButton.outline(
                  onPressed: saving
                      ? null
                      : () => close(_InlineComposerCloseAction.cancel),
                  child: Text(l10n.commonGoBack),
                ),
                if (_recipients.canSaveDraft)
                  AxiButton.primary(
                    onPressed: saving ? null : () => unawaited(handleSave()),
                    loading: saving,
                    child: Text(l10n.chatSaveAsDraft),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool> _handleInlineComposerCloseRequest(ChatState chatState) async {
    final savedSignature = _lastSavedInlineDraftSignature;
    if (!_hasRecipientInput &&
        savedSignature != null &&
        _sameInlineDraftSignature(
          savedSignature,
          _currentInlineDraftSignature(chatState),
        )) {
      _resetInlineComposer(clearInlineComposerDraftId: true);
      return true;
    }
    if (!_hasInlineComposerDraftContent(chatState)) {
      if (savedSignature == null) {
        _resetInlineComposer(clearInlineComposerDraftId: true);
        return true;
      }
    }
    final action = await _confirmInlineComposerClose();
    if (!mounted ||
        action == null ||
        action == _InlineComposerCloseAction.cancel) {
      return false;
    }
    if (action == _InlineComposerCloseAction.discard) {
      _resetInlineComposer(clearInlineComposerDraftId: true);
      return true;
    }
    _resetInlineComposer(clearInlineComposerDraftId: true);
    return true;
  }

  Future<void> _discardInlineComposer() async {
    final draftId = _inlineComposerDraftId;
    if (draftId != null) {
      await context.read<DraftCubit>().deleteDraft(id: draftId);
    }
    _resetInlineComposer(clearInlineComposerDraftId: true);
  }

  Future<void> _handleInlineComposerSendComplete({
    required bool preserveTextInputFocus,
    required bool restoreComposerExpanded,
  }) async {
    if (preserveTextInputFocus) {
      _resetInlineComposer(
        clearInlineComposerDraftId: true,
        requestFocus: true,
        composerExpandedAfterReset: restoreComposerExpanded,
      );
    } else {
      setState(() {
        _clearInlineComposerState(
          clearInlineComposerDraftId: true,
          composerExpandedAfterClear: restoreComposerExpanded,
        );
        _recreateInlineComposer();
      });
      _syncEmailComposerWatermark(chatState: context.read<ChatBloc>().state);
    }
  }

  Future<bool> _prepareChatExit({
    bool forward = false,
    bool returnToMainFirst = true,
  }) async {
    final navigation = context.read<ChatsCubit>().state.navigation;
    if (!widget.active) return false;
    if (navigation.openJid != widget.initialChat.chatId &&
        !(forward &&
            navigation.openJid == null &&
            navigation.forwardStack.isNotEmpty &&
            widget.initialChat.isAxichatWelcomeThread)) {
      return false;
    }
    _dismissTextInputFocus();
    if (returnToMainFirst &&
        (!_chatRoute.isMain || navigation.chatCalendarOpen)) {
      _returnToMainRoute();
      return false;
    }
    final confirmed = await _handleInlineComposerCloseRequest(
      context.read<ChatBloc>().state,
    );
    return confirmed &&
        mounted &&
        widget.active &&
        context.read<ChatsCubit>().state.navigation == navigation;
  }

  Future<bool> _preparePaneExit() => _prepareChatExit(returnToMainFirst: false);

  Future<bool> _requestBack() async {
    if (_pinnedPanelVisible) {
      _closePinnedMessages();
      return true;
    }
    final back = context.read<ChatsCubit>().backFromChat;
    if (!await _prepareChatExit() || !mounted) return false;
    return requestChatNavigation(context, back);
  }

  Future<void> _requestCloseAllChats() async {
    final close = context.read<ChatsCubit>().closeAllChats;
    if (!await _prepareChatExit() || !mounted) return;
    await requestChatNavigation(context, () async {
      await close();
      return true;
    });
  }

  Future<void> _requestForward() async {
    final restore = context.read<ChatsCubit>().restoreChat;
    if (!await _prepareChatExit(forward: true) || !mounted) return;
    await requestChatNavigation(context, () async {
      await restore();
      return true;
    });
  }

  Future<void> _handleEditMessage(Message message) async {
    if (_inlineComposerEditingLocked) return;
    if (!mounted) return;
    final sourceItemKey = _timelineItemForMessage(message)?.id;
    if (sourceItemKey != null) {
      _historyFocusController.itemFocusNode(sourceItemKey)?.requestFocus();
    }
    final origin = FocusScope.of(context).focusedControlInTree;
    final chatId = context.read<ChatBloc>().state.chat?.chatId;
    if (chatId == null) return;
    final composerSignature = _currentInlineDraftSignature(
      context.read<ChatBloc>().state,
    );
    final request = Object();
    setState(() {
      _composerEditRequest = request;
    });
    final addChatEvent = context.read<ChatBloc>().add;
    final completer =
        Completer<
          ({String text, String? subject, List<PendingAttachment> attachments})?
        >();
    try {
      addChatEvent(ChatMessageEditRequested(message, completer: completer));
      final draft = await completer.future;
      if (draft == null) return;
      if (!mounted ||
          _composerEditRequest != request ||
          _inlineComposerEditingLocked ||
          context.read<ChatBloc>().state.chat?.chatId != chatId ||
          !_sameInlineDraftSignature(
            composerSignature,
            _currentInlineDraftSignature(context.read<ChatBloc>().state),
          )) {
        await _deleteInlineStagedAttachments(draft.attachments);
        return;
      }
      final previousAttachments = _pendingAttachments;
      final chatState = context.read<ChatBloc>().state;
      final subject = chatState.chat?.defaultTransport.isEmail == true
          ? draft.subject ?? _emptyText
          : _emptyText;
      _subjectChangeSuppressed = true;
      _inlineComposerController.setSubjectText(subject);
      _lastSubjectValue = subject;
      _subjectChangeSuppressed = false;
      _inlineComposerBodyEdited = true;
      _inlineComposerController.setTextValue(
        TextEditingValue(
          text: draft.text,
          selection: TextSelection.collapsed(offset: draft.text.length),
          composing: TextRange.empty,
        ),
      );
      setState(() {
        _editSource = sourceItemKey == null
            ? null
            : (message: message, itemKey: sourceItemKey);
        _pendingAttachments = draft.attachments;
        _composerHasText =
            !_isEmailComposerWatermarkOnly(
              text: draft.text,
              chatState: chatState,
            ) &&
            draft.text.trim().isNotEmpty;
      });
      if (origin != null && origin.focusedControlInTree == origin) {
        _inlineComposerController.requestTextFocus();
      }
      await _deleteInlineStagedAttachments(previousAttachments);
    } finally {
      if (mounted && identical(_composerEditRequest, request)) {
        setState(() => _composerEditRequest = null);
      }
    }
  }

  Future<bool> _returnToHistoryItem(String itemKey) async {
    if (!mounted || !widget.active) return false;
    if (!_historyFocusController.itemKeys.contains(itemKey)) {
      _showSnackbar(context.l10n.chatHistoryTargetUnavailable);
      return false;
    }
    return _historyFocusController.focusItem(itemKey);
  }

  Future<bool> _returnToComposerSource(String chatId, String itemKey) async {
    if (!mounted || context.read<ChatBloc>().state.chat?.chatId != chatId) {
      return false;
    }
    return _returnToHistoryItem(itemKey);
  }

  void _dismissEditSource() => setState(() => _editSource = null);

  List<ChatComposerAccessory> _composerAccessories({
    required bool canSend,
    required bool sending,
    required bool attachmentsEnabled,
    required TextEditingController textController,
    required FocusNode attachmentButtonFocusNode,
    required ChatState chatState,
  }) {
    final accessories = <ChatComposerAccessory>[
      ChatComposerAccessory.leading(
        child: FocusTraversalOrder(
          order: const NumericFocusOrder(3),
          child: _EmojiPickerAccessory(
            enabled: !_inlineComposerEditingLocked,
            controller: _emojiPopoverController,
            textController: textController,
          ),
        ),
      ),
      ChatComposerAccessory.leading(
        child: FocusTraversalOrder(
          order: const NumericFocusOrder(2),
          child: _AttachmentAccessoryButton(
            focusNode: attachmentButtonFocusNode,
            enabled: attachmentsEnabled,
            busy: _sendingAttachment,
            onPressed: () => _handleAttachmentPressed(chatState),
          ),
        ),
      ),
      ChatComposerAccessory.trailing(
        child: FocusTraversalOrder(
          order: const NumericFocusOrder(4),
          child: _SendMessageAccessory(
            enabled: canSend,
            loading: sending,
            onPressed: () => _handleSendMessage(
              chatState: chatState,
              composerHadInputFocus: _inlineComposerController.hasInputFocus,
            ),
            contextMenuActions: widget.readOnly || sending
                ? const <AxiMenuAction>[]
                : [
                    AxiMenuAction(
                      key: 'save-as-draft',
                      label: context.l10n.chatSaveAsDraft,
                      icon: LucideIcons.save,
                      onPressed: () async {
                        _inlineComposerController.requestTextFocus();
                        await _handleInlineComposerSavePressed();
                      },
                    ),
                  ],
          ),
        ),
      ),
    ];
    return accessories;
  }

  Future<void> _handleAttachmentPressed(ChatState chatState) async {
    final pending = _inlineAttachmentPreparationOperation;
    if (pending != null) {
      await pending;
      return;
    }
    if (_inlineComposerEditingLocked) return;
    final cancellation = CancelableCompleter<void>();
    final operation = _performAttachmentPressed(
      chatState,
      cancellation: cancellation,
    );
    _inlineAttachmentPreparationCancellation = cancellation;
    _inlineAttachmentPreparationOperation = operation;
    try {
      await operation;
    } finally {
      if (_inlineAttachmentPreparationOperation == operation) {
        _inlineAttachmentPreparationOperation = null;
      }
      if (identical(_inlineAttachmentPreparationCancellation, cancellation)) {
        _inlineAttachmentPreparationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
  }

  Future<void> _handleAttachmentsDropped(
    ChatState chatState,
    DroppedAttachmentSourceResult result,
  ) async {
    if (_sendingAttachment || _inlineComposerEditingLocked) return;
    if (result.hasSkippedItems) {
      _showSnackbar(context.l10n.chatAttachmentInaccessible);
    }
    if (result.sources.isEmpty) {
      return;
    }
    final chat = chatState.chat;
    if (chat == null) {
      return;
    }
    final cancellation = CancelableCompleter<void>();
    final operation = _prepareInlineAttachments(
      chat: chat,
      sources: result.sources,
      cancellation: cancellation,
    );
    _inlineAttachmentPreparationCancellation = cancellation;
    _inlineAttachmentPreparationOperation = operation;
    try {
      final added = await operation;
      if (!added && mounted && !cancellation.isCanceled) {
        _showSnackbar(context.l10n.chatAttachmentFailed);
      }
    } finally {
      if (_inlineAttachmentPreparationOperation == operation) {
        _inlineAttachmentPreparationOperation = null;
      }
      if (identical(_inlineAttachmentPreparationCancellation, cancellation)) {
        _inlineAttachmentPreparationCancellation = null;
      }
      if (!cancellation.isCompleted && !cancellation.isCanceled) {
        cancellation.complete();
      }
    }
  }

  Future<void> _performAttachmentPressed(
    ChatState chatState, {
    required CancelableCompleter<void> cancellation,
  }) async {
    if (_sendingAttachment) return;
    final l10n = context.l10n;
    setState(() {
      _sendingAttachment = true;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withReadStream: false,
      );
      if (result == null ||
          result.files.isEmpty ||
          !mounted ||
          cancellation.isCanceled) {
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
        final String fileName = file.name.isNotEmpty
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
        if (hasInvalidPath) {
          _showSnackbar(l10n.chatAttachmentInaccessible);
        }
        return;
      }
      if (cancellation.isCanceled) return;
      final chat = chatState.chat;
      if (chat == null) {
        return;
      }
      await _addInlineAttachmentSources(
        chat: chat,
        sources: sources,
        cancellation: cancellation,
      );
    } on PlatformException catch (error) {
      _showSnackbar(error.message ?? l10n.chatAttachmentFailed);
    } finally {
      if (mounted) {
        setState(() {
          _sendingAttachment = false;
        });
        _queueComposerSeedConsumption();
      }
    }
  }

  Future<bool> _prepareInlineAttachments({
    required chat_models.Chat chat,
    required List<AttachmentImportSource> sources,
    required CancelableCompleter<void> cancellation,
    bool queueShareSeedConsumptionOnCompletion = true,
  }) async {
    if (_sendingAttachment) {
      return false;
    }
    setState(() {
      _sendingAttachment = true;
    });
    var completed = false;
    try {
      final prepared = await _addInlineAttachmentSources(
        chat: chat,
        sources: sources,
        cancellation: cancellation,
      );
      completed = true;
      return prepared;
    } finally {
      if (mounted) {
        setState(() {
          _sendingAttachment = false;
        });
        if (completed && queueShareSeedConsumptionOnCompletion) {
          _queueComposerSeedConsumption();
        }
      }
    }
  }

  Future<bool> _addInlineAttachmentSources({
    required chat_models.Chat chat,
    required List<AttachmentImportSource> sources,
    required CancelableCompleter<void> cancellation,
  }) async {
    final locate = context.read;
    final chatId = chat.chatId;
    if (!mounted ||
        cancellation.isCanceled ||
        sources.isEmpty ||
        locate<ChatBloc>().state.chat?.chatId != chatId) {
      return false;
    }
    final recipients = _recipients;
    final quotedDraft = _quotedDraft;
    final entries = [
      for (final source in sources)
        (pendingId: const Uuid().v4(), source: source),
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
      return false;
    }
    setState(() {
      _pendingAttachments = [..._pendingAttachments, ...placeholders];
      _clearInlineRetryTransportOverride();
    });
    final attachmentsAdded = await _mapInlineAttachmentEntries(
      entries,
      (entry) => _resolveInlineAttachmentSource(
        chat: chat,
        chatId: chatId,
        pendingId: entry.pendingId,
        source: entry.source,
        recipients: recipients,
        quotedDraft: quotedDraft,
        cancellation: cancellation,
      ),
    );
    if (cancellation.isCanceled) {
      return false;
    }
    if (!attachmentsAdded.contains(true)) {
      return false;
    }
    if (!mounted || locate<ChatBloc>().state.chat?.chatId != chatId) {
      return false;
    }
    if (_quotedDraft != null) {
      setState(() {
        _clearQuotedDraft();
      });
    }
    _inlineComposerController.requestTextFocus();
    return true;
  }

  Future<List<T>> _mapInlineAttachmentEntries<E, T>(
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

  Future<bool> _resolveInlineAttachmentSource({
    required chat_models.Chat chat,
    required String chatId,
    required String pendingId,
    required AttachmentImportSource source,
    required List<ComposerRecipient> recipients,
    required Message? quotedDraft,
    required CancelableCompleter<void> cancellation,
  }) async {
    if (!mounted || cancellation.isCanceled) {
      _removePendingAttachment(pendingId);
      return false;
    }
    if (!_pendingAttachments.any((pending) => pending.id == pendingId)) {
      return false;
    }
    final locate = context.read;
    final completer = Completer<PendingAttachment?>();
    locate<ChatBloc>().add(
      ChatAttachmentPicked(
        pendingId: pendingId,
        source: source,
        composerSessionId: _inlineComposerStagingSessionId,
        recipients: recipients,
        chat: chat,
        quotedDraft: quotedDraft,
        completer: completer,
      ),
    );
    final pendingResult = await _awaitInlinePendingAttachment(
      completer.future,
      cancellation: cancellation,
    );
    if (pendingResult.canceled) {
      _removePendingAttachment(pendingId);
      return false;
    }
    final pending = pendingResult.pending;
    if (!mounted || locate<ChatBloc>().state.chat?.chatId != chatId) {
      if (pending != null) {
        await _deleteInlineStagedAttachments([pending]);
      }
      if (mounted) {
        _removePendingAttachment(pendingId);
      }
      return false;
    }
    if (pending == null) {
      _removePendingAttachment(pendingId);
      return false;
    }
    final index = _pendingAttachments.indexWhere(
      (candidate) => candidate.id == pendingId,
    );
    if (index == -1) {
      await _deleteInlineStagedAttachments([pending]);
      return false;
    }
    setState(() {
      final updated = List<PendingAttachment>.from(_pendingAttachments);
      updated[index] = pending;
      _pendingAttachments = updated;
      _clearInlineRetryTransportOverride();
    });
    return true;
  }

  Future<({bool canceled, PendingAttachment? pending})>
  _awaitInlinePendingAttachment(
    Future<PendingAttachment?> pendingFuture, {
    required CancelableCompleter<void> cancellation,
  }) async {
    final canceled = Object();
    final result = await Future.any<Object?>([
      pendingFuture,
      cancellation.operation.valueOrCancellation().then<Object?>(
        (_) => canceled,
      ),
    ]);
    if (!identical(result, canceled)) {
      return (canceled: false, pending: result as PendingAttachment?);
    }
    unawaited(
      pendingFuture.then((pending) async {
        if (pending != null) {
          await _deleteInlineStagedAttachments([pending]);
        }
      }, onError: (_) {}),
    );
    return (canceled: true, pending: null);
  }

  Future<void> _loadDemoPendingAttachments(chat_models.Chat chat) async {
    final locate = context.read;
    final chatId = chat.chatId;
    final completer = Completer<List<PendingAttachment>>();
    locate<ChatBloc>().add(
      ChatDemoPendingAttachmentsRequested(
        chat: chat,
        existingFileNames: _pendingAttachments
            .map((pending) => pending.attachment.fileName)
            .toSet(),
        completer: completer,
      ),
    );
    final attachments = await completer.future;
    if (!mounted ||
        locate<ChatBloc>().state.chat?.chatId != chatId ||
        attachments.isEmpty) {
      return;
    }
    final existingIds = _pendingAttachments
        .map((pending) => pending.id)
        .toSet();
    final existingFileNames = _pendingAttachments
        .map((pending) => pending.attachment.fileName)
        .toSet();
    final additions = attachments
        .where((pending) {
          return !existingIds.contains(pending.id) &&
              existingFileNames.add(pending.attachment.fileName);
        })
        .toList(growable: false);
    if (additions.isEmpty) {
      return;
    }
    setState(() {
      _pendingAttachments = [..._pendingAttachments, ...additions];
      _clearInlineRetryTransportOverride();
    });
  }

  Future<void> _retryPendingAttachment(
    PendingAttachment pending, {
    required chat_models.Chat? chat,
    required Message? quotedDraft,
  }) async {
    if (chat == null || _inlineComposerEditingLocked) {
      return;
    }
    final locate = context.read;
    final chatId = chat.chatId;
    final index = _pendingAttachments.indexWhere(
      (candidate) => candidate.id == pending.id,
    );
    if (index == -1) {
      return;
    }
    final uploading = pending.copyWith(
      status: PendingAttachmentStatus.uploading,
      clearErrorMessage: true,
    );
    setState(() {
      final updated = List<PendingAttachment>.from(_pendingAttachments);
      updated[index] = uploading;
      _pendingAttachments = updated;
    });
    final completer = Completer<PendingAttachment?>();
    locate<ChatBloc>().add(
      ChatAttachmentRetryRequested(
        attachment: pending,
        recipients: _recipients.includedRecipients,
        chat: chat,
        quotedDraft: quotedDraft,
        subject: _inlineComposerController.subject,
        completer: completer,
      ),
    );
    final updatedPending = await completer.future;
    if (!mounted || locate<ChatBloc>().state.chat?.chatId != chatId) {
      return;
    }
    final currentIndex = _pendingAttachments.indexWhere(
      (candidate) => candidate.id == pending.id,
    );
    if (currentIndex == -1) {
      return;
    }
    setState(() {
      final updated = List<PendingAttachment>.from(_pendingAttachments);
      if (updatedPending == null) {
        updated.removeAt(currentIndex);
      } else {
        updated[currentIndex] = updatedPending;
      }
      _pendingAttachments = updated;
    });
  }

  void _removePendingAttachment(String id) {
    if (!mounted) {
      return;
    }
    if (_inlineComposerEditingLocked) {
      return;
    }
    final index = _pendingAttachments.indexWhere((pending) => pending.id == id);
    if (index == -1) {
      return;
    }
    final removed = _pendingAttachments[index];
    setState(() {
      final updated = List<PendingAttachment>.from(_pendingAttachments)
        ..removeAt(index);
      _pendingAttachments = updated;
      _clearInlineRetryTransportOverride();
    });
    unawaited(_deleteInlineStagedAttachments([removed]));
    final metadataId = removed.attachment.metadataId?.trim();
    if (metadataId != null && metadataId.isNotEmpty) {
      context.read<ChatBloc>().add(
        ChatPendingAttachmentMetadataDiscarded(metadataId),
      );
    }
  }

  void _handlePendingAttachmentPressed(PendingAttachment pending) {
    if (!mounted) return;
    _showAttachmentPreview(pending);
  }

  List<AxiMenuAction> _pendingAttachmentMenuItems(
    PendingAttachment pending, {
    required chat_models.Chat? chat,
    required Message? quotedDraft,
  }) {
    final l10n = context.l10n;
    final actions = <AxiMenuAction>[];
    actions.add(
      AxiMenuAction(
        key: (pending.id, 'preview'),
        icon: LucideIcons.eye,
        label: l10n.chatAttachmentView,
        onPressed: () => _showAttachmentPreview(pending),
      ),
    );
    if (pending.status == PendingAttachmentStatus.failed) {
      actions.add(
        AxiMenuAction(
          key: (pending.id, 'retry'),
          icon: LucideIcons.refreshCw,
          label: l10n.chatAttachmentRetry,
          description: pending.errorMessage?.label(l10n),
          onPressed: () => _retryPendingAttachment(
            pending,
            chat: chat,
            quotedDraft: quotedDraft,
          ),
        ),
      );
    }
    actions.add(
      AxiMenuAction(
        key: (pending.id, 'remove'),
        icon: LucideIcons.trash,
        label: l10n.chatAttachmentRemove,
        destructive: true,
        onPressed: () => _removePendingAttachment(pending.id),
      ),
    );
    return actions;
  }

  Future<void> _showAttachmentPreview(PendingAttachment pending) async {
    if (!mounted) return;
    final l10n = context.l10n;
    await showPendingAttachmentPreview(
      context: context,
      pending: pending,
      onRemove: () => _removePendingAttachment(pending.id),
      removeTooltip: l10n.chatAttachmentRemove,
      closeTooltip: l10n.commonClose,
    );
  }

  Future<void> _toggleMessageSelection(Message message) async {
    if (widget.readOnly) return;
    final messageId = message.stanzaID;
    if (_multiSelectActive) {
      _toggleMultiSelectMessage(message);
      return;
    }
    if (_selectedMessageId == messageId) {
      await _clearMessageSelection();
    } else {
      await _selectMessage(messageId);
    }
  }

  String? _recordMessageInteraction(
    String messageId, {
    String? previousMessageId,
  }) {
    if (messageId.trim().isEmpty) {
      return null;
    }
    _previousTappedMessageId = previousMessageId?.trim().isNotEmpty == true
        ? previousMessageId
        : null;
    _lastTappedMessageId = messageId;
    return messageId;
  }

  bool _shouldArmWebViewAutoScrollTarget(
    String targetMessageId, {
    String? previousMessageId,
  }) {
    return shouldArmWebViewTransitionAutoScrollForTesting(
      targetMessageHasWebView: _messageCanRenderSelectedInlineEmailWebView(
        targetMessageId,
      ),
      previousMessageHasWebView: _messageCanRenderSelectedInlineEmailWebView(
        previousMessageId,
      ),
    );
  }

  String? _effectivePreviousWebViewAutoScrollMessageId(
    String? previousMessageId,
  ) {
    final trimmedPreviousMessageId = previousMessageId?.trim();
    if (trimmedPreviousMessageId?.isNotEmpty == true) {
      return trimmedPreviousMessageId;
    }
    final pendingMessageId = _pendingWebViewAutoScrollMessageId?.trim();
    if (pendingMessageId == null || pendingMessageId.isEmpty) {
      return null;
    }
    if (!_messageCanRenderSelectedInlineEmailWebView(pendingMessageId)) {
      return null;
    }
    return pendingMessageId;
  }

  void _recordAndArmWebViewAutoScrollTarget(
    String messageId, {
    String? previousMessageId,
    _WebViewAutoScrollTransition transition =
        _WebViewAutoScrollTransition.interaction,
  }) {
    final effectivePreviousMessageId =
        _effectivePreviousWebViewAutoScrollMessageId(previousMessageId);
    final targetMessageId = _recordMessageInteraction(
      messageId,
      previousMessageId: effectivePreviousMessageId,
    );
    if (targetMessageId == null || targetMessageId.isEmpty) {
      _cancelLastTappedAutoScroll();
      return;
    }
    if (!_shouldArmWebViewAutoScrollTarget(
      targetMessageId,
      previousMessageId: effectivePreviousMessageId,
    )) {
      _cancelLastTappedAutoScroll();
      return;
    }
    _pendingWebViewAutoScrollMessageId = targetMessageId;
    _pendingWebViewAutoScrollTransition = transition;
    _pendingWebViewAutoScrollRequestId += 1;
    _pendingWebViewCloseFallbackMessageId = null;
    _pendingWebViewCloseFallbackRequestId = null;
  }

  void _cancelLastTappedAutoScroll() {
    if (_pendingWebViewAutoScrollMessageId != null ||
        _pendingWebViewAutoScrollTransition != null ||
        _pendingWebViewCloseFallbackMessageId != null ||
        _pendingWebViewCloseFallbackRequestId != null) {
      _pendingWebViewAutoScrollRequestId += 1;
    }
    _pendingWebViewAutoScrollMessageId = null;
    _pendingWebViewAutoScrollTransition = null;
    _pendingWebViewCloseFallbackMessageId = null;
    _pendingWebViewCloseFallbackRequestId = null;
  }

  bool _matchesPendingWebViewAutoScroll(String messageId, int requestId) {
    return _pendingWebViewAutoScrollMessageId == messageId &&
        _pendingWebViewAutoScrollRequestId == requestId;
  }

  bool _matchesPendingWebViewCloseAutoScroll(String messageId, int requestId) {
    return _matchesPendingWebViewAutoScroll(messageId, requestId) &&
        _pendingWebViewAutoScrollTransition?.isClose == true;
  }

  void _completePendingWebViewAutoScroll(String messageId, int requestId) {
    if (!_matchesPendingWebViewAutoScroll(messageId, requestId)) {
      return;
    }
    _pendingWebViewAutoScrollRequestId += 1;
    _pendingWebViewAutoScrollMessageId = null;
    _pendingWebViewAutoScrollTransition = null;
    _pendingWebViewCloseFallbackMessageId = null;
    _pendingWebViewCloseFallbackRequestId = null;
  }

  Future<void> _clearMessageSelection() async {
    final clearedMessageId = _selectedMessageId;
    if (clearedMessageId == null) return;
    _recordAndArmWebViewAutoScrollTarget(
      clearedMessageId,
      previousMessageId: clearedMessageId,
      transition: _WebViewAutoScrollTransition.close,
    );
    final webViewAutoScrollRequestId = _pendingWebViewAutoScrollRequestId;
    final needsCloseFallback = _shouldRunWebViewCloseAutoScrollFallback(
      closeTransitionPending: _matchesPendingWebViewCloseAutoScroll(
        clearedMessageId,
        webViewAutoScrollRequestId,
      ),
      targetMounted: _isTimelineMessageMounted(clearedMessageId),
    );
    if (_messageCanRenderSelectedInlineEmailWebView(clearedMessageId)) {
      setState(() {
        _selectedInlineEmailWebViewExitMessageId = clearedMessageId;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          _selectedMessageId != clearedMessageId ||
          _selectedInlineEmailWebViewExitMessageId != clearedMessageId) {
        return;
      }
    }
    setState(() {
      _selectedMessageId = null;
      _selectedInlineEmailWebViewExitMessageId = null;
    });
    if (needsCloseFallback) {
      _schedulePendingWebViewCloseAutoScrollFallback(
        clearedMessageId,
        webViewAutoScrollRequestId,
      );
    }
  }

  Future<void> _startMultiSelect(Message message) {
    _clearMultiSelection();
    return Future<void>.value();
  }

  void _toggleMultiSelectMessage(Message message) {
    _clearMultiSelection();
  }

  void _syncSelectionCaches(
    ChatState state, {
    Iterable<Message> extraMessages = const [],
    bool notify = true,
  }) {
    if (!mounted) return;
    final messageById = <String, Message>{
      for (final item in state.items) item.stanzaID: item,
      ...state.quotedMessagesById,
    };
    for (final message in extraMessages) {
      messageById[message.stanzaID] = message;
    }
    final availableIds = messageById.keys.toSet();
    final removedKeys = _messageKeys.keys
        .where((id) => !availableIds.contains(id))
        .toList(growable: false);
    final removedSelections = _multiSelectedMessageIds
        .where((id) => !availableIds.contains(id))
        .toList(growable: false);
    var didChange = false;
    if (_emailWebViewHeightByContentKey.isNotEmpty) {
      _pruneEmailWebViewHeights(availableIds);
    }
    if (removedKeys.isNotEmpty) {
      for (final id in removedKeys) {
        _messageKeys.remove(id);
        _bubbleWidthByMessageId.remove(id);
      }
      didChange = true;
    }
    for (final id in availableIds) {
      if (!_messageKeys.containsKey(id)) {
        _messageKeys[id] = GlobalKey();
        didChange = true;
      }
    }
    if (removedSelections.isNotEmpty) {
      _multiSelectedMessageIds.removeAll(removedSelections);
      for (final id in removedSelections) {
        _selectedMessageSnapshots.remove(id);
      }
      didChange = true;
    }
    if (_multiSelectedMessageIds.isNotEmpty) {
      for (final id in _multiSelectedMessageIds) {
        final message = messageById[id];
        if (message == null) continue;
        if (_selectedMessageSnapshots[id] == message) continue;
        _selectedMessageSnapshots[id] = message;
        didChange = true;
      }
    }
    if (!didChange) return;
    if (!notify) {
      return;
    }
    setState(() {});
  }

  void _ensureAvatarPathCaches({
    required List<RosterItem> rosterItems,
    required List<chat_models.Chat> chatItems,
    required String? selfAvatarPath,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
  }) {
    final sameRoster = identical(rosterItems, _cachedRosterItems);
    final sameChats = identical(chatItems, _cachedChatItems);
    final sameSelfAvatar = selfAvatarPath == _cachedSelfAvatarPath;
    final sameXmppSelf = normalizedXmppSelfJid == _cachedNormalizedXmppSelfJid;
    final sameEmailSelf =
        normalizedEmailSelfJid == _cachedNormalizedEmailSelfJid;
    if (sameRoster &&
        sameChats &&
        sameSelfAvatar &&
        sameXmppSelf &&
        sameEmailSelf) {
      return;
    }
    final rosterAvatarPathsByJid = <String, String>{};
    for (final item in rosterItems) {
      final path = item.avatarPath?.trim();
      if (path == null || path.isEmpty) continue;
      final normalizedJid = normalizedAddressValue(item.jid);
      if (normalizedJid == null) continue;
      rosterAvatarPathsByJid[normalizedJid] = path;
    }
    final chatAvatarPathsByJid = <String, String>{};
    for (final chat in chatItems) {
      final path = (chat.avatarPath ?? chat.contactAvatarPath)?.trim();
      if (path == null || path.isEmpty) continue;
      final normalizedJid = normalizedAddressValue(chat.chatId);
      if (normalizedJid != null && normalizedJid.isNotEmpty) {
        chatAvatarPathsByJid[normalizedJid] = path;
      }
      final normalizedRemoteJid = normalizedAddressValue(chat.peerJid);
      if (normalizedRemoteJid != null && normalizedRemoteJid.isNotEmpty) {
        chatAvatarPathsByJid[normalizedRemoteJid] = path;
      }
    }
    final normalizedSelfJids = <String>{};
    if (normalizedXmppSelfJid != null) {
      normalizedSelfJids.add(normalizedXmppSelfJid);
    }
    if (normalizedEmailSelfJid != null) {
      normalizedSelfJids.add(normalizedEmailSelfJid);
    }
    if (normalizedSelfJids.isNotEmpty && selfAvatarPath?.isNotEmpty == true) {
      final selfAvatarPathValue = selfAvatarPath!;
      for (final selfJid in normalizedSelfJids) {
        rosterAvatarPathsByJid.putIfAbsent(selfJid, () => selfAvatarPathValue);
        chatAvatarPathsByJid.putIfAbsent(selfJid, () => selfAvatarPathValue);
      }
    }
    _cachedRosterItems = rosterItems;
    _cachedChatItems = chatItems;
    _cachedSelfAvatarPath = selfAvatarPath;
    _cachedNormalizedXmppSelfJid = normalizedXmppSelfJid;
    _cachedNormalizedEmailSelfJid = normalizedEmailSelfJid;
    _cachedRosterAvatarPathsByJid = rosterAvatarPathsByJid;
    _cachedChatAvatarPathsByJid = chatAvatarPathsByJid;
  }

  void _ensureMessageCaches({
    required List<Message> items,
    required Map<String, Message> quotedMessagesById,
    required List<Message> searchResults,
    required bool searchFiltering,
    required Map<String, List<String>> attachmentsByMessageId,
    required Map<String, String> groupLeaderByMessageId,
    required Map<int, String> emailFullHtmlByDeltaId,
  }) {
    _reconcilePendingReactionPreviews(items);
    final sameItems = identical(items, _cachedItems);
    final sameQuoted = identical(quotedMessagesById, _cachedQuotedMessagesById);
    final sameSearch = identical(searchResults, _cachedSearchResults);
    final sameSearchFiltering = searchFiltering == _cachedSearchFiltering;
    final sameAttachments = identical(
      attachmentsByMessageId,
      _cachedAttachmentsByMessageId,
    );
    final sameGroupLeaders = identical(
      groupLeaderByMessageId,
      _cachedGroupLeaderByMessageId,
    );
    final sameEmailFullHtml = identical(
      emailFullHtmlByDeltaId,
      _cachedEmailFullHtmlByDeltaId,
    );
    if (sameItems &&
        sameQuoted &&
        sameSearch &&
        sameSearchFiltering &&
        sameAttachments &&
        sameGroupLeaders &&
        sameEmailFullHtml) {
      return;
    }
    final messageById = <String, Message>{
      for (final item in items) item.stanzaID: item,
    };
    for (final entry in quotedMessagesById.entries) {
      messageById.putIfAbsent(entry.key, () => entry.value);
    }
    if (searchFiltering) {
      for (final item in searchResults) {
        messageById[item.stanzaID] = item;
      }
    }
    final activeItems = searchFiltering ? searchResults : items;
    bool isGroupedNonLeader(Message message) {
      final messageId = message.stanzaID;
      final leaderId = groupLeaderByMessageId[messageId];
      return leaderId != null && leaderId != messageId;
    }

    final displayItems = activeItems
        .where((message) => !isGroupedNonLeader(message))
        .toList(growable: false);
    const emptyAttachments = <String>[];
    String messageKey(Message message) => message.stanzaID;
    List<String> attachmentsForMessage(Message message) {
      return attachmentsByMessageId[messageKey(message)] ?? emptyAttachments;
    }

    final filteredItems = displayItems
        .where((message) {
          final hasHtml = message.normalizedHtmlBody?.isNotEmpty == true;
          final hasSubject = message.subject?.trim().isNotEmpty == true;
          final deltaMessageId = message.deltaMsgId;
          final attachments = attachmentsForMessage(message);
          return message.body != null ||
              hasSubject ||
              hasHtml ||
              (deltaMessageId != null && deltaMessageId > 0) ||
              message.error.isNotNone ||
              attachments.isNotEmpty;
        })
        .toList(growable: false);
    _cachedItems = items;
    _cachedQuotedMessagesById = quotedMessagesById;
    _cachedSearchResults = searchResults;
    _cachedSearchFiltering = searchFiltering;
    _cachedAttachmentsByMessageId = attachmentsByMessageId;
    _cachedGroupLeaderByMessageId = groupLeaderByMessageId;
    _cachedEmailFullHtmlByDeltaId = emailFullHtmlByDeltaId;
    _cachedMessageById = messageById;
    _cachedFilteredItems = filteredItems;
    _cachedFilteredItemIndexByStanzaId = <String, int>{
      for (var index = 0; index < filteredItems.length; index += 1)
        filteredItems[index].stanzaID: index,
    };
  }

  void _syncTimelineItems(List<ChatTimelineItem> items) {
    if (identical(items, _cachedTimelineItems)) {
      return;
    }
    final availableIds = <String>{};
    final meetingEmails = <String, ChatTimelineMeetingEmail>{};
    final exactEmailMessageIds = <String>{};
    var orderChanged = items.length != _cachedTimelineItems.length;
    for (var index = 0; index < items.length; index += 1) {
      final item = items[index];
      if (!orderChanged && item.id != _cachedTimelineItems[index].id) {
        orderChanged = true;
      }
      availableIds.add(item.id);
      if (item is! ChatTimelineMessageItem) continue;
      availableIds.add(item.messageModel.stanzaID);
      final meetingEmail = item.meetingEmail;
      if (meetingEmail != null) {
        meetingEmails[meetingEmail.source.stanzaID] = meetingEmail;
        exactEmailMessageIds.addAll(
          meetingEmail.messages.map((part) => part.stanzaID),
        );
      }
    }
    _mountedTimelineItemIds.removeWhere((id) => !availableIds.contains(id));
    final pendingMessageId = _pendingWebViewAutoScrollMessageId;
    if (pendingMessageId != null && !availableIds.contains(pendingMessageId)) {
      _cancelLastTappedAutoScroll();
    }
    if (orderChanged) {
      _timelineItemIndexById = _indexTimelineItems(items);
    }
    _cachedTimelineItems = items;
    _meetingEmailsBySourceId = meetingEmails;
    _exactEmailMessageIds = exactEmailMessageIds;
  }

  void _handleTimelineItemMounted(String itemId) {
    _mountedTimelineItemIds.add(itemId);
  }

  void _handleTimelineItemUnmounted(String itemId) {
    _mountedTimelineItemIds.remove(itemId);
    _maybeSchedulePendingWebViewCloseFallbackForUnmountedItem(itemId);
  }

  void _clearMultiSelection() {
    if (_multiSelectedMessageIds.isEmpty) return;
    setState(() {
      _multiSelectedMessageIds.clear();
      _selectedMessageSnapshots.clear();
    });
  }

  List<Message> _collectSelectedMessages(List<Message> orderedMessages) {
    if (_multiSelectedMessageIds.isEmpty) return const [];
    final selected = <Message>[];
    final presentIds = <String>{};
    for (final message in orderedMessages) {
      final id = message.stanzaID;
      if (_multiSelectedMessageIds.contains(id)) {
        selected.add(message);
        presentIds.add(id);
      }
    }
    if (selected.length == _multiSelectedMessageIds.length) {
      return selected;
    }
    for (final id in _multiSelectedMessageIds) {
      if (presentIds.contains(id)) continue;
      final snapshot = _selectedMessageSnapshots[id];
      if (snapshot != null) {
        selected.add(snapshot);
      }
    }
    return selected;
  }

  Future<void> _selectMessage(String messageId) async {
    if (_selectedMessageId != messageId ||
        _selectedInlineEmailWebViewExitMessageId != null) {
      setState(() {
        _selectedMessageId = messageId;
        _selectedInlineEmailWebViewExitMessageId = null;
      });
    }
  }

  ChatTimelineMessageItem? _timelineMessageItemForId(String? messageId) {
    if (messageId == null || messageId.trim().isEmpty) {
      return null;
    }
    for (final item in _cachedTimelineItems) {
      if (item is! ChatTimelineMessageItem) {
        continue;
      }
      if (item.id == messageId ||
          item.messageModel.stanzaID == messageId ||
          item.meetingEmail?.messages.any(
                (part) => part.stanzaID == messageId,
              ) ==
              true) {
        return item;
      }
    }
    return null;
  }

  String? _timelineItemIdForMessageId(String messageId) {
    return _timelineMessageItemForId(messageId)?.id;
  }

  bool _timelineItemMatchesMessageId(String itemId, String messageId) {
    if (itemId == messageId) {
      return true;
    }
    final timelineItem = _timelineMessageItemForId(messageId);
    if (timelineItem == null) {
      return false;
    }
    return timelineItem.id == itemId ||
        timelineItem.messageModel.stanzaID == itemId;
  }

  bool _isTimelineMessageMounted(String messageId) {
    final timelineItemId = _timelineItemIdForMessageId(messageId);
    if (timelineItemId != null &&
        _mountedTimelineItemIds.contains(timelineItemId)) {
      return true;
    }
    return _mountedTimelineItemIds.contains(messageId);
  }

  void _maybeSchedulePendingWebViewCloseFallbackForUnmountedItem(
    String itemId,
  ) {
    final messageId = _pendingWebViewAutoScrollMessageId;
    if (messageId == null) {
      return;
    }
    final requestId = _pendingWebViewAutoScrollRequestId;
    if (!_matchesPendingWebViewCloseAutoScroll(messageId, requestId)) {
      return;
    }
    final unmountedTarget = _timelineItemMatchesMessageId(itemId, messageId);
    if (!_shouldSwitchWebViewCloseAutoScrollToFallback(
      closeTransitionPending: true,
      unmountedTarget: unmountedTarget,
    )) {
      return;
    }
    _schedulePendingWebViewCloseAutoScrollFallback(messageId, requestId);
  }

  void _schedulePendingWebViewCloseAutoScrollFallback(
    String messageId,
    int requestId,
  ) {
    if (!_matchesPendingWebViewCloseAutoScroll(messageId, requestId)) {
      return;
    }
    if (_pendingWebViewCloseFallbackMessageId == messageId &&
        _pendingWebViewCloseFallbackRequestId == requestId) {
      return;
    }
    _pendingWebViewCloseFallbackMessageId = messageId;
    _pendingWebViewCloseFallbackRequestId = requestId;
    unawaited(_runPendingWebViewCloseAutoScrollFallback(messageId, requestId));
  }

  Future<void> _runPendingWebViewCloseAutoScrollFallback(
    String messageId,
    int requestId,
  ) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !_matchesPendingWebViewCloseAutoScroll(messageId, requestId)) {
      return;
    }
    final timelineItemId = _timelineItemIdForMessageId(messageId) ?? messageId;
    final ready = await _prepareTimelineItemContextForScroll(
      timelineItemId,
      jumpBeforeWaiting: true,
    );
    if (!mounted ||
        !_matchesPendingWebViewCloseAutoScroll(messageId, requestId)) {
      return;
    }
    if (!ready) {
      _completePendingWebViewAutoScroll(messageId, requestId);
      return;
    }
    await _scrollPendingWebViewTransitionTarget(
      messageId,
      requestId: requestId,
    );
  }

  bool _messageCanRenderSelectedInlineEmailWebView(String? messageId) {
    final timelineItem = _timelineMessageItemForId(messageId);
    if (timelineItem == null || !timelineItem.isEmailMessage) {
      return false;
    }
    final locate = context.read;
    final chatState = locate<ChatBloc>().state;
    if (chatState.chat?.isAxichatWelcomeThread == true) {
      return false;
    }
    for (final block in timelineItem.emailBodyBlocks) {
      final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(
        block.resolvedHtmlBody,
      );
      if (normalizedHtmlBody != null &&
          _timelineHtmlDerivation(
                normalizedHtmlBody,
                block.originalHtmlDerivation,
              ) !=
              null) {
        return true;
      }
    }
    if (timelineItem.emailRfcGroupKey != null &&
        !timelineItem.isEmailRfcGroupLeader) {
      return false;
    }
    final resolvedHtmlBody =
        timelineItem.resolvedHtmlBody ??
        resolvedEmailHtmlBodyForMessage(
          message: timelineItem.messageModel,
          emailFullHtmlByDeltaId:
              _cachedEmailFullHtmlByDeltaId ?? const <int, String>{},
          deriveHtmlIfMissing: false,
        );
    final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(resolvedHtmlBody);
    return normalizedHtmlBody != null &&
        _timelineHtmlDerivation(
              normalizedHtmlBody,
              timelineItem.originalHtmlDerivation,
            ) !=
            null;
  }

  List<String> _selectedInlineEmailWebViewHeightCacheKeys(String messageId) {
    final timelineItem = _timelineMessageItemForId(messageId);
    if (timelineItem == null || !timelineItem.isEmailMessage) {
      return const [];
    }
    final locate = context.read;
    final chatState = locate<ChatBloc>().state;
    if (chatState.chat?.isAxichatWelcomeThread == true) {
      return const [];
    }
    final settings = locate<SettingsCubit>().state;
    final autoLoadEmailImages =
        chatState.chat?.allowsEmailRemoteImages(
          globalEnabled: settings.autoLoadEmailImages,
        ) ==
        true;
    final webViewBaseFontSize =
        settings.messageTextSize.fontSize +
        context.sizing.progressIndicatorStrokeWidth;
    final contentKeys = <String>[];

    void addContentKey({
      required Object bubbleContentKey,
      required String normalizedHtmlBody,
      required EmailHtmlDerivation emailDerivation,
      required String originalContentKey,
      required String? messageDatabaseId,
      required String? rawHtmlBody,
    }) {
      final originalContentApproved = _originalEmailContentKeys.contains(
        originalContentKey,
      );
      final emailHtmlContentMode =
          emailDerivation.containsBlockedWebViewContent &&
              originalContentApproved
          ? EmailHtmlContentMode.originalPassive
          : EmailHtmlContentMode.safe;
      final shouldLoadImages =
          autoLoadEmailImages ||
          (messageDatabaseId != null &&
              _loadedEmailImageMessageIds.contains(messageDatabaseId));
      contentKeys.add(
        _emailWebViewHeightCacheKey(
          bubbleContentKey: bubbleContentKey,
          html:
              emailHtmlContentMode == EmailHtmlContentMode.originalPassive &&
                  rawHtmlBody != null
              ? rawHtmlBody
              : normalizedHtmlBody,
          contentMode: emailHtmlContentMode,
          shouldLoadImages: shouldLoadImages,
          baseFontSize: webViewBaseFontSize,
        ),
      );
    }

    for (final block in timelineItem.emailBodyBlocks) {
      final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(
        block.resolvedHtmlBody,
      );
      final emailDerivation = _timelineHtmlDerivation(
        normalizedHtmlBody,
        block.originalHtmlDerivation,
      );
      if (normalizedHtmlBody == null || emailDerivation == null) {
        continue;
      }
      addContentKey(
        bubbleContentKey:
            '${timelineItem.id}_email_block_${block.sourceMessageId}',
        normalizedHtmlBody:
            block.emailDisplayBody?.selectedDisplayHtml ?? normalizedHtmlBody,
        emailDerivation: emailDerivation,
        originalContentKey: _emailOriginalContentKeyForBlock(block),
        messageDatabaseId: block.sourceMessageId,
        rawHtmlBody: block.resolvedHtmlBody,
      );
    }
    if (contentKeys.isNotEmpty) {
      return contentKeys;
    }
    if (timelineItem.emailRfcGroupKey != null &&
        !timelineItem.isEmailRfcGroupLeader) {
      return const [];
    }
    final resolvedHtmlBody =
        timelineItem.resolvedHtmlBody ??
        resolvedEmailHtmlBodyForMessage(
          message: timelineItem.messageModel,
          emailFullHtmlByDeltaId:
              _cachedEmailFullHtmlByDeltaId ?? const <int, String>{},
          deriveHtmlIfMissing: false,
        );
    final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(resolvedHtmlBody);
    final emailDerivation = _timelineHtmlDerivation(
      normalizedHtmlBody,
      timelineItem.originalHtmlDerivation,
    );
    if (normalizedHtmlBody == null || emailDerivation == null) {
      return const [];
    }
    addContentKey(
      bubbleContentKey: timelineItem.id,
      normalizedHtmlBody:
          timelineItem.emailDisplayBody?.selectedDisplayHtml ??
          normalizedHtmlBody,
      emailDerivation: emailDerivation,
      originalContentKey: _emailOriginalContentKeyForMessage(
        timelineItem.messageModel,
      ),
      messageDatabaseId: timelineItem.messageModel.stanzaID,
      rawHtmlBody: resolvedHtmlBody,
    );
    return contentKeys;
  }

  bool _selectedInlineEmailWebViewHasMeasuredHeight(String messageId) {
    final contentKeys = _selectedInlineEmailWebViewHeightCacheKeys(messageId);
    if (contentKeys.isEmpty) {
      return false;
    }
    for (final contentKey in contentKeys) {
      final cachedHeight = _emailWebViewHeightByContentKey[contentKey];
      if (cachedHeight == null ||
          cachedHeight.messageId != messageId ||
          cachedHeight.height <= 0) {
        return false;
      }
    }
    return true;
  }

  void _handleBubbleLayoutAnimationEnd(String messageId) {
    final targetMessageId = _pendingWebViewAutoScrollMessageId;
    if (targetMessageId == null) {
      return;
    }
    final requestId = _pendingWebViewAutoScrollRequestId;
    final lastMessageId = _lastTappedMessageId;
    if (lastMessageId == null || lastMessageId != targetMessageId) {
      _cancelLastTappedAutoScroll();
      return;
    }
    final previousMessageId = _previousTappedMessageId;
    final lastMessageHasWebView = _messageCanRenderSelectedInlineEmailWebView(
      lastMessageId,
    );
    final previousMessageHasWebView =
        _messageCanRenderSelectedInlineEmailWebView(previousMessageId);
    if (!lastMessageHasWebView && !previousMessageHasWebView) {
      _cancelLastTappedAutoScroll();
      return;
    }
    if (lastMessageHasWebView && messageId != lastMessageId) {
      return;
    }
    if (shouldWaitForWebViewTransitionHeightForTesting(
          targetMessageHasWebView: lastMessageHasWebView,
          targetMessageIsSelected: _selectedMessageId == lastMessageId,
        ) &&
        !_selectedInlineEmailWebViewHasMeasuredHeight(lastMessageId)) {
      return;
    }
    if (!lastMessageHasWebView &&
        previousMessageHasWebView &&
        messageId != previousMessageId) {
      return;
    }
    unawaited(
      _scrollPendingWebViewTransitionTarget(
        targetMessageId,
        requestId: requestId,
      ),
    );
  }

  void _handleTimelineUserScrollIntent() {
    _cancelLastTappedAutoScroll();
    _historyFocusController.cancelPendingReveal();
    _historyScrollTargetRequest = null;
    context.read<ChatBloc>().add(const ChatHistoryJumpCancelled());
  }

  Future<void> _scrollPendingWebViewTransitionTarget(
    String messageId, {
    required int requestId,
  }) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_matchesPendingWebViewAutoScroll(messageId, requestId)) {
      return;
    }
    try {
      if (_shouldSuppressPendingWebViewOpenAutoScroll(messageId)) {
        return;
      }
      await _scrollMessageTopIntoView(
        messageId,
        duration: _bubbleFocusDuration,
        pendingWebViewAutoScrollMessageId: messageId,
        pendingWebViewAutoScrollRequestId: requestId,
        suppressWhenTopAnchorVisibleInUpperViewport: true,
      );
    } finally {
      _completePendingWebViewAutoScroll(messageId, requestId);
    }
  }

  _RenderMessageActionWrapBottomAnchor? _messageActionWrapBottomAnchorFor(
    String messageId,
  ) {
    final renderBox = _bubbleTopAnchorRegistry.renderBoxFor(
      _messageActionWrapBottomAnchorId(messageId),
    );
    return renderBox is _RenderMessageActionWrapBottomAnchor ? renderBox : null;
  }

  ({double top, double bottom})? _timelineViewportVerticalBounds() {
    final renderObject = _messageListKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) {
      return null;
    }
    final origin = renderObject.localToGlobal(Offset.zero);
    return (top: origin.dy, bottom: origin.dy + renderObject.size.height);
  }

  bool _shouldSuppressPendingWebViewOpenAutoScroll(String messageId) {
    final actionWrapBottomAnchor = _messageActionWrapBottomAnchorFor(messageId);
    final viewport = _timelineViewportVerticalBounds();
    if (actionWrapBottomAnchor == null || viewport == null) {
      return false;
    }
    final actionWrapBottom = actionWrapBottomAnchor
        .localToGlobal(Offset.zero)
        .dy;
    return shouldSuppressWebViewOpenAutoScrollForTesting(
      targetMessageHasWebView: _messageCanRenderSelectedInlineEmailWebView(
        messageId,
      ),
      targetMessageIsSelected: _selectedMessageId == messageId,
      actionWrapBottom: actionWrapBottom,
      actionWrapHeight: actionWrapBottomAnchor.actionWrapHeight,
      viewportTop: viewport.top,
      viewportBottom: viewport.bottom,
    );
  }

  Future<RenderBox?> _waitForBubbleTopAnchor(
    String messageId, {
    String? pendingWebViewAutoScrollMessageId,
    int? pendingWebViewAutoScrollRequestId,
  }) async {
    for (var attempt = 0; attempt < 4; attempt += 1) {
      final renderBox = _bubbleTopAnchorRegistry.renderBoxFor(messageId);
      if (renderBox != null) {
        return renderBox;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          (pendingWebViewAutoScrollMessageId != null &&
              _pendingWebViewAutoScrollMessageId !=
                  pendingWebViewAutoScrollMessageId) ||
          (pendingWebViewAutoScrollRequestId != null &&
              _pendingWebViewAutoScrollRequestId !=
                  pendingWebViewAutoScrollRequestId)) {
        return null;
      }
    }
    return _bubbleTopAnchorRegistry.renderBoxFor(messageId);
  }

  Future<bool> _scrollMessageTopIntoView(
    String messageId, {
    required Duration duration,
    String? meetingSourceMessageId,
    String? pendingWebViewAutoScrollMessageId,
    int? pendingWebViewAutoScrollRequestId,
    bool suppressWhenTopAnchorVisibleInUpperViewport = false,
    bool Function()? isCurrent,
  }) => _duringHistorySeek(() async {
    final meetingCard = meetingSourceMessageId == null
        ? null
        : _meetingCardAnchorRegistry.renderBoxFor(meetingSourceMessageId);
    final renderBox =
        meetingCard != null && meetingCard.hasSize && !meetingCard.size.isEmpty
        ? meetingCard
        : await _waitForBubbleTopAnchor(
            messageId,
            pendingWebViewAutoScrollMessageId:
                pendingWebViewAutoScrollMessageId,
            pendingWebViewAutoScrollRequestId:
                pendingWebViewAutoScrollRequestId,
          );
    if (isCurrent?.call() == false ||
        renderBox == null ||
        !_scrollController.hasClients ||
        !_scrollController.position.hasPixels ||
        (pendingWebViewAutoScrollMessageId != null &&
            _pendingWebViewAutoScrollMessageId !=
                pendingWebViewAutoScrollMessageId) ||
        (pendingWebViewAutoScrollRequestId != null &&
            _pendingWebViewAutoScrollRequestId !=
                pendingWebViewAutoScrollRequestId)) {
      return false;
    }
    if (suppressWhenTopAnchorVisibleInUpperViewport) {
      final viewport = _timelineViewportVerticalBounds();
      final anchorTop = viewport == null
          ? null
          : renderBox.localToGlobal(Offset.zero).dy;
      if (viewport != null &&
          shouldSuppressWebViewTopAnchorAutoScrollForTesting(
            anchorTop: anchorTop,
            viewportTop: viewport.top,
            viewportBottom: viewport.bottom,
          )) {
        return false;
      }
    }
    final position = _scrollController.position;
    Future<void> reveal(RenderBox target, Duration duration) =>
        position.ensureVisible(
          target,
          alignment: _visualTopAlignmentForScrollPosition(),
          duration: duration,
          curve: _bubbleFocusCurve,
          alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        );
    await reveal(renderBox, duration);
    if (meetingSourceMessageId != null && renderBox == meetingCard) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          isCurrent?.call() == false ||
          !_scrollController.hasClients ||
          _scrollController.position != position) {
        return false;
      }
      final currentCard = _meetingCardAnchorRegistry.renderBoxFor(
        meetingSourceMessageId,
      );
      if (currentCard != null &&
          currentCard.hasSize &&
          !currentCard.size.isEmpty) {
        await reveal(currentCard, Duration.zero);
      }
    }
    return true;
  });

  double _visualTopAlignmentForScrollPosition() {
    final position = _scrollController.position;
    if (position.axisDirection == AxisDirection.up ||
        position.axisDirection == AxisDirection.left) {
      return 1.0;
    }
    return 0.0;
  }

  BuildContext? get _unreadDividerContext {
    return _unreadDividerKey.currentContext;
  }

  Future<bool> _waitForUnreadDividerContext() async {
    if (_unreadDividerContext != null) {
      return true;
    }
    for (var attempt = 0; attempt < 8; attempt += 1) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) {
        return false;
      }
      if (_unreadDividerContext != null) {
        return true;
      }
    }
    return _unreadDividerContext != null;
  }

  Future<void> _handleUnreadBoundaryScrollRequest({required int requestId}) =>
      _duringHistorySeek(() => _scrollUnreadBoundary(requestId: requestId));

  Future<void> _scrollUnreadBoundary({required int requestId}) async {
    var didScrollToDivider = false;
    var waitingForEmailLayout = false;
    try {
      final dividerPrepared = await _prepareTimelineItemContextForScroll(
        ChatBloc.unreadDividerScrollTargetMessageId,
        jumpBeforeWaiting: true,
        isCurrent: () => _unreadDividerScrollRequestActive(requestId),
      );
      if (!dividerPrepared || !_unreadDividerScrollRequestActive(requestId)) {
        return;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!_unreadDividerScrollRequestActive(requestId)) return;
      final ready = await _waitForUnreadDividerContext();
      final dividerContext = _unreadDividerContext;
      if (!_unreadDividerScrollRequestActive(requestId) ||
          !ready ||
          dividerContext == null ||
          !dividerContext.mounted) {
        return;
      }

      await _alignUnreadDivider(dividerContext);
      if (!_unreadDividerScrollRequestActive(requestId)) return;
      if (!_unreadDividerLayoutReady()) {
        waitingForEmailLayout = true;
        return;
      }
      if (_unreadDividerContext != dividerContext || !dividerContext.mounted) {
        return;
      }

      await _alignUnreadDivider(dividerContext);
      if (!_unreadDividerScrollRequestActive(requestId)) return;
      waitingForEmailLayout = !_unreadDividerLayoutReady();
      didScrollToDivider =
          !waitingForEmailLayout &&
          _unreadDividerContext == dividerContext &&
          dividerContext.mounted;
    } finally {
      if (didScrollToDivider) {
        _completeUnreadDividerScrollRequest(requestId);
      } else if (_activeUnreadDividerScrollRequestId == requestId) {
        _activeUnreadDividerScrollRequestId = 0;
        if (!waitingForEmailLayout) {
          _retryOrAbandonUnreadDividerScrollRequest(requestId);
        }
      }
    }
  }

  bool _unreadDividerLayoutReady() {
    final dividerIndex = _displayedTimelineItemIndex(
      ChatBloc.unreadDividerScrollTargetMessageId,
    );
    return dividerIndex != null &&
        _emailTimelineLayoutReady(
          context.read<ChatBloc>().state,
          unreadDividerIndex: dividerIndex,
        );
  }

  Future<void> _alignUnreadDivider(BuildContext dividerContext) async {
    await Scrollable.ensureVisible(
      dividerContext,
      alignment: _visualTopAlignmentForScrollPosition(),
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      duration: Duration.zero,
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  bool _unreadDividerScrollRequestActive(int requestId) {
    return mounted &&
        !_initialUnreadDividerAutoScrollSuppressed &&
        _activeUnreadDividerScrollRequestId == requestId;
  }

  bool _hasMessageContext(String messageId) {
    return _messageKeys[messageId]?.currentContext != null;
  }

  int? _displayedMessageIndex(String messageId) {
    return _cachedFilteredItemIndexByStanzaId[messageId];
  }

  ({int min, int max})? _mountedMessageIndexRange() {
    int? minIndex;
    int? maxIndex;
    for (var index = 0; index < _cachedFilteredItems.length; index += 1) {
      final messageId = _cachedFilteredItems[index].stanzaID;
      if (_messageKeys[messageId]?.currentContext == null) {
        continue;
      }
      minIndex = minIndex == null ? index : math.min(minIndex, index);
      maxIndex = maxIndex == null ? index : math.max(maxIndex, index);
    }
    if (minIndex == null || maxIndex == null) {
      return null;
    }
    return (min: minIndex, max: maxIndex);
  }

  bool _hasTimelineItemContext(String itemId) {
    return _mountedTimelineItemIds.contains(itemId);
  }

  int? _displayedTimelineItemIndex(String itemId) =>
      _timelineItemIndexById[itemId];

  bool _hasCachedTimelineItem(String itemId) {
    return _displayedTimelineItemIndex(itemId) != null;
  }

  ({int min, int max})? _mountedTimelineItemIndexRange() {
    int? minIndex;
    int? maxIndex;
    for (var index = 0; index < _cachedTimelineItems.length; index += 1) {
      final itemId = _cachedTimelineItems[index].id;
      if (!_mountedTimelineItemIds.contains(itemId)) {
        continue;
      }
      minIndex = minIndex == null ? index : math.min(minIndex, index);
      maxIndex = maxIndex == null ? index : math.max(maxIndex, index);
    }
    if (minIndex == null || maxIndex == null) {
      return null;
    }
    return (min: minIndex, max: maxIndex);
  }

  Future<bool> _waitForIndexedContext(
    bool Function() hasTargetContext, {
    required bool Function() canSeek,
  }) async {
    if (hasTargetContext()) {
      return true;
    }
    for (var attempt = 0; attempt < 8; attempt += 1) {
      await WidgetsBinding.instance.endOfFrame;
      if (!canSeek()) {
        return false;
      }
      if (hasTargetContext()) {
        return true;
      }
    }
    return hasTargetContext();
  }

  Future<bool> _prepareIndexedContextForScroll({
    required int? Function() targetIndex,
    required int Function() itemCount,
    required bool Function() hasTargetContext,
    required ({int min, int max})? Function() mountedIndexRange,
    bool jumpBeforeWaiting = false,
    bool Function()? isCurrent,
  }) async {
    bool canSeek() => mounted && (isCurrent?.call() ?? true);
    if (!canSeek()) return false;
    if (jumpBeforeWaiting
        ? hasTargetContext()
        : await _waitForIndexedContext(hasTargetContext, canSeek: canSeek)) {
      return true;
    }
    if (!canSeek()) return false;
    if (!_scrollController.hasClients ||
        !_scrollController.position.hasPixels) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!canSeek() || !_scrollController.hasClients) {
      return false;
    }
    final position = _scrollController.position;
    if (!position.hasPixels) {
      return false;
    }
    var lowerOffsetBound = 0.0;
    var upperOffsetBound = double.infinity;
    final attemptedOffsets = <double>[];
    double currentUpperOffsetBound() {
      final maxScrollExtent = math.max(0.0, position.maxScrollExtent);
      return upperOffsetBound.isFinite
          ? math.min(upperOffsetBound, maxScrollExtent)
          : maxScrollExtent;
    }

    double clampOffset(double offset) {
      final maxScrollExtent = math.max(0.0, position.maxScrollExtent);
      return offset.clamp(0.0, maxScrollExtent).toDouble();
    }

    bool wasAttempted(double offset) {
      for (final attempted in attemptedOffsets) {
        if ((attempted - offset).abs() < 1) {
          return true;
        }
      }
      return false;
    }

    for (var attempt = 0; attempt < 14; attempt += 1) {
      if (!canSeek()) return false;
      if (jumpBeforeWaiting
          ? hasTargetContext()
          : await _waitForIndexedContext(hasTargetContext, canSeek: canSeek)) {
        return true;
      }
      if (!canSeek() ||
          !_scrollController.hasClients ||
          _scrollController.position != position) {
        return false;
      }
      final currentTargetIndex = targetIndex();
      final currentItemCount = itemCount();
      if (currentTargetIndex == null || currentItemCount <= 0) {
        if (jumpBeforeWaiting) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) {
            return false;
          }
        }
        continue;
      }
      final maxScrollExtent = math.max(0.0, position.maxScrollExtent);
      final mountedRange = mountedIndexRange();
      double targetOffset;
      if (mountedRange == null) {
        targetOffset = currentItemCount <= 1
            ? _scrollController.offset
            : clampOffset(
                maxScrollExtent * (currentTargetIndex / (currentItemCount - 1)),
              );
      } else if (currentTargetIndex > mountedRange.max) {
        lowerOffsetBound = math.max(lowerOffsetBound, _scrollController.offset);
        targetOffset = clampOffset(
          (lowerOffsetBound + currentUpperOffsetBound()) / 2,
        );
        if ((targetOffset - _scrollController.offset).abs() < 1) {
          targetOffset = currentUpperOffsetBound();
        }
      } else if (currentTargetIndex < mountedRange.min) {
        upperOffsetBound = math.min(upperOffsetBound, _scrollController.offset);
        targetOffset = clampOffset((lowerOffsetBound + upperOffsetBound) / 2);
        if ((targetOffset - _scrollController.offset).abs() < 1) {
          targetOffset = lowerOffsetBound;
        }
      } else {
        targetOffset = _scrollController.offset;
      }
      if ((_scrollController.offset - targetOffset).abs() < 1 &&
          wasAttempted(targetOffset)) {
        break;
      }
      if (wasAttempted(targetOffset)) {
        final lowerCandidate = clampOffset(lowerOffsetBound);
        final upperCandidate = clampOffset(currentUpperOffsetBound());
        if (!wasAttempted(lowerCandidate) &&
            (_scrollController.offset - lowerCandidate).abs() >= 1) {
          targetOffset = lowerCandidate;
        } else if (!wasAttempted(upperCandidate) &&
            (_scrollController.offset - upperCandidate).abs() >= 1) {
          targetOffset = upperCandidate;
        } else {
          break;
        }
      }
      attemptedOffsets.add(targetOffset);
      if ((_scrollController.offset - targetOffset).abs() < 1) {
        if (jumpBeforeWaiting) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) {
            return false;
          }
        }
        continue;
      }
      _scrollController.jumpTo(targetOffset);
      if (jumpBeforeWaiting) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) {
          return false;
        }
      }
    }
    return canSeek() && hasTargetContext();
  }

  Future<bool> _prepareMessageContextForScroll(
    String Function() resolveMessageId, {
    bool Function()? isCurrent,
  }) {
    return _prepareIndexedContextForScroll(
      targetIndex: () => _displayedMessageIndex(resolveMessageId()),
      itemCount: () => _cachedFilteredItems.length,
      hasTargetContext: () => _hasMessageContext(resolveMessageId()),
      mountedIndexRange: _mountedMessageIndexRange,
      isCurrent: isCurrent,
    );
  }

  Future<bool> _prepareTimelineItemContextForScroll(
    String itemId, {
    bool jumpBeforeWaiting = false,
    bool Function()? isCurrent,
  }) {
    return _duringHistorySeek(
      () => _prepareIndexedContextForScroll(
        targetIndex: () => _displayedTimelineItemIndex(itemId),
        itemCount: () => _cachedTimelineItems.length,
        hasTargetContext: () => _hasTimelineItemContext(itemId),
        mountedIndexRange: _mountedTimelineItemIndexRange,
        jumpBeforeWaiting: jumpBeforeWaiting,
        isCurrent: isCurrent,
      ),
    );
  }

  Future<T> _duringHistorySeek<T>(Future<T> Function() action) async {
    final seek = Object();
    _historySeeks.add(seek);
    try {
      return await action();
    } finally {
      _historySeeks.remove(seek);
      if (mounted && _historySeeks.isEmpty) _scheduleReadThresholdSync();
    }
  }

  Future<bool> _revealHistoryItem(Object key) async {
    if (key is! String) return false;
    return _duringHistorySeek(() async {
      final ready = await _prepareTimelineItemContextForScroll(
        key,
        jumpBeforeWaiting: true,
        isCurrent: () => _historyFocusController.isFocusRequestCurrent(key),
      );
      if (!mounted ||
          !ready ||
          !_historyFocusController.isFocusRequestCurrent(key)) {
        return false;
      }
      final rowContext = _historyFocusController.itemContext(key);
      if (rowContext == null || !rowContext.mounted) return false;
      await Scrollable.ensureVisible(
        rowContext,
        alignment: key == _replySource?.itemKey || key == _editSource?.itemKey
            ? _visualTopAlignmentForScrollPosition()
            : 0.0,
      );
      return mounted && _historyFocusController.isFocusRequestCurrent(key);
    });
  }

  void _enterHistoryItem(String key) {
    if (!widget.active || !_routeIsCurrent) return;
    for (final item in _cachedTimelineItems) {
      if (item.id != key) continue;
      if (item is ChatTimelineMessageItem) {
        final message = item.messageModel;
        unawaited(_selectMessage(message.stanzaID));
        _reportReadThresholdIds({
          ..._reportedReadThresholdMessageIds,
          ..._readIdsForMessageRow(message.stanzaID),
        });
      }
      return;
    }
    _showSnackbar(context.l10n.chatHistoryTargetUnavailable);
  }

  Future<void> _handleScrollTargetRequest(String messageId) async {
    final request = Object();
    _historyScrollTargetRequest = request;
    try {
      await _duringHistorySeek(
        () => _scrollToRequestedMessage(messageId, request: request),
      );
    } finally {
      if (_historyScrollTargetRequest == request) {
        _historyScrollTargetRequest = null;
      }
    }
  }

  Future<void> _scrollToRequestedMessage(
    String requestedMessageId, {
    required Object request,
  }) async {
    if (_pinnedPanelVisible) {
      _closePinnedMessages();
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || _historyScrollTargetRequest != request) return;
    final scope = FocusScope.of(context);
    FocusNode? focusedControl() {
      FocusNode? node = scope.focusedChild;
      while (node is FocusScopeNode && node.focusedChild != null) {
        node = node.focusedChild;
      }
      return node;
    }

    final origin = focusedControl();
    bool isCurrent() =>
        mounted &&
        widget.active &&
        _historyScrollTargetRequest == request &&
        focusedControl() == origin;
    String resolveMessageId() {
      final meetingEmail = _timelineMessageItemForId(
        requestedMessageId,
      )?.meetingEmail;
      return meetingEmail == null
          ? requestedMessageId
          : meetingEmail.source.stanzaID;
    }

    await WidgetsBinding.instance.endOfFrame;
    final ready = await _prepareMessageContextForScroll(
      resolveMessageId,
      isCurrent: isCurrent,
    );
    if (!mounted || !isCurrent()) return;
    if (!ready) {
      _showSnackbar(context.l10n.chatHistoryTargetUnavailable);
      return;
    }
    final messageId = resolveMessageId();
    if (!_meetingEmailsBySourceId.containsKey(messageId)) {
      _recordMessageInteraction(
        messageId,
        previousMessageId: _selectedMessageId,
      );
      if (_selectedMessageId != messageId) {
        await _selectMessage(messageId);
      }
    }
    final positioned = await _scrollMessageTopIntoView(
      messageId,
      duration: _bubbleFocusDuration,
      meetingSourceMessageId: requestedMessageId,
      isCurrent: isCurrent,
    );
    if (!mounted || !isCurrent()) return;
    final item = _timelineMessageItemForId(messageId);
    if (item == null) {
      _showSnackbar(context.l10n.chatHistoryTargetUnavailable);
      return;
    }
    await _historyFocusController.focusItem(
      item.id,
      reveal: item.meetingEmail == null || !positioned,
    );
  }

  void _initializeComposerDelivery(ChatState state) {
    _recipients = [_newPinnedRecipient()];
    _selectedDeliveryMode = null;
    if (widget.composerTransport != null) return;
    final settings = context.read<SettingsCubit>();
    final rememberedMode = settings.conversationDeliveryMode(
      _chatAtOpen.chatId,
    );
    final modes = _deliveryModes(
      _chatAtOpen,
      state,
      settings.state,
      context.read<ProfileCubit>().state.jid,
    );
    _selectedDeliveryMode = modes.contains(rememberedMode)
        ? rememberedMode
        : modes.contains(_deliveryMode)
        ? null
        : modes.singleOrNull;
    if (_selectedDeliveryMode?.transport case final transport?) {
      _replacePinnedTarget(_newPinnedRecipient(transport).target);
    }
  }

  @override
  void initState() {
    super.initState();
    final initialState = context.read<ChatBloc>().state;
    _initializeComposerDelivery(initialState);
    _emojiPopoverController = AxiPopoverController();
    _recreateInlineComposer();
    widget.backController?._attach(
      widget.initialChat.chatId,
      _requestBack,
      _preparePaneExit,
    );
    _scrollController = ScrollController()
      ..addListener(_scheduleReadThresholdSync);
    _syncSelectionCaches(context.read<ChatBloc>().state, notify: false);
    _scheduleReadThresholdSync();
    _syncChatTimelineLoadingOverlayTimeout(initialState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _handlePendingUnreadDividerScroll(context.read<ChatBloc>().state);
    });
    unawaited(_loadDemoPendingAttachments(_chatAtOpen));
    if (initialState.messagesLoaded) {
      _hydrateAnimatedMessages(initialState.items);
    }
    _composerHandoffSubscription = context
        .read<ComposerHandoffQueue>()
        .stream
        .listen(_handleComposerHandoff);
    _composerSeedConsumptionSubscription = _composerSeedConsumptionRequests
        .stream
        .asyncMap((_) => _consumePendingComposerSeeds())
        .listen((_) {});
    _queueComposerSeedConsumption();
    context.read<ChatBloc>().add(
      ChatSettingsUpdated(
        _settingsSnapshotFromState(context.read<SettingsCubit>().state),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _ChatSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isOpen && widget.isOpen) {
      _recipientInputController.clear();
      _xmppRecipientInputController.clear();
      _initializeComposerDelivery(context.read<ChatBloc>().state);
      _inlineComposerError = null;
    }
    if (widget.active != oldWidget.active) _refreshReadVisibility();
    if (oldWidget.active && !widget.active) {
      _historyScrollTargetRequest = null;
      _historyFocusController.cancelPendingReveal();
    }
    if (!oldWidget.active && widget.active) {
      _consumePendingOpenMessageSelection(context.read<ChatsCubit>().state);
    }
    if (oldWidget.backController == widget.backController) {
      return;
    }
    oldWidget.backController?._detach(_requestBack);
    widget.backController?._attach(
      widget.initialChat.chatId,
      _requestBack,
      _preparePaneExit,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasCurrent = _routeIsCurrent;
    _routeIsCurrent = AxiRouteVisibility.isCurrentOf(context);
    final chatsState = context.read<ChatsCubit>().state;
    _consumePendingOpenMessageSelection(chatsState);
    _syncChatTimelineLoadingOverlayTimeout(context.read<ChatBloc>().state);
    _syncChatRoute();
    if (wasCurrent != _routeIsCurrent) _refreshReadVisibility();
    _updateChatRouteHistoryEntry();
    _syncEmailComposerWatermark(chatState: context.read<ChatBloc>().state);
  }

  @override
  void dispose() {
    widget.backController?._detach(_requestBack);
    _historyFocusController.dispose();
    _cancelInlineAttachmentPreparation();
    unawaited(
      _deleteInlineStagedAttachments(_unsubmittedInlinePendingAttachments()),
    );
    unawaited(_composerHandoffSubscription?.cancel());
    unawaited(_composerSeedConsumptionSubscription.cancel());
    unawaited(_composerSeedConsumptionRequests.close());
    _resetChatTimelineLoadingTimeout(notify: false);
    _scrollController.dispose();
    _emojiPopoverController.dispose();
    _recipientInputController.dispose();
    _recipientInputFocusNode.dispose();
    _xmppRecipientInputController.dispose();
    _xmppRecipientInputFocusNode.dispose();
    _bubbleRegionRegistry.clear();
    _bubbleTopAnchorRegistry.clear();
    _meetingCardAnchorRegistry.clear();
    _clearChatRouteHistoryEntry();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: _scaffoldMessengerKey,
      child: BlocBuilder<ChatSearchCubit, ChatSearchState>(
        builder: (context, searchState) {
          final searchFiltering =
              searchState.active && searchState.hasSearchCriteria;
          final searchResults = searchState.results;
          final profileJid = context.watch<ProfileCubit>().state.jid;
          final trimmedProfileJid = profileJid.trim();
          final String? selfJid = trimmedProfileJid.isNotEmpty
              ? trimmedProfileJid
              : null;
          final selfIdentity = SelfAvatar(
            jid: selfJid,
            avatar: Avatar.tryParse(
              path: context.watch<ProfileCubit>().state.avatarPath,
              hash: null,
            ),
            hydrating: context.watch<ProfileCubit>().state.avatarHydrating,
          );
          final showToast = ShadToaster.maybeOf(context)?.show;
          return MultiBlocListener(
            listeners: [
              BlocListener<SettingsCubit, SettingsState>(
                listenWhen: (previous, current) =>
                    previous.language != current.language ||
                    previous.chatReadReceipts != current.chatReadReceipts ||
                    previous.emailReadReceipts != current.emailReadReceipts ||
                    previous.autoLoadEmailImages !=
                        current.autoLoadEmailImages ||
                    previous.autoDownloadImages != current.autoDownloadImages ||
                    previous.autoDownloadVideos != current.autoDownloadVideos ||
                    previous.autoDownloadDocuments !=
                        current.autoDownloadDocuments ||
                    previous.autoDownloadArchives !=
                        current.autoDownloadArchives ||
                    previous.emailComposerWatermarkEnabled !=
                        current.emailComposerWatermarkEnabled,
                listener: (context, settings) {
                  context.read<ChatBloc>().add(
                    ChatSettingsUpdated(_settingsSnapshotFromState(settings)),
                  );
                  _syncEmailComposerWatermark(
                    chatState: context.read<ChatBloc>().state,
                    settings: settings,
                  );
                },
              ),
              BlocListener<SettingsCubit, SettingsState>(
                listenWhen: (previous, current) =>
                    previous.endpointConfig != current.endpointConfig,
                listener: (context, settings) {
                  final emailService = settings.endpointConfig.smtpEnabled
                      ? context.read<EmailService>()
                      : null;
                  context.read<ChatBloc>().add(
                    ChatEmailServiceUpdated(emailService),
                  );
                },
              ),
              BlocListener<ChatSearchCubit, ChatSearchState>(
                listenWhen: (previous, current) =>
                    previous.active != current.active ||
                    !identical(previous.results, current.results),
                listener: (context, searchState) {
                  if (!mounted) return;
                  _syncSelectionCaches(
                    context.read<ChatBloc>().state,
                    extraMessages: searchState.active
                        ? searchState.results
                        : const [],
                  );
                  if (searchState.active) {
                    context.read<ChatBloc>().add(
                      ChatRenderedMessagesHydrationRequested(
                        searchState.results,
                        allowOffWindowEmailContentHydration: true,
                      ),
                    );
                    _openChatSearch();
                    return;
                  }
                  if (_chatRoute.isSearch) {
                    _returnToMainRoute();
                  }
                },
              ),
              BlocListener<CalendarBloc, CalendarState>(
                listenWhen: (previous, current) =>
                    previous.isLoading != current.isLoading,
                listener: _handleCalendarImportStateChanged,
              ),
              BlocListener<ChatsCubit, ChatsState>(
                listenWhen: (previous, current) =>
                    previous.openChatRoute != current.openChatRoute,
                listener: (context, chatsState) {
                  if (!widget.syncWithOpenChatRoute ||
                      chatsState.openJid != widget.initialChat.chatId) {
                    return;
                  }
                  if (!mounted) return;
                  final storedRoute = chatsState.openChatRoute;
                  if (_chatRoute == storedRoute) return;
                  final nextRoute = _resolvedStoredChatRoute(
                    route: storedRoute,
                    state: context.read<ChatBloc>().state,
                  );
                  if (nextRoute == _chatRoute) {
                    if (nextRoute != storedRoute) {
                      context.read<ChatsCubit>().setOpenChatRoute(
                        route: nextRoute,
                      );
                    }
                    return;
                  }
                  _setChatRoute(nextRoute);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.toastId != current.toastId &&
                    current.toast != null,
                listener: (context, state) {
                  final toast = state.toast;
                  final show = showToast;
                  if (toast == null || show == null) return;
                  final l10n = context.l10n;
                  const actionLabel = null;
                  const VoidCallback? onAction = null;
                  final toastTitle =
                      toast.title ??
                      switch (toast.variant) {
                        ChatToastVariant.destructive => l10n.toastWhoopsTitle,
                        ChatToastVariant.warning => l10n.toastHeadsUpTitle,
                        ChatToastVariant.info => l10n.toastAllSetTitle,
                      };
                  final toastMessage =
                      toast.encryptionFailure?.label(l10n) ??
                      toast.messageText ??
                      toast.message?.label(
                        l10n,
                        moderationAction: toast.messageActionLabel,
                        moderationTarget: toast.messageTargetLabel,
                      );
                  final toastWidget = switch (toast.variant) {
                    ChatToastVariant.destructive => FeedbackToast.error(
                      title: toastTitle,
                      message: toastMessage,
                      actionLabel: actionLabel,
                      onAction: onAction,
                    ),
                    ChatToastVariant.warning => FeedbackToast.warning(
                      title: toastTitle,
                      message: toastMessage,
                      actionLabel: actionLabel,
                      onAction: onAction,
                    ),
                    ChatToastVariant.info => FeedbackToast.success(
                      title: toastTitle,
                      message: toastMessage,
                      actionLabel: actionLabel,
                      onAction: onAction,
                    ),
                  };
                  show(toastWidget);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.pendingForwardDraft !=
                        current.pendingForwardDraft &&
                    current.pendingForwardDraft != null,
                listener: (context, state) {
                  final draft = state.pendingForwardDraft;
                  if (draft == null) {
                    return;
                  }
                  if (!widget.active) {
                    context.read<ChatBloc>().add(
                      const ChatForwardDraftConsumed(),
                    );
                    return;
                  }
                  openComposeDraft(
                    context,
                    jids: const [''],
                    subject: _forwardDraftSubject(context.l10n, draft),
                    forwardedBlocks: draft.forwardedBlocks,
                    forwardedSourceAttachmentMetadataIds:
                        draft.attachmentMetadataIds,
                  );
                  _clearMultiSelection();
                  context.read<ChatBloc>().add(
                    const ChatForwardDraftConsumed(),
                  );
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.openChatRequestId != current.openChatRequestId,
                listener: (context, state) {
                  if (!widget.active) return;
                  final targetJid = state.openChatJid;
                  if (targetJid == null || targetJid.trim().isEmpty) {
                    return;
                  }
                  context.read<ChatsCubit>().openChat(jid: targetJid);
                },
              ),
              BlocListener<ChatsCubit, ChatsState>(
                listenWhen: (previous, current) =>
                    previous.pendingOpenMessageRequestId !=
                        current.pendingOpenMessageRequestId ||
                    previous.pendingOpenMessageReferenceId !=
                        current.pendingOpenMessageReferenceId ||
                    previous.pendingOpenMessageChatJid !=
                        current.pendingOpenMessageChatJid,
                listener: (context, state) {
                  _consumePendingOpenMessageSelection(state);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    current.scrollTargetMessageId != null &&
                    (current.scrollTargetMessageId ==
                            ChatBloc.unreadDividerScrollTargetMessageId
                        ? _initialUnreadScrollPending(current) &&
                              (previous.scrollTargetRequestId !=
                                      current.scrollTargetRequestId ||
                                  previous.messagesLoaded !=
                                      current.messagesLoaded ||
                                  previous.items != current.items ||
                                  previous.unreadBoundaryMessageId !=
                                      current.unreadBoundaryMessageId ||
                                  previous.emailFullMessageLoading !=
                                      current.emailFullMessageLoading ||
                                  previous.emailTimelineBodies !=
                                      current.emailTimelineBodies ||
                                  previous.emailContentPreparationRevision !=
                                      current.emailContentPreparationRevision)
                        : previous.scrollTargetRequestId !=
                              current.scrollTargetRequestId),
                listener: (_, state) {
                  final messageId = state.scrollTargetMessageId;
                  if (messageId == null || messageId.trim().isEmpty) {
                    return;
                  }
                  if (messageId ==
                      ChatBloc.unreadDividerScrollTargetMessageId) {
                    _handlePendingUnreadDividerScroll(state);
                    return;
                  }
                  unawaited(_handleScrollTargetRequest(messageId));
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.chat?.chatId != current.chat?.chatId ||
                    previous.messagesLoaded != current.messagesLoaded ||
                    previous.items != current.items ||
                    previous.emailContentPreparationRevision !=
                        current.emailContentPreparationRevision ||
                    previous.initialUnreadBootstrapStatus !=
                        current.initialUnreadBootstrapStatus ||
                    previous.scrollTargetMessageId !=
                        current.scrollTargetMessageId ||
                    previous.scrollTargetRequestId !=
                        current.scrollTargetRequestId,
                listener: (_, state) {
                  _syncInitialEmailViewportWarmup(state);
                  _syncChatTimelineLoadingOverlayTimeout(state);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.emailServiceAvailable !=
                        current.emailServiceAvailable ||
                    previous.chat?.defaultTransport !=
                        current.chat?.defaultTransport ||
                    previous.chat?.emailComposerWatermarkEnabled !=
                        current.chat?.emailComposerWatermarkEnabled,
                listener: (_, state) {
                  _syncEmailComposerWatermark(chatState: state);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.focused?.stanzaID != current.focused?.stanzaID ||
                    previous.chat?.chatId != current.chat?.chatId,
                listener: (_, state) {
                  final nextRoute = _resolvedStoredChatRoute(
                    route: _chatRoute,
                    state: state,
                  );
                  if (nextRoute == _chatRoute) {
                    return;
                  }
                  _setChatRoute(nextRoute);
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    !_hydratedAnimatedMessages &&
                    current.messagesLoaded &&
                    (previous.items != current.items ||
                        previous.messagesLoaded != current.messagesLoaded),
                listener: (_, state) => _hydrateAnimatedMessages(state.items),
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.items != current.items ||
                    previous.quotedMessagesById != current.quotedMessagesById,
                listener: (context, state) {
                  final searchState = context.read<ChatSearchCubit>().state;
                  _syncSelectionCaches(
                    state,
                    extraMessages: searchState.active
                        ? searchState.results
                        : const [],
                  );
                },
              ),
              BlocListener<ChatBloc, ChatState>(
                listenWhen: (previous, current) =>
                    previous.chat?.chatId != current.chat?.chatId ||
                    previous.items != current.items ||
                    previous.messagesLoaded != current.messagesLoaded ||
                    previous.scrollTargetMessageId !=
                        current.scrollTargetMessageId ||
                    previous.initialUnreadBootstrapStatus !=
                        current.initialUnreadBootstrapStatus,
                listener: (_, _) => _scheduleReadThresholdSync(),
              ),
            ],
            child: BlocBuilder<ChatBloc, ChatState>(
              builder: (context, state) {
                ProfileState? profileState() =>
                    context.watch<ProfileCubit>().state;
                ChatsState? chatsState() => context.watch<ChatsCubit>().state;
                final chatsCubitState = chatsState();
                final readOnly = widget.readOnly;
                final chatEntity = state.chat;
                if (chatEntity == null) {
                  return const _ChatLoadingView();
                }
                final currentUserId = normalizedBareAddressValue(
                  chatEntity.accountJid,
                );
                if (currentUserId == null) {
                  throw StateError(
                    'Chat ${chatEntity.chatId} has no owning account.',
                  );
                }
                final String? resolvedEmailSelfJid =
                    currentUserId.isDeltaPlaceholderJid ? null : currentUserId;
                final resolvedDirectChatDisplayName =
                    _resolvedDirectChatDisplayName(
                      chat: chatEntity,
                      chatsState: chatsCubitState,
                    );
                final isWelcomeChat = chatEntity.isAxichatWelcomeThread;
                final List<BlocklistEntry> blocklistEntries =
                    _resolveBlocklistEntries(context);
                final BlocklistEntry? chatBlocklistEntry =
                    _resolveChatBlocklistEntry(
                      chat: chatEntity,
                      entries: blocklistEntries,
                      canManageBlock: state.canManageBlock,
                    );
                final bool isChatBlocked = chatBlocklistEntry != null;
                final String? blockAddress = _resolveChatBlockAddress(
                  chat: chatEntity,
                );
                final bool attachmentsBlockedForChat =
                    isChatBlocked ||
                    chatEntity.spam ||
                    chatEntity.isMessageRequest;
                final jid = chatEntity.chatId;
                final isDefaultEmail = chatEntity.defaultTransport.isEmail;
                final isGroupChat = chatEntity.type == ChatType.groupChat;
                final String? trimmedProfileJid = profileState()?.jid.trim();
                final String? selfXmppJid =
                    trimmedProfileJid?.isNotEmpty == true
                    ? trimmedProfileJid
                    : null;
                final isLinkedChat =
                    selfXmppJid != null && chatEntity.isLinkedChat(selfXmppJid);
                final String accountJidForPins = currentUserId;
                final String? normalizedXmppSelfJid = normalizedAddressKey(
                  selfXmppJid,
                );
                final String? normalizedEmailSelfJid = normalizedAddressKey(
                  resolvedEmailSelfJid,
                );
                final String? normalizedPeerJid = normalizedAddressKey(
                  chatEntity.peerJid,
                );
                final String? normalizedChatAccountJid = normalizedAddressKey(
                  currentUserId,
                );
                final bool isSelfChat =
                    normalizedPeerJid != null &&
                    (isDefaultEmail
                        ? normalizedEmailSelfJid != null &&
                              normalizedPeerJid == normalizedEmailSelfJid
                        : normalizedChatAccountJid != null &&
                              normalizedPeerJid == normalizedChatAccountJid);
                final String? selfAvatarPath = profileState()?.avatarPath
                    ?.trim();
                final myOccupantJid = state.roomState?.myOccupantJid;
                final myOccupant = state.roomState?.selfOccupant;
                final selfNick = (myOccupant?.nick ?? chatEntity.myNickname)
                    ?.trim();
                final String? availabilityActorId = isGroupChat
                    ? state.roomState?.resolvedSelfJid(
                        fallbackJid: currentUserId,
                      )
                    : currentUserId;
                final roomBootstrapInProgress =
                    isGroupChat && _isRoomBootstrapInProgress(state);
                final roomJoinFailureState = isGroupChat
                    ? _roomJoinFailureState(state)
                    : null;
                final roomJoinFailed = roomJoinFailureState != null;
                final shareContexts = state.shareContexts;
                final recipients = _recipients;
                final isEmailComposer = _isEmailComposerActive(
                  chatState: state,
                  quotedMessage: _quotedDraft,
                  recipients: recipients,
                );
                final pendingAttachments = _pendingAttachments;
                final settingsState = context.watch<SettingsCubit>().state;
                final composerSendOnEnter = _resolveComposerSendOnEnter(
                  chatState: state,
                  quotedMessage: _quotedDraft,
                  recipients: recipients,
                  settings: settingsState,
                );
                final attachmentRecipients = recipients.includedRecipients;
                final attachmentsEnabled =
                    !_inlineComposerEditingLocked &&
                    (isWelcomeChat ||
                        attachmentRecipients.hasXmppRecipients ||
                        (state.emailServiceAvailable &&
                            attachmentRecipients.hasEmailRecipients));
                final latestStatuses = _latestRecipientStatuses(state);
                final fanOutReports = state.fanOutReports;
                final warningEntry = fanOutReports.entries.isEmpty
                    ? null
                    : fanOutReports.entries.last;
                final showAttachmentWarning =
                    warningEntry?.value.attachmentWarning ?? false;
                final rosterItems =
                    context.watch<RosterCubit>().state.items ??
                    (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
                        as List<RosterItem>?) ??
                    const <RosterItem>[];
                final chatItems =
                    chatsState()?.items ?? const <chat_models.Chat>[];
                _ensureAvatarPathCaches(
                  rosterItems: rosterItems,
                  chatItems: chatItems,
                  selfAvatarPath: selfAvatarPath,
                  normalizedXmppSelfJid: normalizedXmppSelfJid,
                  normalizedEmailSelfJid: normalizedEmailSelfJid,
                );
                final rosterAvatarPathsByJid = _cachedRosterAvatarPathsByJid;
                final chatAvatarPathsByJid = _cachedChatAvatarPathsByJid;
                String? avatarPathForBareJid(String jid) {
                  final normalized = normalizedAddressValue(jid);
                  if (normalized == null || normalized.isEmpty) return null;
                  return rosterAvatarPathsByJid[normalized] ??
                      chatAvatarPathsByJid[normalized];
                }

                String? avatarPathForTypingParticipant(String participant) {
                  final trimmed = participant.trim();
                  if (trimmed.isEmpty) return null;
                  final bareParticipant = bareAddress(trimmed);
                  if (bareParticipant == null) return null;
                  if (bareParticipant == trimmed) {
                    return avatarPathForBareJid(trimmed);
                  }
                  final roomJid = normalizedAddressValue(chatEntity.peerJid);
                  final isRoomParticipant =
                      normalizedAddressValue(bareParticipant) == roomJid;
                  if (!isRoomParticipant) {
                    return avatarPathForBareJid(bareParticipant);
                  }
                  final roomState = state.roomState!;
                  final realJid = roomState.senderRealJid(trimmed);
                  if (realJid == null || realJid.isEmpty) return null;
                  final bareRealJid = bareAddress(realJid) ?? realJid;
                  return avatarPathForBareJid(bareRealJid);
                }

                final storageManager = context.watch<CalendarStorageManager>();
                final storage = storageManager.authStorage;
                final bool personalCalendarAvailable =
                    storageManager.isAuthStorageReady;
                final bool chatCalendarAvailable =
                    storageManager.isAuthStorageReady &&
                    storage != null &&
                    chatEntity.type != ChatType.note &&
                    chatEntity.type != ChatType.groupChat;
                final availableChats =
                    (chatsState()?.items ?? const <chat_models.Chat>[])
                        .where((chat) => chat.chatId != chatEntity.chatId)
                        .toList();
                final openStack = chatsState()?.openStack ?? const <String>[];
                final forwardStack =
                    chatsState()?.forwardStack ?? const <String>[];

                final selfUserId = isGroupChat && myOccupantJid != null
                    ? myOccupantJid
                    : currentUserId;
                final user = ChatUser(
                  id: selfUserId,
                  firstName:
                      (isGroupChat ? myOccupant?.nick : null) ??
                      profileState()?.username ??
                      '',
                );
                final bool canShowSettings = !readOnly;
                final bool isSettingsRoute =
                    canShowSettings && _chatRoute.isSettings;
                final isEmailBacked = chatEntity.defaultTransport.isEmail;
                final canManagePins =
                    !isEmailBacked &&
                    !isLinkedChat &&
                    (isGroupChat
                        ? state.roomState?.canPinMessages ?? false
                        : chatEntity.encryptionProtocol !=
                                  EncryptionProtocol.omemo &&
                              (isWelcomeChat ||
                                  state.xmppCapabilities?.supportsAxichatPins ==
                                      true));
                final canTogglePins = !readOnly && canManagePins;
                final int pinnedCount = state.pinnedMessages.length;
                final mediaQuery = MediaQuery.sizeOf(context);
                final bool isCompactChat = mediaQuery.width < smallScreen;
                final bool showCloseButton =
                    (!readOnly || widget.backController != null) &&
                    (!isWelcomeChat || isCompactChat);
                final List<AppBarActionItem> navigationActions =
                    <AppBarActionItem>[
                      if (!readOnly && openStack.length > 1)
                        AppBarActionItem(
                          key: 'back',
                          label: context.l10n.chatBack,
                          iconData: LucideIcons.arrowLeft,
                          onPressed: () {
                            unawaited(_requestBack());
                          },
                        ),
                      if (!readOnly && forwardStack.isNotEmpty)
                        AppBarActionItem(
                          key: 'restore-chat',
                          label: context.l10n.chatMessageOpenChat,
                          iconData: LucideIcons.arrowRight,
                          onPressed: () {
                            unawaited(_requestForward());
                          },
                        ),
                      if (!readOnly &&
                          !isGroupChat &&
                          isLinkedChat &&
                          selfXmppJid.trim().isNotEmpty)
                        AppBarActionItem(
                          key: 'continue-principal',
                          label: context.l10n.chatLinkedContinueAs(selfXmppJid),
                          iconData: LucideIcons.send,
                          loading: _principalContinuation != null,
                          enabled:
                              _principalContinuation == null &&
                              !_inlineSendDispatching &&
                              !state.composerSendStatus.isLoading,
                          onPressed:
                              _principalContinuation == null &&
                                  !_inlineSendDispatching &&
                                  !state.composerSendStatus.isLoading
                              ? () => _continueFromLinkedChat(chatEntity.chatId)
                              : null,
                        ),
                    ];
                final int navigationActionCount = navigationActions.length;
                final int chatActionCount =
                    _chatBaseActionCount +
                    (state.canInviteToAxichat &&
                            !readOnly &&
                            !isChatBlocked &&
                            (!chatEntity.defaultTransport.isEmail ||
                                state.emailChatSendingAvailable)
                        ? 1
                        : 0) +
                    (isEmailBacked ? 1 : 0) +
                    (isGroupChat ? 1 : 0) +
                    (canShowSettings ? 1 : 0);
                final scaffold = _ChatScaffoldLayout(
                  owner: this,
                  state: state,
                  chatEntity: chatEntity,
                  jid: jid,
                  readOnly: readOnly,
                  isWelcomeChat: isWelcomeChat,
                  isSelfChat: isSelfChat,
                  isGroupChat: isGroupChat,
                  isEmailBacked: isEmailBacked,
                  isEmailComposer: isEmailComposer,
                  chatCalendarAvailable: chatCalendarAvailable,
                  personalCalendarAvailable: personalCalendarAvailable,
                  showCloseButton: showCloseButton,
                  canShowSettings: canShowSettings,
                  isSettingsRoute: isSettingsRoute,
                  calendarSurfaceActive: widget.calendarSurfaceActive,
                  pinnedCount: pinnedCount,
                  navigationActions: navigationActions,
                  navigationActionCount: navigationActionCount,
                  chatActionCount: chatActionCount,
                  selfIdentity: selfIdentity,
                  user: user,
                  selfAvatarPath: selfAvatarPath,
                  selfXmppJid: selfXmppJid,
                  currentUserId: currentUserId,
                  myOccupantJid: myOccupantJid,
                  selfNick: selfNick,
                  normalizedXmppSelfJid: normalizedXmppSelfJid,
                  normalizedEmailSelfJid: normalizedEmailSelfJid,
                  resolvedEmailSelfJid: resolvedEmailSelfJid,
                  resolvedDirectChatDisplayName: resolvedDirectChatDisplayName,
                  availabilityActorId: availabilityActorId,
                  accountJidForPins: accountJidForPins,
                  attachmentsBlockedForChat: attachmentsBlockedForChat,
                  searchFiltering: searchFiltering,
                  searchResults: searchResults,
                  shareContexts: shareContexts,
                  showAttachmentWarning: showAttachmentWarning,
                  availableChats: availableChats,
                  recipients: _displayRecipients(chatEntity),
                  pendingAttachments: pendingAttachments,
                  settingsState: settingsState,
                  composerSendOnEnter: composerSendOnEnter,
                  attachmentsEnabled: attachmentsEnabled,
                  canTogglePins: canTogglePins,
                  roomBootstrapInProgress: roomBootstrapInProgress,
                  roomJoinFailed: roomJoinFailed,
                  roomJoinFailureState: roomJoinFailureState,
                  latestStatuses: latestStatuses,
                  isChatBlocked: isChatBlocked,
                  chatBlocklistEntry: chatBlocklistEntry,
                  blockAddress: blockAddress,
                  profileJid: profileJid,
                  avatarPathForBareJid: avatarPathForBareJid,
                  avatarPathForTypingParticipant:
                      avatarPathForTypingParticipant,
                  onToggleCollapseLongEmails: () {
                    setState(() {
                      _collapseLongEmailMessages = !_collapseLongEmailMessages;
                    });
                  },
                  onClearQuote:
                      _quotedDraft == null || _inlineComposerEditingLocked
                      ? () {}
                      : () => setState(() {
                          _clearQuotedDraft();
                        }),
                  storageManager: storageManager,
                );
                return _ChatContentSurface(
                  chatEntity: chatEntity,
                  calendarAvailable: chatCalendarAvailable,
                  storage: storage,
                  storageManager: storageManager,
                  child: _ChatHistoryScope(
                    chatId: chatEntity.chatId,
                    controller: _historyFocusController,
                    revealItem: _revealHistoryItem,
                    onEnterItem: _enterHistoryItem,
                    isSeeking: () => _historySeeks.isNotEmpty,
                    onWriteRequested: readOnly
                        ? null
                        : _inlineComposerController.requestTextFocus,
                    child: PageStorage(
                      bucket: _chatPageStorage,
                      child: scaffold,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<String?> _pickEmoji() async {
    if (!mounted) return null;
    final emojiSizeMax = context.read<Policy>().getMaxEmojiSize();
    return showAdaptiveBottomSheet<String>(
      context: context,
      useRootNavigator: resolveCommandSurface(context) == CommandSurface.sheet,
      dialogMaxWidth: context.sizing.dialogMaxWidth,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        final picker = SizedBox(
          height: sheetContext.sizing.emojiPickerHeight,
          child: AxiEmojiPicker(
            emojiSizeMax: emojiSizeMax,
            onEmojiSelected: (_, emoji) =>
                Navigator.of(sheetContext).pop(emoji.emoji),
          ),
        );
        return AxiSheetScaffold(
          header: AxiSheetHeader(
            title: Text(sheetContext.l10n.chatReactionsPick),
            onClose: () => Navigator.of(sheetContext).maybePop(),
          ),
          body: picker,
        );
      },
    );
  }

  List<ReactionPreview> _reactionPreviewsForMessage(Message message) {
    return _pendingReactionPreviewsByMessageId[message.stanzaID]?.preview ??
        message.reactionsPreview;
  }

  void _reconcilePendingReactionPreviews(Iterable<Message> messages) {
    final availableIds = messages.map((message) => message.stanzaID).toSet();
    _pendingReactionPreviewsByMessageId.removeWhere((id, pending) {
      if (!availableIds.contains(id)) {
        return true;
      }
      for (final message in messages) {
        if (message.stanzaID == id) {
          return !listEquals(pending.base, message.reactionsPreview);
        }
      }
      return true;
    });
  }

  List<ReactionPreview> _toggleReactionPreview(
    List<ReactionPreview> reactions, {
    required String emoji,
  }) {
    final next = reactions.toList(growable: true);
    final index = next.indexWhere((reaction) => reaction.emoji == emoji);
    if (index < 0) {
      next.add(ReactionPreview(emoji: emoji, count: 1, reactedBySelf: true));
    } else {
      final existing = next[index];
      if (existing.reactedBySelf) {
        if (existing.count <= 1) {
          next.removeAt(index);
        } else {
          next[index] = existing.copyWith(
            count: existing.count - 1,
            reactedBySelf: false,
          );
        }
      } else {
        next[index] = existing.copyWith(
          count: existing.count + 1,
          reactedBySelf: true,
        );
      }
    }
    next.sort((a, b) {
      final countCompare = b.count.compareTo(a.count);
      if (countCompare != 0) {
        return countCompare;
      }
      return a.emoji.compareTo(b.emoji);
    });
    return List<ReactionPreview>.unmodifiable(next);
  }

  Future<void> _handleReactionSelection(Message message) async {
    final selected = await _pickEmoji();
    if (!mounted || selected == null || selected.isEmpty) return;
    await _applyQuickReaction(message, selected);
  }

  void _toggleQuickReactionForMessages(
    Iterable<Message> messages,
    String emoji,
  ) {
    for (final message in messages) {
      _toggleQuickReaction(message, emoji);
    }
  }

  Future<void> _handleMultiReactionSelection(List<Message> messages) async {
    if (messages.isEmpty) return;
    final selected = await _pickEmoji();
    if (!mounted || selected == null || selected.isEmpty) return;
    _toggleQuickReactionForMessages(messages, selected);
  }

  Future<void> _handleForward(Message message) =>
      _openIndependentDraft(() => _openForwardDraft(message));

  Future<void> _openForwardDraft(Message message) async {
    final chatId = context.read<ChatBloc>().state.chat?.chatId;
    if (chatId == null ||
        _timelineItemForMessage(message) == null && message.chatId != chatId) {
      return;
    }
    final sourceItemKey = _timelineItemForMessage(message)?.id;
    final surface = _draftLaunchSurface();
    final completer = Completer<ChatForwardDraft?>();
    context.read<ChatBloc>().add(
      ChatMessageForwardRequested(message: message, completer: completer),
    );
    final ChatForwardDraft? draft;
    try {
      draft = await completer.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      if (!completer.isCompleted) completer.complete(null);
      if (mounted &&
          surface() &&
          context.read<ChatBloc>().state.chat?.chatId == chatId) {
        FeedbackSystem.showError(
          context,
          context.l10n.chatMessageForwardFailed,
        );
      }
      return;
    }
    if (!mounted ||
        !surface() ||
        draft == null ||
        context.read<ChatBloc>().state.chat?.chatId != chatId) {
      return;
    }
    openComposeDraft(
      context,
      jids: const [''],
      subject: _forwardDraftSubject(context.l10n, draft),
      forwardedBlocks: draft.forwardedBlocks,
      forwardedSourceAttachmentMetadataIds: draft.attachmentMetadataIds,
      onReturnToSource: sourceItemKey == null
          ? null
          : () async {
              if (!mounted ||
                  context.read<ChatBloc>().state.chat?.chatId != chatId) {
                return false;
              }
              return _returnToHistoryItem(sourceItemKey);
            },
    );
    _clearMultiSelection();
  }

  Future<void> _handleInviteTap(
    Message message, {
    required String? selfJid,
  }) async {
    if (!widget.active || ModalRoute.of(context)?.isCurrent != true) return;
    final data = message.pseudoMessageData;
    if (data == null) {
      _showSnackbar(context.l10n.chatInviteJoinFailed);
      return;
    }
    final rawRoom = data['roomJid'];
    final rawRoomName = data['roomName'];
    final invitee = data['invitee'];
    final roomJid = rawRoom is String ? validatedMucRoomAddress(rawRoom) : null;
    final roomName = rawRoomName is String ? rawRoomName.trim() : null;
    final chat = context.read<ChatBloc>().state.chat;
    if (roomJid == null) {
      _showSnackbar(context.l10n.chatInviteJoinFailed);
      return;
    }
    if (chat == null || message.chatId != chat.chatId) return;
    if (selfJid == null ||
        chat.accountJid != selfJid ||
        (invitee != null &&
            (invitee is! String || !sameBareAddress(invitee, selfJid)))) {
      _showSnackbar(context.l10n.chatInviteWrongAccount);
      return;
    }
    final roomDisplayName = roomName?.isNotEmpty == true
        ? roomName!
        : context.l10n.chatInviteRoomFallbackLabel;
    final joined = await showFadeScaleDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _RoomInviteDialog(
        roomName: roomDisplayName,
        onJoin: () {
          if (!mounted ||
              !widget.active ||
              context.read<ChatBloc>().state.chat?.chatId != message.chatId) {
            return Future<bool>.value(false);
          }
          final completer = Completer<bool>();
          context.read<ChatBloc>().add(
            ChatInviteJoinRequested(message, completer: completer),
          );
          return completer.future;
        },
      ),
    );
    if (!mounted ||
        !widget.active ||
        joined != true ||
        context.read<ChatBloc>().state.chat?.chatId != message.chatId) {
      return;
    }
    await context.read<ChatsCubit>().openChat(jid: roomJid);
  }

  Future<void> _runShareAction(Future<void> Function() action) async {
    if (_shareRequestStatus.isLoading) return;
    setState(() {
      _shareRequestStatus = RequestStatus.loading;
    });
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          _shareRequestStatus = RequestStatus.none;
        });
      }
    }
  }

  Future<void> _shareMessage({
    required String fallbackText,
    required Message model,
  }) async {
    await _runShareAction(() async {
      final l10n = context.l10n;
      final content = plainTextForMessage(
        fallbackText: fallbackText,
        model: model,
      ).trim();
      if (content.isEmpty) {
        _showSnackbar(l10n.chatShareNoText);
        return;
      }
      await shareMessageText(context, content);
    });
  }

  Future<void> _copyMessage({
    required String fallbackText,
    required Message model,
    bool subjectOnly = false,
  }) async {
    final pending = _copyOperation;
    if (pending != null) {
      await pending;
      return;
    }
    final successMessage = context.l10n.chatCopySuccessMessage;
    final copiedText = subjectOnly
        ? model.displaySubject ?? ''
        : plainTextForMessage(fallbackText: fallbackText, model: model);
    if (copiedText.isEmpty) return;
    final operation = Clipboard.setData(ClipboardData(text: copiedText));
    setState(() {
      _copyOperation = operation;
    });
    try {
      await operation;
      if (mounted) FeedbackSystem.showSuccess(context, successMessage);
    } finally {
      if (mounted) {
        setState(() => _copyOperation = null);
      } else {
        _copyOperation = null;
      }
    }
  }

  Future<void> _handleAddToCalendar({
    required String fallbackText,
    required Message model,
  }) async {
    final l10n = context.l10n;
    final CalendarTask? calendarTask = model.calendarTaskIcs;
    if (calendarTask != null) {
      await _copyTaskToPersonalCalendar(calendarTask);
      return;
    }
    final calendarAvailable = context
        .read<CalendarStorageManager>()
        .isAuthStorageReady;
    const bool demoEmailQuickAdd = kEnableDemoChats;
    if (demoEmailQuickAdd) {
      if (!calendarAvailable) {
        _showSnackbar(l10n.chatCalendarUnavailable);
        return;
      }
      final DateTime baseDate = demoNow();
      final DateTime scheduledTime = DateTime(
        baseDate.year,
        baseDate.month,
        baseDate.day + 1,
        13,
      );
      const Duration duration = Duration(hours: 1);
      const String title = 'hang out';
      context.read<CalendarBloc>().add(
        CalendarEvent.taskAdded(
          title: title,
          scheduledTime: scheduledTime,
          duration: duration,
          priority: TaskPriority.none,
        ),
      );
      FeedbackSystem.showSuccess(
        context,
        l10n.chatCalendarTaskCopySuccessMessage,
      );
      return;
    }
    final seededText = plainTextForMessage(
      fallbackText: fallbackText,
      model: model,
    ).trim();
    if (seededText.isEmpty) {
      _showSnackbar(l10n.chatCalendarNoText);
      return;
    }
    if (!calendarAvailable) {
      _showSnackbar(l10n.chatCalendarUnavailable);
      return;
    }
    final calendarText = await pickCalendarSeed(seededText);
    if (!mounted || calendarText == null) {
      return;
    }

    final locationHelper = LocationAutocompleteHelper.fromState(
      context.read<CalendarBloc>().state,
    );

    await showQuickAddModal(
      context: context,
      prefilledText: calendarText,
      locationHelper: locationHelper,
      locateCalendarBloc: () => context.read<CalendarBloc>(),
      onTaskAdded: (task, queuedCriticalPathIds) => context
          .read<CalendarBloc>()
          .createTask(task, queuedCriticalPathIds: queuedCriticalPathIds),
    );
  }

  Future<String?> pickCalendarSeed(String seededText) async {
    final trimmed = seededText.trim();
    if (trimmed.isEmpty) return null;
    final selection = await showFadeScaleDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) =>
          _CalendarTextSelectionDialog(initialText: trimmed),
    );
    if (!mounted) return null;
    if (selection == null) return null;
    final normalized = selection.trim();
    return normalized.isEmpty ? null : normalized;
  }

  String displayTextForMessage(Message message) {
    final body = message.readableText;
    if (message.error.isNotNone) {
      final l10n = context.l10n;
      final label = message.error.label(l10n);
      return body.isEmpty ? label : l10n.chatMessageErrorWithBody(label, body);
    }
    return body;
  }

  String plainTextForMessage({
    required String fallbackText,
    required Message model,
  }) {
    final plainText = model.readableText;
    if (plainText.isNotEmpty) return plainText;
    return fallbackText.trim();
  }

  String joinedMessageText(List<Message> messages) {
    final buffer = StringBuffer();
    for (final message in messages) {
      final text = displayTextForMessage(message);
      if (text.isEmpty) continue;
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(text);
    }
    return buffer.toString();
  }

  String _forwardDraftSubject(AppLocalizations l10n, ChatForwardDraft draft) {
    final prefix = l10n.chatForwardPrefix.trim();
    final originalSubject = draft.forwardedBlocks.singleOrNull?.originalSubject
        ?.trim();
    if (originalSubject == null || originalSubject.isEmpty) {
      return prefix;
    }
    return '$prefix $originalSubject';
  }

  Future<void> _copySelectedMessages(List<Message> messages) async {
    final l10n = context.l10n;
    final joined = joinedMessageText(messages);
    if (joined.isEmpty) {
      _showSnackbar(l10n.chatCopyNoText);
      return;
    }
    final successMessage = l10n.chatCopySuccessMessage;
    await Clipboard.setData(ClipboardData(text: joined));
    if (!mounted) return;
    FeedbackSystem.showSuccess(context, successMessage);
    _clearMultiSelection();
  }

  Future<void> _shareSelectedMessages(List<Message> messages) async {
    await _runShareAction(() async {
      final l10n = context.l10n;
      final joined = joinedMessageText(messages).trim();
      if (joined.isEmpty) {
        _showSnackbar(l10n.chatShareSelectedNoText);
        return;
      }
      await shareMessageText(context, joined);
      _clearMultiSelection();
    });
  }

  void _forwardSelectedMessages(List<Message> messages) {
    if (messages.length != 1) return;
    unawaited(_handleForward(messages.single));
  }

  Future<void> _addSelectedToCalendar(List<Message> messages) async {
    final l10n = context.l10n;
    if (messages.length == 1 && messages.single.calendarTaskIcs != null) {
      final String? copiedTaskId = await _copyTaskToPersonalCalendar(
        messages.single.calendarTaskIcs!,
      );
      if (copiedTaskId != null) {
        _clearMultiSelection();
      }
      return;
    }
    final calendarAvailable = context
        .read<CalendarStorageManager>()
        .isAuthStorageReady;
    final joined = joinedMessageText(messages).trim();
    if (joined.isEmpty) {
      _showSnackbar(l10n.chatAddToCalendarNoText);
      return;
    }
    if (!calendarAvailable) {
      _showSnackbar(l10n.chatCalendarUnavailable);
      return;
    }
    final calendarText = await pickCalendarSeed(joined);
    if (!mounted || calendarText == null) {
      return;
    }
    final locationHelper = LocationAutocompleteHelper.fromState(
      context.read<CalendarBloc>().state,
    );
    await showQuickAddModal(
      context: context,
      prefilledText: calendarText,
      locationHelper: locationHelper,
      locateCalendarBloc: () => context.read<CalendarBloc>(),
      onTaskAdded: (task, queuedCriticalPathIds) => context
          .read<CalendarBloc>()
          .createTask(task, queuedCriticalPathIds: queuedCriticalPathIds),
    );
    _clearMultiSelection();
  }

  void _showMessageDetailsById(String messageId) {
    final detailId = messageId.trim();
    if (detailId.isEmpty) return;
    context.read<ChatBloc>().add(ChatMessageFocused(detailId));
    _setChatRoute(ChatRouteIndex.details);
  }

  void _syncChatRoute() {
    if (!widget.syncWithOpenChatRoute) {
      return;
    }
    final storedRoute = context.read<ChatsCubit>().state.openChatRoute;
    final nextRoute = _resolvedStoredChatRoute(
      route: storedRoute,
      state: context.read<ChatBloc>().state,
    );
    if (nextRoute == _chatRoute) {
      if (nextRoute != storedRoute) {
        context.read<ChatsCubit>().setOpenChatRoute(route: nextRoute);
      }
      return;
    }
    _setChatRoute(nextRoute);
  }

  ChatRouteIndex _resolvedStoredChatRoute({
    required ChatRouteIndex route,
    required ChatState state,
  }) => resolveStoredChatRoute(
    route: route,
    hasChat: state.chat != null,
    hasFocusedMessage: state.focused != null,
  );

  void _handleChatRouteHistoryRemoved() {
    if (_chatRouteHistoryEntry == null) {
      return;
    }
    _chatRouteHistoryEntry = null;
    if (!mounted) {
      return;
    }
    if (_pinnedPanelVisible) {
      _closePinnedMessages();
      return;
    }
    if (_chatRoute.isMain) {
      return;
    }
    _setChatRoute(ChatRouteIndex.main);
  }

  void _handleChatCalendarCanHandleBackChanged(bool canHandleBack) {
    final nextCanHandleBack = _chatRoute.isCalendar && canHandleBack;
    if (_chatCalendarCanHandleBack == nextCanHandleBack) {
      return;
    }
    _chatCalendarCanHandleBack = nextCanHandleBack;
    if (!mounted) {
      return;
    }
    _reportChatCalendarBackOwner();
    _updateChatRouteHistoryEntry();
  }

  void _reportChatCalendarBackOwner() {
    widget.backController?._setCalendarBackChatId(
      _requestBack,
      _chatCalendarCanHandleBack && widget.calendarSurfaceActive
          ? widget.initialChat.chatId
          : null,
    );
  }

  void _clearChatRouteHistoryEntry() {
    final entry = _chatRouteHistoryEntry;
    _chatRouteHistoryEntry = null;
    entry?.remove();
  }

  void _updateChatRouteHistoryEntry() {
    if (!widget.syncWithOpenChatRoute || widget.backController != null) {
      _clearChatRouteHistoryEntry();
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null) {
      _clearChatRouteHistoryEntry();
      return;
    }
    if (_chatRoute.isMain && !_pinnedPanelVisible) {
      _clearChatRouteHistoryEntry();
      return;
    }
    if (_chatRoute.isCalendar && _chatCalendarCanHandleBack) {
      _clearChatRouteHistoryEntry();
      return;
    }
    if (_chatRouteHistoryEntry != null) {
      return;
    }
    final entry = LocalHistoryEntry(onRemove: _handleChatRouteHistoryRemoved);
    _chatRouteHistoryEntry = entry;
    route.addLocalHistoryEntry(entry);
  }

  void _setChatRoute(
    ChatRouteIndex nextRoute, {
    bool persistToNavigationSession = true,
  }) {
    if (!mounted) return;
    final bool leavingCalendar = _chatRoute.isCalendar && !nextRoute.isCalendar;
    if (!nextRoute.allowsChatInteraction) {
      _dismissTextInputFocus();
    }
    if (!nextRoute.isCalendar && _chatCalendarCanHandleBack) {
      _chatCalendarCanHandleBack = false;
    }
    final bool wasSettings = _chatRoute.isSettings;
    setState(() {
      _previousChatRoute = _chatRoute;
      _chatRoute = nextRoute;
      _pinnedPanelVisible = false;
    });
    if (!wasSettings && nextRoute.isSettings) {}
    if (leavingCalendar) {
      FocusScope.of(context).unfocus();
    }
    if (!nextRoute.isDetails) {
      Future.delayed(baseAnimationDuration, () {
        if (!mounted || _chatRoute.isDetails) return;
        context.read<ChatBloc>().add(const ChatMessageFocused(null));
      });
    }
    if (!nextRoute.isSearch) {
      context.read<ChatSearchCubit>().setActive(false);
    }
    if (widget.syncWithOpenChatRoute && persistToNavigationSession) {
      context.read<ChatsCubit>().setOpenChatRoute(route: nextRoute);
    }
    _updateChatRouteHistoryEntry();
    _refreshReadVisibility();
  }

  void _returnToMainRoute() {
    _setChatRoute(ChatRouteIndex.main);
  }

  void _openChatSearch() {
    if (!mounted) return;
    if (_chatRoute.isSearch) {
      return;
    }
    _setChatRoute(ChatRouteIndex.search);
  }

  void _openChatAttachments() {
    if (!mounted) return;
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null) return;
    if (_chatRoute.isGallery) {
      _setChatRoute(ChatRouteIndex.main);
      return;
    }
    _setChatRoute(ChatRouteIndex.gallery);
  }

  void _toggleImportantMessagesRoute() {
    if (!mounted) {
      return;
    }
    if (_chatRoute.isImportant) {
      _setChatRoute(ChatRouteIndex.main);
      return;
    }
    _setChatRoute(ChatRouteIndex.important);
  }

  void _handleImportantMessageSelected(String messageReferenceId) {
    _setChatRoute(ChatRouteIndex.main);
    context.read<ChatBloc>().add(
      ChatImportantMessageSelected(messageReferenceId),
    );
  }

  void _consumePendingOpenMessageSelection(ChatsState chatsState) {
    if (!widget.active || !_routeIsCurrent) return;
    final requestId = chatsState.pendingOpenMessageRequestId;
    if (requestId == 0 || requestId == _handledPendingOpenMessageRequestId) {
      return;
    }
    final selection = chatsState.navigation.pendingOpenMessage;
    if (selection == null ||
        selection.chatId.trim().isEmpty ||
        selection.referenceId.trim().isEmpty ||
        selection.chatId != context.read<ChatBloc>().state.chat?.chatId) {
      return;
    }
    _handledPendingOpenMessageRequestId = requestId;
    context.read<ChatsCubit>().clearPendingOpenMessageSelection(
      requestId: requestId,
    );
    context.read<ChatBloc>().add(
      ChatImportantMessageSelected(
        selection.referenceId,
        exactStanzaId: selection.exactStanzaId,
      ),
    );
  }

  void _togglePinnedMessages() {
    if (!mounted) return;
    final bool isChatCalendarOpen = context
        .read<ChatsCubit>()
        .state
        .openChatCalendar;
    if (!_chatRoute.isMain || isChatCalendarOpen) {
      _returnToMainRoute();
    }
    setState(() {
      _pinnedPanelVisible = !_pinnedPanelVisible;
      if (_inlineComposerController.hasTextFocus) {
        _inlineComposerController.unfocus();
      }
    });
    _updateChatRouteHistoryEntry();
  }

  void _openPinnedMessages() {
    if (!mounted) return;
    final bool isChatCalendarOpen = context
        .read<ChatsCubit>()
        .state
        .openChatCalendar;
    if (!_chatRoute.isMain || isChatCalendarOpen) {
      _returnToMainRoute();
    }
    setState(() {
      _pinnedPanelVisible = true;
      if (_inlineComposerController.hasTextFocus) {
        _inlineComposerController.unfocus();
      }
    });
    _updateChatRouteHistoryEntry();
  }

  void _closePinnedMessages() {
    if (!mounted) return;
    setState(() {
      _pinnedPanelVisible = false;
    });
    _updateChatRouteHistoryEntry();
  }

  void _toggleQuickReaction(Message message, String emoji) {
    unawaited(_applyQuickReaction(message, emoji));
  }

  Future<void> _applyQuickReaction(Message message, String emoji) async {
    final chat = context.read<ChatBloc>().state.chat;
    if (chat == null) {
      return;
    }
    final currentMessage = _cachedMessageById[message.stanzaID] ?? message;
    if (!currentMessage.canSendXmppReaction(
      chatDefaultTransport: chat.defaultTransport,
    )) {
      return;
    }
    final nextReactions = _toggleReactionPreview(
      _reactionPreviewsForMessage(currentMessage),
      emoji: emoji,
    );
    setState(() {
      _pendingReactionPreviewsByMessageId[message.stanzaID] = (
        base: currentMessage.reactionsPreview,
        preview: nextReactions,
      );
    });
    final completer = Completer<bool>();
    context.read<ChatBloc>().add(
      ChatMessageReactionToggled(
        message: currentMessage,
        emoji: emoji,
        completer: completer,
      ),
    );
    final success = await completer.future;
    if (!mounted || success) {
      return;
    }
    setState(() {
      _pendingReactionPreviewsByMessageId.remove(message.stanzaID);
    });
  }

  Map<ComposerRecipientKey, FanOutRecipientState> _latestRecipientStatuses(
    ChatState state,
  ) {
    if (state.fanOutReports.isEmpty) {
      return const {};
    }
    final lastEntry = state.fanOutReports.entries.last.value;
    final statuses = <ComposerRecipientKey, FanOutRecipientState>{};
    for (final status in lastEntry.statuses) {
      if (!status.state.isSubmitted) {
        statuses[status.recipientKey] = status.state;
      }
    }
    return statuses;
  }

  List<chat_models.Chat> _participantsForBanner(
    ShareContext? context,
    String? chatId,
    String? selfJid,
  ) {
    if (context == null || context.shareId.startsWith('mailbox:')) {
      return const [];
    }
    return context.participants.where((chat_models.Chat participant) {
      final jid = participant.chatId;
      if (chatId != null && jid == chatId) return false;
      if (selfJid != null && jid == selfJid) return false;
      return true;
    }).toList();
  }
}
