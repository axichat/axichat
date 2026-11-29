// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_collection_focus.dart';
import 'package:axichat/src/common/ui/axi_dropdown.dart';
import 'package:axichat/src/common/ui/axi_input.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AxiEmojiPicker extends StatefulWidget {
  const AxiEmojiPicker({
    super.key,
    required this.emojiSizeMax,
    this.textEditingController,
    this.onEmojiSelected,
  });

  final double emojiSizeMax;
  final TextEditingController? textEditingController;
  final OnEmojiSelected? onEmojiSelected;

  @override
  State<AxiEmojiPicker> createState() => _AxiEmojiPickerState();
}

class _AxiEmojiPickerState extends State<AxiEmojiPicker> {
  _EmojiSkinTone _tone = _EmojiSkinTone.asShown;
  final _toneScope = FocusScopeNode(
    debugLabel: 'Emoji tone',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _browserScope = FocusScopeNode(
    debugLabel: 'Emoji browser',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _categoryScope = FocusScopeNode(
    debugLabel: 'Emoji categories',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _footerScope = FocusScopeNode(
    debugLabel: 'Emoji actions',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  FocusNode? _gridFocus;
  late Icon _searchIcon;
  late Icon _backspaceIcon;

  EmojiViewState _adaptSelection(EmojiViewState state) => _EmojiSelectionState(
    state,
    (category, emoji) => state.onEmojiSelected(category, _tone.applyTo(emoji)),
    (category) {
      _gridFocus = null;
      state.onCategoryChanged?.call(category);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _searchIcon = Icon(
      Icons.search,
      semanticLabel: context.l10n.commonSearch,
      color: context.colorScheme.foreground,
    );
    _backspaceIcon = Icon(
      Icons.backspace,
      semanticLabel: context.l10n.emojiBackspace,
      color: context.colorScheme.foreground,
    );
  }

  @override
  void dispose() {
    _toneScope.dispose();
    _browserScope.dispose();
    _categoryScope.dispose();
    _footerScope.dispose();
    super.dispose();
  }

  void _requestTraversalFocus(FocusNode? node) {
    if (node == null) return;
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(node);
  }

  bool _focusGrid() {
    final remembered = _gridFocus;
    if (remembered != null &&
        remembered.context?.mounted == true &&
        remembered.canRequestFocus &&
        remembered.nearestScope == _browserScope) {
      _requestTraversalFocus(remembered);
      return true;
    }
    final nodes = _browserScope.traversalDescendants.where(
      (node) => node.nearestScope == _browserScope,
    );
    final first = ReadingOrderTraversalPolicy()
        .sortDescendants(nodes, _browserScope)
        .firstOrNull;
    if (first == null) return false;
    _requestTraversalFocus(first);
    return true;
  }

  KeyEventResult _handleBrowserKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.tab ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final current = FocusManager.instance.primaryFocus;
    if (current == null || !_browserScope.hasFocus) {
      return KeyEventResult.ignored;
    }
    final reverse = HardwareKeyboard.instance.isShiftPressed;
    if (_categoryScope.hasFocus) {
      final last = FocusTraversalGroup.of(
        context,
      ).findLastFocus(_categoryScope, ignoreCurrentFocus: true);
      if (!reverse && current == last && _focusGrid()) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (_footerScope.hasFocus) {
      final first = FocusTraversalGroup.of(
        context,
      ).findFirstFocus(_footerScope, ignoreCurrentFocus: true);
      if (reverse && current == first && _focusGrid()) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    _gridFocus = current;
    final destination = reverse ? _categoryScope : _footerScope;
    _requestTraversalFocus(
      FocusTraversalGroup.of(
        context,
      ).findFirstFocus(destination, ignoreCurrentFocus: !reverse),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final textTheme = context.textTheme;
    return SingleChildScrollView(
      primary: false,
      child: SizedBox(
        width: sizing.dialogMaxWidth,
        height: sizing.emojiPickerHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FocusScope(
              node: _toneScope,
              child: Padding(
                padding: EdgeInsets.all(spacing.s),
                child: AxiDropdown<_EmojiSkinTone>(
                  value: _tone,
                  widthBehavior: AxiButtonWidth.expand,
                  options: [
                    for (final tone in _EmojiSkinTone.values)
                      AxiDropdownOption(value: tone, label: tone.label(l10n)),
                  ],
                  selectedBuilder: (context, tone) => Text(
                    '${context.l10n.emojiSkinTone}: ${tone.label(context.l10n)}',
                    style: context.textTheme.small,
                  ),
                  onChanged: (tone) => setState(() => _tone = tone),
                ),
              ),
            ),
            Expanded(
              child: EmojiPicker(
                textEditingController: widget.textEditingController,
                onEmojiSelected: widget.onEmojiSelected,
                config: Config(
                  height: null,
                  customSearchIcon: _searchIcon,
                  customBackspaceIcon: _backspaceIcon,
                  locale: Localizations.localeOf(context),
                  emojiViewConfig: EmojiViewConfig(
                    emojiSizeMax: widget.emojiSizeMax,
                    backgroundColor: colors.background,
                    noRecents: const _EmojiNoRecents(),
                  ),
                  skinToneConfig: SkinToneConfig(
                    dialogBackgroundColor: colors.popover,
                    indicatorColor: colors.mutedForeground,
                  ),
                  categoryViewConfig: CategoryViewConfig(
                    initCategory: Category.SMILEYS,
                    customCategoryView:
                        (config, state, tabController, pageController) =>
                            FocusScope(
                              node: _categoryScope,
                              child: _AxiEmojiCategoryView(
                                config,
                                state,
                                tabController,
                                pageController,
                                onTraverseOutside: (forward) {
                                  if (forward && _focusGrid()) return;
                                  _requestTraversalFocus(
                                    FocusTraversalGroup.of(
                                      context,
                                    ).findFirstFocus(
                                      forward ? _footerScope : _toneScope,
                                    ),
                                  );
                                },
                              ),
                            ),
                    tabBarHeight: sizing.iconButtonTapTarget,
                    tabIndicatorAnimDuration:
                        context.motion.composerBannerTransitionDuration,
                    backgroundColor: colors.background,
                    indicatorColor: colors.primary,
                    iconColor: colors.mutedForeground,
                    iconColorSelected: colors.primary,
                    backspaceColor: colors.foreground,
                    dividerColor: colors.border,
                  ),
                  bottomActionBarConfig: BottomActionBarConfig(
                    customBottomActionBar: (config, state, showSearchView) =>
                        FocusScope(
                          node: _footerScope,
                          child: context.designMode.isRefined
                              ? Padding(
                                  padding: EdgeInsets.all(spacing.s),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: AxiButton.ghost(
                                          size: AxiButtonSize.toolbar,
                                          onPressed: showSearchView,
                                          leading: _searchIcon,
                                          child: Text(l10n.commonSearch),
                                        ),
                                      ),
                                      if (widget.textEditingController != null)
                                        AxiIconButton.ghost(
                                          iconData: Icons.backspace,
                                          tooltip: l10n.emojiBackspace,
                                          semanticLabel: l10n.emojiBackspace,
                                          onPressed: state.onBackspacePressed,
                                        ),
                                    ],
                                  ),
                                )
                              : DefaultBottomActionBar(
                                  config,
                                  state,
                                  showSearchView,
                                ),
                        ),
                    backgroundColor: colors.background,
                    buttonColor: colors.background,
                    buttonIconColor: colors.foreground,
                  ),
                  searchViewConfig: SearchViewConfig(
                    backgroundColor: colors.background,
                    buttonIconColor: colors.foreground,
                    inputTextStyle: textTheme.p,
                    hintText: l10n.commonSearch,
                    hintTextStyle: textTheme.muted,
                    customSearchView: (config, state, showEmojiView) =>
                        _AxiEmojiSearchView(
                          config,
                          _adaptSelection(state),
                          showEmojiView,
                          onTraverseBeforeResults: () => _requestTraversalFocus(
                            FocusTraversalGroup.of(
                              context,
                            ).findFirstFocus(_toneScope),
                          ),
                        ),
                  ),
                ),
                customWidget: (config, state, showSearchView) => FocusScope(
                  node: _browserScope,
                  onKeyEvent: _handleBrowserKey,
                  child: DefaultEmojiPickerView(
                    config,
                    _adaptSelection(state),
                    showSearchView,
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

class _AxiEmojiCategoryView extends CategoryView {
  const _AxiEmojiCategoryView(
    super.config,
    super.state,
    super.tabController,
    super.pageController, {
    required this.onTraverseOutside,
  });

  final ValueChanged<bool> onTraverseOutside;

  @override
  State<_AxiEmojiCategoryView> createState() => _AxiEmojiCategoryViewState();
}

class _AxiEmojiCategoryViewState
    extends CategoryViewState<_AxiEmojiCategoryView> {
  @override
  void dispose() {
    closeSkinToneOverlay();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.tabController,
    builder: (context, _) => AxiCollectionFocus(
      axis: Axis.horizontal,
      itemKeys: [for (final item in widget.state.categoryEmoji) item.category],
      initialItemKey:
          widget.state.categoryEmoji[widget.tabController.index].category,
      onTraverseOutside: widget.onTraverseOutside,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (
              var index = 0;
              index < widget.state.categoryEmoji.length;
              index++
            )
              AxiCollectionItem(
                key: ValueKey(widget.state.categoryEmoji[index].category),
                itemKey: widget.state.categoryEmoji[index].category,
                builder: (context, focusNode) => AxiIconButton.ghost(
                  focusNode: focusNode,
                  iconData: getIconForCategory(
                    widget.config.categoryViewConfig.categoryIcons,
                    widget.state.categoryEmoji[index].category,
                  ),
                  semanticLabel: widget.state.categoryEmoji[index].category
                      .label(context.l10n),
                  tooltip: widget.state.categoryEmoji[index].category.label(
                    context.l10n,
                  ),
                  selected: widget.tabController.index == index,
                  onPressed: () {
                    closeSkinToneOverlay();
                    widget.tabController.animateTo(
                      index,
                      duration: widget
                          .config
                          .categoryViewConfig
                          .tabIndicatorAnimDuration,
                    );
                    widget.pageController.jumpToPage(index);
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

extension _EmojiCategoryLabel on Category {
  String label(AppLocalizations l10n) => switch (this) {
    Category.RECENT => l10n.emojiCategoryRecent,
    Category.SMILEYS => l10n.emojiCategorySmileys,
    Category.ANIMALS => l10n.emojiCategoryAnimals,
    Category.FOODS => l10n.emojiCategoryFoods,
    Category.ACTIVITIES => l10n.emojiCategoryActivities,
    Category.TRAVEL => l10n.emojiCategoryTravel,
    Category.OBJECTS => l10n.emojiCategoryObjects,
    Category.SYMBOLS => l10n.emojiCategorySymbols,
    Category.FLAGS => l10n.emojiCategoryFlags,
  };
}

class _AxiEmojiSearchView extends SearchView {
  const _AxiEmojiSearchView(
    super.config,
    super.state,
    super.showEmojiView, {
    required this.onTraverseBeforeResults,
  });

  final VoidCallback onTraverseBeforeResults;

  @override
  State<_AxiEmojiSearchView> createState() => _AxiEmojiSearchViewState();
}

class _AxiEmojiSearchViewState extends SearchViewState<_AxiEmojiSearchView> {
  final _resultsScope = FocusScopeNode(
    debugLabel: 'Emoji search results',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _backFocus = FocusNode(debugLabel: 'Emoji search back');

  @override
  void dispose() {
    closeSkinToneOverlay();
    _resultsScope.dispose();
    _backFocus.dispose();
    focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleSearchKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.tab ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (_resultsScope.hasFocus) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        widget.onTraverseBeforeResults();
      } else {
        _backFocus.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (_backFocus.hasFocus && HardwareKeyboard.instance.isShiftPressed) {
      final result = FocusTraversalGroup.of(
        context,
      ).findFirstFocus(_resultsScope);
      if (result != null && result != _resultsScope) {
        FocusTraversalPolicy.defaultTraversalRequestFocusCallback(result);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onKeyEvent: _handleSearchKey,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final emojiSize = widget.config.emojiViewConfig.getEmojiSize(
          constraints.maxWidth,
        );
        final emojiBoxSize = widget.config.emojiViewConfig.getEmojiBoxSize(
          constraints.maxWidth,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: Colors.transparent,
              child: SizedBox(
                height: emojiBoxSize + context.spacing.s,
                child: FocusScope(
                  node: _resultsScope,
                  child: ListView.builder(
                    padding: EdgeInsets.symmetric(vertical: context.spacing.xs),
                    scrollDirection: Axis.horizontal,
                    itemCount: results.length,
                    itemBuilder: (context, index) => KeyedSubtree(
                      key: ValueKey(results[index].emoji),
                      child: buildEmoji(
                        results[index],
                        emojiSize,
                        emojiBoxSize,
                      ),
                    ),
                    findChildIndexCallback: (key) {
                      final index = results.indexWhere(
                        (emoji) => ValueKey(emoji.emoji) == key,
                      );
                      return index < 0 ? null : index;
                    },
                  ),
                ),
              ),
            ),
            Row(
              children: [
                AxiIconButton.ghost(
                  iconData: Icons.arrow_back,
                  semanticLabel: context.l10n.commonBack,
                  focusNode: _backFocus,
                  onPressed: widget.showEmojiView,
                ),
                Expanded(
                  child: AxiInput(
                    semanticsLabel: context.l10n.commonSearch,
                    placeholder: Text(context.l10n.commonSearch),
                    focusNode: focusNode,
                    onChanged: onTextInputChanged,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _EmojiNoRecents extends StatelessWidget {
  const _EmojiNoRecents();

  @override
  Widget build(BuildContext context) =>
      Text(context.l10n.emojiNoRecents, style: context.textTheme.muted);
}

enum _EmojiSkinTone {
  asShown(null),
  light(SkinTone.light),
  mediumLight(SkinTone.mediumLight),
  medium(SkinTone.medium),
  mediumDark(SkinTone.mediumDark),
  dark(SkinTone.dark);

  const _EmojiSkinTone(this.modifier);

  final String? modifier;

  static final RegExp _modifiers = RegExp(
    SkinTone.values.join('|'),
    unicode: true,
  );

  String label(AppLocalizations l10n) => switch (this) {
    asShown => l10n.emojiSkinToneAsShown,
    light => l10n.emojiSkinToneLight,
    mediumLight => l10n.emojiSkinToneMediumLight,
    medium => l10n.emojiSkinToneMedium,
    mediumDark => l10n.emojiSkinToneMediumDark,
    dark => l10n.emojiSkinToneDark,
  };

  Emoji applyTo(Emoji emoji) {
    final tone = modifier;
    if (tone == null || !emoji.hasSkinTone) return emoji;
    final base = emoji.copyWith(emoji: emoji.emoji.replaceAll(_modifiers, ''));
    return EmojiPickerUtils().applySkinTone(base, tone);
  }
}

class _EmojiSelectionState implements EmojiViewState {
  const _EmojiSelectionState(
    this.source,
    this.onEmojiSelected,
    this.onCategoryChanged,
  );

  final EmojiViewState source;

  @override
  final OnEmojiSelected onEmojiSelected;

  @override
  List<CategoryEmoji> get categoryEmoji => source.categoryEmoji;

  @override
  ValueNotifier<Category?> get categoryNavigationNotifier =>
      source.categoryNavigationNotifier;

  @override
  Category? get currentCategory => source.currentCategory;

  @override
  OnBackspacePressed? get onBackspacePressed => source.onBackspacePressed;

  @override
  OnBackspaceLongPressed get onBackspaceLongPressed =>
      source.onBackspaceLongPressed;

  @override
  VoidCallback get onShowSearchView => source.onShowSearchView;

  @override
  final OnCategoryChanged onCategoryChanged;
}
