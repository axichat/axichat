// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';

class EmailRecipientPickerState extends Equatable {
  EmailRecipientPickerState({
    required this.accountJid,
    this.suggestions = const [],
    this.query = '',
  });

  final String? accountJid;
  final List<EmailRecipientSuggestion> suggestions;
  final String query;

  EmailRecipientFilter? get exactFilter {
    final address = validatedEmailAddress(query)?.toLowerCase();
    if (address == null) return null;
    return EmailRecipientFilter(address: address, accountJid: accountJid);
  }

  late final List<String> matchingAddresses = _matchingAddresses();

  List<String> _matchingAddresses() {
    final term = query.trim().toLowerCase();
    final addresses = {
      for (final suggestion in suggestions)
        if (suggestion.address.contains(term)) suggestion.address,
    };
    return List.unmodifiable(addresses);
  }

  EmailRecipientPickerState copyWith({
    List<EmailRecipientSuggestion>? suggestions,
    String? query,
  }) => EmailRecipientPickerState(
    accountJid: accountJid,
    suggestions: suggestions ?? this.suggestions,
    query: query ?? this.query,
  );

  @override
  List<Object?> get props => [accountJid, suggestions, query];
}

class EmailRecipientSearchState extends Equatable {
  const EmailRecipientSearchState({
    this.query = '',
    this.sort = SearchSortOrder.newestFirst,
    this.hasMore = false,
    this.filter,
    this.sender,
    this.results = const [],
    this.loading = false,
    this.failed = false,
  });

  static const _unset = Object();
  final String query;
  final SearchSortOrder sort;
  final bool hasMore;
  final EmailRecipientFilter? filter;
  final EmailRecipientFilter? sender;
  final List<EmailRecipientSearchResult> results;
  final bool loading;
  final bool failed;

  EmailRecipientSearchState copyWith({
    String? query,
    SearchSortOrder? sort,
    bool? hasMore,
    Object? filter = _unset,
    Object? sender = _unset,
    List<EmailRecipientSearchResult>? results,
    bool? loading,
    bool? failed,
  }) => EmailRecipientSearchState(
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
