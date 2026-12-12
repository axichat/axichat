// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_templates.dart';
import 'package:axichat/src/avatar/bloc/avatar_editor_cubit.dart';
import 'package:axichat/src/avatar/view/signup_avatar_editor_panel.dart';
import 'package:axichat/src/avatar/view/signup_avatar_selector.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ChatsAddButton extends StatelessWidget {
  const ChatsAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locate = context.read;
    return AxiButton.secondary(
      width: context.sizing.buttonHeightRegular,
      padding: EdgeInsets.all(context.spacing.xs),
      tooltip: l10n.chatsCreateGroupChatTooltip,
      semanticLabel: l10n.chatsCreateGroupChatTooltip,
      leading: Icon(LucideIcons.users, size: context.sizing.iconButtonIconSize),
      onPressed: () => showFadeScaleDialog(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (context) {
          final colors = context.colorScheme;
          return MultiBlocProvider(
            providers: [
              BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
              BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
              BlocProvider<AvatarEditorCubit>(
                create: (_) => AvatarEditorCubit(
                  xmppService: locate<XmppService>(),
                  templates: buildDefaultAvatarTemplates(),
                )..initializeCarousel(colors),
              ),
            ],
            child: const _ChatRoomCreateDialog(),
          );
        },
      ),
    );
  }
}

class _ChatRoomCreateDialog extends StatefulWidget {
  const _ChatRoomCreateDialog();

  @override
  State<_ChatRoomCreateDialog> createState() => _ChatRoomCreateDialogState();
}

class _ChatRoomCreateDialogState extends State<_ChatRoomCreateDialog>
    with AxiSurfaceRegistration<_ChatRoomCreateDialog> {
  static const _restrictedRoomNameCharacter = '+';

  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _avatarFocusNode = FocusNode();
  final FocusScopeNode _avatarEditorFocusScope = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  Future<void>? _submission;
  ChatsCreateRoomFailure? _creationFailure;
  String _title = '';
  String? _validationError;
  bool _showAvatarEditor = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAxiSurfaceRegistration(notify: false);
    context.read<AvatarEditorCubit>().setCarouselAutoplayEnabled(
      !context.reduceOrnamentalMotion,
    );
  }

  @override
  bool get isAxiSurfaceOpen => _showAvatarEditor;

  @override
  VoidCallback? get onAxiSurfaceDismiss => _closeAvatarEditor;

  @override
  void dispose() {
    _titleFocusNode.dispose();
    _avatarFocusNode.dispose();
    _avatarEditorFocusScope.dispose();
    super.dispose();
  }

  void _handleTitleChanged(String value) {
    setState(() {
      _title = value;
      _validationError = null;
      _creationFailure = null;
    });
  }

  void _openAvatarEditor() {
    setState(() {
      _showAvatarEditor = true;
    });
    syncAxiSurfaceRegistration();
    _avatarEditorFocusScope.requestFocus();
  }

  void _closeAvatarEditor() {
    if (_submission != null) return;
    if (_avatarFocusNode.canRequestFocus) {
      _avatarFocusNode.requestFocus();
    } else {
      _titleFocusNode.requestFocus();
    }
    setState(() {
      _showAvatarEditor = false;
    });
    syncAxiSurfaceRegistration();
    final colors = context.colorScheme;
    final hasSelection = context
        .read<AvatarEditorCubit>()
        .state
        .hasUserSelectedAvatar;
    context.read<AvatarEditorCubit>().setCarouselEnabled(!hasSelection, colors);
  }

  Future<void> _submit() async {
    if (_submission != null ||
        context.read<ChatsCubit>().state.creationStatus.isLoading ||
        context.read<AvatarEditorCubit>().state.isBusy) {
      return;
    }
    final trimmed = _title.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _validationError = context.l10n.chatsRoomNameRequiredError;
      });
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _titleFocusNode,
      );
      return;
    }
    if (trimmed.contains(_restrictedRoomNameCharacter)) {
      setState(() {
        _validationError = context.l10n.chatsRoomNameInvalidCharacterError(
          _restrictedRoomNameCharacter,
        );
      });
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        _titleFocusNode,
      );
      return;
    }
    final submission = _createRoom(trimmed);
    setState(() {
      _validationError = null;
      _creationFailure = null;
      _submission = submission;
    });
    try {
      await submission;
    } finally {
      if (mounted && identical(_submission, submission)) {
        setState(() => _submission = null);
      }
    }
  }

  Future<void> _createRoom(String title) async {
    if (normalizedBareAddressValue(context.read<ProfileCubit>().state.jid) ==
        null) {
      setState(
        () => _validationError = context.l10n.conversationAccountUnavailable,
      );
      return;
    }
    context.read<AvatarEditorCubit>().pauseCarousel();
    final avatarPayload = await context
        .read<AvatarEditorCubit>()
        .buildSelectedAvatarPayload();
    if (!mounted || context.read<AvatarEditorCubit>().state.errorType != null) {
      return;
    }
    final failure = await context.read<ChatsCubit>().createChatRoom(
      title: title,
      avatar: avatarPayload,
    );
    if (!mounted) return;
    if (failure != null) {
      setState(() => _creationFailure = failure);
    } else if (ModalRoute.of(context)?.isCurrent == true) {
      context.read<ChatsCubit>().clearCreationStatus();
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final locate = context.read;
    final fieldPadding = EdgeInsets.all(spacing.s);
    final errorPadding = EdgeInsets.only(
      left: spacing.s,
      right: spacing.s,
      bottom: spacing.s,
    );
    return BlocBuilder<ChatsCubit, ChatsState>(
      builder: (context, state) {
        final loading = _submission != null || state.creationStatus.isLoading;
        return BlocBuilder<AvatarEditorCubit, AvatarEditorState>(
          builder: (context, avatarState) {
            final avatarErrorText = avatarState.errorType?.resolve(l10n);
            final canSubmit = !avatarState.isBusy && !loading;
            final useActionEnabled = avatarState.canUseCarouselAvatar;
            final previewWidth = math.min(
              MediaQuery.sizeOf(context).width,
              sizing.dialogMaxWidth,
            );
            final dialogMaxHeight =
                MediaQuery.sizeOf(context).height *
                sizing.dialogMaxHeightFraction;
            return AxiInputDialog(
              primaryButtonWidth: AxiButtonWidth.expand,
              title: Text(l10n.chatsCreateChatRoomTitle),
              canPop: !loading,
              showCloseButton: !loading,
              maxWidth: sizing.dialogMaxWidth,
              content: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: dialogMaxHeight),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: fieldPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsetsDirectional.only(
                                start: sizing.iconButtonTapTarget + spacing.s,
                                bottom: spacing.labelGap,
                              ),
                              child: AxiSelectionArea(
                                child: Text(
                                  l10n.chatsRoomNamePlaceholder,
                                  style: context.textTheme.fieldLabel,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                SignupAvatarSelector(
                                  focusNode: _avatarFocusNode,
                                  bytes: avatarState.displayedBytes,
                                  username: _title,
                                  processing: avatarState.isBusy || loading,
                                  showRotationTimer:
                                      avatarState.carouselRunning,
                                  rotationStartedAt:
                                      avatarState.carouselStartedAt,
                                  rotationDuration:
                                      AvatarEditorCubit.avatarCarouselInterval,
                                  onTap: _openAvatarEditor,
                                ),
                                SizedBox(width: spacing.s),
                                Expanded(
                                  child: AxiTextFormField(
                                    variant: AxiInputVariant.outlined,
                                    semanticsLabel:
                                        l10n.chatsRoomNamePlaceholder,
                                    focusNode: _titleFocusNode,
                                    autofocus: false,
                                    readOnly: loading,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _submit(),
                                    onChanged: _handleTitleChanged,
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: EdgeInsetsDirectional.only(
                                start: sizing.iconButtonTapTarget + spacing.s,
                                top: spacing.xs,
                              ),
                              child: PrincipalAccountActionNotice(
                                messageForAccount: l10n.chatsRoomAccountHint,
                              ),
                            ),
                            if (_validationError != null ||
                                _creationFailure != null)
                              Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: sizing.iconButtonTapTarget + spacing.s,
                                  top: spacing.xs,
                                ),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _validationError ??
                                        _creationFailure!.resolve(l10n),
                                    style: context.textTheme.error,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (avatarErrorText != null)
                        Padding(
                          padding: errorPadding,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                avatarErrorText,
                                style: context.designMode.isRefined
                                    ? context.textTheme.error
                                    : context.textTheme.small.copyWith(
                                        color: context.colorScheme.destructive,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      if (_showAvatarEditor)
                        Padding(
                          padding: EdgeInsets.only(top: spacing.s),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: previewWidth,
                              ),
                              child: Stack(
                                children: [
                                  FocusScope(
                                    node: _avatarEditorFocusScope,
                                    child: SignupAvatarEditorPanel(
                                      autofocus: true,
                                      processing: avatarState.isBusy || loading,
                                      mode: avatarState.editorMode,
                                      avatarBytes: avatarState.previewBytes,
                                      showRotationTimer:
                                          avatarState.carouselRunning,
                                      rotationStartedAt:
                                          avatarState.carouselStartedAt,
                                      rotationDuration: AvatarEditorCubit
                                          .avatarCarouselInterval,
                                      cropBytes:
                                          avatarState.draftAvatar?.sourceBytes,
                                      cropRect:
                                          avatarState.draftAvatar?.cropRect,
                                      imageWidth: avatarState
                                          .draftAvatar
                                          ?.sourceWidth
                                          ?.toDouble(),
                                      imageHeight: avatarState
                                          .draftAvatar
                                          ?.sourceHeight
                                          ?.toDouble(),
                                      onCropChanged: (rect) => context
                                          .read<AvatarEditorCubit>()
                                          .updateCropRect(rect),
                                      onCropReset: () => context
                                          .read<AvatarEditorCubit>()
                                          .resetCrop(),
                                      onCropCommitted: (rect) => context
                                          .read<AvatarEditorCubit>()
                                          .commitCrop(rect),
                                      onShuffle: () => context
                                          .read<AvatarEditorCubit>()
                                          .pauseOnPreviewAvatar(
                                            context.colorScheme,
                                          ),
                                      onUpload: () => context
                                          .read<AvatarEditorCubit>()
                                          .pickImage(),
                                      onUseCurrent: () => context
                                          .read<AvatarEditorCubit>()
                                          .selectCarouselAvatar(),
                                      useActionEnabled: useActionEnabled,
                                      canShuffleBackground:
                                          avatarState.canShuffleBackground,
                                      onShuffleBackground:
                                          avatarState.canShuffleBackground
                                          ? () => locate<AvatarEditorCubit>()
                                                .shuffleBackground(
                                                  context.colorScheme,
                                                )
                                          : null,
                                    ),
                                  ),
                                  Positioned(
                                    top: spacing.xs,
                                    right: spacing.xs,
                                    child: AxiIconButton(
                                      iconData: LucideIcons.x,
                                      semanticLabel: l10n.commonClose,
                                      tooltip: l10n.commonClose,
                                      onPressed: loading
                                          ? null
                                          : _closeAvatarEditor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              callbackText: l10n.chatsCreateChatRoomAction,
              loading: loading,
              callback: canSubmit ? _submit : null,
            );
          },
        );
      },
    );
  }
}
