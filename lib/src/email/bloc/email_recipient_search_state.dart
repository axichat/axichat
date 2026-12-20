// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';

class EmailRecipientSearchState extends Equatable {
  EmailRecipientSearchState({
    this.suggestions = const [],
    this.suggestionsQuery = '',
    this.query = '',
    this.sort = SearchSortOrder.newestFirst,
    this.hasMore = false,
    this.filter,
    this.sender,
    this.results = const [],
    this.loading = false,
    this.failed = false,
    this.scopeAccountJid,
  });

  static const _unset = Object();
  final List<EmailRecipientSuggestion> suggestions;
  final String suggestionsQuery;
  final String query;
  final SearchSortOrder sort;
  final bool hasMore;
  final EmailRecipientFilter? filter;
  final EmailRecipientFilter? sender;
  final List<EmailRecipientSearchResult> results;
  final bool loading;
  final bool failed;
  final String? scopeAccountJid;

  EmailRecipientFilter? get exactFilter {
    final address = validatedEmailAddress(suggestionsQuery)?.toLowerCase();
    if (address == null) return null;
    return EmailRecipientFilter(address: address, accountJid: scopeAccountJid);
  }

  late final List<String> matchingAddresses = _matchingAddresses();

  List<String> _matchingAddresses() {
    final query = suggestionsQuery.trim().toLowerCase();
    final addresses = {
      for (final suggestion in suggestions)
        if (suggestion.address.contains(query)) suggestion.address,
    };
    return List.unmodifiable(addresses);
  }

  EmailRecipientSearchState copyWith({
    List<EmailRecipientSuggestion>? suggestions,
    String? suggestionsQuery,
    String? query,
    SearchSortOrder? sort,
    bool? hasMore,
    Object? filter = _unset,
    Object? sender = _unset,
    List<EmailRecipientSearchResult>? results,
    bool? loading,
    bool? failed,
  }) => EmailRecipientSearchState(
    scopeAccountJid: scopeAccountJid,
    suggestions: suggestions ?? this.suggestions,
    suggestionsQuery: suggestionsQuery ?? this.suggestionsQuery,
    query: query ?? this.query,
    sort: sort ?? this.sort,
    hasMore: hasMore ?? this.hasMore,
    sender: identical(sender, _unset)
        ? this.sender
        : sender as EmailRecipientFilter?,
    filter: identical(filter, _unset)
        ? this.filter
        : filter as EmailRecipientFilter?,
    results: results ?? this.results,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
  );

  @override
  List<Object?> get props => [
    scopeAccountJid,
    suggestions,
    suggestionsQuery,
    query,
    sort,
    hasMore,
    filter,
    sender,
    results,
    loading,
    failed,
  ];
}
