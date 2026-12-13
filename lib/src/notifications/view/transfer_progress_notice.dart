// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<bool> confirmExportOverwrite(BuildContext context, String path) async {
  if (!context.mounted) return false;
  final l10n = context.l10n;
  final confirmed = await confirm(
    context,
    title: l10n.transferReplaceTitle,
    message: l10n.transferReplaceMessage(path),
    confirmLabel: l10n.transferReplace,
    cancelLabel: l10n.commonCancel,
  );
  return confirmed == true;
}

Future<ExportSaveResult> saveExportWithProgress(
  BuildContext context, {
  required String filename,
  required String format,
  required Future<File?> Function(void Function(ExportStage, int?, int?) report)
  prepare,
  bool deleteSource = true,
  bool openFolderOnly = false,
}) async {
  final l10n = context.l10n;
  final toaster = ShadToaster.maybeOf(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final platform = defaultTargetPlatform;
  final label = ValueNotifier('$format · ${l10n.transferStageSelecting}');
  final status = ValueNotifier(RequestStatus.loading);
  final dismiss = showTransferProgressNotice(context, label, status: status);
  final resultDuration = context.motion.statusBannerSuccessDuration;
  final failureDuration = context.motion.shortSnackBarDuration;
  try {
    final result = await savePreparedExport(
      filename: filename,
      platform: platform,
      prepare: (report) async {
        if (!context.mounted) return null;
        return prepare(report);
      },
      format: format,
      l10n: l10n,
      notifications: context.read<NotificationService>(),
      confirmOverwrite: (path) => confirmExportOverwrite(context, path),
      deleteSource: deleteSource,
      openFolderOnly: openFolderOnly,
      onProgress: (stage, completed, total) {
        label.value =
            '$format · ${stage.label(l10n)}'
            '${total == null ? '' : ' $completed/$total'}';
      },
    );
    switch (result.outcome) {
      case ExportSaveOutcome.saved:
        final savedFilename = result.filename;
        status.value = RequestStatus.success;
        label.value = '$format · ${l10n.transferSaved}\n$savedFilename';
        if (toaster != null && toaster.mounted) {
          final canOpen = result.canOpenDestination(
            platform,
            folderOnly: openFolderOnly,
          );
          toaster.show(
            FeedbackToast.success(
              title: l10n.transferSaved,
              message: savedFilename,
              actionLabel: canOpen
                  ? (openFolderOnly ? l10n.transferOpenFolder : l10n.commonOpen)
                  : null,
              onAction: canOpen
                  ? () async {
                      if (await result.openDestination(
                        platform,
                        folderOnly: openFolderOnly,
                      )) {
                        return;
                      }
                      if (messenger != null && messenger.mounted) {
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            AxiSnackBar(
                              content: Text(
                                platform == TargetPlatform.android &&
                                        savedFilename != null
                                    ? l10n.transferOpenInFiles(savedFilename)
                                    : l10n.transferOpenFailed,
                              ),
                              duration: failureDuration,
                            ),
                          );
                      }
                    }
                  : null,
            ),
          );
        }
      case ExportSaveOutcome.cancelled:
        status.value = RequestStatus.none;
        label.value = '$format · ${l10n.transferCancelled}';
        if (toaster != null && toaster.mounted) {
          toaster.show(FeedbackToast.info(message: l10n.transferCancelled));
        }
      case ExportSaveOutcome.empty:
        break;
    }
    return result;
  } on FileSystemException {
    status.value = RequestStatus.failure;
    label.value = '$format · ${l10n.transferFailed}';
    rethrow;
  } on PlatformException {
    status.value = RequestStatus.failure;
    label.value = '$format · ${l10n.transferFailed}';
    rethrow;
  } finally {
    void removePresentation() {
      dismiss();
      label.dispose();
      status.dispose();
    }

    if (status.value == RequestStatus.loading) {
      removePresentation();
    } else {
      Timer(resultDuration, removePresentation);
    }
  }
}

VoidCallback showTransferProgressNotice(
  BuildContext context,
  ValueListenable<String> label, {
  ValueListenable<RequestStatus>? status,
}) => _TransferNoticePresentation.show(context, label, status);

class _TransferNoticePresentation {
  _TransferNoticePresentation();
  static final _hosts = Expando<_TransferNoticePresentation>();
  final items =
      ValueNotifier<
        Map<ValueListenable<String>, ValueListenable<RequestStatus>?>
      >({});
  late final OverlayEntry entry;

  static VoidCallback show(
    BuildContext context,
    ValueListenable<String> label,
    ValueListenable<RequestStatus>? status,
  ) {
    final overlay = Overlay.of(context);
    var host = _hosts[overlay];
    if (host == null) {
      final created = _TransferNoticePresentation();
      final theme = ShadTheme.of(context);
      created.entry = OverlayEntry(
        builder: (context) => ShadTheme(
          data: theme,
          child: _TransferProgressNotice(items: created.items),
        ),
      );
      _hosts[overlay] = created;
      overlay.insert(created.entry);
      host = created;
    }
    final presentation = host;
    presentation.items.value = {...presentation.items.value, label: status};
    return () {
      if (!identical(_hosts[overlay], presentation)) return;
      presentation.items.value = {...presentation.items.value}..remove(label);
      if (presentation.items.value.isEmpty) {
        _hosts[overlay] = null;
        presentation.entry.remove();
        presentation.entry.dispose();
        presentation.items.dispose();
      }
    };
  }
}

class _TransferProgressNotice extends StatelessWidget {
  const _TransferProgressNotice({required this.items});
  final ValueListenable<
    Map<ValueListenable<String>, ValueListenable<RequestStatus>?>
  >
  items;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: EdgeInsets.only(
            left: context.spacing.m + MediaQuery.viewPaddingOf(context).left,
            right: context.spacing.m + MediaQuery.viewPaddingOf(context).right,
            bottom:
                context.spacing.l +
                MediaQuery.viewInsetsOf(context).bottom +
                MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: context.sizing.menuMaxWidth),
            child: ValueListenableBuilder(
              valueListenable: items,
              builder: (context, entries, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in entries.entries)
                    Padding(
                      padding: EdgeInsets.only(bottom: context.spacing.xs),
                      child: ListenableBuilder(
                        listenable: Listenable.merge([item.key, item.value]),
                        builder: (context, _) => _TransferNoticeSurface(
                          label: item.key.value,
                          status: item.value?.value ?? RequestStatus.loading,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransferNoticeSurface extends StatelessWidget {
  const _TransferNoticeSurface({required this.label, required this.status});
  final String label;
  final RequestStatus status;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: AxiModalSurface(
        backgroundColor: status.isFailure
            ? context.colorScheme.destructive
            : context.colorScheme.card,
        cornerRadius: context.radii.containerSm,
        padding: EdgeInsets.all(context.spacing.s),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status.isLoading)
              const AxiProgressIndicator()
            else
              Icon(
                switch (status) {
                  RequestStatus.success => Icons.check_circle_rounded,
                  RequestStatus.failure => Icons.error_rounded,
                  _ => Icons.cancel_outlined,
                },
                size: context.sizing.menuItemIconSize,
                color: status.isFailure
                    ? context.colorScheme.destructiveForeground
                    : context.colorScheme.primary,
              ),
            SizedBox(width: context.spacing.xs),
            Flexible(
              child: Text(
                label,
                style: context.textTheme.small.copyWith(
                  color: status.isFailure
                      ? context.colorScheme.destructiveForeground
                      : context.colorScheme.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
