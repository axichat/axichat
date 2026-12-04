// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

class ChatMessageDetails extends StatefulWidget {
  const ChatMessageDetails({
    super.key,
    this.onAddRecipient,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.focusedTimelineMessageItem,
  });

  final Future<bool> Function(storage_models.Chat recipient)? onAddRecipient;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;

  @override
  State<ChatMessageDetails> createState() => _ChatMessageDetailsState();
}

class _ChatMessageDetailsState extends State<ChatMessageDetails> {
  Locale? _lastLocale;
  late intl.DateFormat _timestampFormat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (_lastLocale == locale) return;
    _lastLocale = locale;
    _timestampFormat = intl.DateFormat.yMMMMEEEEd(
      locale.toLanguageTag(),
    ).add_jms();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChatBloc, ChatState>(
      builder: (context, state) {
        final l10n = context.l10n;
        final locate = context.read;
        final message = state.focused;
        if (message == null) return const SizedBox.shrink();
        final emailContentKey = _emailOriginalContentKeyForMessage(message);
        return BlocSelector<ProfileCubit, ProfileState, String?>(
          selector: (profileState) => profileState.jid,
          builder: (context, profileJid) {
            final chat = state.chat;
            if (chat == null) {
              return const Center(child: AxiProgressIndicator());
            }
            final bareSender = bareAddress(message.senderJid);
            final bool isPlaceholderSender =
                bareSender?.isDeltaPlaceholderJid ?? false;
            final isFromSelf =
                isPlaceholderSender || message.isFromAccount(chat.accountJid);
            final displayedAccountJid =
                profileJid != null && chat.isLinkedChat(profileJid)
                ? chat.accountJid
                : null;
            final shareContext = state.shareContexts[message.stanzaID];
            final shareParticipants = _shareParticipants(
              shareContext?.participants ?? const <storage_models.Chat>[],
              state.chat?.chatId,
              profileJid,
            );
            final transport = message.displayTransportFor(chat);
            final deltaMessageId = message.deltaMsgId;
            final protocolLabel = transport.label;
            final colors = context.colorScheme;
            final spacing = context.spacing;
            final sizing = context.sizing;
            final textTheme = context.textTheme;
            final settings = context.watch<SettingsCubit>().state;
            final protocolIcon = Icon(
              transport.isEmail
                  ? LucideIcons.mail
                  : message.encryptionProtocol.isNotNone
                  ? LucideIcons.lock
                  : LucideIcons.messageCircle,
              semanticLabel: transport.isEmail
                  ? null
                  : message.encryptionProtocol.isNotNone
                  ? l10n.chatMessageEncrypted
                  : l10n.chatMessageUnencrypted,
              size: sizing.menuItemIconSize,
              color: context.designMode.isRefined
                  ? colors.mutedForeground
                  : transport.isEmail
                  ? colors.destructive
                  : colors.primary,
            );
            final timestamp = message.timestamp?.toLocal();
            final timestampLabel = timestamp == null
                ? l10n.commonUnknownLabel
                : _timestampFormat.format(timestamp);
            final showEmailRecipients =
                isFromSelf && transport.isEmail && shareParticipants.isNotEmpty;
            final showReactions =
                transport.isXmpp && message.reactionsPreview.isNotEmpty;
            final copyLabel = l10n.chatActionCopy;
            final accountJid = chat.accountJid;
            if (isPlaceholderSender && accountJid == null) {
              throw StateError(
                'Chat ${chat.chatId} has no owning account for its Delta self identity.',
              );
            }
            final resolvedSenderAddress = isPlaceholderSender
                ? message.senderJid.resolveDeltaPlaceholderForAccount(
                    accountJid: accountJid!,
                  )
                : normalizeAddress(message.senderJid);
            if (resolvedSenderAddress == null ||
                resolvedSenderAddress.isEmpty) {
              throw StateError(
                'Message ${message.stanzaID} has no sender identity.',
              );
            }
            final originalFrom =
                message.pseudoMessageData?['emailOriginalFrom'];
            final senderAddress =
                originalFrom is String && message.isEmailBacked
                ? originalFrom
                : resolvedSenderAddress.trim();
            final hideSenderAddress =
                state.chat?.isAxichatWelcomeThread == true;
            final String? rawHeaders = deltaMessageId == null
                ? null
                : state.emailRawHeadersByDeltaId[deltaMessageId];
            final bool isHeadersLoading =
                deltaMessageId != null &&
                state.emailRawHeadersLoading.contains(deltaMessageId);
            final bool isHeadersUnavailable =
                deltaMessageId != null &&
                state.emailRawHeadersUnavailable.contains(deltaMessageId);
            final VoidCallback? onHeadersRequested = deltaMessageId == null
                ? null
                : () => locate<ChatBloc>().add(
                    ChatEmailHeadersRequested(message),
                  );
            final String? resolvedHtmlBody =
                widget.focusedTimelineMessageItem?.resolvedHtmlBody ??
                resolvedEmailHtmlBodyForMessage(
                  message: message,
                  emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
                  deriveHtmlIfMissing: false,
                );
            final normalizedHtmlBody = resolvedHtmlBody?.trim();
            final hasHtmlBody =
                normalizedHtmlBody != null && normalizedHtmlBody.isNotEmpty;
            final blocked = context.select<BlocklistCubit?, bool>(
              (bloc) => bloc?.state.blocksEmailContent(chat, message) != false,
            );
            final canShow =
                locate<ChatBloc>().sessionMode.allowsRemoteActivity &&
                !blocked &&
                chat.canShowEmailImagesFor(message);
            final autoLoad =
                canShow &&
                chat.allowsEmailRemoteImages(
                  globalEnabled: settings.autoLoadEmailImages,
                );
            final shouldLoadSafeRemoteImages =
                canShow &&
                (autoLoad ||
                    widget.loadedEmailImageMessageIds.contains(
                      message.stanzaID,
                    ));
            final alwaysShow =
                canShow && !autoLoad && chat.canRememberEmailImagesFor(message)
                ? () => locate<ChatBloc>().allowSenderImages(message)
                : null;
            void onRemoteImagesApproved() =>
                widget.onEmailImagesApproved(message.stanzaID);
            final String? fallbackBodyText = switch (message.body?.trim()) {
              final String text when text.isNotEmpty => text,
              _ => null,
            };
            final String? fallbackQuotedText = deltaMessageId == null
                ? null
                : switch (state.emailQuotedTextByDeltaId[deltaMessageId]
                      ?.trim()) {
                    final String text when text.isNotEmpty => text,
                    _ => null,
                  };
            final String? emailFallbackText =
                fallbackBodyText ?? fallbackQuotedText;
            final projectedEmailBodyEntries =
                _emailDetailBodyEntriesForTimelineItem(
                  widget.focusedTimelineMessageItem,
                );
            final xmppCapabilities = state.xmppCapabilities;
            final supportsXmppMarkers =
                xmppCapabilities?.supportsMarkers == true;
            final supportsXmppReceipts =
                xmppCapabilities?.supportsReceipts == true;
            final hasDeliveryFailure = message.hasDeliveryFailure;
            final showsReceivedStatus =
                transport.isEmail ||
                message.received ||
                hasDeliveryFailure ||
                supportsXmppMarkers ||
                supportsXmppReceipts;
            final showsDisplayedStatus = transport.isEmail
                ? isFromSelf
                : message.displayed ||
                      hasDeliveryFailure ||
                      supportsXmppMarkers;
            final bool? sentStatus = message.acked
                ? true
                : (hasDeliveryFailure ? false : null);
            final bool? receivedStatus = message.received
                ? true
                : (hasDeliveryFailure ? false : null);
            final bool? displayedStatus = message.displayed
                ? true
                : (hasDeliveryFailure ? false : null);
            final metadataItems = <Widget>[];
            final stanzaId = message.trimmedStanzaId;
            if (stanzaId != null) {
              metadataItems.add(
                _MessageDetailsInfo(
                  label: l10n.chatMessageDetailsStanzaIdLabel,
                  value: stanzaId,
                  copyValue: stanzaId,
                  copyLabel: copyLabel,
                ),
              );
            }
            final originId = message.originID?.trim();
            if (originId?.isNotEmpty == true) {
              metadataItems.add(
                _MessageDetailsInfo(
                  label: l10n.chatMessageDetailsOriginIdLabel,
                  value: originId!,
                  copyValue: originId,
                  copyLabel: copyLabel,
                ),
              );
            }
            final occupantId = message.occupantID?.trim();
            if (occupantId?.isNotEmpty == true) {
              metadataItems.add(
                _MessageDetailsInfo(
                  label: l10n.chatMessageDetailsOccupantIdLabel,
                  value: occupantId!,
                  copyValue: occupantId,
                  copyLabel: copyLabel,
                ),
              );
            }
            final deltaAccountId = message.deltaAccountId;
            final deltaAccountLabel = deltaAccountId.toString();
            metadataItems.add(
              _MessageDetailsInfo(
                label: l10n.chatMessageDetailsDeltaAccountIdLabel,
                value: deltaAccountLabel,
                copyValue: deltaAccountLabel,
                copyLabel: copyLabel,
              ),
            );
            if (deltaMessageId != null) {
              final deltaLabel = deltaMessageId.toString();
              metadataItems.add(
                _MessageDetailsInfo(
                  label: l10n.chatMessageDetailsDeltaIdLabel,
                  value: deltaLabel,
                  copyValue: deltaLabel,
                  copyLabel: copyLabel,
                ),
              );
            }
            final localId = message.stanzaID.trim();
            if (localId.isNotEmpty) {
              metadataItems.add(
                _MessageDetailsInfo(
                  label: l10n.chatMessageDetailsLocalIdLabel,
                  value: localId,
                  copyValue: localId,
                  copyLabel: copyLabel,
                ),
              );
            }
            return SingleChildScrollView(
              child: Container(
                width: double.maxFinite,
                padding: EdgeInsets.all(spacing.m),
                child: Column(
                  spacing: spacing.l,
                  crossAxisAlignment: context.designMode.isRefined
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.center,
                  children: [
                    if (projectedEmailBodyEntries.isNotEmpty)
                      Column(
                        spacing: spacing.m,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in projectedEmailBodyEntries)
                            if (entry.html != null)
                              AxiEmailHtmlPreview(
                                html: entry.html!,
                                shouldLoadSafeRemoteImages:
                                    canShow &&
                                    _shouldLoadEmailDetailRemoteImages(
                                      autoLoadEmailImages: autoLoad,
                                      loadedEmailImageMessageIds:
                                          widget.loadedEmailImageMessageIds,
                                      messageDatabaseId: entry.sourceMessageId,
                                    ),
                                originalContentUnblocked: widget
                                    .originalEmailContentKeys
                                    .contains(entry.originalContentKey),
                                baseFontSize: settings.messageTextSize.fontSize,
                                onAlwaysLoadImages: alwaysShow,
                                onRemoteImagesApproved: !canShow
                                    ? null
                                    : () => widget.onEmailImagesApproved(
                                        entry.sourceMessageId,
                                      ),
                                onOriginalContentUnblocked: () =>
                                    widget.onOriginalEmailContentRequested(
                                      context,
                                      entry.originalContentKey,
                                    ),
                                onLinkTap: (url) =>
                                    _handleLinkTap(context, url),
                              )
                            else
                              SelectableText(entry.text, style: textTheme.lead),
                        ],
                      )
                    else if (hasHtmlBody)
                      AxiEmailHtmlPreview(
                        html: normalizedHtmlBody,
                        shouldLoadSafeRemoteImages: shouldLoadSafeRemoteImages,
                        originalContentUnblocked: widget
                            .originalEmailContentKeys
                            .contains(emailContentKey),
                        baseFontSize: settings.messageTextSize.fontSize,
                        onAlwaysLoadImages: alwaysShow,
                        onRemoteImagesApproved: canShow
                            ? onRemoteImagesApproved
                            : null,
                        onOriginalContentUnblocked: () =>
                            widget.onOriginalEmailContentRequested(
                              context,
                              emailContentKey,
                            ),
                        onLinkTap: (url) => _handleLinkTap(context, url),
                      )
                    else if (emailFallbackText != null &&
                        emailFallbackText.isNotEmpty)
                      SelectableText(emailFallbackText, style: textTheme.lead)
                    else if (emailFallbackText == null ||
                        emailFallbackText.isEmpty)
                      SelectableText(message.body ?? '', style: textTheme.lead),
                    if (shareContext?.subject?.isNotEmpty == true)
                      Column(
                        spacing: spacing.s,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AxiSelectionArea(
                            child: Text(
                              context.l10n.chatMessageSubjectLabel,
                              style: textTheme.muted,
                            ),
                          ),
                          AxiSelectionArea(
                            child: Text(
                              shareContext!.subject!,
                              style: textTheme.p.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    if (showEmailRecipients)
                      Column(
                        spacing: spacing.s,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AxiSelectionArea(
                            child: Text(
                              context.l10n.chatMessageRecipientsLabel,
                              style: textTheme.muted,
                            ),
                          ),
                          Wrap(
                            spacing: spacing.s,
                            runSpacing: spacing.s,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final participant in shareParticipants)
                                _RecipientActionsChip(
                                  key: ValueKey<(MessageTransport, String)>((
                                    participant.defaultTransport,
                                    normalizedAddressKeyOrEmpty(
                                      participant.chatId,
                                    ),
                                  )),
                                  chat: participant,
                                  onAddRecipient: widget.onAddRecipient,
                                  canCreateEmailChat:
                                      state.emailServiceAvailable &&
                                      participant.deltaChatId == null,
                                ),
                            ],
                          ),
                        ],
                      )
                    else if (shareParticipants.isNotEmpty)
                      Column(
                        spacing: spacing.s,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AxiSelectionArea(
                            child: Text(
                              context.l10n.chatMessageAlsoSentToLabel,
                              style: textTheme.muted,
                            ),
                          ),
                          Wrap(
                            spacing: spacing.s,
                            runSpacing: spacing.s,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final participant in shareParticipants)
                                _RecipientActionsChip(
                                  key: ValueKey<(MessageTransport, String)>((
                                    participant.defaultTransport,
                                    normalizedAddressKeyOrEmpty(
                                      participant.chatId,
                                    ),
                                  )),
                                  chat: participant,
                                  onAddRecipient: widget.onAddRecipient,
                                  canCreateEmailChat:
                                      state.emailServiceAvailable &&
                                      participant.deltaChatId == null,
                                ),
                            ],
                          ),
                        ],
                      ),
                    if (transport.isXmpp)
                      _RecipientsRow(
                        sender: state.chat?.localizedDisplayName(context.l10n),
                        recipients: shareParticipants,
                      ),
                    if (deltaMessageId != null)
                      EmailMessageRecipients(
                        chat: chat,
                        message: message,
                        allowRuleCreation:
                            state.sessionMode.allowsRemoteActivity,
                      ),
                    if (showReactions)
                      _ReactionsRow(reactions: message.reactionsPreview),
                    if (isFromSelf)
                      Wrap(
                        spacing: spacing.m,
                        runSpacing: spacing.m,
                        alignment: WrapAlignment.center,
                        children: [
                          _MessageStatusBadge(
                            label: l10n.chatMessageStatusSent,
                            status: sentStatus,
                          ),
                          if (showsReceivedStatus)
                            _MessageStatusBadge(
                              label: l10n.chatMessageStatusReceived,
                              status: receivedStatus,
                            ),
                          if (showsDisplayedStatus)
                            _MessageStatusBadge(
                              label: l10n.chatMessageStatusDisplayed,
                              status: displayedStatus,
                            ),
                        ],
                      ),
                    Column(
                      spacing: spacing.m,
                      crossAxisAlignment: context.designMode.isRefined
                          ? CrossAxisAlignment.stretch
                          : CrossAxisAlignment.center,
                      children: [
                        _MessageDetailsInfo(
                          label: l10n.chatMessageInfoTimestamp,
                          value: timestampLabel,
                        ),
                        Wrap(
                          spacing: spacing.l,
                          runSpacing: spacing.m,
                          alignment: context.designMode.isRefined
                              ? WrapAlignment.start
                              : WrapAlignment.center,
                          children: [
                            _MessageDetailsInfo(
                              label: l10n.chatMessageInfoProtocol,
                              value: protocolLabel,
                              leading: protocolIcon,
                            ),
                            if (message.deviceID != null)
                              _MessageDetailsInfo(
                                label: l10n.chatMessageInfoDevice,
                                value: '#${message.deviceID}',
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (!hideSenderAddress && senderAddress.isNotEmpty)
                      _MessageDetailsInfo(
                        label: l10n.chatMessageDetailsSenderLabel,
                        value: senderAddress,
                        copyValue: senderAddress,
                        copyLabel: copyLabel,
                      ),
                    if (displayedAccountJid case final accountJid?)
                      _MessageDetailsInfo(
                        label: isFromSelf
                            ? l10n.chatMessageDetailsSendingFromLabel
                            : l10n.chatMessageDetailsReceivedThroughLabel,
                        value: accountJid,
                        copyValue: accountJid,
                        copyLabel: copyLabel,
                      ),
                    if (transport.isEmail && isFromSelf)
                      if (message.originalEmailSenderName case final name?)
                        _MessageDetailsInfo(
                          label: l10n.emailSentAs,
                          value: name,
                          copyValue: name,
                          copyLabel: copyLabel,
                        ),
                    if (transport.isEmail && !isFromSelf)
                      for (final address in message.addressedEmailSubaddresses)
                        _MessageDetailsInfo(
                          label: l10n.emailAddressedTo,
                          value: address,
                          copyValue: address,
                          copyLabel: copyLabel,
                        ),
                    if (metadataItems.isNotEmpty)
                      Column(
                        spacing: spacing.s,
                        crossAxisAlignment: context.designMode.isRefined
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        children: [
                          AxiSelectionArea(
                            child: Text(
                              l10n.chatMessageDetailsMetadataLabel,
                              style: context.designMode.isRefined
                                  ? textTheme.sectionTitle
                                  : textTheme.muted,
                            ),
                          ),
                          if (context.designMode.isRefined)
                            Column(
                              spacing: spacing.m,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: metadataItems,
                            )
                          else
                            Wrap(
                              spacing: spacing.m,
                              runSpacing: spacing.m,
                              alignment: WrapAlignment.center,
                              children: metadataItems,
                            ),
                        ],
                      ),
                    if (deltaMessageId != null)
                      _MessageTextDumpSection(
                        content: rawHeaders,
                        title: l10n.chatMessageDetailsHeadersLabel,
                        buttonLabel: l10n.chatMessageDetailsHeadersActionLabel,
                        onLoadRequested: onHeadersRequested,
                        note: l10n.chatMessageDetailsHeadersNote,
                        loadingLabel:
                            l10n.chatMessageDetailsHeadersLoadingLabel,
                        unavailableLabel:
                            l10n.chatMessageDetailsHeadersUnavailableLabel,
                        isLoading: isHeadersLoading,
                        isUnavailable: isHeadersUnavailable,
                      ),
                    if (message.error.isNotNone)
                      Column(
                        spacing: spacing.s,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasDeliveryFailure)
                            AxiSelectionArea(
                              child: Text(
                                l10n.chatMessageInfoError,
                                style: textTheme.muted,
                              ),
                            ),
                          AxiSelectionArea(
                            child: Text(
                              message.error.label(l10n),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<storage_models.Chat> _shareParticipants(
    List<storage_models.Chat> participants,
    String? chatId,
    String? selfJid,
  ) {
    if (participants.isEmpty) {
      return const <storage_models.Chat>[];
    }
    return participants.where((participant) {
      final jid = participant.chatId;
      if (chatId != null && jid == chatId) {
        return false;
      }
      if (selfJid != null && sameBareAddress(participant.peerJid, selfJid)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _handleLinkTap(BuildContext context, String url) async {
    if (!context.mounted) return;
    final l10n = context.l10n;
    final report = assessLinkSafety(raw: url, kind: LinkSafetyKind.message);
    if (report == null || !report.isSafe) {
      _showSnackbar(context, l10n.chatInvalidLink(url.trim()));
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
    if (!context.mounted) return;
    if (action == null) return;
    if (action == LinkAction.copy) {
      await Clipboard.setData(ClipboardData(text: report.displayUri));
      return;
    }
    final launched = await launchUrl(
      report.uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      _showSnackbar(context, l10n.chatUnableToOpenHost(report.displayHost));
    }
  }

  void _showSnackbar(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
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
}

class _MessageTextDumpSection extends StatelessWidget {
  const _MessageTextDumpSection({
    required this.content,
    required this.title,
    required this.buttonLabel,
    this.onLoadRequested,
    required this.note,
    required this.loadingLabel,
    required this.unavailableLabel,
    required this.isLoading,
    required this.isUnavailable,
  });

  final String? content;
  final String title;
  final String buttonLabel;
  final VoidCallback? onLoadRequested;
  final String note;
  final String loadingLabel;
  final String unavailableLabel;
  final bool isLoading;
  final bool isUnavailable;

  bool get _canOpen => content?.trim().isNotEmpty == true;

  String? get _statusLabel {
    if (isLoading) return loadingLabel;
    if (isUnavailable) return unavailableLabel;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = _statusLabel;
    final spacing = context.spacing;
    final trimmedNote = note.trim();
    final hasNote = trimmedNote.isNotEmpty;
    return Column(
      spacing: spacing.s,
      crossAxisAlignment: context.designMode.isRefined
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        AxiSelectionArea(
          child: Text(
            title,
            style: context.designMode.isRefined
                ? context.textTheme.sectionTitle
                : context.textTheme.muted,
          ),
        ),
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          alignment: context.designMode.isRefined
              ? WrapAlignment.start
              : WrapAlignment.center,
          children: [
            AxiButton(
              variant: AxiButtonVariant.secondary,
              loading: isLoading && !_canOpen,
              onPressed: _canOpen
                  ? () => _showTextDumpDialog(context)
                  : (isLoading ? null : onLoadRequested),
              child: Text(buttonLabel),
            ),
            AxiButton(
              variant: AxiButtonVariant.outline,
              onPressed: _canOpen
                  ? () async {
                      await Clipboard.setData(ClipboardData(text: content!));
                    }
                  : null,
              child: Text(context.l10n.chatActionCopy),
            ),
          ],
        ),
        if (statusLabel != null)
          Semantics(
            container: true,
            liveRegion: true,
            child: AxiSelectionArea(
              child: Text(statusLabel, style: context.textTheme.muted),
            ),
          ),
        if (hasNote)
          AxiSelectionArea(
            child: Text(trimmedNote, style: context.textTheme.muted),
          ),
        if (_canOpen)
          ShadCard(
            padding: EdgeInsets.all(spacing.m),
            child: SelectableText(content!, style: context.textTheme.small),
          ),
      ],
    );
  }

  Future<void> _showTextDumpDialog(BuildContext context) async {
    final text = content;
    if (text == null || !_canOpen) return;
    final l10n = context.l10n;
    await showFadeScaleDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _TextDumpDialog(
          content: text,
          title: title,
          note: note,
          copyLabel: l10n.chatActionCopy,
          closeLabel: l10n.commonClose,
        );
      },
    );
  }
}

class _TextDumpDialog extends StatelessWidget {
  const _TextDumpDialog({
    required this.content,
    required this.title,
    required this.note,
    required this.copyLabel,
    required this.closeLabel,
  });

  final String content;
  final String title;
  final String note;
  final String copyLabel;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    final trimmedNote = note.trim();
    final hasNote = trimmedNote.isNotEmpty;
    final spacing = context.spacing;
    final maxHeight =
        MediaQuery.sizeOf(context).height *
        context.sizing.dialogMaxHeightFraction;
    return AxiDialog(
      constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
      title: Text(title, style: context.modalHeaderTextStyle),
      actions: [
        AxiButton(
          variant: AxiButtonVariant.secondary,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: content));
          },
          child: Text(copyLabel),
        ),
        AxiButton(
          variant: AxiButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(closeLabel),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            spacing: spacing.s,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasNote)
                AxiSelectionArea(
                  child: Text(trimmedNote, style: context.textTheme.muted),
                ),
              ShadCard(
                padding: EdgeInsets.all(spacing.m),
                child: SelectableText(content, style: context.textTheme.small),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageStatusBadge extends StatelessWidget {
  const _MessageStatusBadge({required this.label, required this.status});

  final String label;
  final bool? status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    return Semantics(
      container: true,
      label: label,
      value: switch (status) {
        true => l10n.commonYesLabel,
        false => l10n.commonNoLabel,
        null => l10n.commonUnknownLabel,
      },
      excludeSemantics: true,
      child: ShadBadge.secondary(
        padding: EdgeInsets.all(spacing.s),
        child: Row(
          spacing: spacing.xs,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            _MessageStatusIndicator(status: status),
          ],
        ),
      ),
    );
  }
}

class _MessageStatusIndicator extends StatelessWidget {
  const _MessageStatusIndicator({required this.status});

  final bool? status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final sizing = context.sizing;
    if (status == null) {
      return Icon(
        Icons.question_mark,
        size: sizing.menuItemIconSize,
        color: colors.mutedForeground,
      );
    }
    return Icon(
      status == true ? LucideIcons.check600 : LucideIcons.x600,
      size: sizing.menuItemIconSize,
      color: status == true ? colors.green : colors.destructive,
    );
  }
}

List<
  ({
    String? html,
    String originalContentKey,
    String sourceMessageId,
    String text,
  })
>
_emailDetailBodyEntriesForTimelineItem(ChatTimelineMessageItem? item) {
  final blocks = item?.emailBodyBlocks;
  if (blocks == null || blocks.isEmpty) {
    return const <
      ({
        String? html,
        String originalContentKey,
        String sourceMessageId,
        String text,
      })
    >[];
  }
  final entries =
      <
        ({
          String? html,
          String originalContentKey,
          String sourceMessageId,
          String text,
        })
      >[];
  for (final block in blocks) {
    final entry = _emailDetailBodyEntryForBlock(block);
    if (entry != null) {
      entries.add(entry);
    }
  }
  return List<
    ({
      String? html,
      String originalContentKey,
      String sourceMessageId,
      String text,
    })
  >.unmodifiable(entries);
}

({
  String? html,
  String originalContentKey,
  String sourceMessageId,
  String text,
})?
_emailDetailBodyEntryForBlock(ChatTimelineEmailBodyBlock block) {
  final html = block.resolvedHtmlBody?.trim();
  final text = block.plainText.trim();
  if ((html == null || html.isEmpty) && text.isEmpty) {
    return null;
  }
  return (
    html: html == null || html.isEmpty ? null : html,
    originalContentKey: _emailOriginalContentKeyForBlock(block),
    sourceMessageId: block.sourceMessageId,
    text: text,
  );
}

bool _shouldLoadEmailDetailRemoteImages({
  required bool autoLoadEmailImages,
  required Set<String> loadedEmailImageMessageIds,
  required String? messageDatabaseId,
}) =>
    autoLoadEmailImages ||
    (messageDatabaseId != null &&
        loadedEmailImageMessageIds.contains(messageDatabaseId));

class _MessageDetailsInfo extends StatelessWidget {
  const _MessageDetailsInfo({
    required this.label,
    required this.value,
    this.leading,
    this.copyValue,
    this.copyLabel,
  });

  final String label;
  final String value;
  final Widget? leading;
  final String? copyValue;
  final String? copyLabel;

  @override
  Widget build(BuildContext context) {
    final trimmedCopyValue = copyValue?.trim();
    final canCopy = trimmedCopyValue?.isNotEmpty == true;
    final resolvedCopyLabel = copyLabel ?? context.l10n.chatActionCopy;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final copyButton = canCopy
        ? AxiIconButton.ghost(
            semanticLabel: resolvedCopyLabel,
            tooltip: resolvedCopyLabel,
            iconData: LucideIcons.copy,
            iconSize: sizing.menuItemIconSize,
            color: context.colorScheme.mutedForeground,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: trimmedCopyValue!));
            },
          )
        : null;
    final valueText = SelectableText(
      value,
      textAlign: context.designMode.isRefined
          ? TextAlign.start
          : TextAlign.center,
      style: context.designMode.isRefined
          ? context.textTheme.body
          : context.textTheme.small,
    );
    final valueRow = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: context.designMode.isRefined
          ? MainAxisAlignment.start
          : MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, SizedBox(width: spacing.xs)],
        Flexible(fit: FlexFit.loose, child: valueText),
        if (copyButton != null) ...[SizedBox(width: spacing.xs), copyButton],
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: context.designMode.isRefined
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        AxiSelectionArea(
          child: Text(
            label,
            style: context.designMode.isRefined
                ? context.textTheme.supporting
                : context.textTheme.muted,
          ),
        ),
        if (context.designMode.isRefined) SizedBox(height: spacing.labelGap),
        valueRow,
      ],
    );
  }
}

class _RecipientChip extends StatelessWidget {
  const _RecipientChip({required this.chat, required this.onPressed});

  final storage_models.Chat chat;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return AxiButton(
      variant: AxiButtonVariant.secondary,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.mail, size: sizing.menuItemIconSize),
          SizedBox(width: spacing.xs),
          Text(chat.localizedDisplayName(context.l10n)),
        ],
      ),
    );
  }
}

class _RecipientActionsChip extends StatefulWidget {
  const _RecipientActionsChip({
    super.key,
    required this.chat,
    required this.onAddRecipient,
    required this.canCreateEmailChat,
  });

  final storage_models.Chat chat;
  final Future<bool> Function(storage_models.Chat recipient)? onAddRecipient;
  final bool canCreateEmailChat;

  @override
  State<_RecipientActionsChip> createState() => _RecipientActionsChipState();
}

class _RecipientActionsChipState extends State<_RecipientActionsChip> {
  final AxiPopoverController _controller = AxiPopoverController();
  bool _creatingEmailChat = false;
  bool _addingRecipient = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final recipientName = widget.chat.localizedDisplayName(context.l10n);
    final endpoint = context.watch<SettingsCubit>().state.endpointConfig;
    final actions = <AxiMenuAction>[
      if (widget.onAddRecipient != null &&
          !widget.chat.isXmppRoom &&
          (widget.chat.defaultTransport.isEmail
              ? endpoint.smtpEnabled
              : endpoint.xmppEnabled))
        AxiMenuAction(
          key: (widget.chat.chatId, 'add-recipient'),
          label: context.l10n.chatMessageAddRecipients,
          enabled: !_creatingEmailChat && !_addingRecipient,
          onPressed: () async {
            setState(() => _addingRecipient = true);
            final bool added;
            try {
              added = await widget.onAddRecipient!(widget.chat);
            } finally {
              if (mounted) setState(() => _addingRecipient = false);
            }
            if (!mounted || !context.mounted || !added) return;
            _controller.hide();
            final messenger = ScaffoldMessenger.maybeOf(context);
            if (messenger == null) return;
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                AxiSnackBar(
                  duration: context.motion.shortSnackBarDuration,
                  content: Text(
                    context.l10n.chatMessageAddRecipientSuccess(recipientName),
                  ),
                ),
              );
          },
        ),
      AxiMenuAction(
        key: (widget.chat.chatId, 'open-chat'),
        label: context.l10n.chatMessageOpenChat,
        enabled: !_creatingEmailChat,
        onPressed: () {
          _controller.hide();
          context.read<ChatsCubit>().openChat(jid: widget.chat.chatId);
        },
      ),
      if (widget.canCreateEmailChat)
        AxiMenuAction(
          key: (widget.chat.chatId, 'create-email-chat'),
          label: context.l10n.chatMessageCreateChat,
          enabled: !_creatingEmailChat,
          leading: _creatingEmailChat ? const AxiProgressIndicator() : null,
          onPressed: _creatingEmailChat
              ? null
              : () async {
                  setState(() {
                    _creatingEmailChat = true;
                  });
                  final completion = Completer<bool>();
                  context.read<ChatBloc>().add(
                    ChatRecipientEmailChatRequested(
                      recipient: widget.chat,
                      failureMessage: context.l10n.chatMessageCreateChatFailure(
                        recipientName,
                      ),
                      completion: completion,
                    ),
                  );
                  await completion.future;
                  if (!mounted) return;
                  setState(() {
                    _creatingEmailChat = false;
                  });
                  _controller.hide();
                },
        ),
    ];
    return AxiPopover(
      controller: _controller,
      closeOnTapOutside: !_creatingEmailChat,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (context) => AxiMenu(actions: actions),
      child: AxiButton(
        variant: AxiButtonVariant.secondary,
        onPressed: _creatingEmailChat ? null : _controller.toggle,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.mail, size: sizing.menuItemIconSize),
            SizedBox(width: spacing.xs),
            Text(recipientName),
          ],
        ),
      ),
    );
  }
}

class _MessageDetailsReactionChip extends StatelessWidget {
  const _MessageDetailsReactionChip({required this.reaction});

  final ReactionPreview reaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final highlight = reaction.reactedBySelf;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlight ? colors.secondary : colors.card,
        borderRadius: context.radius,
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.m,
          vertical: spacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(reaction.emoji, style: context.textTheme.p),
            SizedBox(width: spacing.xs),
            Text('${reaction.count}', style: context.textTheme.small),
          ],
        ),
      ),
    );
  }
}

class _RecipientsRow extends StatelessWidget {
  const _RecipientsRow({required this.sender, required this.recipients});

  final String? sender;
  final List<storage_models.Chat> recipients;

  @override
  Widget build(BuildContext context) {
    if (recipients.isEmpty) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    return Column(
      spacing: spacing.s,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (sender != null)
          AxiSelectionArea(
            child: Text(
              context.l10n.chatMessageFromLabel(sender!),
              style: context.textTheme.muted,
            ),
          ),
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          alignment: WrapAlignment.center,
          children: [
            for (final participant in recipients)
              _RecipientChip(
                chat: participant,
                onPressed: () => context.read<ChatsCubit>().openChat(
                  jid: participant.chatId,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ReactionsRow extends StatelessWidget {
  const _ReactionsRow({required this.reactions});

  final List<ReactionPreview> reactions;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    return Column(
      spacing: spacing.s,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AxiSelectionArea(
          child: Text(
            context.l10n.chatMessageReactionsLabel,
            style: context.textTheme.muted,
          ),
        ),
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          alignment: WrapAlignment.center,
          children: [
            for (final reaction in reactions)
              _MessageDetailsReactionChip(reaction: reaction),
          ],
        ),
      ],
    );
  }
}
