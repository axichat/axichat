// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

class _ChatSettingsButtons extends StatelessWidget {
  const _ChatSettingsButtons({
    required this.state,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onRenameContact,
  });

  final ChatState state;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final VoidCallback? onRenameContact;

  @override
  Widget build(BuildContext context) {
    final chat = state.chat;
    if (chat == null) {
      return const SizedBox.expand();
    }
    final AppLocalizations l10n = context.l10n;
    final settingsState = context.watch<SettingsCubit>().state;
    final bool signatureActive =
        chat.shareSignatureEnabled ?? settingsState.shareTokenSignatureEnabled;
    final String signatureHint = signatureActive
        ? l10n.chatSignatureHintEnabled
        : l10n.chatSignatureHintDisabled;
    final String signatureWarning = l10n.chatSignatureHintWarning;
    final bool showAttachmentToggle =
        chat.defaultTransport.isXmpp && chat.type != ChatType.note;
    final bool canRenameContact =
        chat.type == ChatType.chat && !chat.isAxichatWelcomeThread;
    final bool showXmppCapabilities =
        chat.defaultTransport.isXmpp && !chat.isAxichatWelcomeThread;
    final blockTransport = chat.defaultTransport;
    final itemPadding = EdgeInsets.symmetric(
      horizontal: context.spacing.m,
      vertical: context.designMode.isRefined
          ? context.spacing.s
          : context.spacing.m,
    );
    final encryptionControlAvailability = state.encryptionControlAvailability;
    final List<Widget> tiles = [
      if (context.designMode.isRefined && !chat.isAxichatWelcomeThread)
        Padding(
          padding: EdgeInsets.all(context.spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: context.spacing.m,
            children: [
              if (chat.peerJid case final peerJid?)
                _ChatSettingsAddress(
                  label: l10n.chatSettingsChattingWith,
                  address: peerJid,
                ),
              if (chat.accountJid case final accountJid?)
                _ChatSettingsAddress(
                  label: l10n.chatSettingsSendingFrom,
                  address: accountJid,
                ),
            ],
          ),
        ),
      _ChatSettingsSection(
        label: l10n.accessibilityConversationLabel,
        showDivider: false,
        children: [
          if (chat.type == ChatType.chat &&
              !chat.isAxichatWelcomeThread &&
              !chat.isAxiImServerAnnouncementThread &&
              !chat.isDetachedArchive &&
              chat.accountJid != chat.peerJid)
            const _ChatSenderActions(inSettings: true),
          if (chat.type == ChatType.chat &&
              !chat.isDetachedArchive &&
              !chat.isAxichatWelcomeThread &&
              validatedBareAddress(chat.peerJid) != null)
            AxiListButton(
              leading: Icon(
                LucideIcons.folder,
                size: context.sizing.iconButtonIconSize,
              ),
              onPressed: () => showFolderRuleSheet(
                context,
                address: chat.peerJid!,
                displayName: chat.title,
                title: l10n.contactFolderRuleTitle,
              ),
              child: Text(l10n.contactFolderRuleTitle),
            ),
          if (canRenameContact && onRenameContact != null)
            AxiListButton(
              leading: Icon(
                LucideIcons.pencilLine,
                size: context.sizing.iconButtonIconSize,
              ),
              onPressed: onRenameContact,
              child: Text(l10n.chatContactRenameTooltip),
            ),
          Padding(
            padding: itemPadding,
            child: _ChatViewFilterControl(
              filter: state.viewFilter,
              onChanged: onViewFilterChanged,
            ),
          ),
          if (showXmppCapabilities && !context.designMode.isRefined)
            Padding(
              padding: itemPadding,
              child: _ChatCapabilitiesSection(
                capabilities: state.xmppCapabilities,
                isGroupChat: chat.type == ChatType.groupChat,
              ),
            ),
          if (chat.defaultTransport.isEmail)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.emailComposerWatermark,
                title: l10n.settingsEmailComposerWatermark,
                subtitle: l10n.settingsEmailComposerWatermarkDescription,
                inheritedValue: settingsState.emailComposerWatermarkEnabled,
                value: chat.emailComposerWatermarkEnabled,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatEmailComposerWatermarkChanged(
                    chatId: chat.chatId,
                    enabled: value,
                  ),
                ),
              ),
            ),
        ],
      ),
      _ChatSettingsSection(
        label: l10n.settingsPrivacyLabel,
        children: [
          if (encryptionControlAvailability.isVisible)
            Padding(
              padding: itemPadding,
              child: _ChatEncryptionControl(
                protocol: chat.encryptionProtocol,
                selectableProtocols: state.selectableEncryptionProtocols,
                enabled: encryptionControlAvailability.canConfigure,
                loading: state.chatEncryptionStatus.isLoading,
                onChanged: (protocol) => context.read<ChatBloc>().add(
                  ChatEncryptionChanged(protocol: protocol),
                ),
              ),
            ),
          if (encryptionControlAvailability.isVisible &&
              chat.type == ChatType.chat)
            AxiListButton(
              leading: Icon(
                LucideIcons.shieldCheck,
                size: context.sizing.iconButtonIconSize,
              ),
              onPressed: () => showAdvancedEncryption(context, chat.chatId),
              child: Text(l10n.verificationAdvancedTitle),
            ),
          if (chat.defaultTransport.isXmpp)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.readReceipts,
                title: l10n.settingsChatReadReceipts,
                subtitle: l10n.settingsChatReadReceiptsDescription,
                inheritedValue: settingsState.chatReadReceipts,
                value: chat.markerResponsive,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatResponsivityChanged(
                    chatId: chat.chatId,
                    responsive: value,
                  ),
                ),
              ),
            ),
          if (chat.defaultTransport.isXmpp)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.typingIndicators,
                title: l10n.settingsTypingIndicators,
                subtitle: l10n.settingsTypingIndicatorsDescription,
                inheritedValue: settingsState.indicateTyping,
                value: chat.typingIndicatorsEnabled,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatTypingIndicatorsChanged(
                    chatId: chat.chatId,
                    enabled: value,
                  ),
                ),
              ),
            ),
          if (chat.defaultTransport.isEmail)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.emailImageAutoload,
                title: l10n.settingsAutoLoadEmailImages,
                subtitle: l10n.settingsAutoLoadEmailImagesDescription,
                inheritedValue: settingsState.autoLoadEmailImages,
                value: chat.emailRemoteImagesEnabled,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatEmailRemoteImagesChanged(
                    chatId: chat.chatId,
                    enabled: value,
                  ),
                ),
              ),
            ),
          if (chat.defaultTransport.isEmail)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.emailReadReceipts,
                title: l10n.settingsEmailReadReceipts,
                subtitle: l10n.settingsEmailReadReceiptsDescription,
                inheritedValue: settingsState.emailReadReceipts,
                value: chat.emailReadReceiptsEnabled,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatEmailReadReceiptsChanged(
                    chatId: chat.chatId,
                    enabled: value,
                  ),
                ),
              ),
            ),
          if (chat.defaultTransport.isEmail)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.shareSignature,
                title: l10n.chatSignatureToggleLabel,
                subtitle: '$signatureHint $signatureWarning',
                inheritedValue: settingsState.shareTokenSignatureEnabled,
                value: chat.shareSignatureEnabled,
                onChanged: (enabled) => context.read<ChatBloc>().add(
                  ChatShareSignatureToggled(chat: chat, enabled: enabled),
                ),
              ),
            ),
        ],
      ),
      _ChatSettingsSection(
        label: l10n.settingsSectionNotifications,
        children: [
          Padding(
            padding: itemPadding,
            child: _ChatNotificationBehaviorControl(
              state: state,
              behavior: chat.effectiveNotificationBehavior,
              inheritedMuted: blockTransport.isEmail
                  ? settingsState.emailNotificationsMuted
                  : settingsState.chatNotificationsMuted,
              onChanged: onNotificationBehaviorChanged,
            ),
          ),
          if (defaultTargetPlatform.supportsNotificationPreviewControls)
            Padding(
              padding: itemPadding,
              child: _ChatNotificationPreviewControl(
                state: state,
                setting: chat.notificationPreviewSetting,
                inheritedPreviewsEnabled:
                    settingsState.notificationPreviewsEnabled,
                onChanged: (setting) => context.read<ChatBloc>().add(
                  ChatNotificationPreviewSettingChanged(
                    chat: chat,
                    setting: setting,
                  ),
                ),
              ),
            ),
        ],
      ),
      _ChatSettingsSection(
        label: l10n.chatSettingsSafety,
        children: [
          if (showAttachmentToggle)
            Padding(
              padding: itemPadding,
              child: _ChatAttachmentTrustToggle(state: state, chat: chat),
            ),
          if (chat.defaultTransport.isEmail)
            Padding(
              padding: itemPadding,
              child: _ChatInheritedBoolControl(
                state: state,
                settingId: ChatSettingId.emailSendConfirmation,
                title: l10n.settingsEmailSendConfirmation,
                subtitle: l10n.settingsEmailSendConfirmationDescription,
                inheritedValue: settingsState.emailSendConfirmationEnabled,
                value: chat.emailSendConfirmationEnabled,
                onChanged: (value) => context.read<ChatBloc>().add(
                  ChatEmailSendConfirmationChanged(
                    chatId: chat.chatId,
                    enabled: value,
                  ),
                ),
              ),
            ),
          if (chat.type == ChatType.chat &&
              !chat.isAxichatWelcomeThread &&
              !chat.isAxiImServerAnnouncementThread &&
              !chat.isDetachedArchive &&
              chat.accountJid != chat.peerJid)
            const _ChatBlockControl(),
        ],
      ),
      if (showXmppCapabilities && context.designMode.isRefined)
        Padding(
          padding: EdgeInsets.symmetric(vertical: context.spacing.m),
          child: _ChatCapabilitiesSection(
            key: ValueKey(chat.chatId),
            capabilities: state.xmppCapabilities,
            isGroupChat: chat.type == ChatType.groupChat,
          ),
        ),
    ];
    return ListView(padding: EdgeInsets.zero, children: tiles);
  }
}

class _ChatSettingsAddress extends StatelessWidget {
  const _ChatSettingsAddress({required this.label, required this.address});

  final String label;
  final String address;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: context.spacing.xs,
    children: [
      AxiSelectionArea(child: Text(label, style: context.textTheme.metadata)),
      SelectableText(address, style: context.textTheme.body),
    ],
  );
}

class _ChatSettingsSection extends StatelessWidget {
  const _ChatSettingsSection({
    required this.label,
    required this.children,
    this.showDivider = true,
  });

  final String label;
  final List<Widget> children;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final spacing = context.spacing;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDivider) ...[
            SizedBox(height: spacing.m),
            const AxiModalEdgeDivider(),
          ],
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.m,
              vertical: spacing.s,
            ),
            child: Semantics(
              container: true,
              header: true,
              child: AxiSelectionArea(
                child: Text(
                  label.toUpperCase(),
                  style: context.textTheme.sectionLabelM,
                ),
              ),
            ),
          ),
          _ChatSettingsColumn(children: children),
        ],
      ),
    );
  }
}

class _ChatSettingsColumn extends StatelessWidget {
  const _ChatSettingsColumn({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: context.sizing.profileCompactMaxWidth,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _ChatCapabilitiesSection extends StatefulWidget {
  const _ChatCapabilitiesSection({
    super.key,
    required this.capabilities,
    required this.isGroupChat,
  });

  final XmppPeerCapabilities? capabilities;
  final bool isGroupChat;

  @override
  State<_ChatCapabilitiesSection> createState() =>
      _ChatCapabilitiesSectionState();
}

class _ChatCapabilitiesSectionState extends State<_ChatCapabilitiesSection> {
  bool _expanded = false;

  String _formatFeatureLabel(String feature) {
    final trimmed = feature.trim();
    if (trimmed.isEmpty) return trimmed;
    final normalized = trimmed
        .replaceAll('urn:xmpp:', '')
        .replaceAll('http://jabber.org/protocol/', '')
        .replaceAll('jabber:iq:', '')
        .replaceAll('urn:ietf:params:xml:ns:', '')
        .replaceAll('/', ' ')
        .replaceAll('#', ' ')
        .replaceAll(':', ' ')
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
    final parts = normalized
        .split(RegExp(r'\\s+'))
        .where((part) => part.trim().isNotEmpty)
        .toList();
    return parts
        .map((part) {
          final lower = part.toLowerCase();
          if (lower.length <= 3) {
            return lower.toUpperCase();
          }
          if (lower.length == 4 && lower == 'xep') {
            return lower.toUpperCase();
          }
          return lower[0].toUpperCase() + lower.substring(1);
        })
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final capabilities = widget.capabilities;
    final capabilitiesResolvedAt = capabilities?.capabilitiesResolvedAt;
    final String subtitle = capabilitiesResolvedAt == null
        ? l10n.commonUnknownLabel
        : l10n.chatSettingsCapabilitiesUpdated(
            TimeFormatter.formatFriendlyDateTime(l10n, capabilitiesResolvedAt),
          );
    final supportsMarkers = capabilities?.supportsMarkers ?? false;
    final supportsReceipts = capabilities?.supportsReceipts ?? false;
    final supportsTypingIndicators =
        capabilities?.supportsFeature(mox.chatStateXmlns) ?? false;
    final supportsReactions =
        capabilities?.supportsFeature(mox.messageReactionsXmlns) ?? false;
    final supportsMam = capabilities?.supportsFeature(mox.mamXmlns) ?? false;
    final supportsMuc =
        widget.isGroupChat &&
        (capabilities?.supportsFeature(mox.mucXmlns) ?? false);
    final List<_CapabilityEntry> entries = [
      if (supportsMarkers || supportsReceipts)
        _CapabilityEntry(
          label: context.designMode.isRefined
              ? l10n.chatCapabilityReadReceipts
              : l10n.settingsChatReadReceipts,
          detail: l10n.settingsChatReadReceiptsDescription,
        ),
      if (supportsTypingIndicators)
        _CapabilityEntry(
          label: context.designMode.isRefined
              ? l10n.chatCapabilityTypingIndicators
              : l10n.settingsTypingIndicators,
          detail: l10n.settingsTypingIndicatorsDescription,
        ),
      if (supportsReactions)
        _CapabilityEntry(
          label: context.designMode.isRefined
              ? l10n.chatMessageReactionsLabel
              : _formatFeatureLabel(mox.messageReactionsXmlns),
          detail: l10n.chatReactionsPrompt,
        ),
      if (supportsMam)
        _CapabilityEntry(
          label: context.designMode.isRefined
              ? l10n.chatCapabilityMessageHistory
              : _formatFeatureLabel(mox.mamXmlns),
        ),
      if (supportsMuc)
        _CapabilityEntry(
          label: context.designMode.isRefined
              ? l10n.chatCapabilityGroupChat
              : _formatFeatureLabel(mox.mucXmlns),
        ),
      if (supportsMuc) _CapabilityEntry(label: l10n.mucSectionModerators),
    ];

    if (context.designMode.isRefined) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AxiModalEdgeDivider(),
          _ChatSettingsColumn(
            children: [
              Semantics(
                expanded: _expanded,
                child: AxiListButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  trailing: Icon(
                    _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: sizing.menuItemIconSize,
                  ),
                  child: Text(l10n.chatSettingsCapabilitiesTitle),
                ),
              ),
              if (_expanded)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: spacing.m),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: spacing.s,
                    children: [
                      Text(subtitle, style: context.textTheme.metadata),
                      if (entries.isEmpty)
                        Text(
                          l10n.chatSettingsCapabilitiesEmpty,
                          style: context.textTheme.supporting,
                        )
                      else
                        for (final entry in entries)
                          Text(entry.label, style: context.textTheme.body),
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.chatSettingsCapabilitiesTitle),
        SizedBox(height: spacing.xs),
        Text(subtitle, style: context.textTheme.muted),
        SizedBox(height: spacing.s),
        if (entries.isEmpty)
          Text(
            l10n.chatSettingsCapabilitiesEmpty,
            style: context.textTheme.muted,
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final availableWidth = constraints.maxWidth;
              final minTileWidth = math.max(
                sizing.menuMinWidth,
                sizing.menuItemHeight * 6,
              );
              final double spacingWidth = spacing.s;
              final int columns = math.max(
                1,
                (availableWidth / (minTileWidth + spacingWidth)).floor(),
              );
              final double totalSpacing = spacingWidth * (columns - 1);
              final double tileWidth =
                  (availableWidth - totalSpacing) / columns;
              return Wrap(
                spacing: spacingWidth,
                runSpacing: spacingWidth,
                children: entries
                    .map(
                      (entry) => SizedBox(
                        width: tileWidth,
                        child: _CapabilityTile(
                          label: entry.label,
                          detail: entry.detail,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
      ],
    );
  }
}

class _CapabilityEntry {
  const _CapabilityEntry({required this.label, this.detail});

  final String label;
  final String? detail;
}

class _CapabilityTile extends StatelessWidget {
  const _CapabilityTile({required this.label, required this.detail});

  final String label;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    return AxiModalSurface(
      padding: EdgeInsets.all(spacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          if (detail != null) ...[
            SizedBox(height: spacing.xs),
            Text(detail!, style: textTheme.muted),
          ],
        ],
      ),
    );
  }
}

class _ChatSettingsRow extends StatelessWidget {
  const _ChatSettingsRow({
    required this.title,
    this.subtitle,
    required this.trailing,
    this.statusKind,
    this.loading = false,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;
  final _ChatSettingStatusKind? statusKind;
  final bool loading;

  @override
  Widget build(BuildContext context) => AxiSettingsRow(
    title: title,
    description: subtitle,
    loading: loading,
    control: trailing,
    status: statusKind == null
        ? null
        : _ChatSettingStatusText(kind: statusKind!),
  );
}

enum _ChatSettingStatusKind { notSynced, notSaved }

class _ChatSettingStatusText extends StatelessWidget {
  const _ChatSettingStatusText({required this.kind});

  final _ChatSettingStatusKind kind;

  @override
  Widget build(BuildContext context) {
    final label = switch (kind) {
      _ChatSettingStatusKind.notSynced =>
        context.l10n.settingsSyncStatusNotSynced,
      _ChatSettingStatusKind.notSaved =>
        context.l10n.settingsSaveStatusNotSaved,
    };
    return AxiStatusChip(label: label, tone: AxiStatusChipTone.warning);
  }
}

class _ChatEncryptionControl extends StatelessWidget {
  const _ChatEncryptionControl({
    required this.protocol,
    required this.selectableProtocols,
    required this.enabled,
    required this.loading,
    required this.onChanged,
  });

  final EncryptionProtocol protocol;
  final Set<EncryptionProtocol> selectableProtocols;
  final bool enabled;
  final bool loading;
  final ValueChanged<EncryptionProtocol> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    final options =
        <({EncryptionProtocol protocol, String label})>[
              (
                protocol: EncryptionProtocol.omemo,
                label: l10n.chatEncryptionOmemoOption,
              ),
              (
                protocol: EncryptionProtocol.none,
                label: l10n.chatEncryptionPlaintextOption,
              ),
            ]
            .where(
              (option) =>
                  option.protocol == protocol ||
                  selectableProtocols.contains(option.protocol),
            )
            .toList(growable: false);
    final selected = options.firstWhere(
      (option) => option.protocol == protocol,
      orElse: () => options.first,
    );
    return _ChatSettingsRow(
      title: l10n.chatEncryptionTitle,
      subtitle: l10n.chatEncryptionDescription,
      loading: loading,
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<EncryptionProtocol>(
          maxWidth: sizing.menuMaxWidth,
          value: selected.protocol,
          enabled: enabled && !loading,
          onChanged: onChanged,
          options: options
              .map(
                (option) => AxiDropdownOption<EncryptionProtocol>(
                  value: option.protocol,
                  label: option.label,
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(growable: false),
          selectedBuilder: (_, value) => Text(
            options
                .firstWhere(
                  (option) => option.protocol == value,
                  orElse: () => options.first,
                )
                .label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _ChatViewFilterControl extends StatelessWidget {
  const _ChatViewFilterControl({required this.filter, required this.onChanged});

  final MessageTimelineFilter filter;
  final ValueChanged<MessageTimelineFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final sizing = context.sizing;
    String label(MessageTimelineFilter value) => switch (value) {
      MessageTimelineFilter.allWithContact => l10n.chatFilterAllLabel,
      MessageTimelineFilter.directOnly => l10n.chatFilterDirectOnlyLabel,
    };
    return _ChatSettingsRow(
      title: l10n.chatFilterTitle,
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<MessageTimelineFilter>(
          maxWidth: sizing.menuMaxWidth,
          value: filter,
          onChanged: (value) {
            onChanged(value);
          },
          options: MessageTimelineFilter.values
              .map(
                (option) => AxiDropdownOption<MessageTimelineFilter>(
                  value: option,
                  label: label(option),
                  child: Text(
                    label(option),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          selectedBuilder: (_, value) =>
              Text(label(value), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

class _ChatNotificationPreviewControl extends StatelessWidget {
  const _ChatNotificationPreviewControl({
    required this.state,
    required this.setting,
    required this.inheritedPreviewsEnabled,
    required this.onChanged,
  });

  final ChatState state;
  final NotificationPreviewSetting? setting;
  final bool inheritedPreviewsEnabled;
  final ValueChanged<NotificationPreviewSetting?> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final sizing = context.sizing;
    final settingId = ChatSettingId.notificationPreview;
    return _ChatSettingsRow(
      title: l10n.settingsNotificationPreviews,
      subtitle: l10n.settingsNotificationPreviewsDescription,
      statusKind: _chatSettingStatusKind(state, settingId),
      loading: state.isChatSettingLoading(settingId),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<NotificationPreviewSetting?>(
          maxWidth: sizing.menuMaxWidth,
          value: setting,
          enabled: !state.isChatSettingLoading(settingId),
          onChanged: (value) {
            onChanged(value);
          },
          options:
              <NotificationPreviewSetting?>[
                    null,
                    ...NotificationPreviewSetting.values,
                  ]
                  .map(
                    (option) => AxiDropdownOption<NotificationPreviewSetting?>(
                      value: option,
                      label: option == null
                          ? _inheritedPreviewLabel(l10n)
                          : option.label(
                              showLabel: l10n.chatNotificationPreviewOptionShow,
                              hideLabel: l10n.chatNotificationPreviewOptionHide,
                            ),
                      child: Text(
                        option == null
                            ? _inheritedPreviewLabel(l10n)
                            : option.label(
                                showLabel:
                                    l10n.chatNotificationPreviewOptionShow,
                                hideLabel:
                                    l10n.chatNotificationPreviewOptionHide,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
          selectedBuilder: (_, value) => Text(
            value == null
                ? _inheritedPreviewLabel(l10n)
                : value.label(
                    showLabel: l10n.chatNotificationPreviewOptionShow,
                    hideLabel: l10n.chatNotificationPreviewOptionHide,
                  ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  String _inheritedPreviewLabel(AppLocalizations l10n) {
    return l10n.chatSettingInheritOption(
      inheritedPreviewsEnabled
          ? l10n.chatSettingStateOn
          : l10n.chatSettingStateOff,
    );
  }
}

class _ChatInheritedBoolControl extends StatelessWidget {
  const _ChatInheritedBoolControl({
    required this.state,
    required this.settingId,
    required this.title,
    required this.subtitle,
    required this.inheritedValue,
    required this.value,
    required this.onChanged,
  });

  final ChatState state;
  final ChatSettingId settingId;
  final String title;
  final String subtitle;
  final bool inheritedValue;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    return _ChatSettingsRow(
      title: title,
      subtitle: subtitle,
      statusKind: _chatSettingStatusKind(state, settingId),
      loading: state.isChatSettingLoading(settingId),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<bool?>(
          maxWidth: sizing.menuMaxWidth,
          value: value,
          enabled: !state.isChatSettingLoading(settingId),
          onChanged: onChanged,
          options: <bool?>[null, true, false]
              .map(
                (option) => AxiDropdownOption<bool?>(
                  value: option,
                  label: _boolOptionLabel(l10n, option),
                  child: Text(
                    _boolOptionLabel(l10n, option),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          selectedBuilder: (_, option) => Text(
            _boolOptionLabel(l10n, option),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  String _boolOptionLabel(AppLocalizations l10n, bool? option) {
    return switch (option) {
      null => l10n.chatSettingInheritOption(
        inheritedValue ? l10n.chatSettingStateOn : l10n.chatSettingStateOff,
      ),
      true => l10n.chatSettingStateOn,
      false => l10n.chatSettingStateOff,
    };
  }
}

class _ChatNotificationBehaviorControl extends StatelessWidget {
  const _ChatNotificationBehaviorControl({
    required this.state,
    required this.behavior,
    required this.inheritedMuted,
    required this.onChanged,
  });

  final ChatState state;
  final ChatNotificationBehavior? behavior;
  final bool inheritedMuted;
  final ValueChanged<ChatNotificationBehavior?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    const settingId = ChatSettingId.notificationBehavior;
    return _ChatSettingsRow(
      title: l10n.chatMuteNotifications,
      subtitle: l10n.settingsMuteNotificationsDescription,
      statusKind: _chatSettingStatusKind(state, settingId),
      loading: state.isChatSettingLoading(settingId),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<ChatNotificationBehavior?>(
          maxWidth: sizing.menuMaxWidth,
          value: behavior,
          enabled: !state.isChatSettingLoading(settingId),
          onChanged: onChanged,
          options:
              <ChatNotificationBehavior?>[
                    null,
                    ChatNotificationBehavior.muted,
                    ChatNotificationBehavior.alwaysNotify,
                  ]
                  .map(
                    (option) => AxiDropdownOption<ChatNotificationBehavior?>(
                      value: option,
                      label: _notificationBehaviorLabel(l10n, option),
                      child: Text(
                        _notificationBehaviorLabel(l10n, option),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
          selectedBuilder: (_, option) => Text(
            _notificationBehaviorLabel(l10n, option),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  String _notificationBehaviorLabel(
    AppLocalizations l10n,
    ChatNotificationBehavior? option,
  ) {
    return switch (option) {
      null => l10n.chatSettingInheritOption(
        inheritedMuted ? l10n.chatSettingStateOn : l10n.chatSettingStateOff,
      ),
      ChatNotificationBehavior.muted => l10n.chatNotificationBehaviorOptionMute,
      ChatNotificationBehavior.alwaysNotify =>
        l10n.chatNotificationBehaviorOptionAlwaysNotify,
    };
  }
}

class _ChatAttachmentTrustToggle extends StatelessWidget {
  const _ChatAttachmentTrustToggle({required this.state, required this.chat});

  final ChatState state;
  final chat_models.Chat chat;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.watch<SettingsCubit>().state;
    final effectiveEnabled = switch (chat.attachmentAutoDownload) {
      AttachmentAutoDownload.allowed => true,
      AttachmentAutoDownload.blocked => false,
      null => settings.anyAttachmentAutoDownloadEnabled,
    };
    final hint = effectiveEnabled
        ? l10n.chatAttachmentAutoDownloadHintOn
        : l10n.chatAttachmentAutoDownloadHintOff;
    return _ChatInheritedAttachmentAutoDownloadControl(
      state: state,
      title: l10n.chatAttachmentAutoDownloadLabel,
      subtitle: hint,
      inheritedEnabled: settings.anyAttachmentAutoDownloadEnabled,
      value: chat.attachmentAutoDownload,
      onChanged: (value) => context.read<ChatBloc>().add(
        ChatAttachmentAutoDownloadToggled(chat: chat, value: value),
      ),
    );
  }
}

class _ChatInheritedAttachmentAutoDownloadControl extends StatelessWidget {
  const _ChatInheritedAttachmentAutoDownloadControl({
    required this.state,
    required this.title,
    required this.subtitle,
    required this.inheritedEnabled,
    required this.value,
    required this.onChanged,
  });

  final ChatState state;
  final String title;
  final String subtitle;
  final bool inheritedEnabled;
  final AttachmentAutoDownload? value;
  final ValueChanged<AttachmentAutoDownload?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    const settingId = ChatSettingId.attachmentAutoDownload;
    return _ChatSettingsRow(
      title: title,
      subtitle: subtitle,
      statusKind: _chatSettingStatusKind(state, settingId),
      loading: state.isChatSettingLoading(settingId),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
        child: AxiDropdown<AttachmentAutoDownload?>(
          maxWidth: sizing.menuMaxWidth,
          value: value,
          enabled: !state.isChatSettingLoading(settingId),
          onChanged: onChanged,
          options:
              <AttachmentAutoDownload?>[
                    null,
                    AttachmentAutoDownload.allowed,
                    AttachmentAutoDownload.blocked,
                  ]
                  .map(
                    (option) => AxiDropdownOption<AttachmentAutoDownload?>(
                      value: option,
                      label: _attachmentAutoDownloadOptionLabel(l10n, option),
                      child: Text(
                        _attachmentAutoDownloadOptionLabel(l10n, option),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
          selectedBuilder: (_, option) => Text(
            _attachmentAutoDownloadOptionLabel(l10n, option),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  String _attachmentAutoDownloadOptionLabel(
    AppLocalizations l10n,
    AttachmentAutoDownload? option,
  ) {
    return switch (option) {
      null => l10n.chatSettingInheritOption(
        inheritedEnabled ? l10n.chatSettingStateOn : l10n.chatSettingStateOff,
      ),
      AttachmentAutoDownload.allowed => l10n.settingsAutoDownloadScopeAlways,
      AttachmentAutoDownload.blocked => l10n.sessionCapabilityStatusOff,
    };
  }
}

_ChatSettingStatusKind? _chatSettingStatusKind(
  ChatState state,
  ChatSettingId settingId,
) {
  if (state.isChatSettingLoading(settingId)) {
    return null;
  }
  if (state.chatSettingStatuses[settingId] == RequestStatus.failure) {
    return _ChatSettingStatusKind.notSaved;
  }
  if (state.chat?.isChatSettingNotSynced(settingId) ?? false) {
    return _ChatSettingStatusKind.notSynced;
  }
  return null;
}

class _ChatSenderActions extends StatelessWidget {
  const _ChatSenderActions({this.onSelected, this.inSettings = false});

  final VoidCallback? onSelected;
  final bool inSettings;

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatBloc, ChatState>(
    builder: (context, state) {
      final chat = state.chat;
      if (chat == null) return const SizedBox.shrink();
      return BlocBuilder<ChatsCubit, ChatsState>(
        builder: (context, chats) =>
            BlocBuilder<BlocklistCubit, BlocklistState>(
              builder: (context, blocking) {
                final actions = <AxiMenuAction>[
                  AxiMenuAction(
                    key: (chat.chatId, 'placement'),
                    label: chat.isMessageRequest
                        ? context.l10n.messageRequestMoveToChats
                        : context.l10n.messageRequestMoveToRequests,
                    icon: LucideIcons.inbox,
                    loading: state.requestAcceptanceStatus.isLoading,
                    enabled:
                        state.sessionMode.allowsRemoteActivity &&
                        !state.senderActionPending &&
                        (chat.isMessageRequest || !chat.savedContact),
                    disabledReason: chat.savedContact
                        ? context.l10n.senderContactRequired
                        : !state.sessionMode.allowsRemoteActivity
                        ? context.l10n.senderActionUnavailable
                        : null,
                    description: chat.savedContact
                        ? context.l10n.senderContactRequired
                        : !state.sessionMode.allowsRemoteActivity
                        ? context.l10n.senderActionUnavailable
                        : null,
                    onPressed: () {
                      onSelected?.call();
                      context.read<ChatBloc>().add(
                        ChatRequestAccepted(
                          chatId: chat.chatId,
                          placement: chat.isMessageRequest
                              ? ChatRequestPlacement.chats
                              : ChatRequestPlacement.requests,
                        ),
                      );
                    },
                  ),
                  AxiMenuAction(
                    key: (chat.chatId, 'contact'),
                    label: chat.savedContact
                        ? context.l10n.contactsRemoveContactLabel
                        : context.l10n.rosterAddTitle,
                    icon: chat.savedContact
                        ? LucideIcons.userMinus
                        : LucideIcons.userPlus,
                    loading: state.contactAddStatus.isLoading,
                    enabled:
                        !state.senderActionPending &&
                        (chat.savedContact
                            ? state.canRemoveContact
                            : state.canAddContact),
                    disabledReason:
                        (chat.savedContact
                            ? state.canRemoveContact
                            : state.canAddContact)
                        ? null
                        : context.l10n.senderActionUnavailable,
                    description:
                        (chat.savedContact
                            ? state.canRemoveContact
                            : state.canAddContact)
                        ? null
                        : context.l10n.senderActionUnavailable,
                    onPressed: () {
                      onSelected?.call();
                      context.read<ChatBloc>().add(
                        ChatContactChanged(
                          chatId: chat.chatId,
                          contact: !chat.savedContact,
                          failureMessage:
                              context.l10n.senderContactUpdateFailed,
                        ),
                      );
                    },
                  ),
                  if (!inSettings)
                    AxiMenuAction(
                      key: (chat.chatId, 'block'),
                      label:
                          state.canManageBlock &&
                              blocking.entryForConversation(chat) != null
                          ? context.l10n.blocklistUnblock
                          : context.l10n.blocklistBlock,
                      icon: LucideIcons.ban,
                      destructive: blocking.entryForConversation(chat) == null,
                      loading: blocking.isUpdatingConversation(chat),
                      enabled:
                          state.canManageBlock &&
                          !state.senderActionPending &&
                          blocking is! BlocklistLoading,
                      disabledReason: state.canManageBlock
                          ? null
                          : context.l10n.senderActionUnavailable,
                      description: !state.canManageBlock
                          ? context.l10n.senderActionUnavailable
                          : chat.defaultTransport.isEmail
                          ? context.l10n.emailBlockAllAccountsDescription
                          : null,
                      onPressed: () async {
                        onSelected?.call();
                        await context
                            .read<BlocklistCubit>()
                            .setConversationBlocked(
                              chatId: chat.chatId,
                              blocked:
                                  blocking.entryForConversation(chat) == null,
                            );
                      },
                    ),
                  if (chat.spam)
                    AxiMenuAction(
                      key: (chat.chatId, 'remove-filter'),
                      label: context.l10n.spamNotSpamAxichat,
                      description: context.l10n.spamRestoreAxichatDescription,
                      icon: LucideIcons.filterX,
                      loading: chats.spamUpdatingJids.contains(chat.chatId),
                      enabled:
                          !state.senderActionPending &&
                          state.canReportSpam &&
                          !chats.spamUpdatingJids.contains(chat.chatId),
                      disabledReason: state.canReportSpam
                          ? null
                          : context.l10n.senderActionUnavailable,
                      onPressed: () async {
                        onSelected?.call();
                        final result = await context
                            .read<ChatsCubit>()
                            .moveSpamToInbox(chatId: chat.chatId);
                        if (context.mounted && result == false) {
                          ShadToaster.maybeOf(context)?.show(
                            FeedbackToast.error(
                              message: context.l10n.chatSpamUpdateFailed,
                            ),
                          );
                        }
                      },
                    ),
                ];
                if (!inSettings) return AxiMenu(actions: actions);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final action in actions)
                      AxiListButton(
                        key: ValueKey(action.key),
                        leading: Icon(
                          action.icon,
                          size: context.sizing.iconButtonIconSize,
                        ),
                        loading: action.loading,
                        disabledReason: action.disabledReason,
                        onPressed: action.enabled && !action.loading
                            ? action.onPressed
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(action.label),
                            if (action.description case final description?)
                              Text(description, style: context.textTheme.muted),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
      );
    },
  );
}

class _ChatBlockControl extends StatelessWidget {
  const _ChatBlockControl();

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatBloc, ChatState>(
    builder: (context, state) {
      final chat = state.chat;
      if (chat == null) return const SizedBox.shrink();
      return BlocBuilder<BlocklistCubit, BlocklistState>(
        builder: (context, blocking) => AxiListButton.destructiveGhost(
          loading: blocking.isUpdatingConversation(chat),
          disabledReason: state.canManageBlock
              ? null
              : context.l10n.senderActionUnavailable,
          onPressed:
              state.canManageBlock &&
                  !state.senderActionPending &&
                  blocking is! BlocklistLoading
              ? () => context.read<BlocklistCubit>().setConversationBlocked(
                  chatId: chat.chatId,
                  blocked: blocking.entryForConversation(chat) == null,
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                blocking.entryForConversation(chat) == null
                    ? context.l10n.blocklistBlock
                    : context.l10n.blocklistUnblock,
              ),
              if (chat.defaultTransport.isEmail)
                Text(
                  context.l10n.emailBlockAllAccountsDescription,
                  style: context.textTheme.muted,
                ),
            ],
          ),
        ),
      );
    },
  );
}
