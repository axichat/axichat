// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/attachments/service/attachment_pdf_session.dart';
import 'package:bloc/bloc.dart';
import 'package:pdfrx/pdfrx.dart';

part 'attachment_pdf_state.dart';

class AttachmentPdfCubit extends Cubit<AttachmentPdfState> {
  AttachmentPdfCubit({
    required String path,
    AttachmentPdfSession Function(
      String path,
      PdfPasswordProvider passwordProvider,
    )?
    sessionFactory,
  }) : _path = path,
       _sessionFactory = sessionFactory,
       super(const AttachmentPdfState(status: AttachmentPdfStatus.loading));

  final String _path;
  final AttachmentPdfSession Function(String, PdfPasswordProvider)?
  _sessionFactory;
  AttachmentPdfSession? _session;
  Object? _openRequest;
  Object? _pageRequest;
  Completer<String?>? _password;
  Future<void> _pagePipeline = Future<void>.value();

  Future<void> open() async {
    _password?.complete(null);
    _password = null;
    _session?.close();
    _pageRequest = null;
    _pagePipeline = Future<void>.value();
    final request = Object();
    _openRequest = request;
    emit(const AttachmentPdfState(status: AttachmentPdfStatus.loading));
    var passwordAttempts = 0;
    Future<String?> passwordProvider() async {
      if (_openRequest != request) return null;
      final password = Completer<String?>();
      _password = password;
      emit(
        AttachmentPdfState(
          status: passwordAttempts == 0
              ? AttachmentPdfStatus.passwordRequired
              : AttachmentPdfStatus.passwordRejected,
        ),
      );
      passwordAttempts += 1;
      return await password.future;
    }

    final factory = _sessionFactory;
    final session = factory == null
        ? AttachmentPdfSession(path: _path, passwordProvider: passwordProvider)
        : factory(_path, passwordProvider);
    _session = session;
    try {
      final pageCount = await session.open();
      if (_openRequest != request) return;
      emit(
        AttachmentPdfState(
          status: pageCount == 0
              ? AttachmentPdfStatus.empty
              : AttachmentPdfStatus.ready,
          documentRef: session.documentRef,
          sessionIdentity: session.identity,
          pageCount: pageCount,
          pageNumber: pageCount == 0 ? null : 1,
        ),
      );
      if (pageCount > 0) await readPage(1);
    } on PdfException {
      if (_openRequest == request) {
        emit(const AttachmentPdfState(status: AttachmentPdfStatus.failed));
      }
    } on FileSystemException {
      if (_openRequest == request) {
        emit(const AttachmentPdfState(status: AttachmentPdfStatus.failed));
      }
    }
  }

  void submitPassword(String password) {
    final pending = _password;
    if (pending == null) return;
    _password = null;
    emit(const AttachmentPdfState(status: AttachmentPdfStatus.unlocking));
    pending.complete(password);
  }

  Future<void> readPage(int pageNumber) async {
    final session = _session;
    final snapshot = state;
    if (session == null ||
        snapshot.status != AttachmentPdfStatus.ready ||
        pageNumber < 1 ||
        pageNumber > snapshot.pageCount) {
      return;
    }
    final request = Object();
    _pageRequest = request;
    emit(snapshot.withPage(pageNumber, AttachmentPdfPageStatus.loading));
    final preceding = _pagePipeline;
    final finished = Completer<void>();
    _pagePipeline = finished.future;
    try {
      await preceding;
      if (_pageRequest != request || !identical(_session, session)) return;
      final page = await session.readPage(pageNumber);
      if (_pageRequest != request || !identical(_session, session)) return;
      emit(
        snapshot.withPage(
          pageNumber,
          page.text.trim().isEmpty
              ? AttachmentPdfPageStatus.imageOnly
              : AttachmentPdfPageStatus.text,
          page: page,
        ),
      );
    } on PdfException {
      if (_pageRequest == request && identical(_session, session)) {
        emit(snapshot.withPage(pageNumber, AttachmentPdfPageStatus.failed));
      }
    } on FileSystemException {
      if (_pageRequest == request && identical(_session, session)) {
        emit(snapshot.withPage(pageNumber, AttachmentPdfPageStatus.failed));
      }
    } finally {
      finished.complete();
    }
  }

  @override
  Future<void> close() async {
    _openRequest = null;
    _pageRequest = null;
    _password?.complete(null);
    _password = null;
    _session?.close();
    _session = null;
    await super.close();
  }
}
