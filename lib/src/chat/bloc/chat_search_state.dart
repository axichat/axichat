// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/chat/bloc/chat_search_cubit.dart';

class ChatSearchState extends Equatable {
  static const Object _unset = Object();

  const ChatSearchState({
    this.active = false,
    this.query = '',
    this.sort = SearchSortOrder.newestFirst,
    this.filter = MessageTimelineFilter.directOnly,
    this.importantOnly = false,
    this.status = RequestStatus.none,
    this.hasMore = false,
    this.results = const [],
    this.emailTimelineBodies = const {},
    this.error,
    this.subjectFilter,
    this.excludeSubject = false,
    this.subjects = const [],
    this.recipient,
    this.sender,
  });

  final bool active;
  final String query;
  final SearchSortOrder sort;
  final MessageTimelineFilter filter;
  final bool importantOnly;
  final RequestStatus status;
  final bool hasMore;
  final List<Message> results;
  final Map<String, EmailTimelineBody> emailTimelineBodies;
  final String? error;
  final String? subjectFilter;
  final bool excludeSubject;
  final List<String> subjects;
  final EmailRecipientFilter? recipient;
  final EmailRecipientFilter? sender;

  bool get hasResults => results.isNotEmpty;

  Map<String, EmailTimelineBody> timelineBodiesFor(
    Map<String, EmailTimelineBody> page,
    Map<int, String> fullHtml,
  ) {
    if (emailTimelineBodies.isEmpty) return page;
    if (page.isEmpty) return emailTimelineBodies;
    return {
      ...emailTimelineBodies,
      for (final message in results)
        if (page[message.stanzaID] case final body?
            when body.matchesSource(message, fullHtml[message.deltaMsgId]))
          message.stanzaID: body,
    };
  }

  bool get canLoadMore =>
      !status.isLoading && (hasMore || (status.isFailure && hasSearchCriteria));

  bool get hasSearchCriteria =>
      query.trim().isNotEmpty ||
      subjectFilter?.trim().isNotEmpty == true ||
      importantOnly ||
      recipient != null ||
      sender != null;

  ChatSearchState copyWith({
    bool? active,
    String? query,
    SearchSortOrder? sort,
    MessageTimelineFilter? filter,
    bool? importantOnly,
    RequestStatus? status,
    bool? hasMore,
    List<Message>? results,
    Map<String, EmailTimelineBody>? emailTimelineBodies,
    String? error,
    Object? subjectFilter = _unset,
    bool? excludeSubject,
    List<String>? subjects,
    Object? recipient = _unset,
    Object? sender = _unset,
  }) {
    return ChatSearchState(
      sender: identical(sender, _unset)
          ? this.sender
          : sender as EmailRecipientFilter?,
      recipient: identical(recipient, _unset)
          ? this.recipient
          : recipient as EmailRecipientFilter?,
      active: active ?? this.active,
      query: query ?? this.query,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
      importantOnly: importantOnly ?? this.importantOnly,
      status: status ?? this.status,
      hasMore: hasMore ?? this.hasMore,
      results: results ?? this.results,
      emailTimelineBodies:
          emailTimelineBodies ??
          (results == null ? this.emailTimelineBodies : const {}),
      error: error,
      subjectFilter: identical(subjectFilter, _unset)
          ? this.subjectFilter
          : subjectFilter as String?,
      excludeSubject: excludeSubject ?? this.excludeSubject,
      subjects: subjects ?? this.subjects,
    );
  }

  @override
  List<Object?> get props => [
    recipient,
    sender,
    active,
    query,
    sort,
    filter,
    importantOnly,
    status,
    hasMore,
    results,
    emailTimelineBodies,
    error,
    subjectFilter,
    excludeSubject,
    subjects,
  ];
}
