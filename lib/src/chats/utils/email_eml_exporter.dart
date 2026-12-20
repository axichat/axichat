// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import 'package:archive/archive_io.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/chats/utils/export_tools.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/storage/database.dart' show MessageAttachmentData;
import 'package:axichat/src/storage/models.dart';
import 'package:path/path.dart' as p;

const String emailEmlExportTempDirectoryName = 'email_exports';
const int _messageAttachmentLookupBatchSize = 900;
const int _emailContentResolutionConcurrency = 6;

typedef EmailEmlExportProgressCallback =
    void Function(EmailEmlExportProgress progress);
typedef EmailEmlHistoryPageLoader =
    Future<List<Message>> Function({
      required String jid,
      required int offset,
      required int limit,
    });
typedef EmailEmlPagePreparer =
    Future<List<Message>> Function({
      required Chat chat,
      required List<Message> messages,
    });
typedef EmailEmlRfcGroupLoader =
    Future<List<Message>> Function(Message message);

class EmailEmlContent {
  const EmailEmlContent({
    this.mimeHeaders,
    this.rfc822PlainText,
    this.rfc822HtmlBody,
    this.fullHtml,
    this.bodyUnavailable = false,
    this.warning,
  });

  final String? mimeHeaders;
  final String? rfc822PlainText;
  final String? rfc822HtmlBody;
  final String? fullHtml;
  final bool bodyUnavailable;
  final String? warning;
}

class EmailEmlExportResult {
  const EmailEmlExportResult({
    required this.file,
    required this.messageCount,
    this.warnings = const <String>[],
  });

  final File file;
  final int messageCount;
  final List<String> warnings;
}

class EmailEmlExportProgress {
  const EmailEmlExportProgress({
    required this.completedItems,
    required this.totalItems,
    this.stage = ExportStage.preparing,
  });

  final int completedItems;
  final int totalItems;
  final ExportStage stage;
}

class EmailEmlExporter {
  const EmailEmlExporter._();

  static Future<EmailEmlExportResult> exportMessages({
    required List<Chat> chats,
    required Future<List<Message>> Function(String jid) loadHistory,
    required Future<Map<String, List<MessageAttachmentData>>> Function(
      Iterable<String> messageIds, {
      required String chatId,
    })
    loadMessageAttachmentsForMessages,
    required Future<List<MessageAttachmentData>> Function(
      String transportGroupId, {
      required String chatId,
    })
    loadMessageAttachmentsForGroup,
    required Future<List<FileMetadataData>> Function(Iterable<String> ids)
    loadFileMetadataByIds,
    required Future<EmailEmlContent> Function(Message message) loadEmailContent,
    Future<int> Function(String jid)? countHistory,
    EmailEmlHistoryPageLoader? loadHistoryPage,
    EmailEmlPagePreparer? prepareEmailContentPage,
    EmailEmlRfcGroupLoader? loadRfcEmailGroup,
    EmailEmlExportProgressCallback? onProgress,
    int contentResolutionConcurrency = _emailContentResolutionConcurrency,
  }) async {
    final directory = await appOwnedTemporaryDirectory(
      emailEmlExportTempDirectoryName,
    );
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final timestamp = const Uuid().v4();
    final zipFile = File(p.join(directory.path, 'emails-$timestamp.zip'));
    final temporaryFiles = <File>[];
    final zipEncoder = ZipFileEncoder();
    var zipOpen = false;
    var encoded = false;
    var exportedMessages = 0;
    var completedItems = 0;
    var encodedItems = 0;
    final warnings = <String>[];

    try {
      final totalItems = await _countEmailExportItems(
        chats: chats,
        loadHistory: loadHistory,
        countHistory: countHistory,
        loadHistoryPage: loadHistoryPage,
        loadRfcEmailGroup: loadRfcEmailGroup,
      );
      if (totalItems == 0) {
        throw const EmailEmlExportEmptyException();
      }
      zipEncoder.create(zipFile.path);
      zipOpen = true;
      onProgress?.call(
        EmailEmlExportProgress(
          completedItems: completedItems,
          totalItems: totalItems,
        ),
      );

      for (final chat in chats) {
        final renderedMessageIds = <String>{};
        final renderedRfcEmailGroupKeys = <String>{};
        await for (final rawPage in _emailExportMessagePages(
          chat: chat,
          loadHistory: loadHistory,
          countHistory: countHistory,
          loadHistoryPage: loadHistoryPage,
        )) {
          final expandedPage = await _expandedEmailExportMessages(
            chat: chat,
            messages: rawPage,
            loadRfcEmailGroup: loadRfcEmailGroup,
            renderedMessageIds: renderedMessageIds,
            renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
          );
          if (expandedPage.isEmpty) {
            continue;
          }
          onProgress?.call(
            EmailEmlExportProgress(
              completedItems: completedItems,
              totalItems: totalItems,
            ),
          );
          final preparedPage = prepareEmailContentPage == null
              ? expandedPage
              : await prepareEmailContentPage(
                  chat: chat,
                  messages: expandedPage,
                );
          final jobs = await _emailExportJobsForMessages(
            chat: chat,
            messages: preparedPage,
            loadMessageAttachmentsForMessages:
                loadMessageAttachmentsForMessages,
            loadMessageAttachmentsForGroup: loadMessageAttachmentsForGroup,
            loadFileMetadataByIds: loadFileMetadataByIds,
            renderedMessageIds: renderedMessageIds,
            renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
          );
          if (jobs.isEmpty) {
            continue;
          }
          final resolvedJobs = await _resolveEmailExportJobs(
            jobs: jobs,
            contentResolutionConcurrency: contentResolutionConcurrency,
            loadEmailContent: loadEmailContent,
            onResolved: () {
              completedItems++;
              onProgress?.call(
                EmailEmlExportProgress(
                  completedItems: completedItems,
                  totalItems: totalItems,
                ),
              );
            },
          );

          onProgress?.call(
            EmailEmlExportProgress(
              completedItems: encodedItems,
              totalItems: totalItems,
              stage: ExportStage.encoding,
            ),
          );
          for (final resolvedJob in resolvedJobs) {
            warnings.addAll(resolvedJob.warnings);
            final source = resolvedJob.source;
            if (source == null) {
              encodedItems++;
              onProgress?.call(
                EmailEmlExportProgress(
                  completedItems: encodedItems,
                  totalItems: totalItems,
                  stage: ExportStage.encoding,
                ),
              );
              continue;
            }
            final message = source.message;
            final content = source.content;
            final entryName = _emlFilename(message, exportedMessages + 1);
            final emlFile = File(
              p.join(directory.path, '$timestamp-$exportedMessages.eml'),
            );
            temporaryFiles.add(emlFile);
            await _writeEmlFile(
              file: emlFile,
              chat: resolvedJob.job.chat,
              message: message,
              content: content,
              attachments: resolvedJob.job.attachments,
            );
            await zipEncoder.addFile(emlFile, 'messages/$entryName');
            exportedMessages++;
            encodedItems++;
            onProgress?.call(
              EmailEmlExportProgress(
                completedItems: encodedItems,
                totalItems: totalItems,
                stage: ExportStage.encoding,
              ),
            );
          }
        }
      }

      if (exportedMessages == 0) {
        if (warnings.isNotEmpty) {
          throw EmailEmlExportIncompleteException(warnings);
        }
        throw const EmailEmlExportEmptyException();
      }
      if (warnings.isNotEmpty) {
        final warningsFile = File(
          p.join(directory.path, '$timestamp-warnings.txt'),
        );
        temporaryFiles.add(warningsFile);
        await writeExportWarningsFile(
          file: warningsFile,
          header: 'Axichat email export warnings',
          warnings: warnings,
        );
        await zipEncoder.addFile(warningsFile, 'warnings.txt');
      }

      await zipEncoder.close();
      zipOpen = false;
      encoded = true;
      return EmailEmlExportResult(
        file: zipFile,
        messageCount: exportedMessages,
        warnings: warnings,
      );
    } finally {
      if (zipOpen) {
        try {
          await zipEncoder.close();
        } on FileSystemException {
          // Keep the original export error.
        }
      }
      try {
        if (!encoded && await zipFile.exists()) {
          await zipFile.delete();
        }
      } on FileSystemException {
        // Keep the original export error.
      }
      for (final file in temporaryFiles) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
        }
      }
    }
  }
}

Future<int> _countEmailExportItems({
  required List<Chat> chats,
  required Future<List<Message>> Function(String jid) loadHistory,
  required Future<int> Function(String jid)? countHistory,
  required EmailEmlHistoryPageLoader? loadHistoryPage,
  required EmailEmlRfcGroupLoader? loadRfcEmailGroup,
}) async {
  var totalItems = 0;
  for (final chat in chats) {
    final renderedMessageIds = <String>{};
    final renderedRfcEmailGroupKeys = <String>{};
    await for (final rawPage in _emailExportMessagePages(
      chat: chat,
      loadHistory: loadHistory,
      countHistory: countHistory,
      loadHistoryPage: loadHistoryPage,
    )) {
      final expandedPage = await _expandedEmailExportMessages(
        chat: chat,
        messages: rawPage,
        loadRfcEmailGroup: loadRfcEmailGroup,
        renderedMessageIds: renderedMessageIds,
        renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
      );
      if (expandedPage.isEmpty) {
        continue;
      }
      totalItems += _countEmailExportItemsForMessages(
        chat: chat,
        messages: expandedPage,
        renderedMessageIds: renderedMessageIds,
        renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
      );
    }
  }
  return totalItems;
}

Stream<List<Message>> _emailExportMessagePages({
  required Chat chat,
  required Future<List<Message>> Function(String jid) loadHistory,
  required Future<int> Function(String jid)? countHistory,
  required EmailEmlHistoryPageLoader? loadHistoryPage,
}) async* {
  if (loadHistoryPage == null || countHistory == null) {
    yield await loadHistory(chat.chatId);
    return;
  }
  yield* exportHistoryPages(
    jid: chat.chatId,
    countHistory: countHistory,
    loadHistoryPage: loadHistoryPage,
  );
}

Future<List<Message>> _expandedEmailExportMessages({
  required Chat chat,
  required List<Message> messages,
  required EmailEmlRfcGroupLoader? loadRfcEmailGroup,
  required Set<String> renderedMessageIds,
  required Set<String> renderedRfcEmailGroupKeys,
}) async {
  final filtered = _messagesForEmailExport(chat: chat, messages: messages);
  if (filtered.isEmpty) {
    return const [];
  }
  final byMessageId = <String, Message>{};
  for (final message in filtered) {
    if (renderedMessageIds.contains(message.stanzaID)) {
      continue;
    }
    final groupKey = message.emailRfcGroupKey;
    if (groupKey != null && renderedRfcEmailGroupKeys.contains(groupKey)) {
      continue;
    }
    if (groupKey == null || loadRfcEmailGroup == null) {
      byMessageId[message.stanzaID] = message;
      continue;
    }
    List<Message> groupMessages;
    try {
      groupMessages = await loadRfcEmailGroup(message);
    } on Exception {
      groupMessages = [message];
    }
    final exportableGroupMessages = _messagesForEmailExport(
      chat: chat,
      messages: groupMessages,
    );
    var addedGroupMessage = false;
    for (final candidate in exportableGroupMessages) {
      if (candidate.emailRfcGroupKey != groupKey ||
          renderedMessageIds.contains(candidate.stanzaID)) {
        continue;
      }
      byMessageId[candidate.stanzaID] = candidate;
      addedGroupMessage = true;
    }
    if (!addedGroupMessage) {
      byMessageId[message.stanzaID] = message;
    }
  }
  return byMessageId.values.toList(growable: false);
}

Future<List<_EmailExportJob>> _emailExportJobsForMessages({
  required Chat chat,
  required List<Message> messages,
  required Future<Map<String, List<MessageAttachmentData>>> Function(
    Iterable<String> messageIds, {
    required String chatId,
  })
  loadMessageAttachmentsForMessages,
  required Future<List<MessageAttachmentData>> Function(
    String transportGroupId, {
    required String chatId,
  })
  loadMessageAttachmentsForGroup,
  required Future<List<FileMetadataData>> Function(Iterable<String> ids)
  loadFileMetadataByIds,
  required Set<String> renderedMessageIds,
  required Set<String> renderedRfcEmailGroupKeys,
}) async {
  final exportMessages = _messagesForEmailExport(
    chat: chat,
    messages: messages,
  );
  if (exportMessages.isEmpty) {
    return const [];
  }

  final messageIds = exportMessages
      .map((message) => message.stanzaID)
      .whereType<String>()
      .where((id) => id.trim().isNotEmpty)
      .toList(growable: false);
  final attachmentsByMessage = <String, List<MessageAttachmentData>>{};
  for (
    var index = 0;
    index < messageIds.length;
    index += _messageAttachmentLookupBatchSize
  ) {
    final end = index + _messageAttachmentLookupBatchSize < messageIds.length
        ? index + _messageAttachmentLookupBatchSize
        : messageIds.length;
    attachmentsByMessage.addAll(
      await loadMessageAttachmentsForMessages(
        messageIds.sublist(index, end),
        chatId: chat.chatId,
      ),
    );
  }
  final refsByMessageId = <String, List<_EmailAttachmentRef>>{};
  final metadataIds = <String>{};
  final attachmentsByGroup = <String, List<MessageAttachmentData>>{};
  for (final message in exportMessages) {
    var messageAttachments = attachmentsByMessage[message.stanzaID] ?? const [];
    final transportGroupId = messageAttachments.isEmpty
        ? null
        : messageAttachments.first.transportGroupId?.trim();
    if (transportGroupId != null && transportGroupId.isNotEmpty) {
      messageAttachments =
          attachmentsByGroup[transportGroupId] ??
          await loadMessageAttachmentsForGroup(
            transportGroupId,
            chatId: message.chatId,
          );
      attachmentsByGroup[transportGroupId] = messageAttachments;
    }
    final refs = _attachmentRefsForMessage(
      message: message,
      attachments: messageAttachments,
    );
    if (refs.isNotEmpty) {
      refsByMessageId[message.stanzaID] = refs;
      metadataIds.addAll(refs.map((ref) => ref.fileMetadataId));
    }
  }

  final metadataItems = await loadFileMetadataByIds(metadataIds);
  final metadataById = {
    for (final metadata in metadataItems) metadata.id: metadata,
  };
  final exportItems = _emailExportItemsForMessages(
    messages: exportMessages,
    refsByMessageId: refsByMessageId,
    renderedMessageIds: renderedMessageIds,
    renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
  );
  final jobs = <_EmailExportJob>[];
  for (final item in exportItems) {
    final itemWarnings = <String>[];
    final attachments = await _attachmentsForExportItem(
      item: item,
      refsByMessageId: refsByMessageId,
      metadataById: metadataById,
      warnings: itemWarnings,
    );
    jobs.add(
      _EmailExportJob(
        chat: chat,
        item: item,
        attachments: attachments,
        warnings: itemWarnings,
      ),
    );
  }
  return jobs;
}

int _countEmailExportItemsForMessages({
  required Chat chat,
  required List<Message> messages,
  required Set<String> renderedMessageIds,
  required Set<String> renderedRfcEmailGroupKeys,
}) {
  final exportMessages = _messagesForEmailExport(
    chat: chat,
    messages: messages,
  );
  if (exportMessages.isEmpty) {
    return 0;
  }
  return _emailExportItemsForMessages(
    messages: exportMessages,
    refsByMessageId: const <String, List<_EmailAttachmentRef>>{},
    renderedMessageIds: renderedMessageIds,
    renderedRfcEmailGroupKeys: renderedRfcEmailGroupKeys,
  ).length;
}

Future<List<_ResolvedEmailExportJob>> _resolveEmailExportJobs({
  required List<_EmailExportJob> jobs,
  required int contentResolutionConcurrency,
  required Future<EmailEmlContent> Function(Message message) loadEmailContent,
  required void Function() onResolved,
}) async {
  final results = List<_ResolvedEmailExportJob?>.filled(jobs.length, null);
  var nextIndex = 0;
  final workerCount = _boundedWorkerCount(
    requested: contentResolutionConcurrency,
    totalItems: jobs.length,
  );

  Future<void> runWorker() async {
    while (true) {
      final index = nextIndex;
      nextIndex++;
      if (index >= jobs.length) {
        return;
      }
      results[index] = await _resolveEmailExportJob(
        job: jobs[index],
        loadEmailContent: loadEmailContent,
      );
      onResolved();
    }
  }

  await Future.wait(
    List<Future<void>>.generate(workerCount, (_) => runWorker()),
  );
  return results.cast<_ResolvedEmailExportJob>();
}

int _boundedWorkerCount({required int requested, required int totalItems}) {
  if (totalItems <= 0) {
    return 0;
  }
  if (requested <= 1) {
    return 1;
  }
  return requested < totalItems ? requested : totalItems;
}

Future<_ResolvedEmailExportJob> _resolveEmailExportJob({
  required _EmailExportJob job,
  required Future<EmailEmlContent> Function(Message message) loadEmailContent,
}) async {
  final warnings = List<String>.of(job.warnings);
  try {
    final source = await _loadEmailContentForExportItem(
      item: job.item,
      attachments: job.attachments,
      loadEmailContent: loadEmailContent,
      addWarning: (message, warning) {
        warnings.add('${message.stanzaID}: $warning');
      },
    );
    return _ResolvedEmailExportJob(
      job: job,
      source: source,
      warnings: warnings,
    );
  } on Exception {
    warnings.add(
      '${job.item.messages.first.stanzaID}: Full email content could not be exported.',
    );
    return _ResolvedEmailExportJob(job: job, warnings: warnings);
  }
}

class EmailEmlExportEmptyException implements Exception {
  const EmailEmlExportEmptyException();
}

class EmailEmlExportIncompleteException implements Exception {
  EmailEmlExportIncompleteException(Iterable<String> warnings)
    : warnings = List<String>.unmodifiable(warnings);

  final List<String> warnings;

  @override
  String toString() =>
      'EmailEmlExportIncompleteException: ${warnings.join(' ')}';
}

class _EmailAttachmentRef {
  const _EmailAttachmentRef({
    required this.fileMetadataId,
    required this.sortOrder,
  });

  final String fileMetadataId;
  final int sortOrder;
}

class _EmailExportItem {
  const _EmailExportItem({required this.messages});

  final List<Message> messages;
}

class _EmailExportSource {
  const _EmailExportSource({required this.message, required this.content});

  final Message message;
  final EmailEmlContent content;
}

class _EmailExportJob {
  const _EmailExportJob({
    required this.chat,
    required this.item,
    required this.attachments,
    required this.warnings,
  });

  final Chat chat;
  final _EmailExportItem item;
  final List<FileMetadataData> attachments;
  final List<String> warnings;
}

class _ResolvedEmailExportJob {
  const _ResolvedEmailExportJob({
    required this.job,
    this.source,
    this.warnings = const <String>[],
  });

  final _EmailExportJob job;
  final _EmailExportSource? source;
  final List<String> warnings;
}

List<Message> _messagesForEmailExport({
  required Chat chat,
  required List<Message> messages,
}) {
  if (messages.isEmpty) {
    return const [];
  }
  return messages
      .where((message) {
        if (message.pseudoMessageType != null) {
          return false;
        }
        if (message.isEmailBacked) {
          return true;
        }
        return chat.defaultTransport.isEmail;
      })
      .toList(growable: false);
}

List<_EmailExportItem> _emailExportItemsForMessages({
  required List<Message> messages,
  required Map<String, List<_EmailAttachmentRef>> refsByMessageId,
  required Set<String> renderedMessageIds,
  required Set<String> renderedRfcEmailGroupKeys,
}) {
  final rfcEmailGroupsByMessageId = buildRfcEmailGroupsByMessageId(
    messages: messages,
    attachmentsForMessage: (message) =>
        refsByMessageId[message.stanzaID]
            ?.map((ref) => ref.fileMetadataId)
            .toList(growable: false) ??
        const <String>[],
    bodyTextForMessage: (_) => '',
    requireMeaningfulBody: false,
  );
  final items = <_EmailExportItem>[];
  for (final message in messages) {
    if (renderedMessageIds.contains(message.stanzaID)) {
      continue;
    }
    final rfcEmailGroup = rfcEmailGroupsByMessageId[message.stanzaID];
    final rfcEmailGroupKey = message.emailRfcGroupKey;
    if (rfcEmailGroup != null && rfcEmailGroupKey != null) {
      if (!renderedRfcEmailGroupKeys.add(rfcEmailGroupKey)) {
        continue;
      }
      renderedMessageIds.addAll(
        rfcEmailGroup.messages.map((message) => message.stanzaID),
      );
      items.add(_EmailExportItem(messages: rfcEmailGroup.messages));
      continue;
    }
    renderedMessageIds.add(message.stanzaID);
    items.add(_EmailExportItem(messages: [message]));
  }
  return items;
}

List<_EmailAttachmentRef> _attachmentRefsForMessage({
  required Message message,
  required List<MessageAttachmentData> attachments,
}) {
  if (attachments.isEmpty) {
    final fallbackId = message.fileMetadataID?.trim();
    if (fallbackId == null || fallbackId.isEmpty) {
      return const [];
    }
    return <_EmailAttachmentRef>[
      _EmailAttachmentRef(fileMetadataId: fallbackId, sortOrder: 0),
    ];
  }
  final ordered = attachments.toList(growable: false)
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return ordered
      .map(
        (attachment) => _EmailAttachmentRef(
          fileMetadataId: attachment.fileMetadataId,
          sortOrder: attachment.sortOrder,
        ),
      )
      .toList(growable: false);
}

Future<_EmailExportSource?> _loadEmailContentForExportItem({
  required _EmailExportItem item,
  required List<FileMetadataData> attachments,
  required Future<EmailEmlContent> Function(Message message) loadEmailContent,
  required void Function(Message message, String warning) addWarning,
}) async {
  final contentByMessageId = <String, EmailEmlContent>{};
  final warningsAddedForMessageId = <String>{};
  for (final message in item.messages) {
    final content = await loadEmailContent(message);
    contentByMessageId[message.stanzaID] = content;
    final warning = _emailContentWarning(content);
    if (warning != null && warningsAddedForMessageId.add(message.stanzaID)) {
      addWarning(message, warning);
    }
  }
  final groupedBodySource = _groupedBodySource(
    item: item,
    contentByMessageId: contentByMessageId,
  );
  if (groupedBodySource != null &&
      _hasCompleteEmailContentForExportItem(
        item: item,
        message: groupedBodySource.message,
        content: groupedBodySource.content,
        contentByMessageId: contentByMessageId,
        attachments: attachments,
      ) &&
      _hasExportableEmlContent(
        groupedBodySource.message,
        groupedBodySource.content,
        attachments,
      )) {
    return groupedBodySource;
  }
  for (final preferBody in const [true, false]) {
    for (final message in item.messages) {
      final content =
          contentByMessageId[message.stanzaID] ?? const EmailEmlContent();
      final hasResolvedBody = _hasResolvedBodyContent(message, content);
      if (preferBody != hasResolvedBody) {
        continue;
      }
      if (!_hasCompleteEmailContentForExportItem(
        item: item,
        message: message,
        content: content,
        contentByMessageId: contentByMessageId,
        attachments: attachments,
      )) {
        continue;
      }
      if (!_hasExportableEmlContent(message, content, attachments)) {
        continue;
      }
      return _EmailExportSource(message: message, content: content);
    }
  }

  for (final message in item.messages) {
    final content =
        contentByMessageId[message.stanzaID] ?? const EmailEmlContent();
    final warning = _emailContentWarning(content);
    if (warning != null && warningsAddedForMessageId.add(message.stanzaID)) {
      addWarning(message, warning);
    }
  }
  final warningMessage = item.messages.first;
  if (!item.messages.any((message) {
    final content =
        contentByMessageId[message.stanzaID] ?? const EmailEmlContent();
    return _hasCompleteEmailContentForExportItem(
      item: item,
      message: message,
      content: content,
      contentByMessageId: contentByMessageId,
      attachments: attachments,
    );
  })) {
    addWarning(warningMessage, 'Full email content was not available.');
  }
  if (!item.messages.any((message) {
    final content =
        contentByMessageId[message.stanzaID] ?? const EmailEmlContent();
    return _hasExportableEmlContent(message, content, attachments);
  })) {
    addWarning(warningMessage, 'Email has no exportable content.');
  }
  return null;
}

_EmailExportSource? _groupedBodySource({
  required _EmailExportItem item,
  required Map<String, EmailEmlContent> contentByMessageId,
}) {
  if (item.messages.length < 2) {
    return null;
  }
  final bodyParts = <({Message message, EmailEmlContent content})>[];
  for (final message in item.messages) {
    final content =
        contentByMessageId[message.stanzaID] ?? const EmailEmlContent();
    if (_hasResolvedBodyContent(message, content)) {
      bodyParts.add((message: message, content: content));
    }
  }
  if (bodyParts.isEmpty) {
    return null;
  }
  final primary = bodyParts.first;
  if (bodyParts.length == 1) {
    return _EmailExportSource(
      message: primary.message,
      content: primary.content,
    );
  }
  final plainTextParts = <String>[];
  final htmlParts = <String>[];
  final seenPlainText = <String>{};
  final seenHtml = <String>{};
  for (final part in bodyParts) {
    final plainText = _resolvedPlainText(part.message, part.content);
    if (_hasValue(plainText) &&
        seenPlainText.add(_canonicalExportBodyText(plainText!))) {
      plainTextParts.add(plainText);
    }
    final htmlBody = _resolvedHtmlBody(part.message, part.content);
    if (_hasValue(htmlBody) &&
        seenHtml.add(_canonicalExportBodyText(htmlBody!))) {
      htmlParts.add(htmlBody);
    }
  }
  return _EmailExportSource(
    message: primary.message,
    content: EmailEmlContent(
      mimeHeaders: primary.content.mimeHeaders,
      rfc822PlainText: plainTextParts.isEmpty
          ? primary.content.rfc822PlainText
          : plainTextParts.join('\n\n'),
      rfc822HtmlBody: htmlParts.isEmpty
          ? primary.content.rfc822HtmlBody
          : htmlParts.join('\n<br><br>\n'),
      fullHtml: htmlParts.isEmpty ? primary.content.fullHtml : null,
      bodyUnavailable: primary.content.bodyUnavailable,
      warning: primary.content.warning,
    ),
  );
}

String _canonicalExportBodyText(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ');

String? _emailContentWarning(EmailEmlContent content) {
  final warning = content.warning?.trim();
  return warning == null || warning.isEmpty ? null : warning;
}

bool _hasCompleteEmailContentForExportItem({
  required _EmailExportItem item,
  required Message message,
  required EmailEmlContent content,
  required Map<String, EmailEmlContent> contentByMessageId,
  required List<FileMetadataData> attachments,
}) {
  if (!_hasCompleteEmailContent(message, content, attachments)) {
    return false;
  }
  if (item.messages.length == 1 || _hasResolvedBodyContent(message, content)) {
    return true;
  }
  return item.messages.every((candidate) {
    if (!candidate.isEmailBacked) {
      return true;
    }
    final candidateContent =
        contentByMessageId[candidate.stanzaID] ?? const EmailEmlContent();
    return _hasResolvedBodyContent(candidate, candidateContent) ||
        candidate.rfc822BodyContentUnavailable ||
        candidateContent.bodyUnavailable;
  });
}

Future<List<FileMetadataData>> _attachmentsForExportItem({
  required _EmailExportItem item,
  required Map<String, List<_EmailAttachmentRef>> refsByMessageId,
  required Map<String, FileMetadataData> metadataById,
  required List<String> warnings,
}) async {
  final attachments = <FileMetadataData>[];
  final seenMetadataIds = <String>{};
  for (final message in item.messages) {
    for (final ref
        in refsByMessageId[message.stanzaID] ?? const <_EmailAttachmentRef>[]) {
      if (!seenMetadataIds.add(ref.fileMetadataId)) {
        continue;
      }
      final metadata = metadataById[ref.fileMetadataId];
      if (metadata == null) {
        warnings.add('Missing attachment metadata ${ref.fileMetadataId}.');
        continue;
      }
      final path = metadata.path?.trim();
      if (path == null || path.isEmpty || !await File(path).exists()) {
        warnings.add(
          'Attachment ${metadata.id} file is not available locally.',
        );
        continue;
      }
      attachments.add(metadata);
    }
  }
  return attachments;
}

Future<void> _writeEmlFile({
  required File file,
  required Chat chat,
  required Message message,
  required EmailEmlContent content,
  required List<FileMetadataData> attachments,
}) async {
  final sink = file.openWrite();
  try {
    final plainText = _resolvedPlainText(message, content);
    final htmlBody = _resolvedHtmlBody(message, content);
    final hasPlain = _hasValue(plainText);
    final hasHtml = _hasValue(htmlBody);
    final hasAttachments = attachments.isNotEmpty;
    final mixedBoundary = _mimeBoundary('mixed', message.stanzaID);
    final alternativeBoundary = _mimeBoundary('alternative', message.stanzaID);

    _writeHeader(
      sink,
      'From',
      _resolvedAddressHeader(
        rawHeaders: content.mimeHeaders,
        headerName: 'from',
        address: message.senderJid,
      ),
    );
    _writeHeader(
      sink,
      'To',
      _resolvedAddressHeader(
        rawHeaders: content.mimeHeaders,
        headerName: 'to',
        address: _recipientAddress(chat, message),
      ),
    );
    _writeOptionalHeader(sink, 'Cc', _headerFromRaw(content.mimeHeaders, 'cc'));
    _writeHeader(sink, 'Subject', _subjectHeader(message, content.mimeHeaders));
    _writeHeader(
      sink,
      'Date',
      _headerFromRaw(content.mimeHeaders, 'date') ??
          _formatRfc822Date(message.timestamp ?? DateTime.now().toUtc()),
    );
    _writeOptionalHeader(
      sink,
      'Message-ID',
      _messageIdHeader(message, content.mimeHeaders),
    );
    _writeLine(sink, 'MIME-Version: 1.0');

    if (hasAttachments) {
      _writeLine(
        sink,
        'Content-Type: multipart/mixed; boundary="$mixedBoundary"',
      );
      _writeBlankLine(sink);
      await _writeBodyPart(
        sink,
        plainText: plainText,
        htmlBody: htmlBody,
        hasPlain: hasPlain,
        hasHtml: hasHtml,
        parentBoundary: mixedBoundary,
        alternativeBoundary: alternativeBoundary,
      );
      for (final attachment in attachments) {
        await _writeAttachmentPart(sink, mixedBoundary, attachment);
      }
      _writeLine(sink, '--$mixedBoundary--');
      return;
    }

    if (hasPlain && hasHtml) {
      _writeLine(
        sink,
        'Content-Type: multipart/alternative; boundary="$alternativeBoundary"',
      );
      _writeBlankLine(sink);
      _writeTextPart(
        sink,
        boundary: alternativeBoundary,
        mimeType: 'text/plain',
        content: plainText!,
      );
      _writeTextPart(
        sink,
        boundary: alternativeBoundary,
        mimeType: 'text/html',
        content: htmlBody!,
      );
      _writeLine(sink, '--$alternativeBoundary--');
      return;
    }

    _writeSingleBody(sink, plainText: plainText, htmlBody: htmlBody);
  } finally {
    await sink.flush();
    await sink.close();
  }
}

Future<void> _writeBodyPart(
  IOSink sink, {
  required String? plainText,
  required String? htmlBody,
  required bool hasPlain,
  required bool hasHtml,
  required String parentBoundary,
  required String alternativeBoundary,
}) async {
  _writeLine(sink, '--$parentBoundary');
  if (hasPlain && hasHtml) {
    _writeLine(
      sink,
      'Content-Type: multipart/alternative; boundary="$alternativeBoundary"',
    );
    _writeBlankLine(sink);
    _writeTextPart(
      sink,
      boundary: alternativeBoundary,
      mimeType: 'text/plain',
      content: plainText!,
    );
    _writeTextPart(
      sink,
      boundary: alternativeBoundary,
      mimeType: 'text/html',
      content: htmlBody!,
    );
    _writeLine(sink, '--$alternativeBoundary--');
    return;
  }
  _writeSingleBody(sink, plainText: plainText, htmlBody: htmlBody);
}

void _writeSingleBody(
  IOSink sink, {
  required String? plainText,
  required String? htmlBody,
}) {
  final body = _hasValue(htmlBody) ? htmlBody! : plainText ?? '';
  final mimeType = _hasValue(htmlBody) ? 'text/html' : 'text/plain';
  _writeLine(sink, 'Content-Type: $mimeType; charset=utf-8');
  _writeLine(sink, 'Content-Transfer-Encoding: base64');
  _writeBlankLine(sink);
  _writeBase64String(sink, body);
}

void _writeTextPart(
  IOSink sink, {
  required String boundary,
  required String mimeType,
  required String content,
}) {
  _writeLine(sink, '--$boundary');
  _writeLine(sink, 'Content-Type: $mimeType; charset=utf-8');
  _writeLine(sink, 'Content-Transfer-Encoding: base64');
  _writeBlankLine(sink);
  _writeBase64String(sink, content);
}

Future<void> _writeAttachmentPart(
  IOSink sink,
  String boundary,
  FileMetadataData metadata,
) async {
  final filename = sanitizeEmailAttachmentFilename(
    metadata.filename,
    fallbackPath: metadata.path,
  );
  final mimeType =
      sanitizeEmailMimeType(metadata.mimeType) ?? 'application/octet-stream';
  final path = metadata.path?.trim();
  if (path == null || path.isEmpty) {
    throw StateError('Attachment ${metadata.id} has no local path.');
  }
  _writeLine(sink, '--$boundary');
  _writeLine(
    sink,
    'Content-Type: $mimeType; name="${_quotedHeaderParam(filename)}"',
  );
  _writeLine(
    sink,
    'Content-Disposition: attachment; filename="${_quotedHeaderParam(filename)}"',
  );
  _writeLine(sink, 'Content-Transfer-Encoding: base64');
  _writeBlankLine(sink);
  await _writeBase64File(sink, File(path));
}

void _writeHeader(IOSink sink, String name, String value) {
  _writeLine(sink, '$name: $value');
}

void _writeOptionalHeader(IOSink sink, String name, String? value) {
  if (value == null || value.trim().isEmpty) {
    return;
  }
  _writeHeader(sink, name, value);
}

void _writeLine(IOSink sink, String line) {
  sink.add(utf8.encode('$line\r\n'));
}

void _writeBlankLine(IOSink sink) {
  _writeLine(sink, '');
}

void _writeBase64String(IOSink sink, String value) {
  _writeWrappedBase64(sink, base64.encode(utf8.encode(value)));
}

Future<void> _writeBase64File(IOSink sink, File file) async {
  var pending = '';
  await for (final chunk in base64.encoder.bind(file.openRead())) {
    pending += chunk;
    while (pending.length >= 76) {
      _writeLine(sink, pending.substring(0, 76));
      pending = pending.substring(76);
    }
  }
  if (pending.isNotEmpty) {
    _writeLine(sink, pending);
  }
}

void _writeWrappedBase64(IOSink sink, String value) {
  for (var index = 0; index < value.length; index += 76) {
    final end = index + 76 > value.length ? value.length : index + 76;
    _writeLine(sink, value.substring(index, end));
  }
}

String? _resolvedPlainText(Message message, EmailEmlContent content) {
  if (_hasValue(content.rfc822PlainText)) {
    return content.rfc822PlainText;
  }
  if (_canUseStoredBodyForEml(message) && _hasValue(message.body)) {
    return message.body;
  }
  return null;
}

String? _resolvedHtmlBody(Message message, EmailEmlContent content) {
  if (_hasValue(content.rfc822HtmlBody)) {
    return content.rfc822HtmlBody;
  }
  if (_hasValue(content.fullHtml)) {
    return content.fullHtml;
  }
  if (_canUseStoredBodyForEml(message) && _hasValue(message.htmlBody)) {
    return message.htmlBody;
  }
  return null;
}

bool _canUseStoredBodyForEml(Message message) {
  if (!message.isEmailBacked) {
    return true;
  }
  final deltaMsgId = message.deltaMsgId;
  return message.hasRfc822BodyContent || deltaMsgId == null || deltaMsgId <= 0;
}

bool _hasResolvedBodyContent(Message message, EmailEmlContent content) {
  return _hasValue(_resolvedPlainText(message, content)) ||
      _hasValue(_resolvedHtmlBody(message, content));
}

bool _hasCompleteEmailContent(
  Message message,
  EmailEmlContent content,
  List<FileMetadataData> attachments,
) {
  if (!message.isEmailBacked) {
    return true;
  }
  if (_hasValue(content.rfc822PlainText) || _hasValue(content.rfc822HtmlBody)) {
    return true;
  }
  if (_hasValue(content.fullHtml)) {
    return true;
  }
  final deltaMsgId = message.deltaMsgId;
  if ((message.hasRfc822BodyContent || deltaMsgId == null || deltaMsgId <= 0) &&
      (_hasValue(message.body) || _hasValue(message.htmlBody))) {
    return true;
  }
  if ((message.rfc822BodyContentUnavailable || content.bodyUnavailable) &&
      _hasBodylessExportableEmlContent(message, content, attachments)) {
    return true;
  }
  return false;
}

bool _hasBodylessExportableEmlContent(
  Message message,
  EmailEmlContent content,
  List<FileMetadataData> attachments,
) {
  return _hasValue(message.subject) ||
      _hasValue(_headerFromRaw(content.mimeHeaders, 'subject')) ||
      attachments.isNotEmpty;
}

bool _hasExportableEmlContent(
  Message message,
  EmailEmlContent content,
  List<FileMetadataData> attachments,
) {
  return _hasValue(_resolvedPlainText(message, content)) ||
      _hasValue(_resolvedHtmlBody(message, content)) ||
      _hasValue(message.subject) ||
      _hasValue(_headerFromRaw(content.mimeHeaders, 'subject')) ||
      attachments.isNotEmpty;
}

String _recipientAddress(Chat chat, Message message) {
  final localAddress = normalizedAddressValue(chat.accountJid);
  if (localAddress == null || localAddress.isDeltaPlaceholderJid) {
    throw StateError('Email chat is missing its account address');
  }
  final peerAddress = normalizedAddressValue(chat.peerJid);
  if (peerAddress == null || peerAddress.isDeltaPlaceholderJid) {
    throw StateError('Email chat is missing its peer address');
  }
  return sameNormalizedAddressValue(message.senderJid, localAddress)
      ? peerAddress
      : localAddress;
}

String _addressHeaderValue(String value) {
  final sanitized = sanitizeEmailHeaderValue(value);
  if (sanitized == null || sanitized.isEmpty) {
    throw StateError('Email export address is invalid');
  }
  return sanitized;
}

String _resolvedAddressHeader({
  required String? rawHeaders,
  required String headerName,
  required String address,
}) {
  final rawAddress = _headerFromRaw(rawHeaders, headerName);
  if (rawAddress != null && rawAddress.trim().isNotEmpty) {
    return rawAddress;
  }
  return _addressHeaderValue(address);
}

String? _messageIdHeader(Message message, String? rawHeaders) {
  final rawMessageId = _headerFromRaw(rawHeaders, 'message-id');
  final normalizedRawMessageId = genuineEmailMessageId(rawMessageId);
  if (normalizedRawMessageId != null) {
    return '<$normalizedRawMessageId>';
  }
  final originMessageId = genuineEmailMessageId(message.originID);
  if (originMessageId == null) {
    return null;
  }
  return '<$originMessageId>';
}

String _subjectHeader(Message message, String? rawHeaders) {
  final subject = message.subject?.trim();
  if (subject != null && subject.isNotEmpty) {
    return _encodedHeaderText(subject);
  }
  final rawSubject = _headerFromRaw(rawHeaders, 'subject');
  if (rawSubject != null && rawSubject.trim().isNotEmpty) {
    return rawSubject;
  }
  return '(no subject)';
}

String? _headerFromRaw(String? rawHeaders, String headerName) {
  final sanitized = sanitizeRawEmailHeaders(rawHeaders);
  if (sanitized == null) {
    return null;
  }
  final target = headerName.toLowerCase();
  final lines = sanitized.split('\n');
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final separator = line.indexOf(':');
    if (separator <= 0) {
      continue;
    }
    final name = line.substring(0, separator).trim().toLowerCase();
    if (name != target) {
      continue;
    }
    var value = line.substring(separator + 1).trim();
    while (index + 1 < lines.length &&
        (lines[index + 1].startsWith(' ') ||
            lines[index + 1].startsWith('\t'))) {
      value = '$value ${lines[index + 1].trim()}';
      index++;
    }
    return sanitizeEmailHeaderValue(value);
  }
  return null;
}

String _encodedHeaderText(String value) {
  final sanitized = sanitizeEmailHeaderValue(value) ?? '';
  if (sanitized.codeUnits.every((unit) => unit >= 32 && unit <= 126)) {
    return sanitized;
  }
  return '=?UTF-8?B?${base64.encode(utf8.encode(sanitized))}?=';
}

String _quotedHeaderParam(String value) =>
    value.replaceAll('\\', r'\\').replaceAll('"', r'\"');

String _mimeBoundary(String label, String seed) {
  final safeSeed = seed.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  final suffix = safeSeed.isEmpty
      ? DateTime.now().microsecondsSinceEpoch.toString()
      : safeSeed;
  return '----=_Axichat_${label}_$suffix';
}

String _emlFilename(Message message, int index) {
  final timestamp = message.timestamp
      ?.toUtc()
      .toIso8601String()
      .replaceAll(':', '')
      .replaceAll('-', '')
      .replaceAll('.', '')
      .replaceAll('Z', 'z');
  final subject = sanitizeEmailAttachmentFilename(
    message.subject,
    fallbackName: 'message',
  ).replaceAll(' ', '_');
  final id = message.stanzaID.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final prefix = index.toString().padLeft(6, '0');
  final timestampLabel = timestamp ?? 'undated';
  return '$prefix-$timestampLabel-${subject}_$id.eml';
}

String _formatRfc822Date(DateTime value) {
  final utc = value.toUtc();
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int number) => number.toString().padLeft(2, '0');
  return '${weekdays[utc.weekday - 1]}, ${two(utc.day)} '
      '${months[utc.month - 1]} ${utc.year} ${two(utc.hour)}:'
      '${two(utc.minute)}:${two(utc.second)} +0000';
}

bool _hasValue(String? value) => value?.trim().isNotEmpty == true;
