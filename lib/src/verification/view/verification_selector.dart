// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/bool_tool.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/verification/bloc/verification_cubit.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class VerificationSelector extends StatelessWidget {
  const VerificationSelector({super.key, required this.fingerprint});

  final OmemoFingerprint fingerprint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<VerificationCubit, VerificationState>(
      builder: (context, state) {
        final colors = context.colorScheme;
        final spacing = context.spacing;
        final self =
            state.currentFingerprint?.deviceID == fingerprint.deviceID &&
            state.currentFingerprint?.jid == fingerprint.jid &&
            state.currentFingerprint?.fingerprint == fingerprint.fingerprint;
        return AxiModalSurface(
          padding: EdgeInsets.all(spacing.s),
          borderColor: self ? null : fingerprint.trust.color(colors),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (state.error != null)
                Text(
                  state.error == LegacyOmemoFailure.staleFingerprint
                      ? l10n.verificationFingerprintChanged
                      : l10n.verificationFailed,
                ),
              Text(
                l10n.verificationDeviceIdLabel(fingerprint.deviceID.toString()),
              ),
              if (self)
                Text(l10n.verificationCurrentDevice)
              else
                SizedBox(
                  width: context.sizing.menuMaxWidth,
                  child: AxiTextFormField(
                    initialValue: fingerprint.label,
                    placeholder: Text(l10n.verificationAddLabelPlaceholder),
                    enabled: !state.loading && fingerprint.enabled,
                    onSubmitted: (value) async => await context
                        .read<VerificationCubit>()
                        .labelFingerprint(
                          fingerprint: fingerprint,
                          label: value,
                        ),
                  ),
                ),
              DisplayFingerprint(fingerprint: fingerprint.fingerprint),
              if (self)
                AxiButton.destructive(
                  loading: state.loading,
                  child: Text(l10n.verificationRegenerateDevice),
                  onPressed: () async {
                    if (await confirm(
                          context,
                          text: l10n.verificationRegenerateWarning,
                        ) !=
                        true) {
                      return;
                    }
                    if (context.mounted) {
                      await context
                          .read<VerificationCubit>()
                          .regenerateDevice();
                    }
                  },
                )
              else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: context.spacing.s,
                  children: [
                    Icon(
                      fingerprint.trust.iconData(),
                      color: fingerprint.trust.color(colors),
                    ),
                    Flexible(
                      child: AxiDropdown<BTBVTrustState>(
                        value: fingerprint.trust,
                        onChanged: state.loading || !fingerprint.enabled
                            ? null
                            : (trust) async => await context
                                  .read<VerificationCubit>()
                                  .setDeviceTrust(
                                    fingerprint: fingerprint,
                                    trust: trust,
                                  ),
                        options: BTBVTrustState.values
                            .map(
                              (trust) => AxiDropdownOption<BTBVTrustState>(
                                value: trust,
                                label: trust.label(l10n),
                                child: Text(trust.label(l10n)),
                              ),
                            )
                            .toList(),
                        selectedBuilder:
                            (BuildContext context, BTBVTrustState value) =>
                                Text(value.label(l10n)),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: context.spacing.s,
                  children: [
                    Icon(
                      fingerprint.trusted.toShieldIcon,
                      color: fingerprint.trusted
                          ? colors.green
                          : colors.destructive,
                    ),
                    Flexible(
                      child: Text(
                        fingerprint.trusted
                            ? l10n.verificationTrusted
                            : l10n.verificationNotTrusted,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

extension _TrustStateLocalization on BTBVTrustState {
  String label(AppLocalizations l10n) => switch (this) {
    BTBVTrustState.notTrusted => l10n.verificationTrustNone,
    BTBVTrustState.blindTrust => l10n.verificationTrustBlind,
    BTBVTrustState.verified => l10n.verificationTrustVerified,
  };

  IconData iconData() => switch (this) {
    BTBVTrustState.notTrusted => LucideIcons.shieldX,
    BTBVTrustState.blindTrust => LucideIcons.shieldQuestionMark,
    BTBVTrustState.verified => LucideIcons.shieldCheck,
  };

  Color color(ShadColorScheme colors) => switch (this) {
    BTBVTrustState.notTrusted => colors.destructive,
    BTBVTrustState.blindTrust => colors.warning,
    BTBVTrustState.verified => colors.green,
  };
}
