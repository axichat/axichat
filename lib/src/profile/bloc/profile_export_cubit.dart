// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/profile/utils/contact_exporter.dart';
import 'package:axichat/src/chats/utils/email_eml_exporter.dart';
import 'package:axichat/src/chats/utils/message_exporter.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

part 'profile_export_state.dart';

enum ProfileExportKind {
  xmppMessages,
  xmppContacts,
  emailMessages,
  emailContacts;

  String get fileLabel => switch (this) {
    xmppMessages => 'xmpp-messages',
    xmppContacts => 'xmpp-contacts',
    emailMessages => 'emails',
    emailContacts => 'email-contacts',
  };
}

enum ProfileExportOutcome { success, empty, incomplete, failure }

extension ProfileExportOutcomeChecks on ProfileExportOutcome {
  bool get isSuccess => this == ProfileExportOutcome.success;

  bool get isEmpty => this == ProfileExportOutcome.empty;

  bool get isIncomplete => this == ProfileExportOutcome.incomplete;

  bool get isFailure => this == ProfileExportOutcome.failure;
}

class ProfileExportResult {
  const ProfileExportResult._({
    required this.kind,
    required this.outcome,
    this.file,
    this.itemCount = 0,
    this.warnings = const <String>[],
  });

  const ProfileExportResult.success({
    required ProfileExportKind kind,
    required File file,
    required int itemCount,
  }) : this._(
         kind: kind,
         outcome: ProfileExportOutcome.success,
         file: file,
         itemCount: itemCount,
       );

  const ProfileExportResult.empty({required ProfileExportKind kind})
    : this._(kind: kind, outcome: ProfileExportOutcome.empty, itemCount: 0);

  const ProfileExportResult.incomplete({
    required ProfileExportKind kind,
    File? file,
    int itemCount = 0,
    List<String> warnings = const <String>[],
  }) : this._(
         kind: kind,
         outcome: ProfileExportOutcome.incomplete,
         file: file,
         itemCount: itemCount,
         warnings: warnings,
       );

  const ProfileExportResult.failure({required ProfileExportKind kind})
    : this._(kind: kind, outcome: ProfileExportOutcome.failure, itemCount: 0);

  final ProfileExportKind kind;
  final ProfileExportOutcome outcome;
  final File? file;
  final int itemCount;
  final List<String> warnings;

  bool get hasFile => file != null;
}

class ProfileExportCubit extends Cubit<ProfileExportState> {
  ProfileExportCubit({
    required XmppService xmppService,
    EmailService? emailService,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       super(const ProfileExportState());

  final XmppService _xmppService;
  final EmailService? _emailService;
  Future<void>? _exportCompletion;

  @override
  Future<void> close() async {
    await _exportCompletion;
    return super.close();
  }

  Future<ProfileExportResult> exportXmppMessages({
    void Function(ExportStage, int?, int?)? onProgress,
  }) => _runExport(
    kind: ProfileExportKind.xmppMessages,
    operation: () async {
      onProgress?.call(ExportStage.reading, null, null);
      return _exportXmppMessageTranscript(onProgress);
    },
  );

  Future<ProfileExportResult> exportEmailMessages({
    void Function(ExportStage, int?, int?)? onProgress,
  }) async {
    if (_emailService == null) {
      return const ProfileExportResult.failure(
        kind: ProfileExportKind.emailMessages,
      );
    }
    return _runExport(
      kind: ProfileExportKind.emailMessages,
      operation: () => _exportEmailEmlMessages(onProgress),
    );
  }

  Future<ProfileExportResult> exportXmppContacts(
    ContactExportFormat format,
    ContactExportLabels labels, {
    void Function(ExportStage, int?, int?)? onProgress,
  }) => _runExport(
    kind: ProfileExportKind.xmppContacts,
    operation: () => _exportXmppContacts(format, labels, onProgress),
  );

  Future<ProfileExportResult> exportEmailContacts(
    ContactExportFormat format,
    ContactExportLabels labels, {
    void Function(ExportStage, int?, int?)? onProgress,
  }) => _runExport(
    kind: ProfileExportKind.emailContacts,
    operation: () => _exportEmailContacts(format, labels, onProgress),
  );

  Future<ProfileExportResult> _runExport({
    required ProfileExportKind kind,
    required Future<ProfileExportResult> Function() operation,
  }) async {
    if (_exportCompletion != null) {
      return ProfileExportResult.failure(kind: kind);
    }
    final completion = Completer<void>();
    _exportCompletion = completion.future;
    emit(
      state.copyWith(
        status: RequestStatus.loading,
        activeKind: kind,
        completedItems: 0,
        totalItems: 0,
      ),
    );
    try {
      return await operation();
    } on EmailEmlExportEmptyException {
      return ProfileExportResult.empty(kind: kind);
    } on EmailEmlExportIncompleteException catch (error) {
      return ProfileExportResult.incomplete(
        kind: kind,
        warnings: error.warnings,
      );
    } on FileSystemException {
      return ProfileExportResult.failure(kind: kind);
    } on MissingPlatformDirectoryException {
      return ProfileExportResult.failure(kind: kind);
    } on PlatformException {
      return ProfileExportResult.failure(kind: kind);
    } on XmppException {
      return ProfileExportResult.failure(kind: kind);
    } on TimeoutException {
      return ProfileExportResult.failure(kind: kind);
    } finally {
      emit(
        state.copyWith(
          status: RequestStatus.none,
          clearActiveKind: true,
          clearProgress: true,
        ),
      );
      _exportCompletion = null;
      completion.complete();
    }
  }

  Future<ProfileExportResult> _exportXmppMessageTranscript(
    void Function(ExportStage, int?, int?)? onProgress,
  ) async {
    final result = await MessageExporter(
      xmppService: _xmppService,
      onProgress: onProgress,
    ).exportAllXmppMessages();
    return _profileResultFromMessageExport(
      kind: ProfileExportKind.xmppMessages,
      result: result,
    );
  }

  Future<ProfileExportResult> _exportEmailEmlMessages(
    void Function(ExportStage, int?, int?)? onProgress,
  ) async {
    onProgress?.call(ExportStage.reading, null, null);
    final result = await MessageExporter(
      xmppService: _xmppService,
      emailService: _emailService,
      onEmailProgress: (progress) {
        _updateEmailExportProgress(progress);
        onProgress?.call(
          progress.stage,
          progress.completedItems,
          progress.totalItems,
        );
      },
    ).exportAllEmailMessages();
    return _profileResultFromMessageExport(
      kind: ProfileExportKind.emailMessages,
      result: result,
    );
  }

  ProfileExportResult _profileResultFromMessageExport({
    required ProfileExportKind kind,
    required MessageExportResult result,
  }) {
    return switch (result.outcome) {
      MessageExportOutcome.success => ProfileExportResult.success(
        kind: kind,
        file: result.file!,
        itemCount: result.itemCount,
      ),
      MessageExportOutcome.empty => ProfileExportResult.empty(kind: kind),
      MessageExportOutcome.incomplete => ProfileExportResult.incomplete(
        kind: kind,
        file: result.file,
        itemCount: result.itemCount,
        warnings: result.warnings,
      ),
      MessageExportOutcome.failure => ProfileExportResult.failure(kind: kind),
    };
  }

  void _updateEmailExportProgress(EmailEmlExportProgress progress) {
    if (!state.isBusy || state.activeKind != ProfileExportKind.emailMessages) {
      return;
    }
    emit(
      state.copyWith(
        completedItems: progress.completedItems,
        totalItems: progress.totalItems,
      ),
    );
  }

  Future<ProfileExportResult> _exportXmppContacts(
    ContactExportFormat format,
    ContactExportLabels labels,
    void Function(ExportStage, int?, int?)? onProgress,
  ) => _exportContacts(
    kind: ProfileExportKind.xmppContacts,
    transport: MessageTransport.xmpp,
    format: format,
    labels: labels,
    fileLabel: 'xmpp-contacts',
    onProgress: onProgress,
  );

  Future<ProfileExportResult> _exportEmailContacts(
    ContactExportFormat format,
    ContactExportLabels labels,
    void Function(ExportStage, int?, int?)? onProgress,
  ) => _exportContacts(
    kind: ProfileExportKind.emailContacts,
    transport: MessageTransport.email,
    format: format,
    labels: labels,
    fileLabel: 'email-contacts',
    onProgress: onProgress,
  );

  Future<ProfileExportResult> _exportContacts({
    required ProfileExportKind kind,
    required MessageTransport transport,
    required ContactExportFormat format,
    required ContactExportLabels labels,
    required String fileLabel,
    void Function(ExportStage, int?, int?)? onProgress,
  }) async {
    onProgress?.call(ExportStage.reading, null, null);
    final directory = await _xmppService.loadContactDirectorySnapshot();
    final contacts = _sortedContacts(
      directory
          .where(
            (entry) => transport.isXmpp
                ? entry.hasXmppRoster && entry.linkedAccountJid == null
                : entry.hasEmailContact,
          )
          .map(
            (entry) => ContactExportEntry(
              address: entry.address.trim(),
              displayName: entry.preferredDisplayName(transport),
              transport: transport,
            ),
          )
          .where((entry) => entry.address.isNotEmpty)
          .toList(growable: false),
    );
    if (contacts.isEmpty) {
      return ProfileExportResult.empty(kind: kind);
    }
    onProgress?.call(ExportStage.encoding, null, null);
    final file = await ContactExporter.exportContacts(
      contacts: contacts,
      format: format,
      fileLabel: fileLabel,
      labels: labels,
      onProgress: (completed, total) =>
          onProgress?.call(ExportStage.encoding, completed, total),
    );
    return ProfileExportResult.success(
      kind: kind,
      file: file,
      itemCount: contacts.length,
    );
  }

  List<ContactExportEntry> _sortedContacts(List<ContactExportEntry> contacts) =>
      contacts.toList()..sort((a, b) {
        final aKey = (a.displayName?.isNotEmpty == true)
            ? a.displayName!.toLowerCase()
            : a.address.toLowerCase();
        final bKey = (b.displayName?.isNotEmpty == true)
            ? b.displayName!.toLowerCase()
            : b.address.toLowerCase();
        return aKey.compareTo(bKey);
      });
}
