// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/bloc/email_contact_import_cubit.dart';
import 'package:axichat/src/email/service/email_contact_import_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

class EmailContactImportTile extends StatelessWidget {
  const EmailContactImportTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locate = context.read;
    return BlocSelector<EmailContactImportCubit, EmailContactImportState, bool>(
      selector: (state) => state is EmailContactImportInProgress,
      builder: (context, loading) {
        return ListItemPadding(
          child: AxiListTile(
            leading: const Icon(LucideIcons.userRoundPlus),
            title: l10n.emailContactsImportTitle,
            subtitle: l10n.emailContactsImportSubtitle,
            onTap: loading
                ? null
                : () {
                    locate<EmailContactImportCubit>().reset();
                    showFadeScaleDialog(
                      context: context,
                      builder: (dialogContext) => BlocProvider.value(
                        value: locate<EmailContactImportCubit>(),
                        child: const EmailContactImportDialog(),
                      ),
                    );
                  },
          ),
        );
      },
    );
  }
}

class EmailContactImportActionButton extends StatelessWidget {
  const EmailContactImportActionButton({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final locate = context.read;
    return BlocSelector<EmailContactImportCubit, EmailContactImportState, bool>(
      selector: (state) => state is EmailContactImportInProgress,
      builder: (context, loading) {
        return Padding(
          padding:
              padding ??
              EdgeInsets.symmetric(horizontal: spacing.l, vertical: spacing.xs),
          child: AxiListButton(
            leading: const Icon(LucideIcons.userRoundPlus),
            disabledReason: context.contactOfflineReason,
            onPressed: loading || !context.canEditSynced
                ? null
                : () {
                    locate<EmailContactImportCubit>().reset();
                    showFadeScaleDialog(
                      context: context,
                      builder: (dialogContext) => BlocProvider.value(
                        value: locate<EmailContactImportCubit>(),
                        child: const EmailContactImportDialog(),
                      ),
                    );
                  },
            child: Text(context.l10n.emailContactsImportTitle),
          ),
        );
      },
    );
  }
}

class EmailContactImportDialog extends StatefulWidget {
  const EmailContactImportDialog({super.key});

  @override
  State<EmailContactImportDialog> createState() =>
      _EmailContactImportDialogState();
}

class _EmailContactImportDialogState extends State<EmailContactImportDialog> {
  EmailContactImportFormat _format = EmailContactImportFormat.gmail;
  File? _selectedFile;
  String? _selectedFileName;
  Future<void>? _filePicker;
  String? _fileError;
  final ValueNotifier<String> _progress = ValueNotifier('');
  VoidCallback? _dismissProgress;

  @override
  void dispose() {
    _dismissProgress?.call();
    _progress.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_filePicker != null) return;
    final picker = _selectFile();
    setState(() {
      _filePicker = picker;
      _fileError = null;
    });
    try {
      await picker;
    } finally {
      if (mounted) setState(() => _filePicker = null);
    }
  }

  Future<void> _selectFile() async {
    final FilePickerResult? pickerResult;
    try {
      pickerResult = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: _format.allowedExtensions,
      );
    } on PlatformException {
      if (!mounted) {
        return;
      }
      _showFileAccessError();
      return;
    }
    if (!mounted || pickerResult == null || pickerResult.files.isEmpty) {
      return;
    }
    final path = pickerResult.files.single.path;
    if (path == null) {
      _showFileAccessError();
      return;
    }
    setState(() {
      _selectedFile = File(path);
      _selectedFileName = p.basename(path);
      _fileError = null;
    });
  }

  void _showFileAccessError() {
    setState(
      () => _fileError = context.l10n.emailContactsImportFileAccessError,
    );
  }

  Future<void> _startImport() async {
    final file = _selectedFile;
    if (file == null) {
      return;
    }
    await context.read<EmailContactImportCubit>().importContacts(
      file: file,
      format: _format,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    return BlocConsumer<EmailContactImportCubit, EmailContactImportState>(
      listener: (context, state) {
        if (state is EmailContactImportInProgress) {
          _progress.value =
              '${_format.allowedExtensions.first.toUpperCase()} · '
              '${state.stage.label(context.l10n)}'
              '${state.total == null ? '' : ' ${state.completed}/${state.total}'}';
          _dismissProgress ??= showTransferProgressNotice(context, _progress);
        } else {
          _dismissProgress?.call();
          _dismissProgress = null;
        }
        final showToast = ShadToaster.maybeOf(context)?.show;
        if (state is EmailContactImportSuccess) {
          final summary = state.summary;
          if (summary.hasImported) {
            showToast?.call(
              FeedbackToast.success(message: _successMessage(l10n, summary)),
            );
            if (ModalRoute.of(context)?.isCurrent == true) {
              context.pop();
            }
            return;
          }
          showToast?.call(
            FeedbackToast.info(
              message: l10n.emailContactsImportNoValidContacts,
            ),
          );
        }
      },
      builder: (context, state) {
        final bool loading = state is EmailContactImportInProgress;
        final bool busy = loading || _filePicker != null;
        final bool importEnabled = _selectedFile != null && !busy;
        final String fileLabel =
            _selectedFileName ?? l10n.emailContactsImportNoFile;
        final TextStyle fileStyle = _selectedFileName == null
            ? context.textTheme.muted
            : context.textTheme.small;
        final TextStyle selectTextStyle = context.designMode.isRefined
            ? context.textTheme.fieldInput
            : context.textTheme.small;
        final EmailContactImportFailureReason? failureReason =
            state is EmailContactImportFailure ? state.reason : null;
        return AxiInputDialog(
          disabledReason: context.contactOfflineReason,
          title: Text(l10n.emailContactsImportTitle),
          loading: loading,
          canPop: !busy,
          callbackText: l10n.emailContactsImportAction,
          callback: importEnabled ? _startImport : null,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.emailContactsImportSubtitle,
                style: context.textTheme.muted,
              ),
              SizedBox(height: spacing.m),
              Text(
                l10n.emailContactsImportFormatLabel,
                style: context.designMode.isRefined
                    ? context.textTheme.fieldLabel
                    : context.textTheme.small,
              ),
              SizedBox(height: spacing.s),
              AxiDropdown<EmailContactImportFormat>(
                buttonSize: context.designMode.isRefined
                    ? AxiButtonSize.regular
                    : AxiButtonSize.sm,
                semanticLabel: l10n.emailContactsImportFormatLabel,
                value: _format,
                widthBehavior: AxiButtonWidth.expand,
                onChanged: busy
                    ? null
                    : (value) {
                        setState(() {
                          _format = value;
                          _selectedFile = null;
                          _selectedFileName = null;
                          _fileError = null;
                        });
                        context.read<EmailContactImportCubit>().reset();
                      },
                options: EmailContactImportFormat.values
                    .map(
                      (format) => AxiDropdownOption<EmailContactImportFormat>(
                        value: format,
                        label: format.label(l10n),
                        child: Text(format.label(l10n), style: selectTextStyle),
                      ),
                    )
                    .toList(),
                selectedBuilder: (context, format) =>
                    Text(format.label(l10n), style: selectTextStyle),
              ),
              SizedBox(height: spacing.m),
              Text(
                l10n.emailContactsImportFileLabel,
                style: context.designMode.isRefined
                    ? context.textTheme.fieldLabel
                    : context.textTheme.small,
              ),
              SizedBox(height: spacing.s),
              Wrap(
                spacing: spacing.s,
                runSpacing: spacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      fileLabel,
                      style: fileStyle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  AxiButton.outline(
                    onPressed: busy ? null : _pickFile,
                    child: Text(l10n.emailContactsImportChooseFile),
                  ),
                ],
              ),
              if (_fileError != null || failureReason != null) ...[
                SizedBox(height: spacing.m),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _fileError ?? _failureMessage(l10n, failureReason!),
                    style: context.designMode.isRefined
                        ? context.textTheme.error
                        : context.textTheme.small,
                  ),
                ),
              ],
              if (state is EmailContactImportSuccess &&
                  !state.summary.hasImported)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.emailContactsImportNoValidContacts,
                    style: context.textTheme.small,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

extension EmailContactImportFormatLabel on EmailContactImportFormat {
  String label(AppLocalizations l10n) {
    switch (this) {
      case EmailContactImportFormat.gmail:
        return l10n.emailContactsImportFormatGmail;
      case EmailContactImportFormat.outlook:
        return l10n.emailContactsImportFormatOutlook;
      case EmailContactImportFormat.yahoo:
        return l10n.emailContactsImportFormatYahoo;
      case EmailContactImportFormat.genericCsv:
        return l10n.emailContactsImportFormatGenericCsv;
      case EmailContactImportFormat.vcard:
        return l10n.emailContactsImportFormatVcard;
    }
  }
}

String _failureMessage(
  AppLocalizations l10n,
  EmailContactImportFailureReason reason,
) {
  switch (reason) {
    case EmailContactImportFailureReason.noEmailAccount:
      return l10n.emailContactsImportAccountRequired;
    case EmailContactImportFailureReason.emptyFile:
      return l10n.emailContactsImportEmptyFile;
    case EmailContactImportFailureReason.readFailure:
      return l10n.emailContactsImportReadFailure;
    case EmailContactImportFailureReason.fileTooLarge:
      return l10n.emailContactsImportFileTooLarge;
    case EmailContactImportFailureReason.unsupportedFileType:
      return l10n.emailContactsImportUnsupportedFile;
    case EmailContactImportFailureReason.noContacts:
      return l10n.emailContactsImportNoContacts;
    case EmailContactImportFailureReason.tooManyContacts:
      return l10n.emailContactsImportTooManyContacts;
    case EmailContactImportFailureReason.importFailed:
      return l10n.emailContactsImportFailed;
  }
}

String _successMessage(
  AppLocalizations l10n,
  EmailContactImportSummary summary,
) {
  return l10n.emailContactsImportSuccess(
    summary.imported,
    summary.duplicates,
    summary.invalid,
    summary.failed,
  );
}
