// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DesignPreviewControls extends StatelessWidget {
  const DesignPreviewControls({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.designPreviewTitle,
            style: context.textTheme.sectionTitle,
          ),
          SizedBox(height: context.spacing.s),
          Text(
            context.l10n.designPreviewDescription,
            style: context.textTheme.supporting,
          ),
          SizedBox(height: context.spacing.s),
          _DesignPreviewRow(
            label: context.l10n.designPreviewRefined,
            value: state.uiDesignMode.isRefined,
            enabled: !state.isGlobalSettingLoading(
              GlobalSettingId.uiDesignMode,
            ),
            onChanged: (enabled) => context
                .read<SettingsCubit>()
                .updateUiDesignMode(state.uiDesignMode.withRefined(enabled)),
          ),
          _DesignPreviewRow(
            label: context.l10n.designPreviewExperimental,
            value: state.uiDesignMode.isExperimental,
            enabled: !state.isGlobalSettingLoading(
              GlobalSettingId.uiDesignMode,
            ),
            onChanged: (enabled) =>
                context.read<SettingsCubit>().updateUiDesignMode(
                  state.uiDesignMode.withExperimental(enabled),
                ),
          ),
        ],
      ),
    );
  }
}

class _DesignPreviewRow extends StatelessWidget {
  const _DesignPreviewRow({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });
  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.textTheme.fieldLabel)),
        SizedBox(width: context.spacing.m),
        AxiSwitch(value: value, enabled: enabled, onChanged: onChanged),
      ],
    ),
  );
}

class DesignPreviewButton extends StatelessWidget {
  const DesignPreviewButton({super.key, this.compact = false});

  final bool compact;

  void _showControls(BuildContext context) {
    final locate = context.read;
    showAdaptiveBottomSheet<void>(
      context: context,
      builder: (context) => BlocProvider.value(
        value: locate<SettingsCubit>(),
        child: Padding(
          padding: EdgeInsets.all(context.spacing.m),
          child: const DesignPreviewControls(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => compact
      ? AxiIconButton.ghost(
          iconData: LucideIcons.slidersHorizontal,
          semanticLabel: context.l10n.designPreviewTitle,
          tooltip: context.l10n.designPreviewTitle,
          onPressed: () => _showControls(context),
        )
      : AxiButton.ghost(
          size: AxiButtonSize.sm,
          child: Text(context.l10n.designPreviewTitle),
          onPressed: () => _showControls(context),
        );
}
