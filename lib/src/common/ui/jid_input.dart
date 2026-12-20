// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/address_autocomplete.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/ui/address_autocomplete_field.dart';
import 'package:axichat/src/common/ui/axi_input.dart';
import 'package:axichat/src/common/ui/axi_text_input.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class JidInput extends StatelessWidget {
  const JidInput({
    super.key,
    required this.onChanged,
    required this.jidOptions,
    this.suggestionDomains = const <String>{},
    this.initialValue,
    this.error,
    this.enabled = true,
    this.textInputAction,
    this.onSubmitted,
  });

  final void Function(String) onChanged;
  final List<String> jidOptions;
  final Set<String> suggestionDomains;
  final String? initialValue;
  final String? error;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Autocomplete<String>(
      optionsViewOpenDirection: .mostSpace,
      initialValue: initialValue == null
          ? null
          : TextEditingValue(text: initialValue!),
      onSelected: onChanged,
      optionsBuilder: (value) {
        if (value.text.isEmpty) {
          return const <String>[];
        }
        return addressAutocompleteSuggestions(
          input: value.text,
          knownDomains: suggestionDomains,
          knownAddresses: jidOptions,
          requireEmailAddress: false,
        );
      },
      optionsViewBuilder: (_, onSelected, options) =>
          AddressAutocompleteOptions(options: options, onSelected: onSelected),
      fieldViewBuilder: (context, controller, focus, selectHighlighted) {
        final input = AxiTextInput(
          variant: AxiInputVariant.outlined,
          groupId: EditableText,
          semanticsLabel: context.l10n.linkedXmppAccountJidLabel,
          controller: controller,
          focusNode: focus,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: textInputAction,
          enabled: enabled,
          placeholder: Text(context.l10n.jidInputPlaceholder),
          onChanged: onChanged,
          onEditingComplete: () {},
          onSubmitted: (_) {
            selectHighlighted();
            onSubmitted?.call(controller.text);
          },
        );
        final errorText =
            error ??
            (!focus.hasFocus &&
                    controller.text.isNotEmpty &&
                    !AddressStringExtensions(controller.text).isValidJid
                ? context.l10n.jidInputInvalid
                : null);
        return Column(
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: [
            ExcludeSemantics(
              child: Text(
                context.l10n.linkedXmppAccountJidLabel,
                style: context.textTheme.fieldLabel,
              ),
            ),
            SizedBox(height: context.spacing.labelGap),
            input,
            if (errorText != null)
              Padding(
                padding: inputSubtextInsets,
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    errorText,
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
