// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'email_recipient_search_state.dart';

class EmailRecipientSearchCubit extends Cubit<EmailRecipientSearchState> {
  EmailRecipientSearchCubit({
    required MessageService messageService,
    this.accountJid,
    this.chatId,
    this.collectionId,
  }) : _messageService = messageService,
       super(EmailRecipientSearchState(scopeAccountJid: accountJid)) {
    _suggestions = _messageService
        .emailRecipientSuggestionsStream(accountJid: accountJid)
        .listen((values) => emit(state.copyWith(suggestions: values)));
  }

  final MessageService _messageService;
  final String? accountJid;
  final String? chatId;
  final String? collectionId;
  late final StreamSubscription<List<EmailRecipientSuggestion>> _suggestions;
  StreamSubscription<List<EmailRecipientSearchResult>>? _results;
  int _generation = 0;

  void updateSuggestionsQuery(String query) =>
      emit(state.copyWith(suggestionsQuery: query));

  Future<void> search({
    required EmailRecipientFilter? filter,
    required String query,
    required SearchSortOrder sort,
  }) async {
    final generation = ++_generation;
    final previous = _results;
    _results = null;
    emit(
      state.copyWith(
        filter: filter,
        results: const [],
        loading: filter != null,
        failed: false,
      ),
    );
    await previous?.cancel();
    if (generation != _generation || filter == null) return;
    if (accountJid != null && filter.accountJid != accountJid) {
      emit(state.copyWith(loading: false, failed: true));
      return;
    }
    _results = _messageService
        .emailRecipientSearchStream(
          address: filter.address,
          accountJid: filter.accountJid,
          chatId: chatId,
          collectionId: collectionId,
          query: query,
          ascending: !sort.isNewestFirst,
        )
        .handleError((Object error) {
          if (generation != _generation) return;
          emit(state.copyWith(loading: false, failed: true));
        }, test: (error) => error is XmppException)
        .listen(
          (results) {
            if (generation != _generation) return;
            emit(
              state.copyWith(results: results, loading: false, failed: false),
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
    for (final kind in EmailRecipientKind.values)
      kind: state.where((entry) => entry.kind == kind).toList(growable: false),
  };

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
