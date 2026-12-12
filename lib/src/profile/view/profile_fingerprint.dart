// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ProfileFingerprint extends StatefulWidget {
  const ProfileFingerprint({super.key});

  @override
  State<ProfileFingerprint> createState() => _ProfileFingerprintState();
}

class _ProfileFingerprintState extends State<ProfileFingerprint> {
  var _didLoadFingerprints = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoadFingerprints) {
      return;
    }
    _didLoadFingerprints = true;
    context.read<ProfileCubit>().loadFingerprints();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final fingerprint = state.fingerprint;
        if (fingerprint == null) return const SizedBox.shrink();
        return AxiListButton(
          leading: Icon(
            LucideIcons.fingerprint,
            size: context.sizing.menuItemIconSize,
          ),
          onPressed: () => showFadeScaleDialog<void>(
            context: context,
            builder: (context) => AxiDialog(
              title: Text(context.l10n.profileDeviceFingerprint),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.spacing.m,
                children: [
                  Text(
                    context.l10n.verificationDeviceIdLabel(
                      fingerprint.deviceID,
                    ),
                    style: context.textTheme.small,
                    textAlign: TextAlign.center,
                  ),
                  DisplayFingerprint(fingerprint: fingerprint.fingerprint),
                ],
              ),
            ),
          ),
          child: Text(context.l10n.profileDeviceFingerprint),
        );
      },
    );
  }
}
