// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:sqlite3/common.dart' show SqliteException;

part 'chat_search_state.dart';

class ChatSearchCubit extends Cubit<ChatSearchState> {
  ChatSearchCubit({
    required this.chatId,
    required MessageService messageService,
    this.resultLimit = 200,
  }) : _messageService = messageService,
       super(const ChatSearchState());

  final String chatId;
  final MessageService _messageService;
  final int resultLimit;

  Timer? _debounce;
  StreamSubscription<ChatSearchState>? _resultsSubscription;
  bool _subjectsLoaded = false;
  int _searchGeneration = 0;
  int _activationGeneration = 0;

  Future<void> toggleActive() async {
    await setActive(!state.active);
  }

  Future<void> cancelSearch() async {
    _activationGeneration++;
    final canceled = _invalidateSearch();
    emit(ChatSearchState(sort: state.sort, subjects: state.subjects));
    await canceled;
  }

  Future<void> setActive(bool active) async {
    final activationGeneration = ++_activationGeneration;
    if (!active) {
      await _invalidateSearch();
      if (activationGeneration != _activationGeneration) return;
      emit(
        state.copyWith(
          active: false,
          hasMore: false,
          status: RequestStatus.none,
          results: const [],
          error: null,
          excludeSubject: false,
          subjectFilter: null,
          recipient: null,
          sender: null,
        ),
      );
      return;
    }
    emit(state.copyWith(active: true));
    final searchGeneration = _searchGeneration;
    await _maybeLoadSubjects(activationGeneration);
    if (activationGeneration != _activationGeneration ||
        searchGeneration != _searchGeneration) {
      return;
    }
    if (state.query.trim().isNotEmpty ||
        state.subjectFilter?.trim().isNotEmpty == true ||
        state.importantOnly ||
        state.recipient != null ||
        state.sender != null) {
      await _scheduleSearch(immediate: true);
    }
  }

  Future<void> updateQuery(String value) async {
    emit(state.copyWith(query: value));
    await _scheduleSearch();
  }

  Future<void> updateSender(EmailRecipientFilter? sender) async {
    emit(state.copyWith(sender: sender));
    await _scheduleSearch(immediate: true);
  }

  Future<void> updateRecipient(EmailRecipientFilter? recipient) async {
    emit(state.copyWith(recipient: recipient));
    await _scheduleSearch(immediate: true);
  }

  Future<void> updateSort(SearchSortOrder sort) async {
    if (state.sort == sort) return;
    emit(state.copyWith(sort: sort));
    await _scheduleSearch(immediate: true);
  }

  Future<void> updateFilter(MessageTimelineFilter filter) async {
    if (state.filter == filter) return;
    emit(state.copyWith(filter: filter));
    await _scheduleSearch(immediate: true);
  }

  Future<void> updateImportantOnly(bool importantOnly) async {
    if (state.importantOnly == importantOnly) {
      return;
    }
    emit(state.copyWith(importantOnly: importantOnly));
    await _scheduleSearch(immediate: true);
  }

  Future<void> _maybeLoadSubjects(int activationGeneration) async {
    if (_subjectsLoaded) return;
    try {
      final subjects = await _messageService.subjectsForChat(chatId);
      if (activationGeneration != _activationGeneration) return;
      _subjectsLoaded = true;
      emit(state.copyWith(subjects: subjects, error: state.error));
    } on XmppException {
      return;
    }
  }

  Future<void> updateSubjectFilter(String? subject) async {
    emit(
      state.copyWith(
        subjectFilter: subject?.trim().isEmpty == true ? null : subject?.trim(),
      ),
    );
    await _scheduleSearch(immediate: true);
  }

  Future<void> toggleExcludeSubject(bool exclude) async {
    emit(state.copyWith(excludeSubject: exclude));
    await _scheduleSearch(immediate: true);
  }

  Future<int> _invalidateSearch() async {
    final generation = ++_searchGeneration;
    _debounce?.cancel();
    _debounce = null;
    final previous = _resultsSubscription;
    _resultsSubscription = null;
    await previous?.cancel();
    return generation;
  }

  Future<void> loadMore() async {
    if (!state.canLoadMore) return;
    final limit = state.results.length + resultLimit;
    emit(state.copyWith(status: RequestStatus.loading));
    final generation = await _invalidateSearch();
    if (generation == _searchGeneration) {
      await _performSearch(generation, limit: limit);
    }
  }

  Future<void> _scheduleSearch({bool immediate = false}) async {
    emit(
      state.copyWith(
        hasMore: false,
        results: const [],
        status: state.hasSearchCriteria
            ? RequestStatus.loading
            : RequestStatus.none,
      ),
    );
    final generation = await _invalidateSearch();
    if (generation != _searchGeneration) return;
    if (!state.hasSearchCriteria) return;
    if (immediate) {
      await _performSearch(generation);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _debounce = null;
      unawaited(_performSearch(generation));
    });
  }

  Future<void> _performSearch(int generation, {int? limit}) async {
    if (generation != _searchGeneration || !state.hasSearchCriteria) return;
    final query = state.query.trim();
    final subject = state.subjectFilter?.trim();
    emit(state.copyWith(status: RequestStatus.loading, error: null));
    try {
      final results = _messageService.searchChatMessagesStream(
        chatId: chatId,
        query: query,
        subject: subject,
        excludeSubject: state.excludeSubject,
        filter: state.filter,
        collectionId: state.importantOnly
            ? SystemMessageCollection.important.id
            : null,
        recipient: state.recipient,
        sender: state.sender,
        sortOrder: state.sort,
        limit: limit ?? resultLimit,
      );
      _resultsSubscription = results
          .asyncMap((messages) async {
            final bodies = await EmailTimelineBody.prepareSearch(
              messages,
              previous: state.emailTimelineBodies,
            );
            return state.copyWith(
              status: RequestStatus.success,
              results: messages,
              emailTimelineBodies: bodies,
              hasMore: messages.length == (limit ?? resultLimit),
              error: null,
            );
          })
          .handleError(
            (Object error, StackTrace stack) {
              if (generation != _searchGeneration) return;
              emit(
                state.copyWith(
                  status: RequestStatus.failure,
                  error: error.toString(),
                ),
              );
            },
            test: (error) => error is XmppException || error is SqliteException,
          )
          .listen(
            (result) {
              if (generation != _searchGeneration) return;
              emit(result);
            },
            onDone: () {
              if (generation != _searchGeneration ||
                  state.status != RequestStatus.loading) {
                return;
              }
              emit(
                state.copyWith(
                  status: RequestStatus.failure,
                  error: XmppAbortedException().toString(),
                ),
              );
            },
          );
    } on XmppException catch (error) {
      if (generation != _searchGeneration) return;
      emit(
        state.copyWith(status: RequestStatus.failure, error: error.toString()),
      );
    }
  }

  @override
  Future<void> close() async {
    _activationGeneration += 1;
    await _invalidateSearch();
    await super.close();
  }
}
