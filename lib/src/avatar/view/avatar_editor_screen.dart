// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_templates.dart';
import 'package:axichat/src/avatar/bloc/avatar_editor_cubit.dart';
import 'package:axichat/src/avatar/editing/editable_avatar.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AvatarEditorScreen extends StatelessWidget {
  const AvatarEditorScreen({super.key, required this.locate, this.onBack});

  final T Function<T>() locate;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final templates = buildDefaultAvatarTemplates();
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: locate<ProfileCubit>()),
        BlocProvider.value(value: locate<SettingsCubit>()),
        BlocProvider(
          create: (context) => AvatarEditorCubit(
            xmppService: locate<XmppService>(),
            templates: templates,
          )..initialize(ShadTheme.of(context, listen: false).colorScheme),
        ),
      ],
      child: _AvatarEditorBody(templates: templates, onBack: onBack),
    );
  }
}

class _AvatarEditorBody extends StatefulWidget {
  const _AvatarEditorBody({required this.templates, this.onBack});

  final List<AvatarTemplate> templates;
  final VoidCallback? onBack;

  @override
  State<_AvatarEditorBody> createState() => _AvatarEditorBodyState();
}

class _AvatarEditorBodyState extends State<_AvatarEditorBody> {
  final _editorKey = GlobalKey();
  final _editorFocus = FocusNode(canRequestFocus: false);

  @override
  void dispose() {
    _editorFocus.dispose();
    super.dispose();
  }

  bool _revealFocusedControl(ScrollMetricsNotification metrics) {
    if (metrics.depth != 0 || !_editorFocus.hasFocus) return false;
    final target = FocusManager.instance.primaryFocus?.context;
    if (target == null || !target.mounted) return false;
    final scroll = Scrollable.maybeOf(target, axis: Axis.vertical);
    if (scroll == null || scroll.notificationContext != metrics.context) {
      return false;
    }
    final control = target.findRenderObject();
    if (control == null || !control.attached) return false;
    unawaited(scroll.position.ensureVisible(control, alignment: 0.5));
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final state = context.watch<AvatarEditorCubit>().state;
    final profile = context.watch<ProfileCubit>().state;
    final save = state.draftAvatar == null || state.isBusy
        ? null
        : () => context.read<AvatarEditorCubit>().publish(
            draftAvatar: state.draftAvatar,
            backgroundColor: state.backgroundColor,
          );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) => AxiAppBar(
                showTitle: false,
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: spacing.s,
                  children: [
                    AxiIconButton.ghost(
                      iconData: LucideIcons.arrowLeft,
                      semanticLabel: l10n.commonBack,
                      tooltip: l10n.commonBack,
                      onPressed: widget.onBack ?? context.pop,
                    ),
                    Flexible(
                      child: AxiSelectionArea(
                        child: Text(
                          l10n.profileEditAvatar,
                          style: context.pageTitleTextStyle,
                        ),
                      ),
                    ),
                  ],
                ),
                trailing:
                    constraints.maxWidth <
                        MediaQuery.textScalerOf(
                          context,
                        ).scale(sizing.desktopSecondaryPaneMinWidth)
                    ? AxiIconButton(
                        iconData: LucideIcons.save,
                        loading: state.publishing,
                        onPressed: save,
                        tooltip: l10n.avatarSaveAvatar,
                        semanticLabel: l10n.avatarSaveAvatar,
                      )
                    : AxiButton.primary(
                        loading: state.publishing,
                        onPressed: save,
                        leading: Icon(
                          LucideIcons.save,
                          size: sizing.iconButtonIconSize,
                        ),
                        child: Text(l10n.avatarSaveAvatar),
                      ),
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: largeScreen),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final editorWidth = sizing.menuMaxWidth + spacing.m * 2;
                      final split =
                          constraints.maxWidth >=
                          editorWidth +
                              sizing.desktopSecondaryPaneMinWidth +
                              spacing.m * 2;
                      final editor = Focus(
                        key: _editorKey,
                        focusNode: _editorFocus,
                        canRequestFocus: false,
                        child: _AvatarSummaryCard(
                          state: state,
                          profile: profile,
                          isWide: split,
                        ),
                      );
                      return NotificationListener<ScrollMetricsNotification>(
                        onNotification: _revealFocusedControl,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (split)
                              SizedBox(
                                width: editorWidth,
                                child: SingleChildScrollView(
                                  primary: false,
                                  padding: EdgeInsets.all(spacing.m),
                                  child: editor,
                                ),
                              ),
                            if (split)
                              VerticalDivider(
                                width: context.borderSide.width,
                                color: context.borderSide.color,
                                thickness: context.borderSide.width,
                              ),
                            Expanded(
                              child: SingleChildScrollView(
                                key: const PageStorageKey('avatar-gallery'),
                                padding: EdgeInsets.all(spacing.m),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: spacing.m,
                                  children: [
                                    if (!split) editor,
                                    _DefaultsSection(
                                      templates: widget.templates,
                                      state: state,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarSummaryCard extends StatelessWidget {
  const _AvatarSummaryCard({
    required this.state,
    required this.profile,
    required this.isWide,
  });

  final AvatarEditorState state;
  final ProfileState profile;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final template = state.draftAvatar?.template;
    final showBackgroundPicker =
        state.draftAvatar?.source == AvatarSource.template &&
        template != null &&
        template.category != AvatarTemplateCategory.abstract &&
        template.hasAlphaBackground;
    final size = isWide
        ? sizing.buttonHeightLg * 2
        : sizing.buttonHeightLg * 1.5;
    final errorText = state.errorType?.resolve(l10n);
    final avatarSavedMessage = l10n.avatarSavedMessage;
    final showSuccessMessage =
        !state.publishing &&
        errorText == null &&
        state.lastSavedHash != null &&
        state.draftAvatar?.payload.hash == state.lastSavedHash;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.m,
      children: [
        _AvatarCenterStage(state: state, profile: profile, avatarSize: size),
        _AvatarActionButtons(state: state),
        if (errorText != null || showSuccessMessage)
          Semantics(
            liveRegion: true,
            child: Text(
              errorText ?? avatarSavedMessage,
              textAlign: TextAlign.center,
              style: context.textTheme.small.copyWith(
                color: errorText != null ? colors.destructive : colors.primary,
              ),
            ),
          ),
        if (showBackgroundPicker) _BackgroundPicker(state: state),
      ],
    );
  }
}

class _AvatarActionButtons extends StatelessWidget {
  const _AvatarActionButtons({required this.state});

  final AvatarEditorState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s,
      children: [
        AxiButton.outline(
          busy: state.shuffling,
          onPressed: state.isBusy
              ? null
              : () => context.read<AvatarEditorCubit>().shuffleTemplate(colors),
          leading: Icon(LucideIcons.refreshCw, size: sizing.iconButtonIconSize),
          child: Text(l10n.signupAvatarShuffle),
        ),
        AxiButton.outline(
          busy: state.processing,
          onPressed: state.isBusy
              ? null
              : context.read<AvatarEditorCubit>().pickImage,
          leading: Icon(LucideIcons.upload, size: sizing.iconButtonIconSize),
          child: Text(l10n.signupAvatarUploadImage),
        ),
      ],
    );
  }
}

class _AvatarCenterStage extends StatelessWidget {
  const _AvatarCenterStage({
    required this.state,
    required this.profile,
    required this.avatarSize,
  });

  final AvatarEditorState state;
  final ProfileState profile;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final draftAvatar = state.draftAvatar;
    final sourceBytes = draftAvatar?.sourceBytes;
    final imageWidth = draftAvatar?.sourceWidth?.toDouble();
    final imageHeight = draftAvatar?.sourceHeight?.toDouble();
    final canCommit =
        draftAvatar?.source == AvatarSource.upload && !state.processing;
    final cropRect =
        (draftAvatar?.cropRect == null ||
            imageWidth == null ||
            imageHeight == null)
        ? (imageWidth != null && imageHeight != null
              ? AxiImageCropper.fallbackCropRect(
                  imageWidth: imageWidth,
                  imageHeight: imageHeight,
                  minCropSide: AvatarEditorCubit.minCropSide,
                )
              : null)
        : draftAvatar?.cropRect;
    final hasCropPreview =
        draftAvatar?.source == AvatarSource.upload &&
        sourceBytes != null &&
        sourceBytes.isNotEmpty &&
        imageWidth != null &&
        imageHeight != null &&
        imageWidth > 0 &&
        imageHeight > 0 &&
        cropRect != null &&
        cropRect.width > 0 &&
        cropRect.height > 0;
    final previewBytes = state.displayedBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Hero(
          tag: 'avatar',
          child: hasCropPreview
              ? ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
                  child: AxiImageCropper(
                    busy: state.processing || state.publishing,
                    bytes: sourceBytes,
                    imageWidth: imageWidth,
                    imageHeight: imageHeight,
                    cropRect: cropRect,
                    onCropChanged: context
                        .read<AvatarEditorCubit>()
                        .updateCropRect,
                    onCropReset: context.read<AvatarEditorCubit>().resetCrop,
                    onCropCommitted: canCommit
                        ? (rect) =>
                              context.read<AvatarEditorCubit>().commitCrop(rect)
                        : null,
                    minCropSide: AvatarEditorCubit.minCropSide,
                  ),
                )
              : SelfAxiAvatar(size: avatarSize, avatarBytes: previewBytes),
        ),
        if (hasCropPreview)
          Padding(
            padding: EdgeInsets.only(top: spacing.s),
            child: AxiButton.secondary(
              busy: state.processing,
              onPressed: canCommit
                  ? () => context.read<AvatarEditorCubit>().commitCrop(cropRect)
                  : null,
              child: Text(l10n.commonDone),
            ),
          ),
        SizedBox(height: spacing.m),
        Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: spacing.xxs,
          children: [
            Text(
              profile.username,
              style: context.textTheme.h3.copyWith(color: colors.foreground),
              textAlign: TextAlign.center,
            ),
            Text(
              profile.jid,
              style: context.textTheme.muted,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ],
    );
  }
}

class _BackgroundPicker extends StatefulWidget {
  const _BackgroundPicker({required this.state});

  final AvatarEditorState state;

  @override
  State<_BackgroundPicker> createState() => _BackgroundPickerState();
}

class _BackgroundPickerState extends State<_BackgroundPicker> {
  final _formKey = GlobalKey<FormState>();
  final _colorCode = TextEditingController();

  @override
  void initState() {
    super.initState();
    _readColor();
  }

  @override
  void didUpdateWidget(covariant _BackgroundPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.backgroundColor != widget.state.backgroundColor) {
      _readColor();
    }
  }

  void _readColor() => _colorCode.text = widget.state.backgroundColor
      .toARGB32()
      .toRadixString(16)
      .padLeft(8, '0')
      .toUpperCase();

  @override
  void dispose() {
    _colorCode.dispose();
    super.dispose();
  }

  Future<void> _applyColor() async {
    if (_formKey.currentState?.validateAndFocus() != true) return;
    final color = Color(int.parse(_colorCode.text, radix: 16));
    await context.read<AvatarEditorCubit>().setBackgroundColor(
      color,
      context.colorScheme,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final presets = [
      (label: l10n.avatarBackgroundTransparent, color: Colors.transparent),
      (label: l10n.avatarColorPresetAccent, color: colors.accent),
      (label: l10n.avatarColorPresetPrimary, color: colors.primary),
      (label: l10n.avatarColorPresetSecondary, color: colors.secondary),
      (label: l10n.avatarColorPresetCard, color: colors.card),
      (label: l10n.avatarColorPresetBackground, color: colors.background),
      (
        label: l10n.avatarColorPresetForeground,
        color: colors.foreground.withAlpha((0.65 * 255).round()),
      ),
    ];
    return AxiModalSurface(
      padding: EdgeInsets.all(spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.s,
        children: [
          Text(
            l10n.avatarBackgroundTitle,
            style: context.textTheme.h4.copyWith(color: colors.foreground),
          ),
          Text(
            l10n.avatarBackgroundDescription,
            style: context.textTheme.small.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s,
              children: [
                AxiTextFormField(
                  controller: _colorCode,
                  semanticsLabel: l10n.avatarColorCodeLabel,
                  label: l10n.avatarColorCodeLabel,
                  readOnly: state.isBusy,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onEditingComplete: () {},
                  onSubmitted: state.isBusy ? null : (_) => _applyColor(),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  validator: (value) =>
                      RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(value)
                      ? null
                      : l10n.avatarColorCodeInvalid,
                ),
                AxiButton.secondary(
                  busy: state.isBusy,
                  onPressed: state.isBusy ? null : _applyColor,
                  child: Text(l10n.avatarApplyColor),
                ),
              ],
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: sizing.menuMaxWidth),
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: AbsorbPointer(
                    absorbing: state.isBusy,
                    child: ColorPicker(
                      color: state.backgroundColor,
                      onColorChanged: (color) => context
                          .read<AvatarEditorCubit>()
                          .setBackgroundColor(color, colors),
                      pickersEnabled: const {
                        ColorPickerType.both: false,
                        ColorPickerType.primary: false,
                        ColorPickerType.accent: false,
                        ColorPickerType.bw: false,
                        ColorPickerType.custom: false,
                        ColorPickerType.customSecondary: false,
                        ColorPickerType.wheel: true,
                      },
                      width: sizing.iconButtonSize,
                      height: sizing.iconButtonSize,
                      spacing: spacing.s,
                      runSpacing: spacing.s,
                      hasBorder: true,
                      borderColor: context.borderSide.color,
                      borderRadius: context.radius.topLeft.x,
                      wheelDiameter: sizing.menuMaxWidth * 0.7,
                      wheelWidth: spacing.m,
                      showColorCode: false,
                      colorCodeHasColor: true,
                      colorCodeTextStyle: context.textTheme.small.copyWith(
                        color: colors.foreground,
                      ),
                      colorCodePrefixStyle: context.textTheme.small.copyWith(
                        color: colors.mutedForeground,
                      ),
                      heading: Text(
                        l10n.avatarBackgroundWheelTitle,
                        style: context.textTheme.small.copyWith(
                          color: colors.foreground,
                        ),
                      ),
                      subheading: Text(
                        l10n.avatarBackgroundWheelDescription,
                        style: context.textTheme.small.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                      actionButtons: const ColorPickerActionButtons(
                        dialogActionButtons: false,
                        closeButton: false,
                        okButton: false,
                      ),
                      copyPasteBehavior: const ColorPickerCopyPasteBehavior(
                        longPressMenu: false,
                        editFieldCopyButton: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: spacing.s,
            runSpacing: spacing.s,
            children: [
              for (final preset in presets)
                AxiButton.outline(
                  selected: preset.color == state.backgroundColor,
                  busy: state.isBusy,
                  onPressed: state.isBusy
                      ? null
                      : () => context
                            .read<AvatarEditorCubit>()
                            .setBackgroundColor(preset.color, colors),
                  leading: ExcludeSemantics(
                    child: ColorIndicator(
                      color: preset.color,
                      width: sizing.menuItemIconSize,
                      height: sizing.menuItemIconSize,
                      borderRadius: context.radius.topLeft.x,
                      hasBorder: true,
                      borderColor: context.borderSide.color,
                    ),
                  ),
                  child: Text(preset.label),
                ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ColorIndicator(
                color: state.backgroundColor,
                width: sizing.iconButtonTapTarget,
                height: sizing.iconButtonTapTarget,
                borderRadius: context.radius.topLeft.x,
                hasBorder: true,
                borderColor: context.borderSide.color,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  l10n.avatarBackgroundPreview,
                  style: context.textTheme.small.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DefaultsSection extends StatelessWidget {
  const _DefaultsSection({required this.templates, required this.state});

  final List<AvatarTemplate> templates;
  final AvatarEditorState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.s,
      children: [
        Text(
          l10n.avatarDefaultsTitle,
          style: context.textTheme.h4.copyWith(color: colors.foreground),
        ),
        for (final category in AvatarTemplateCategory.values)
          _CategoryCarouselCard(
            title: category.label(l10n),
            busy: state.isBusy,
            templates: [
              for (final template in templates)
                if (template.category == category) template,
            ],
            selectedId: state.draftAvatar?.template?.id,
            onSelect: (template) => context
                .read<AvatarEditorCubit>()
                .selectTemplate(template, colors),
          ),
      ],
    );
  }
}

extension _AvatarTemplateCategoryLabel on AvatarTemplateCategory {
  String label(AppLocalizations l10n) => switch (this) {
    AvatarTemplateCategory.abstract => l10n.avatarCategoryAbstract,
    AvatarTemplateCategory.stem => l10n.avatarCategoryStem,
    AvatarTemplateCategory.sports => l10n.avatarCategorySports,
    AvatarTemplateCategory.music => l10n.avatarCategoryMusic,
    AvatarTemplateCategory.misc => l10n.avatarCategoryMisc,
  };
}

extension _AvatarTemplateLocalization on AvatarTemplate {
  String label(AppLocalizations l10n) {
    if (id.startsWith('abstract-')) {
      final number = int.tryParse(id.split('-').last);
      return l10n.avatarTemplateAbstract(number ?? 0);
    }
    switch (id) {
      case 'stem-atom':
        return l10n.avatarTemplateAtom;
      case 'stem-beaker':
        return l10n.avatarTemplateBeaker;
      case 'stem-compass':
        return l10n.avatarTemplateCompass;
      case 'stem-cpu':
        return l10n.avatarTemplateCpu;
      case 'stem-gear':
        return l10n.avatarTemplateGear;
      case 'stem-globe':
        return l10n.avatarTemplateGlobe;
      case 'stem-laptop':
        return l10n.avatarTemplateLaptop;
      case 'stem-microscope':
        return l10n.avatarTemplateMicroscope;
      case 'stem-robot':
        return l10n.avatarTemplateRobot;
      case 'stem-stethoscope':
        return l10n.avatarTemplateStethoscope;
      case 'stem-telescope':
        return l10n.avatarTemplateTelescope;
      case 'sports-archery':
        return l10n.avatarTemplateArchery;
      case 'sports-baseball':
        return l10n.avatarTemplateBaseball;
      case 'sports-basketball':
        return l10n.avatarTemplateBasketball;
      case 'sports-boxing':
        return l10n.avatarTemplateBoxing;
      case 'sports-cycling':
        return l10n.avatarTemplateCycling;
      case 'sports-darts':
        return l10n.avatarTemplateDarts;
      case 'sports-football':
        return l10n.avatarTemplateFootball;
      case 'sports-golf':
        return l10n.avatarTemplateGolf;
      case 'sports-pingpong':
        return l10n.avatarTemplatePingPong;
      case 'sports-ski':
        return l10n.avatarTemplateSkiing;
      case 'sports-soccer':
        return l10n.avatarTemplateSoccer;
      case 'sports-tennis':
        return l10n.avatarTemplateTennis;
      case 'sports-volleyball':
        return l10n.avatarTemplateVolleyball;
      case 'music-drum':
        return l10n.avatarTemplateDrums;
      case 'music-electricguitar':
        return l10n.avatarTemplateElectricGuitar;
      case 'music-guitar':
        return l10n.avatarTemplateGuitar;
      case 'music-microphone':
        return l10n.avatarTemplateMicrophone;
      case 'music-piano':
        return l10n.avatarTemplatePiano;
      case 'music-saxophone':
        return l10n.avatarTemplateSaxophone;
      case 'music-violin':
        return l10n.avatarTemplateViolin;
      case 'misc-cards':
        return l10n.avatarTemplateCards;
      case 'misc-chess':
        return l10n.avatarTemplateChess;
      case 'misc-chess2':
        return l10n.avatarTemplateChessAlt;
      case 'misc-dice':
        return l10n.avatarTemplateDice;
      case 'misc-dice2':
        return l10n.avatarTemplateDiceAlt;
      case 'misc-esports':
        return l10n.avatarTemplateEsports;
      case 'misc-sword':
        return l10n.avatarTemplateSword;
      case 'misc-videogames':
        return l10n.avatarTemplateVideoGames;
      case 'misc-videogames2':
        return l10n.avatarTemplateVideoGamesAlt;
      default:
        return id;
    }
  }
}

class _CategoryCarouselCard extends StatefulWidget {
  const _CategoryCarouselCard({
    required this.title,
    required this.templates,
    required this.selectedId,
    required this.onSelect,
    required this.busy,
  });

  final String title;
  final List<AvatarTemplate> templates;
  final String? selectedId;
  final void Function(AvatarTemplate) onSelect;
  final bool busy;

  @override
  State<_CategoryCarouselCard> createState() => _CategoryCarouselCardState();
}

class _CategoryCarouselCardState extends State<_CategoryCarouselCard> {
  final _collection = AxiCollectionFocusController();

  @override
  void dispose() {
    _collection.dispose();
    super.dispose();
  }

  Future<void> _navigate(int offset) async {
    final current = _collection.currentItemKey;
    if (current == null) return;
    final index = _collection.itemKeys.indexOf(current);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= _collection.itemKeys.length) {
      return;
    }
    await _collection.focusItem(_collection.itemKeys[target]);
  }

  Future<bool> _revealTemplate(Object itemKey) async {
    final itemContext = _collection.itemContext(itemKey);
    final renderObject = itemContext?.findRenderObject();
    if (itemContext == null || renderObject == null) return false;
    final scrollable = Scrollable.maybeOf(itemContext, axis: Axis.horizontal);
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      if (!_collection.isFocusRequestCurrent(itemKey)) return false;
      if (scrollable == null) {
        await Scrollable.ensureVisible(itemContext, alignmentPolicy: policy);
      } else {
        await scrollable.position.ensureVisible(
          renderObject,
          alignmentPolicy: policy,
        );
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final templates = widget.templates;
    if (templates.isEmpty) return const SizedBox.shrink();
    final scaler = MediaQuery.textScalerOf(context);
    final horizontalInset = EdgeInsets.symmetric(horizontal: spacing.m);
    return LayoutBuilder(
      builder: (context, constraints) {
        final baseWidth = sizing.buttonHeightLg * 2.5;
        final previewHeight =
            sizing.buttonHeightLg * 2 +
            math.max(
              sizing.buttonHeightLg,
              scaler.scale(sizing.buttonHeightLg),
            );
        final scaledWidth = scaler
            .scale(baseWidth)
            .clamp(baseWidth, sizing.menuMaxWidth)
            .toDouble();
        final available = math.max(
          0.0,
          constraints.maxWidth - horizontalInset.horizontal,
        );
        final columns = ((available + spacing.s) / (scaledWidth + spacing.s))
            .floor();
        final wrap = columns >= 3;
        final previewWidth = wrap
            ? (available - (columns - 1) * spacing.s) / columns
            : math.min(scaledWidth, available);
        final cards = <Widget>[
          for (final template in templates)
            AxiCollectionItem(
              key: ValueKey(template.id),
              itemKey: template.id,
              builder: (context, focusNode) => SizedBox(
                width: previewWidth,
                height: previewHeight,
                child: _TemplatePreviewCard(
                  focusNode: focusNode,
                  template: template,
                  isSelected: template.id == widget.selectedId,
                  busy: widget.busy,
                  onTap: () => widget.onSelect(template),
                ),
              ),
            ),
        ];
        return AxiModalSurface(
          padding: EdgeInsets.symmetric(vertical: spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.s,
            children: [
              Padding(
                padding: horizontalInset,
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          widget.title,
                          style: context.textTheme.muted.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ),
                    if (!wrap) ...[
                      AxiIconButton(
                        iconData: LucideIcons.chevronLeft,
                        semanticLabel: l10n.commonPrevious,
                        tooltip: l10n.commonPrevious,
                        onPressed: templates.length > 1
                            ? () => _navigate(-1)
                            : null,
                      ),
                      SizedBox(width: spacing.xs),
                      AxiIconButton(
                        iconData: LucideIcons.chevronRight,
                        semanticLabel: l10n.commonNext,
                        tooltip: l10n.commonNext,
                        onPressed: templates.length > 1
                            ? () => _navigate(1)
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
              AxiCollectionFocus(
                controller: _collection,
                axis: Axis.horizontal,
                revealItem: _revealTemplate,
                itemKeys: [for (final template in templates) template.id],
                initialItemKey:
                    templates.any(
                      (template) => template.id == widget.selectedId,
                    )
                    ? widget.selectedId
                    : null,
                child: wrap
                    ? Padding(
                        padding: horizontalInset,
                        child: Wrap(
                          spacing: spacing.s,
                          runSpacing: spacing.s,
                          children: cards,
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: horizontalInset,
                        child: Row(spacing: spacing.s, children: cards),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TemplatePreviewCard extends StatelessWidget {
  const _TemplatePreviewCard({
    required this.focusNode,
    required this.template,
    required this.isSelected,
    required this.busy,
    required this.onTap,
  });

  final FocusNode focusNode;
  final AvatarTemplate template;
  final bool isSelected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final assetPath = template.assetPath;
    return AxiButton.outline(
      focusNode: focusNode,
      selected: isSelected,
      semanticLabel: template.label(l10n),
      busy: busy,
      onPressed: busy ? null : onTap,
      constrainChild: true,
      widthBehavior: AxiButtonWidth.expand,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: spacing.xs,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(spacing.s),
              child: ClipRRect(
                borderRadius: context.radius,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: colors.card),
                  child: assetPath == null
                      ? Center(
                          child: Icon(
                            LucideIcons.imageOff,
                            size: sizing.iconButtonIconSize,
                            color: colors.mutedForeground,
                          ),
                        )
                      : Image.asset(
                          assetPath,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                ),
              ),
            ),
          ),
          Text(
            template.label(l10n),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: isSelected ? context.textTheme.p : context.textTheme.small,
          ),
        ],
      ),
    );
  }
}
