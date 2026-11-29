// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:sqlite3/common.dart' show SqliteException;

part 'email_recipient_search_state.dart';

class EmailRecipientSearchCubit extends Cubit<EmailRecipientSearchState> {
  EmailRecipientSearchCubit({
    required MessageService messageService,
    this.accountJid,
    this.chatId,
    this.collectionId,
    bool suggestSenders = false,
  }) : _messageService = messageService,
       super(EmailRecipientSearchState(scopeAccountJid: accountJid)) {
    _suggestions = _messageService
        .emailRecipientSuggestionsStream(
          accountJid: accountJid,
          bySender: suggestSenders,
        )
        .listen((values) => emit(state.copyWith(suggestions: values)));
  }

  final MessageService _messageService;
  final String? accountJid;
  final String? chatId;
  final String? collectionId;
  late final StreamSubscription<List<EmailRecipientSuggestion>> _suggestions;
  StreamSubscription<List<EmailRecipientSearchResult>>? _results;
  int _generation = 0;
  static const int _pageSize = 100;
  int _resultLimit = _pageSize;

  void updateSuggestionsQuery(String query) =>
      emit(state.copyWith(suggestionsQuery: query));

  Future<void> search({
    required EmailRecipientFilter? filter,
    EmailRecipientFilter? sender,
    required String query,
    required SearchSortOrder sort,
  }) {
    _resultLimit = _pageSize;
    return _search(
      filter: filter,
      sender: sender,
      query: query,
      sort: sort,
      clearResults: true,
    );
  }

  Future<void> loadMore() async {
    if (!state.hasMore) return;
    final nextLimit = state.results.length + _pageSize;
    if (nextLimit == _resultLimit) return;
    _resultLimit = nextLimit;
    await _search(
      filter: state.filter,
      sender: state.sender,
      query: state.query,
      sort: state.sort,
      clearResults: false,
    );
  }

  Future<void> retry() => _search(
    filter: state.filter,
    sender: state.sender,
    query: state.query,
    sort: state.sort,
    clearResults: false,
  );

  Future<void> _search({
    required EmailRecipientFilter? filter,
    EmailRecipientFilter? sender,
    required String query,
    required SearchSortOrder sort,
    required bool clearResults,
  }) async {
    final generation = ++_generation;
    final previous = _results;
    _results = null;
    emit(
      state.copyWith(
        filter: filter,
        sender: sender,
        results: clearResults ? const [] : state.results,
        query: query,
        sort: sort,
        hasMore: clearResults ? false : state.hasMore,
        loading: filter != null || sender != null,
        failed: false,
      ),
    );
    await previous?.cancel();
    if (generation != _generation || (filter == null && sender == null)) return;
    if (accountJid != null &&
        ((filter != null && filter.accountJid != accountJid) ||
            (sender != null && sender.accountJid != accountJid))) {
      emit(state.copyWith(loading: false, failed: true));
      return;
    }
    _results = _messageService
        .emailRecipientSearchStream(
          address: filter?.address,
          sender: sender,
          accountJid: filter?.accountJid,
          chatId: chatId,
          collectionId: collectionId,
          query: query,
          ascending: !sort.isNewestFirst,
          limit: _resultLimit + 1,
        )
        .handleError((Object error) {
          if (generation != _generation) return;
          emit(state.copyWith(loading: false, failed: true));
        }, test: (error) => error is XmppException || error is SqliteException)
        .listen(
          (results) {
            if (generation != _generation) return;
            emit(
              state.copyWith(
                results: List<EmailRecipientSearchResult>.unmodifiable(
                  results.take(_resultLimit),
                ),
                hasMore: results.length > _resultLimit,
                loading: false,
                failed: false,
              ),
            );
          },
          onDone: () {
            if (generation != _generation || !state.loading) return;
            emit(state.copyWith(loading: false, failed: true));
          },
        );
  }

  @override
  Future<void> close() async {
    _generation++;
    await _suggestions.cancel();
    await _results?.cancel();
    return super.close();
  }
}

class EmailMessageRecipientsCubit extends Cubit<List<EmailRecipientEntry>> {
  EmailMessageRecipientsCubit({
    required MessageService messageService,
    required String chatId,
    required String messageId,
  }) : super(const []) {
    _subscription = messageService
        .emailRecipientsStream(chatId: chatId, messageId: messageId)
        .listen(emit);
  }

  late final StreamSubscription<List<EmailRecipientEntry>> _subscription;

  Map<EmailRecipientKind, List<EmailRecipientEntry>> get groups => {
    for (final kind in [EmailRecipientKind.to, EmailRecipientKind.cc])
      kind: state.where((entry) => entry.kind == kind).toList(growable: false),
  };

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
