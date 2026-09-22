// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'attachment_pdf_cubit.dart';

enum AttachmentPdfStatus {
  loading,
  passwordRequired,
  passwordRejected,
  unlocking,
  ready,
  empty,
  failed,
}

enum AttachmentPdfPageStatus { loading, text, imageOnly, failed }

class AttachmentPdfState {
  const AttachmentPdfState({
    required this.status,
    this.documentRef,
    this.sessionIdentity,
    this.pageCount = 0,
    this.pageNumber,
    this.pageStatus = AttachmentPdfPageStatus.loading,
    this.page,
  });

  final AttachmentPdfStatus status;
  final PdfDocumentRef? documentRef;
  final Object? sessionIdentity;
  final int pageCount;
  final int? pageNumber;
  final AttachmentPdfPageStatus pageStatus;
  final AttachmentPdfPage? page;

  AttachmentPdfState withPage(
    int pageNumber,
    AttachmentPdfPageStatus pageStatus, {
    AttachmentPdfPage? page,
  }) => AttachmentPdfState(
    status: status,
    documentRef: documentRef,
    sessionIdentity: sessionIdentity,
    pageCount: pageCount,
    pageNumber: pageNumber,
    pageStatus: pageStatus,
    page: page,
  );
}
