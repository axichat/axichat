// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/verification/bloc/verification_cubit.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> showAdvancedEncryption(BuildContext context, String chatId) {
  final locate = context.read;
  return showAdaptiveBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    semanticsLabel: context.l10n.verificationAdvancedTitle,
    surfacePadding: EdgeInsets.zero,
    builder: (context) => BlocProvider(
      create: (_) => VerificationCubit(
        chatId: chatId,
        omemoService: locate<XmppService>(),
      ),
      child: const VerificationSheet(),
    ),
  );
}

class VerificationSheet extends StatelessWidget {
  const VerificationSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<VerificationCubit, VerificationState>(
      listenWhen: (previous, current) =>
          previous.repairResult != current.repairResult,
      listener: (context, state) {
        final result = state.repairResult;
        if (result == null) return;
        ShadToaster.maybeOf(context)?.show(switch (result.failure) {
          final failure? => FeedbackToast.error(
            message: failure.label(context.l10n),
          ),
          null => FeedbackToast.info(
            title: context.l10n.verificationRepairRequested,
          ),
        });
      },
      builder: (context, state) => AxiSheetScaffold(
        header: AxiSheetHeader(
          title: Text(l10n.verificationAdvancedTitle),
          onClose: () => Navigator.of(context).pop(),
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.all(context.spacing.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.spacing.m,
            children: [
              Text(
                l10n.verificationCompareDescription,
                style: context.textTheme.muted,
              ),
              Text(
                l10n.verificationRepairDescription,
                style: context.textTheme.muted,
              ),
              if (state.error case final error?)
                AxiErrorText(error.label(l10n)),
              AxiButton.secondary(
                loading: state.action == VerificationAction.refresh,
                onPressed: state.busy
                    ? null
                    : () => context.read<VerificationCubit>().refresh(),
                child: Text(l10n.verificationRefresh),
              ),
              Text(l10n.verificationOwnDevices, style: context.textTheme.h4),
              for (final device in state.ownDevices)
                SizedBox(
                  width: double.infinity,
                  child: VerificationSelector(device: device),
                ),
              Text(
                l10n.verificationContactDevices,
                style: context.textTheme.h4,
              ),
              if (state.hasNoPublishedPeerDevices)
                Text(
                  l10n.messageErrorOmemoRecipientUnavailable,
                  style: context.textTheme.muted,
                ),
              for (final device in state.peerDevices)
                SizedBox(
                  width: double.infinity,
                  child: VerificationSelector(device: device),
                ),
              if (state.inactiveDevices.isNotEmpty) ...[
                Text(
                  l10n.verificationInactiveDevices,
                  style: context.textTheme.h4,
                ),
                for (final device in state.inactiveDevices)
                  SizedBox(
                    width: double.infinity,
                    child: VerificationSelector(device: device),
                  ),
              ],
              AxiSelectionArea(
                child: Text(
                  l10n.chatEncryptionDescription,
                  style: context.textTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VerificationSelector extends StatelessWidget {
  const VerificationSelector({super.key, required this.device});
  final LegacyOmemoDevice device;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<VerificationCubit, VerificationState>(
      builder: (context, state) => AxiModalSurface(
        padding: EdgeInsets.all(context.spacing.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.spacing.s,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(device.address.jid, style: context.textTheme.muted),
            if (device.current) Text(l10n.verificationCurrentDevice),
            if (!device.active) Text(l10n.verificationInactive),
            if (device.trust case final trust?) ...[
              Text(trust.level.label(l10n)),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: context.spacing.xs,
                  children: [
                    Text(
                      l10n.profileDeviceFingerprint,
                      style: context.textTheme.fieldLabelSecondary,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      l10n.verificationDeviceIdLabel(
                        device.address.deviceId.toString(),
                      ),
                      style: context.textTheme.metadata,
                      textAlign: TextAlign.center,
                    ),
                    DisplayFingerprint(fingerprint: trust.fingerprint),
                  ],
                ),
              ),
              if (device.canManage) ...[
                AxiTextFormField(
                  key: ValueKey((
                    device.address,
                    trust.fingerprint,
                    trust.label,
                  )),
                  initialValue: trust.label,
                  placeholder: Text(l10n.verificationAddLabelPlaceholder),
                  enabled: !state.busy,
                  onSubmitted: (label) => context
                      .read<VerificationCubit>()
                      .labelFingerprint(trust, label),
                ),
                Wrap(
                  spacing: context.spacing.s,
                  runSpacing: context.spacing.s,
                  children: [
                    AxiButton.secondary(
                      onPressed:
                          state.busy ||
                              trust.level == LegacyOmemoTrustLevel.verified
                          ? null
                          : () => context
                                .read<VerificationCubit>()
                                .setDeviceTrust(
                                  trust,
                                  LegacyOmemoTrustLevel.verified,
                                ),
                      child: Text(l10n.verificationMarkVerified),
                    ),
                    AxiButton.secondary(
                      onPressed:
                          state.busy ||
                              trust.level == LegacyOmemoTrustLevel.trusted
                          ? null
                          : () => context
                                .read<VerificationCubit>()
                                .setDeviceTrust(
                                  trust,
                                  LegacyOmemoTrustLevel.trusted,
                                ),
                      child: Text(l10n.verificationAllowUnverified),
                    ),
                    AxiButton.secondary(
                      onPressed:
                          state.busy ||
                              trust.level == LegacyOmemoTrustLevel.untrusted
                          ? null
                          : () => context
                                .read<VerificationCubit>()
                                .setDeviceTrust(
                                  trust,
                                  LegacyOmemoTrustLevel.untrusted,
                                ),
                      child: Text(l10n.verificationBlock),
                    ),
                    if (device.canRepair)
                      AxiButton.secondary(
                        loading:
                            state.action == VerificationAction.repair &&
                            state.pendingDevice == device.address,
                        onPressed: state.busy
                            ? null
                            : () => context.read<VerificationCubit>().repair(
                                trust,
                              ),
                        child: Text(l10n.verificationRepair),
                      ),
                  ],
                ),
              ],
            ] else ...[
              Text(
                l10n.verificationDeviceIdLabel(
                  device.address.deviceId.toString(),
                ),
                style: context.textTheme.metadata,
              ),
              Text(
                l10n.verificationKeyUnavailable,
                style: context.textTheme.muted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
