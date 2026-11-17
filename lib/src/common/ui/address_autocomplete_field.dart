// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/address_autocomplete.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';

class AddressAutocompleteField extends StatelessWidget {
  const AddressAutocompleteField({
    super.key,
    required this.controller,
    required this.focusNode,
    this.onChanged,
    required this.knownAddresses,
    this.suggestionDomains = const <String>{},
    this.preferredDomains = defaultAddressAutocompleteDomains,
    this.primaryDomain,
    this.suggestDomainsBeforeAt = false,
    this.placeholder,
    this.variant = AxiInputVariant.ghost,
    this.semanticsLabel,
    this.error,
    this.enabled = true,
    this.readOnly = false,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.requireEmailAddress = true,
    this.tapRegionGroup,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onChanged;
  final Iterable<String> knownAddresses;
  final Set<String> suggestionDomains;
  final List<String> preferredDomains;
  final String? primaryDomain;
  final bool suggestDomainsBeforeAt;
  final Widget? placeholder;
  final AxiInputVariant variant;
  final String? semanticsLabel;
  final String? error;
  final bool enabled;
  final bool readOnly;
  final String? Function(String)? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool requireEmailAddress;
  final Object? tapRegionGroup;

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
      textEditingController: controller,
      focusNode: focusNode,
      displayStringForOption: (option) => option,
      onSelected: (value) {
        onChanged?.call(value);
        focusNode.requestFocus();
      },
      optionsBuilder: (value) {
        if (!enabled || readOnly || value.text.trim().isEmpty) {
          return const <String>[];
        }
        return addressAutocompleteSuggestions(
          input: suggestDomainsBeforeAt && !value.text.contains('@')
              ? '${value.text.trim()}@'
              : value.text,
          knownDomains: suggestionDomains,
          knownAddresses: knownAddresses,
          primaryDomain: primaryDomain,
          preferredDomains: preferredDomains,
          requireEmailAddress: requireEmailAddress,
        );
      },
      optionsViewBuilder: (context, onSelected, options) => TextFieldTapRegion(
        groupId: tapRegionGroup ?? focusNode,
        child: AddressAutocompleteOptions(
          options: options,
          onSelected: onSelected,
        ),
      ),
      fieldViewBuilder: (context, controller, focusNode, selectHighlighted) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (validator != null)
              AxiTextFormField(
                variant: variant,
                semanticsLabel: semanticsLabel,
                groupId: tapRegionGroup ?? focusNode,
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                readOnly: readOnly,
                validator: validator,
                autofillHints: autofillHints,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: textInputAction,
                placeholder: placeholder,
                onChanged: onChanged,
                onEditingComplete: () {},
                onSubmitted: (_) {
                  selectHighlighted();
                  onSubmitted?.call(controller.text);
                },
              )
            else
              AxiTextInput(
                variant: variant,
                semanticsLabel: semanticsLabel,
                groupId: tapRegionGroup ?? focusNode,
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                readOnly: readOnly,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                textCapitalization: TextCapitalization.none,
                textInputAction: textInputAction,
                placeholder: placeholder,
                onChanged: onChanged,
                onEditingComplete: () {},
                onSubmitted: (_) {
                  selectHighlighted();
                  onSubmitted?.call(controller.text);
                },
              ),
            if (error != null)
              Padding(
                padding: inputSubtextInsets,
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: context.textTheme.small.copyWith(
                      color: context.colorScheme.destructive,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class AddressAutocompleteOptions extends StatelessWidget {
  const AddressAutocompleteOptions({
    super.key,
    required this.options,
    required this.onSelected,
  });

  final Iterable<String> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final renderedOptions = options.toList(growable: false);
    return AxiModalSurface(
      borderColor: context.borderSide.color,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.maxHeight.isFinite
              ? math.min(context.sizing.menuMaxHeight, constraints.maxHeight)
              : context.sizing.menuMaxHeight;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, option) in renderedOptions.indexed)
                      _AddressAutocompleteOption(
                        key: ValueKey(option),
                        option: option,
                        highlighted:
                            AutocompleteHighlightedOption.of(context) == index,
                        onSelected: onSelected,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AddressAutocompleteOption extends StatefulWidget {
  const _AddressAutocompleteOption({
    super.key,
    required this.option,
    required this.highlighted,
    required this.onSelected,
  });

  final String option;
  final bool highlighted;
  final ValueChanged<String> onSelected;

  @override
  State<_AddressAutocompleteOption> createState() =>
      _AddressAutocompleteOptionState();
}

class _AddressAutocompleteOptionState
    extends State<_AddressAutocompleteOption> {
  @override
  void didUpdateWidget(covariant _AddressAutocompleteOption oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlighted && !oldWidget.highlighted) {
      unawaited(_revealHighlight());
    }
  }

  Future<void> _revealHighlight() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !widget.highlighted) return;
    await Scrollable.ensureVisible(context);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: widget.highlighted,
    child: ExcludeFocus(
      child: AxiButton.ghost(
        skipTraversal: true,
        selected: widget.highlighted,
        onPressed: () => widget.onSelected(widget.option),
        child: Text(widget.option, style: context.textTheme.small),
      ),
    ),
  );
}
