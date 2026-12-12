// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_templates.dart';
import 'package:axichat/src/avatar/bloc/avatar_editor_cubit.dart';
import 'package:axichat/src/avatar/view/signup_avatar_editor_panel.dart';
import 'package:axichat/src/chat/bloc/chat_bloc.dart';
import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp/muc/occupant.dart';
import 'package:axichat/src/xmpp/muc/room_state.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/models/chat_models.dart' as chat_models;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class RoomMembersSheet extends StatelessWidget {
  RoomMembersSheet({
    required RoomState roomState,
    required List<RoomMemberSection> memberSections,
    required bool canInvite,
    required bool avatarUpdateInFlight,
    required Future<ChatMessageKey?> Function(String jid) onInvite,
    required Future<ChatMessageKey?> Function(
      String occupantId,
      MucModerationAction action,
      String actionLabel,
    )
    onAction,
    required Future<bool> Function(String jid) onOpenDirectChat,
    String? roomAvatarPath,
    String? roomTitle,
    Future<ChatMessageKey?> Function(String nickname)? onChangeNickname,
    Future<void> Function()? onLeaveRoom,
    Future<void> Function()? onDestroyRoom,
    String? currentNickname,
    VoidCallback? onClose,
    super.key,
  }) : content = RoomMembersContent(
         roomState: roomState,
         memberSections: memberSections,
         canInvite: canInvite,
         avatarUpdateInFlight: avatarUpdateInFlight,
         onInvite: onInvite,
         onAction: onAction,
         onOpenDirectChat: onOpenDirectChat,
         roomAvatarPath: roomAvatarPath,
         roomTitle: roomTitle,
         onChangeNickname: onChangeNickname,
         onLeaveRoom: onLeaveRoom,
         onDestroyRoom: onDestroyRoom,
         currentNickname: currentNickname,
         onClose: onClose,
       );

  final RoomMembersContent content;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      padding: EdgeInsets.zero,
      borderColor: Colors.transparent,
      shadows: const <BoxShadow>[],
      child: content,
    );
  }
}

class RoomMembersContent extends StatelessWidget {
  const RoomMembersContent({
    required this.roomState,
    required this.memberSections,
    required this.canInvite,
    required this.avatarUpdateInFlight,
    required this.onInvite,
    required this.onAction,
    required this.onOpenDirectChat,
    this.roomAvatarPath,
    this.roomTitle,
    this.onChangeNickname,
    this.onLeaveRoom,
    this.onDestroyRoom,
    this.currentNickname,
    this.onClose,
    super.key,
  });

  final RoomState roomState;
  final List<RoomMemberSection> memberSections;
  final bool canInvite;
  final bool avatarUpdateInFlight;
  final Future<ChatMessageKey?> Function(String jid) onInvite;
  final Future<ChatMessageKey?> Function(
    String occupantId,
    MucModerationAction action,
    String actionLabel,
  )
  onAction;
  final Future<bool> Function(String jid) onOpenDirectChat;
  final String? roomAvatarPath;
  final String? roomTitle;
  final Future<ChatMessageKey?> Function(String nickname)? onChangeNickname;
  final Future<void> Function()? onLeaveRoom;
  final Future<void> Function()? onDestroyRoom;
  final String? currentNickname;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = context.textTheme;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final avatarSectionPadding = EdgeInsets.fromLTRB(
      spacing.m,
      0,
      spacing.m,
      spacing.s,
    );
    final avatarPath = roomAvatarPath?.trim();
    final canEditAvatar = roomState.canEditAvatar;
    final showAvatarSection = avatarPath?.isNotEmpty == true || canEditAvatar;
    final showMembersLoading =
        memberSections.isEmpty && roomState.isBootstrapPending;
    final roomJoinFailed =
        memberSections.isEmpty && !showMembersLoading && roomState.hasJoinError;
    final roomJoinFailureDetail = roomState.joinErrorText?.trim();
    final Widget content = Column(
      crossAxisAlignment: context.designMode.isRefined
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        if (context.designMode.isRefined)
          AxiSheetHeader(
            title: Text(l10n.mucMembersTitle),
            onClose: onClose,
            showCloseButton: onClose != null,
            actions: [
              if (canInvite)
                AxiIconButton.ghost(
                  iconData: LucideIcons.userPlus,
                  semanticLabel: l10n.mucInviteUser,
                  tooltip: l10n.mucInviteUser,
                  onPressed: () => _handleInvite(context),
                ),
            ],
          )
        else
          Container(
            decoration: BoxDecoration(
              border: Border(bottom: context.borderSide),
            ),
            padding: EdgeInsets.fromLTRB(
              spacing.m,
              spacing.m,
              spacing.m,
              spacing.s,
            ),
            child: _HeaderRow(
              canInvite: canInvite,
              onInviteTap: () => _handleInvite(context),
              onClose: onClose,
              l10n: l10n,
            ),
          ),
        SizedBox(height: spacing.s),
        if (showAvatarSection)
          Padding(
            padding: avatarSectionPadding,
            child: _RoomAvatarSection(
              roomJid: roomState.roomJid,
              roomTitle: roomTitle,
              avatarPath: avatarPath,
              canEdit: canEditAvatar,
              loading: avatarUpdateInFlight,
              onEdit: canEditAvatar && !avatarUpdateInFlight
                  ? () => _handleAvatarEdit(context, avatarPath)
                  : null,
            ),
          ),
        if (!context.designMode.isRefined) ...[
          if (onChangeNickname != null ||
              onLeaveRoom != null ||
              onDestroyRoom != null)
            Padding(
              padding: EdgeInsets.fromLTRB(spacing.m, 0, spacing.m, spacing.s),
              child: _RoomManagementActions(
                onPromptNickname: onChangeNickname == null
                    ? null
                    : () => _promptNickname(context),
                onLeaveRoom: onLeaveRoom,
                onDestroyRoom: roomState.myAffiliation.isOwner
                    ? onDestroyRoom
                    : null,
                currentNickname: currentNickname,
              ),
            ),
        ],
        SizedBox(height: spacing.s),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(spacing.m, 0, spacing.m, spacing.m),
            child: showMembersLoading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AxiProgressIndicator(
                          color: colors.foreground,
                          semanticsLabel: l10n.chatMembersLoading,
                        ),
                        SizedBox(height: spacing.s),
                        Text(
                          l10n.chatMembersLoadingEllipsis,
                          style: theme.muted.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  )
                : roomJoinFailed
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.triangleAlert,
                          size: context.sizing.iconButtonIconSize,
                          color: colors.destructive,
                        ),
                        SizedBox(height: spacing.s),
                        Text(
                          l10n.chatInviteJoinFailed,
                          style: theme.muted.copyWith(
                            color: colors.destructive,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (roomJoinFailureDetail?.isNotEmpty == true) ...[
                          SizedBox(height: spacing.xs),
                          Text(
                            roomJoinFailureDetail!,
                            style: theme.muted.copyWith(
                              color: colors.mutedForeground,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  )
                : _MembersList(
                    sections: memberSections,
                    onAction: onAction,
                    onOpenDirectChat: onOpenDirectChat,
                    myOccupantJid: roomState.myOccupantJid,
                  ),
          ),
        ),
        if (context.designMode.isRefined) ...[
          const AxiModalSectionDivider(),
          SizedBox(height: spacing.s),
          if (onChangeNickname != null ||
              onLeaveRoom != null ||
              onDestroyRoom != null)
            Padding(
              padding: EdgeInsets.fromLTRB(spacing.m, 0, spacing.m, spacing.s),
              child: _RoomManagementActions(
                onPromptNickname: onChangeNickname == null
                    ? null
                    : () => _promptNickname(context),
                onLeaveRoom: onLeaveRoom,
                onDestroyRoom: roomState.myAffiliation.isOwner
                    ? onDestroyRoom
                    : null,
                currentNickname: currentNickname,
              ),
            ),
        ],
      ],
    );

    return content;
  }

  Future<void> _handleInvite(BuildContext context) async {
    final locate = context.read;
    await showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      preferDialogOnMobile: true,
      useRootNavigator: false,
      surfacePadding: EdgeInsets.zero,
      semanticsLabel: context.l10n.mucInviteUsers,
      builder: (sheetContext) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: locate<ChatsCubit>()),
          BlocProvider.value(value: locate<RosterCubit>()),
          BlocProvider.value(value: locate<ProfileCubit>()),
          BlocProvider.value(value: locate<SettingsCubit>()),
        ],
        child: _InviteChipsSheet(
          onInvite: onInvite,
          onClose: () => Navigator.of(sheetContext).pop(),
        ),
      ),
    );
  }

  Future<void> _promptNickname(BuildContext context) async {
    final dialogMaxWidth = context.sizing.dialogMaxWidth;
    await showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      preferDialogOnMobile: true,
      useRootNavigator: false,
      showCloseButton: false,
      dialogMaxWidth: dialogMaxWidth,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        final pop = Navigator.of(sheetContext).pop;
        return _NicknameSheet(
          initialNickname: currentNickname,
          onCancel: () => pop(),
          onSubmit: onChangeNickname!,
          onSaved: () => pop(),
        );
      },
    );
  }

  Future<void> _handleAvatarEdit(
    BuildContext context,
    String? avatarPath,
  ) async {
    final locate = context.read;
    final chatState = locate<ChatBloc>().state;
    final chat = chatState.chat;
    final roomState = chatState.roomState;
    if (chat == null || roomState == null) {
      return;
    }
    await RoomAvatarEditorSheet.show(
      context,
      avatarPath: avatarPath,
      onSave: (avatar) {
        if (!context.mounted) {
          return Future<ChatMessageKey?>.value(
            ChatMessageKey.chatRoomAvatarUpdateFailed,
          );
        }
        final completer = Completer<ChatMessageKey?>();
        locate<ChatBloc>().add(
          ChatRoomAvatarChangeRequested(
            avatar: avatar,
            chat: chat,
            roomState: roomState,
            completer: completer,
          ),
        );
        return completer.future;
      },
    );
  }
}

class _RoomAvatarSection extends StatelessWidget {
  const _RoomAvatarSection({
    required this.roomJid,
    required this.roomTitle,
    required this.avatarPath,
    required this.canEdit,
    required this.loading,
    this.onEdit,
  });

  final String roomJid;
  final String? roomTitle;
  final String? avatarPath;
  final bool canEdit;
  final bool loading;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final motion = context.motion;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final avatarSize = sizing.iconButtonTapTarget;
    final avatarSpacing = spacing.s;
    final l10n = context.l10n;
    final avatarShape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, avatarSize),
    );
    final overlayAlpha = motion.tapFocusAlpha + motion.tapHoverAlpha;
    final avatar = SizedBox.square(
      dimension: avatarSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          HydratedAxiAvatar(
            avatar: AvatarPresentation.avatar(
              label: roomJid,
              colorSeed: roomJid,
              avatar: Avatar.tryParse(path: avatarPath, hash: null),
              loading: false,
            ),
            size: avatarSize,
          ),
          if (loading)
            IgnorePointer(
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: avatarShape),
                child: ColoredBox(
                  color: colors.foreground.withValues(alpha: overlayAlpha),
                  child: Center(
                    child: AxiProgressIndicator(
                      color: colors.background,
                      semanticsLabel: l10n.mucEditAvatar,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final editButton = canEdit
        ? AxiButton.outline(
            onPressed: onEdit,
            loading: loading,
            child: Text(l10n.mucEditAvatar),
          )
        : null;
    final identity = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        SizedBox(width: avatarSpacing),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _displayTitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.large.strong,
              ),
              SizedBox(height: spacing.xs),
              Text(
                roomJid,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.small.copyWith(color: colors.mutedForeground),
              ),
            ],
          ),
        ),
      ],
    );
    if (context.designMode.isRefined && editButton != null) {
      return AxiAdaptiveRow(
        allowLeadingWrap: true,
        leading: identity,
        trailing: editButton,
      );
    }
    return Row(
      children: [
        Expanded(child: identity),
        if (editButton != null) SizedBox(width: avatarSpacing),
        ?editButton,
      ],
    );
  }

  String _displayTitle() {
    final trimmedTitle = roomTitle?.trim();
    if (trimmedTitle != null && trimmedTitle.isNotEmpty) {
      return trimmedTitle;
    }
    return roomJid;
  }
}

class _RoomManagementActions extends StatefulWidget {
  const _RoomManagementActions({
    required this.currentNickname,
    this.onPromptNickname,
    this.onLeaveRoom,
    this.onDestroyRoom,
  });

  final String? currentNickname;
  final Future<void> Function()? onPromptNickname;
  final Future<void> Function()? onLeaveRoom;
  final Future<void> Function()? onDestroyRoom;

  @override
  State<_RoomManagementActions> createState() => _RoomManagementActionsState();
}

class _RoomManagementActionsState extends State<_RoomManagementActions> {
  Future<bool?>? _confirmation;
  _RoomManagementAction? _loadingAction;
  String? _error;

  bool get _busy => _confirmation != null || _loadingAction != null;

  Future<void> _handleConfirmedAction({
    required _RoomManagementAction action,
    required Future<void> Function() onConfirmed,
    required String title,
    required String message,
    required String confirmLabel,
    required String timeoutMessage,
  }) async {
    if (_busy) return;
    final confirmation = confirm(
      context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructiveConfirm: true,
    );
    setState(() {
      _confirmation = confirmation;
      _error = null;
    });
    try {
      final confirmed = await confirmation;
      if (confirmed != true || !mounted) return;
      setState(() {
        _confirmation = null;
        _loadingAction = action;
      });
      await onConfirmed();
    } on XmppMessageException {
      if (mounted) setState(() => _error = timeoutMessage);
    } on TimeoutException {
      if (mounted) setState(() => _error = timeoutMessage);
    } finally {
      if (mounted) {
        setState(() {
          _confirmation = null;
          _loadingAction = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          children: [
            if (widget.onPromptNickname != null)
              AxiButton.outline(
                onPressed: _busy
                    ? null
                    : () async {
                        await widget.onPromptNickname!();
                      },
                leading: Icon(
                  LucideIcons.pencil,
                  size: sizing.menuItemIconSize,
                ),
                child: Text(
                  widget.currentNickname == null
                      ? l10n.mucChangeNickname
                      : l10n.mucChangeNicknameWithCurrent(
                          widget.currentNickname!,
                        ),
                ),
              ),
            if (widget.onLeaveRoom != null)
              AxiButton(
                variant: context.designMode.isRefined
                    ? AxiButtonVariant.destructiveGhost
                    : AxiButtonVariant.destructive,
                onPressed: _busy
                    ? null
                    : () => _handleConfirmedAction(
                        action: _RoomManagementAction.leave,
                        onConfirmed: widget.onLeaveRoom!,
                        title: l10n.mucLeaveRoomConfirmTitle,
                        message: l10n.mucLeaveRoomConfirmBody,
                        confirmLabel: l10n.mucLeaveRoom,
                        timeoutMessage: l10n.chatLeaveRoomFailed,
                      ),
                loading: _loadingAction == _RoomManagementAction.leave,
                leading: Icon(
                  LucideIcons.logOut,
                  size: sizing.menuItemIconSize,
                ),
                child: Text(l10n.mucLeaveRoom),
              ),
            if (widget.onDestroyRoom != null)
              AxiButton(
                variant: context.designMode.isRefined
                    ? AxiButtonVariant.destructiveGhost
                    : AxiButtonVariant.destructive,
                onPressed: _busy
                    ? null
                    : () => _handleConfirmedAction(
                        action: _RoomManagementAction.destroy,
                        onConfirmed: widget.onDestroyRoom!,
                        title: l10n.mucDestroyRoomConfirmTitle,
                        message: l10n.mucDestroyRoomConfirmBody,
                        confirmLabel: l10n.mucDestroyRoom,
                        timeoutMessage: l10n.chatDestroyRoomFailed,
                      ),
                loading: _loadingAction == _RoomManagementAction.destroy,
                leading: Icon(
                  LucideIcons.trash2,
                  size: sizing.menuItemIconSize,
                ),
                child: Text(l10n.mucDestroyRoom),
              ),
          ],
        ),
        if (_error != null) ...[
          SizedBox(height: spacing.s),
          Semantics(liveRegion: true, child: AxiErrorText(_error!)),
        ],
      ],
    );
  }
}

enum _RoomManagementAction { leave, destroy }

class _MembersList extends StatelessWidget {
  const _MembersList({
    required this.sections,
    required this.onAction,
    required this.onOpenDirectChat,
    required this.myOccupantJid,
  });

  final List<RoomMemberSection> sections;
  final Future<ChatMessageKey?> Function(
    String occupantId,
    MucModerationAction action,
    String actionLabel,
  )
  onAction;
  final Future<bool> Function(String jid) onOpenDirectChat;
  final String? myOccupantJid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final spacing = context.spacing;
    final rows = [
      for (final section in sections)
        for (var index = 0; index < section.members.length; index += 1)
          (
            member: section.members[index],
            heading: index == 0 ? section.kind : null,
          ),
    ];
    return AxiCollectionListView(
      itemKeys: [for (final row in rows) row.member.occupant.occupantId],
      emptyLabel: l10n.mucNoMembers,
      header: Padding(
        padding: EdgeInsets.only(bottom: spacing.s),
        child: Text(l10n.mucMemberListMayBeIncomplete, style: textTheme.muted),
      ),
      empty: ExcludeSemantics(
        child: Center(child: Text(l10n.mucNoMembers, style: textTheme.muted)),
      ),
      padding: EdgeInsets.zero,
      itemBuilder: (context, index, focusNode) {
        final row = rows[index];
        final member = row.member;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (row.heading case final kind?)
              Padding(
                padding: EdgeInsets.only(
                  top: index == 0 ? spacing.xs : spacing.m,
                  bottom: spacing.xs,
                ),
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    _titleForKind(kind, l10n),
                    style: textTheme.sectionLabelM,
                  ),
                ),
              ),
            Padding(
              key: ValueKey(member.occupant.occupantId),
              padding: EdgeInsets.symmetric(vertical: spacing.xs),
              child: _MemberTile(
                focusNode: focusNode,
                occupant: member.occupant,
                subtitle: _roleSubtitle(member.occupant, l10n),
                actions: member.actions,
                directChatJid: member.directChatJid,
                avatarPath: member.avatarPath,
                onAction: onAction,
                onOpenDirectChat: onOpenDirectChat,
                isSelf: member.occupant.occupantId == myOccupantJid,
                l10n: l10n,
              ),
            ),
          ],
        );
      },
    );
  }

  String _titleForKind(RoomMemberSectionKind kind, AppLocalizations l10n) {
    return switch (kind) {
      RoomMemberSectionKind.owners => l10n.mucSectionOwners,
      RoomMemberSectionKind.admins => l10n.mucSectionAdmins,
      RoomMemberSectionKind.moderators => l10n.mucSectionModerators,
      RoomMemberSectionKind.members => l10n.mucSectionMembers,
      RoomMemberSectionKind.participants => l10n.mucSectionParticipants,
      RoomMemberSectionKind.visitors => l10n.mucSectionVisitors,
    };
  }

  String _roleSubtitle(Occupant occupant, AppLocalizations l10n) {
    final labels = <String>[];
    if (occupant.affiliation.isOwner) {
      labels.add(l10n.mucRoleOwner);
    } else if (occupant.affiliation.isAdmin) {
      labels.add(l10n.mucRoleAdmin);
    } else if (occupant.affiliation.isMember) {
      labels.add(l10n.mucRoleMember);
    } else if (occupant.role.isParticipant) {
      labels.add(l10n.mucRoleParticipant);
    } else if (occupant.role.isVisitor) {
      labels.add(l10n.mucRoleVisitor);
    }
    if (occupant.role.isModerator) labels.add(l10n.mucRoleModerator);
    return labels.join(' • ');
  }
}

class _MemberTile extends StatefulWidget {
  const _MemberTile({
    required this.focusNode,
    required this.occupant,
    required this.subtitle,
    required this.actions,
    required this.directChatJid,
    required this.avatarPath,
    required this.onAction,
    required this.onOpenDirectChat,
    required this.isSelf,
    required this.l10n,
  });

  final FocusNode focusNode;
  final Occupant occupant;
  final String subtitle;
  final List<MucModerationAction> actions;
  final String? directChatJid;
  final String? avatarPath;
  final Future<ChatMessageKey?> Function(
    String occupantId,
    MucModerationAction action,
    String actionLabel,
  )
  onAction;
  final Future<bool> Function(String jid) onOpenDirectChat;
  final bool isSelf;
  final AppLocalizations l10n;

  @override
  State<_MemberTile> createState() => _MemberTileState();
}

class _MemberTileState extends State<_MemberTile>
    with AutomaticKeepAliveClientMixin<_MemberTile> {
  late final AxiPopoverController _popoverController = AxiPopoverController();
  late final AxiPopoverController _contextMenuController =
      AxiPopoverController();
  String? _loadingActionId;
  ChatMessageKey? _error;

  bool get _hasActionPanel =>
      _actionBusy || widget.directChatJid != null || widget.actions.isNotEmpty;

  bool get _actionBusy => _loadingActionId != null;

  @override
  bool get wantKeepAlive => _actionBusy || _error != null;

  @override
  void dispose() {
    _popoverController.dispose();
    _contextMenuController.dispose();
    super.dispose();
  }

  Future<void> _handleMemberAction(_MemberActionSpec action) async {
    if (_actionBusy) {
      return;
    }
    setState(() {
      _loadingActionId = action.id;
      _error = null;
    });
    updateKeepAlive();
    try {
      final error = await action.onPressed();
      if (!mounted) return;
      if (error == null) {
        _popoverController.hide();
        _contextMenuController.hide();
      } else {
        setState(() => _error = error);
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => _error = ChatMessageKey.chatModerationFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingActionId = null);
        updateKeepAlive();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final avatarKey = widget.occupant.avatarKey;
    final overlayAlpha = context.motion.tapFocusAlpha;
    final tileBackgroundColor = widget.isSelf
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: overlayAlpha),
            colors.card,
          )
        : colors.card;
    final surfaceBorderColor = context.borderSide.color;
    final shape = RoundedSuperellipseBorder(
      borderRadius: context.radius,
      side: context.borderSide,
    );
    final avatar = ExcludeSemantics(
      child: HydratedAxiAvatar(
        avatar: AvatarPresentation.avatar(
          label: avatarKey,
          colorSeed: avatarKey,
          avatar: Avatar.tryParse(path: widget.avatarPath, hash: null),
          loading: false,
        ),
        size: sizing.iconButtonSize,
      ),
    );
    final memberLabel = [
      widget.occupant.nick,
      if (widget.isSelf) widget.l10n.chatSenderYou,
    ].join(', ');
    final menuLabel =
        '${widget.l10n.commonMoreOptions}: ${widget.occupant.nick}';
    final actionSpecs = <_MemberActionSpec>[
      if (widget.directChatJid != null)
        _MemberActionSpec(
          id: 'chat:${widget.directChatJid}',
          label: widget.l10n.mucActionOpenChat,
          icon: LucideIcons.messagesSquare,
          onPressed: () async {
            final opened = await widget.onOpenDirectChat(widget.directChatJid!);
            return opened ? null : ChatMessageKey.chatModerationFailed;
          },
        ),
      ...widget.actions.map((action) {
        final descriptor = _MemberActionDescriptor.forAction(
          action,
          widget.l10n,
        );
        return _MemberActionSpec(
          id: 'moderation:${widget.occupant.occupantId}:${action.name}',
          label: descriptor.label,
          icon: descriptor.icon,
          destructive: descriptor.destructive,
          onPressed: () => widget.onAction(
            widget.occupant.occupantId,
            action,
            descriptor.label,
          ),
        );
      }),
    ];
    final cutoutGap = spacing.xxs;
    final iconButtonSize = sizing.iconButtonSize;
    final iconCutoutThickness = iconButtonSize + (cutoutGap * 2);
    final iconCutoutDepth = (iconButtonSize / 2) + cutoutGap;
    final menuActions = actionSpecs
        .map(
          (action) => AxiMenuAction(
            key: (widget.occupant.occupantId, action.id),
            loading: _loadingActionId == action.id,
            label: '${action.label}: ${widget.occupant.nick}',
            child: Text(action.label),
            leading: Icon(action.icon),
            destructive: action.destructive,
            dismissOnPressed: false,
            enabled: !_actionBusy,
            onPressed: () async {
              await _handleMemberAction(action);
            },
          ),
        )
        .toList(growable: false);

    final tile = AxiListTile(
      focusNode: widget.focusNode,
      skipTraversal: true,
      onTap: _hasActionPanel ? _popoverController.toggle : null,
      leading: avatar,
      titleWidget: AxiSelectionArea(
        child: Text(
          widget.occupant.nick,
          semanticsLabel: memberLabel,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.small.strong,
        ),
      ),
      subtitle: [
        if (widget.subtitle.isNotEmpty) widget.subtitle,
        if (_actionBusy) widget.l10n.commonWorking,
      ].join(' • '),
      paintSurface: false,
      tapBounce: false,
      contentPadding: EdgeInsetsDirectional.fromSTEB(
        spacing.m,
        spacing.xs,
        spacing.m,
        spacing.xs,
      ),
    );

    final cutouts = !_hasActionPanel
        ? const <CutoutSpec>[]
        : <CutoutSpec>[
            CutoutSpec(
              edge: CutoutEdge.right,
              alignment: const Alignment(1, 0),
              depth: iconCutoutDepth,
              thickness: iconCutoutThickness,
              cornerRadius: context.radii.squircle,
              child: AxiPopover(
                controller: _popoverController,
                semanticsLabel: menuLabel,
                closeOnTapOutside: true,
                padding: EdgeInsets.zero,
                decoration: ShadDecoration.none,
                shadows: const <BoxShadow>[],
                popover: (context) => AxiMenu(
                  actions: menuActions,
                  footer: _error == null
                      ? null
                      : _MemberActionError(error: _error!),
                ),
                child: _MemberActionsMenuButton(
                  backgroundColor: tileBackgroundColor,
                  loading: _actionBusy,
                  onPressed: _actionBusy ? null : _popoverController.toggle,
                  semanticLabel: menuLabel,
                ),
              ),
            ),
          ];

    final tileSurface = CutoutSurface(
      backgroundColor: tileBackgroundColor,
      borderColor: surfaceBorderColor,
      cutouts: cutouts,
      shape: shape,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          return SizedBox(width: maxWidth, child: tile);
        },
      ),
    );
    final interactiveTile = tileSurface.withTapBounce(enabled: _hasActionPanel);
    final Widget row;
    if (!_hasActionPanel) {
      row = Focus(
        focusNode: widget.focusNode,
        skipTraversal: true,
        includeSemantics: false,
        child: AnimatedBuilder(
          animation: widget.focusNode,
          builder: (context, child) => Semantics(
            container: true,
            focusable: true,
            focused: widget.focusNode.hasPrimaryFocus,
            onFocus: widget.focusNode.requestFocus,
            label: [
              memberLabel,
              if (widget.subtitle.isNotEmpty) widget.subtitle,
            ].join(', '),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: context.radius,
                  side: widget.focusNode.hasPrimaryFocus
                      ? context.borderSide.copyWith(color: colors.ring)
                      : BorderSide.none,
                ),
              ),
              child: child,
            ),
          ),
          child: ExcludeSemantics(child: interactiveTile),
        ),
      );
    } else {
      row = AxiContextMenuRegion(
        controller: _contextMenuController,
        items: [
          AxiMenu(
            actions: menuActions,
            footer: _error == null ? null : _MemberActionError(error: _error!),
          ),
        ],
        child: interactiveTile,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        AnimatedBuilder(
          animation: Listenable.merge([
            _popoverController,
            _contextMenuController,
          ]),
          builder: (context, child) =>
              _error != null &&
                  !_popoverController.isOpen &&
                  !_contextMenuController.isOpen
              ? _MemberActionError(error: _error!)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _MemberActionSpec {
  const _MemberActionSpec({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final bool destructive;
  final Future<ChatMessageKey?> Function() onPressed;
}

class _MemberActionError extends StatelessWidget {
  const _MemberActionError({required this.error});

  final ChatMessageKey error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(context.spacing.s),
      child: Semantics(
        liveRegion: true,
        child: AxiErrorText(error.label(context.l10n)),
      ),
    );
  }
}

class _MemberActionsMenuButton extends StatelessWidget {
  const _MemberActionsMenuButton({
    required this.backgroundColor,
    required this.loading,
    required this.onPressed,
    required this.semanticLabel,
  });

  final Color backgroundColor;
  final bool loading;
  final VoidCallback? onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final sizing = context.sizing;
    return AxiIconButton(
      iconData: LucideIcons.ellipsisVertical,
      tooltip: semanticLabel,
      semanticLabel: semanticLabel,
      skipTraversal: true,
      onPressed: onPressed,
      loading: loading,
      iconSize: sizing.iconButtonIconSize,
      buttonSize: sizing.iconButtonSize,
      tapTargetSize: sizing.iconButtonSize,
      color: colors.mutedForeground,
      backgroundColor: backgroundColor,
      borderColor: colors.border,
      borderWidth: context.borderSide.width,
      cornerRadius: context.radii.squircle,
    );
  }
}

class _MemberActionDescriptor {
  const _MemberActionDescriptor({
    required this.label,
    required this.icon,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final bool destructive;

  static _MemberActionDescriptor forAction(
    MucModerationAction action,
    AppLocalizations l10n,
  ) {
    switch (action) {
      case MucModerationAction.kick:
        return _MemberActionDescriptor(
          label: l10n.mucActionKick,
          icon: LucideIcons.logOut,
          destructive: true,
        );
      case MucModerationAction.ban:
        return _MemberActionDescriptor(
          label: l10n.mucActionBan,
          icon: LucideIcons.shieldOff,
          destructive: true,
        );
      case MucModerationAction.member:
        return _MemberActionDescriptor(
          label: l10n.mucActionMakeMember,
          icon: LucideIcons.userRound,
        );
      case MucModerationAction.admin:
        return _MemberActionDescriptor(
          label: l10n.mucActionMakeAdmin,
          icon: LucideIcons.shield,
        );
      case MucModerationAction.owner:
        return _MemberActionDescriptor(
          label: l10n.mucActionMakeOwner,
          icon: LucideIcons.crown,
        );
      case MucModerationAction.moderator:
        return _MemberActionDescriptor(
          label: l10n.mucActionGrantModerator,
          icon: LucideIcons.gavel,
        );
      case MucModerationAction.participant:
        return _MemberActionDescriptor(
          label: l10n.mucActionRevokeModerator,
          icon: LucideIcons.userMinus,
        );
    }
  }
}

class RoomAvatarEditorSheet extends StatefulWidget {
  const RoomAvatarEditorSheet({
    required this.avatarPath,
    required this.onCancel,
    required this.onSave,
    required this.onSaved,
    super.key,
  });

  final String? avatarPath;
  final VoidCallback onCancel;
  final Future<ChatMessageKey?> Function(AvatarUploadPayload avatar) onSave;
  final VoidCallback onSaved;

  @override
  State<RoomAvatarEditorSheet> createState() => _RoomAvatarEditorSheetState();

  static Future<void> show(
    BuildContext context, {
    required Future<ChatMessageKey?> Function(AvatarUploadPayload avatar)
    onSave,
    String? avatarPath,
  }) {
    final locate = context.read;
    final xmppService = locate<XmppService>();
    final dialogMaxWidth = context.sizing.dialogMaxWidth;
    return showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      preferDialogOnMobile: true,
      useRootNavigator: false,
      showCloseButton: false,
      dialogMaxWidth: dialogMaxWidth,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        final pop = Navigator.of(sheetContext).pop;
        final colors = sheetContext.colorScheme;
        return BlocProvider(
          create: (_) => AvatarEditorCubit(
            xmppService: xmppService,
            templates: buildDefaultAvatarTemplates(),
          )..initializeRoomAvatarCarousel(colors, avatarPath: avatarPath),
          child: RoomAvatarEditorSheet(
            avatarPath: avatarPath,
            onCancel: () => pop(),
            onSave: onSave,
            onSaved: () => pop(),
          ),
        );
      },
    );
  }
}

class _RoomAvatarEditorSheetState extends State<RoomAvatarEditorSheet> {
  Future<void>? _saveOperation;
  ChatMessageKey? _saveError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.read<AvatarEditorCubit>().setCarouselAutoplayEnabled(
      !context.reduceOrnamentalMotion,
    );
  }

  Future<void> _handleSave() async {
    if (_saveOperation != null ||
        context.read<AvatarEditorCubit>().state.isBusy) {
      return;
    }
    final operation = _save();
    setState(() {
      _saveOperation = operation;
      _saveError = null;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _saveOperation = null);
    }
  }

  Future<void> _save() async {
    context.read<AvatarEditorCubit>().pauseCarousel();
    final payload = await context
        .read<AvatarEditorCubit>()
        .buildSelectedAvatarPayload();
    if (!mounted || payload == null) return;
    final error = await widget.onSave(payload);
    if (!mounted) return;
    if (error == null) {
      if (ModalRoute.of(context)?.isCurrent == true) widget.onSaved();
    } else {
      setState(() => _saveError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = context.modalHeaderTextStyle;
    final l10n = context.l10n;
    final spacing = context.spacing;
    return BlocBuilder<AvatarEditorCubit, AvatarEditorState>(
      builder: (context, avatarState) {
        final errorText =
            _saveError?.label(l10n) ?? avatarState.errorType?.resolve(l10n);
        final saveEnabled =
            _saveOperation == null &&
            !avatarState.isBusy &&
            avatarState.draftAvatar != null;
        final useActionEnabled = avatarState.canUseCarouselAvatar;
        final Widget actions = AxiDialogActions(
          children: [
            AxiButton.outline(
              onPressed: _saveOperation == null ? widget.onCancel : null,
              child: Text(l10n.commonCancel),
            ),
            AxiButton.primary(
              onPressed: saveEnabled ? _handleSave : null,
              loading: _saveOperation != null,
              child: Text(l10n.avatarSaveAvatar),
            ),
          ],
        );
        return PopScope(
          canPop: _saveOperation == null,
          child: AxiDialogScaffold.sections(
            header: AxiDialogHeader(
              title: Text(l10n.mucEditAvatar, style: titleStyle),
              onClose: _saveOperation == null ? widget.onCancel : null,
            ),
            footer: actions,
            sections: [
              AxiModalSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SignupAvatarEditorPanel(
                      processing: avatarState.isBusy || _saveOperation != null,
                      mode: avatarState.editorMode,
                      avatarBytes: avatarState.previewBytes,
                      showRotationTimer: avatarState.carouselRunning,
                      rotationStartedAt: avatarState.carouselStartedAt,
                      rotationDuration:
                          AvatarEditorCubit.avatarCarouselInterval,
                      cropBytes: avatarState.draftAvatar?.sourceBytes,
                      cropRect: avatarState.draftAvatar?.cropRect,
                      imageWidth: avatarState.draftAvatar?.sourceWidth
                          ?.toDouble(),
                      imageHeight: avatarState.draftAvatar?.sourceHeight
                          ?.toDouble(),
                      onCropChanged: (rect) => context
                          .read<AvatarEditorCubit>()
                          .updateCropRect(rect),
                      onCropReset: () =>
                          context.read<AvatarEditorCubit>().resetCrop(),
                      onCropCommitted: (rect) =>
                          context.read<AvatarEditorCubit>().commitCrop(rect),
                      onShuffle: () => context
                          .read<AvatarEditorCubit>()
                          .pauseOnPreviewAvatar(context.colorScheme),
                      onUpload: () =>
                          context.read<AvatarEditorCubit>().pickImage(),
                      onUseCurrent: () => context
                          .read<AvatarEditorCubit>()
                          .selectCarouselAvatar(),
                      useActionEnabled: useActionEnabled,
                      canShuffleBackground: avatarState.canShuffleBackground,
                      onShuffleBackground: avatarState.canShuffleBackground
                          ? () => context
                                .read<AvatarEditorCubit>()
                                .shuffleBackground(context.colorScheme)
                          : null,
                    ),
                    if (errorText != null) ...[
                      SizedBox(height: spacing.s),
                      Semantics(
                        liveRegion: true,
                        child: AxiErrorText(errorText),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String? _mucInviteAccountDomain(String? selfJid) {
  final domain = addressDomainPart(selfJid)?.toLowerCase();
  if (domain == null || domain.isEmpty) {
    return null;
  }
  return domain;
}

bool _isMucInviteEligibleAddress(String? address, {required String? domain}) {
  final bare = validatedBareAddress(address);
  if (bare == null || isAxichatWelcomeThreadJid(bare)) {
    return false;
  }
  final addressDomain = addressDomainPart(bare)?.toLowerCase();
  if (addressDomain == null || addressDomain.isEmpty) {
    return false;
  }
  return domain != null && addressDomain == domain;
}

bool _isMucInviteEligibleChat(
  chat_models.Chat chat, {
  required String? domain,
}) {
  if (chat.type != chat_models.ChatType.chat) {
    return false;
  }
  if (chat.defaultTransport.isEmail || chat.isAxichatWelcomeThread) {
    return false;
  }
  return _isMucInviteEligibleAddress(
    _mucInviteChatAddress(chat),
    domain: domain,
  );
}

bool _isMucInviteEligibleTarget(Contact target, {required String? domain}) {
  if ((target.configuredTransport?.isEmail ?? false) ||
      target.isAxichatWelcomeThread) {
    return false;
  }
  return _isMucInviteEligibleAddress(target.bareRemoteAddress, domain: domain);
}

String? _mucInviteAddressForTarget(Contact target) {
  return target.bareRemoteAddress;
}

String? _mucInviteChatAddress(chat_models.Chat chat) {
  return validatedBareAddress(chat.peerJid);
}

class _InviteChipsSheet extends StatefulWidget {
  const _InviteChipsSheet({required this.onInvite, required this.onClose});

  final Future<ChatMessageKey?> Function(String jid) onInvite;
  final VoidCallback onClose;

  @override
  State<_InviteChipsSheet> createState() => _InviteChipsSheetState();
}

class _InviteChipsSheetState extends State<_InviteChipsSheet> {
  List<ComposerRecipient> _recipients = const [];
  Future<void>? _submission;
  ChatMessageKey? _error;

  Future<void> _submit(
    BuildContext context,
    List<ComposerRecipient> recipients,
  ) async {
    if (_submission != null) return;
    final domain = _mucInviteAccountDomain(context.read<ChatsCubit>().selfJid);
    for (final recipient in recipients) {
      if (!_isMucInviteEligibleTarget(recipient.target, domain: domain) ||
          _mucInviteAddressForTarget(recipient.target) == null) {
        setState(() => _error = ChatMessageKey.chatInviteDomainRestricted);
        return;
      }
    }
    final submission = _sendInvites(recipients);
    setState(() {
      _submission = submission;
      _error = null;
    });
    try {
      await submission;
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  Future<void> _sendInvites(List<ComposerRecipient> recipients) async {
    for (final recipient in recipients) {
      final invitee = _mucInviteAddressForTarget(recipient.target);
      if (invitee == null) {
        setState(() => _error = ChatMessageKey.chatInviteDomainRestricted);
        return;
      }
      final error = await widget.onInvite(invitee);
      if (!mounted) return;
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      setState(() {
        _recipients = _recipients
            .where((item) => item.key != recipient.key)
            .toList(growable: false);
      });
    }
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: _submission == null,
      child: RecipientPickerSheet(
        title: Text(l10n.mucInviteUsers),
        deliveryMode: RecipientDeliveryMode.xmpp,
        primaryLabel: l10n.commonSend,
        primaryIconData: LucideIcons.send,
        recipients: _recipients,
        onRecipientsChanged: (recipients) {
          if (_submission != null) return;
          setState(() => _recipients = recipients);
        },
        loading: _submission != null,
        errorText: _error?.label(l10n),
        onClose: widget.onClose,
        recipientKeyBuilder: (target) {
          final invitee = _mucInviteAddressForTarget(target);
          if (invitee == null) {
            throw StateError(
              'An invitation recipient requires a bare address.',
            );
          }
          return ComposerRecipientKey(invitee);
        },
        chatFilter: (chat, selfJid) {
          return _isMucInviteEligibleChat(
            chat,
            domain: _mucInviteAccountDomain(selfJid),
          );
        },
        databaseSuggestionFilter: (address, selfJid) {
          return _isMucInviteEligibleAddress(
            address,
            domain: _mucInviteAccountDomain(selfJid),
          );
        },
        resolveRecipient: (context, target, selfJid) async {
          if (!_isMucInviteEligibleTarget(
            target,
            domain: _mucInviteAccountDomain(selfJid),
          )) {
            FeedbackSystem.showInfo(
              context,
              context.l10n.mucInviteEligibleRecipientsOnly,
            );
            return null;
          }
          final address = _mucInviteAddressForTarget(target);
          return address != null &&
                  await canAddRecipientAddress(context, address)
              ? target
              : null;
        },
        onSubmit: _submit,
      ),
    );
  }
}

class _NicknameSheet extends StatefulWidget {
  const _NicknameSheet({
    required this.initialNickname,
    required this.onSubmit,
    required this.onSaved,
    required this.onCancel,
  });

  final String? initialNickname;
  final Future<ChatMessageKey?> Function(String nickname) onSubmit;
  final VoidCallback onSaved;
  final VoidCallback onCancel;

  @override
  State<_NicknameSheet> createState() => _NicknameSheetState();
}

class _NicknameSheetState extends State<_NicknameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialNickname ?? '',
  );
  Future<ChatMessageKey?>? _submission;
  ChatMessageKey? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submission != null ||
        _formKey.currentState?.validateAndFocus() != true) {
      return;
    }
    final submission = widget.onSubmit(_controller.text.trim());
    setState(() {
      _submission = submission;
      _error = null;
    });
    try {
      final error = await submission;
      if (!mounted) return;
      if (error == null) {
        if (ModalRoute.of(context)?.isCurrent == true) widget.onSaved();
      } else {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final Widget actions = AxiDialogActions(
      children: [
        AxiButton.primary(
          widthBehavior: AxiButtonWidth.expand,
          onPressed: _submission == null ? _submit : null,
          loading: _submission != null,
          child: Text(l10n.mucUpdateNickname),
        ),
        AxiButton.outline(
          onPressed: _submission != null
              ? null
              : () => closeSheetWithKeyboardDismiss(context, widget.onCancel),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
    return PopScope(
      canPop: _submission == null,
      child: Form(
        key: _formKey,
        child: AxiDialogScaffold.sections(
          header: AxiDialogHeader(
            title: Text(l10n.mucChangeNicknameTitle),
            onClose: _submission == null ? widget.onCancel : null,
          ),
          footer: actions,
          sections: [
            AxiModalSection.compact(
              child: AxiTextFormField(
                controller: _controller,
                autofocus: false,
                readOnly: _submission != null,
                semanticsLabel: l10n.contactsNicknameLabel,
                placeholder: Text(l10n.mucEnterNicknamePlaceholder),
                validator: (value) => value.trim().isEmpty
                    ? l10n.mucEnterNicknamePlaceholder
                    : null,
                onSubmitted: (_) => _submit(),
              ),
            ),
            if (_error != null)
              AxiModalSection.compact(
                child: Semantics(
                  liveRegion: true,
                  child: AxiErrorText(_error!.label(l10n)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.canInvite,
    required this.onInviteTap,
    required this.onClose,
    required this.l10n,
  });

  final bool canInvite;
  final Future<void> Function()? onInviteTap;
  final VoidCallback? onClose;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final headerStyle = context.modalHeaderTextStyle;
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.s,
      runSpacing: spacing.s,
      children: [
        Text(l10n.mucMembersTitle, style: headerStyle),
        if (canInvite)
          AxiButton.outline(
            size: AxiButtonSize.toolbar,
            onPressed: onInviteTap,
            leading: Icon(LucideIcons.userPlus, size: sizing.menuItemIconSize),
            child: Text(l10n.mucInviteUser),
          ),
        if (onClose != null) ...[
          AxiIconButton(
            iconData: LucideIcons.x,
            semanticLabel: l10n.commonClose,
            tooltip: l10n.commonClose,
            onPressed: onClose,
          ),
        ],
      ],
    );
  }
}
