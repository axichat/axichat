// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';

class EmailRecipientSearchState extends Equatable {
  const EmailRecipientSearchState({
    this.suggestions = const [],
    this.suggestionsQuery = '',
    this.query = '',
    this.sort = SearchSortOrder.newestFirst,
    this.hasMore = false,
    this.filter,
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
  final List<EmailRecipientSearchResult> results;
  final bool loading;
  final bool failed;
  final String? scopeAccountJid;

  EmailRecipientFilter? get exactFilter {
    final address = validatedEmailAddress(suggestionsQuery)?.toLowerCase();
    if (address == null || !address.isValidEmailAddress) return null;
    return EmailRecipientFilter(address: address, accountJid: scopeAccountJid);
  }

  Map<String, List<EmailRecipientSuggestion>> get suggestionGroups {
    final groups = <String, List<EmailRecipientSuggestion>>{};
    for (final suggestion in suggestions) {
      if (!suggestion.address.contains(suggestionsQuery.trim().toLowerCase())) {
        continue;
      }
      groups.putIfAbsent(suggestion.accountJid, () => []).add(suggestion);
    }
    return groups;
  }

  EmailRecipientSearchState copyWith({
    List<EmailRecipientSuggestion>? suggestions,
    String? suggestionsQuery,
    String? query,
    SearchSortOrder? sort,
    bool? hasMore,
    Object? filter = _unset,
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
    results,
    loading,
    failed,
  ];
}
