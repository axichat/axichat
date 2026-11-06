// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/chats_list.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/transport/email_delta_worker_runtime.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef _SpamSearchInputs = ({bool active, TabSearchState tabState});

class SpamList extends StatelessWidget {
  const SpamList({super.key, required this.searchSlot});

  final HomeSearchSlot searchSlot;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<HomeBloc, HomeState, _SpamSearchInputs>(
      selector: (state) =>
          (active: state.active, tabState: state.stateForSlot(searchSlot)),
      builder: (context, searchInputs) => _SpamSearchSync(
        searchInputs: searchInputs,
        child: BlocBuilder<ChatsCubit, ChatsState>(
          buildWhen: (previous, current) =>
              previous.items != current.items ||
              previous.spamEntries != current.spamEntries ||
              previous.manageableSpamChatIds != current.manageableSpamChatIds ||
              previous.spamUpdatingJids != current.spamUpdatingJids,
          builder: (context, state) {
            if (state.items == null) {
              return Center(
                child: AxiProgressIndicator(
                  color: context.colorScheme.foreground,
                ),
              );
            }
            return _SpamListBody(
              items: state.spamEntries,
              manageableChatIds: state.manageableSpamChatIds,
              updatingJids: state.spamUpdatingJids,
            );
          },
        ),
      ),
    );
  }
}

class _SpamSearchSync extends StatefulWidget {
  const _SpamSearchSync({required this.searchInputs, required this.child});

  final _SpamSearchInputs searchInputs;
  final Widget child;

  @override
  State<_SpamSearchSync> createState() => _SpamSearchSyncState();
}

class _SpamSearchSyncState extends State<_SpamSearchSync> {
  _SpamSearchInputs? _lastInputs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncIfNeeded(widget.searchInputs);
  }

  @override
  void didUpdateWidget(covariant _SpamSearchSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchInputs != widget.searchInputs) {
      _syncIfNeeded(widget.searchInputs);
    }
  }

  void _syncIfNeeded(_SpamSearchInputs inputs) {
    if (_lastInputs == inputs) {
      return;
    }
    _lastInputs = inputs;
    context.read<ChatsCubit>().updateSpamSearchSnapshot(
      active: inputs.active,
      query: inputs.tabState.query,
      filterId: inputs.tabState.filterId,
      sortOrder: inputs.tabState.sort,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SpamListBody extends StatelessWidget {
  const _SpamListBody({
    required this.items,
    required this.manageableChatIds,
    required this.updatingJids,
  });

  final List<SpamListEntry> items;
  final Set<String> manageableChatIds;
  final Set<String> updatingJids;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final profileJid = context.watch<ProfileCubit>().state.jid;
    final resolvedProfileJid = profileJid.trim();
    final String? selfJid = resolvedProfileJid.isNotEmpty
        ? resolvedProfileJid
        : null;
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParse(
        path: context.watch<ProfileCubit>().state.avatarPath,
        hash: null,
      ),
      hydrating: context.watch<ProfileCubit>().state.avatarHydrating,
    );
    if (items.isEmpty) {
      return Center(
        child: Text(l10n.spamEmpty, style: context.textTheme.muted),
      );
    }

    return ColoredBox(
      color: context.colorScheme.background,
      child: ListView.builder(
        padding: EdgeInsets.only(top: spacing.m, bottom: spacing.xxl),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final entry = items[index];
          final chat = entry.chat;
          if (entry.isProviderSpam) {
            final message = entry.message;
            if (message == null) {
              throw StateError('Provider spam has no message');
            }
            return _ProviderSpamMessage(
              key: ValueKey((message.chatId, message.stanzaID)),
              entry: entry,
            );
          }
          final isUpdating = updatingJids.contains(chat.chatId);
          return ListItemPadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.spamSourceAxichat, style: context.textTheme.muted),
                ChatListTile(
                  item: chat,
                  selectionActive: false,
                  isSelected: false,
                  isOpen: false,
                  selfIdentity: selfIdentity,
                  spamContext: true,
                  spamUpdating: isUpdating,
                  onMoveToInbox: manageableChatIds.contains(chat.chatId)
                      ? () => _moveToInbox(context, chat)
                      : null,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

Future<void> _moveToInbox(BuildContext context, Chat chat) async {
  final toaster = ShadToaster.maybeOf(context);
  final success = await context.read<ChatsCubit>().moveSpamToInbox(
    chatId: chat.chatId,
  );
  if (!context.mounted) {
    return;
  }
  if (success == null) {
    return;
  }
  if (!success) {
    toaster?.show(
      FeedbackToast.error(message: context.l10n.chatSpamUpdateFailed),
    );
    return;
  }
  toaster?.show(
    FeedbackToast.success(
      title: context.l10n.spamMoveToastTitle,
      message: context.l10n.spamMoveToastMessage(chat.title),
    ),
  );
}

class _ProviderSpamMessage extends StatefulWidget {
  const _ProviderSpamMessage({super.key, required this.entry});
  final SpamListEntry entry;

  @override
  State<_ProviderSpamMessage> createState() => _ProviderSpamMessageState();
}

class _ProviderSpamMessageState extends State<_ProviderSpamMessage> {
  bool _expanded = false;
  ({Future<void> work, bool network})? _operation;

  Future<void> _run(
    Future<void> Function() action, {
    bool network = false,
    String? failureMessage,
  }) async {
    final existing = _operation;
    if (existing != null) return existing.work;
    final operation = action();
    setState(() => _operation = (work: operation, network: network));
    try {
      await operation;
    } on EmailServiceException {
      _showFailure(failureMessage);
    } on DeltaChatException {
      _showFailure(failureMessage);
    } on DeltaSafeException {
      _showFailure(failureMessage);
    } on EmailDeltaWorkerRuntimeException {
      _showFailure(failureMessage);
    } finally {
      if (mounted && identical(_operation?.work, operation)) {
        setState(() => _operation = null);
      }
    }
  }

  void _showFailure(String? message) {
    if (mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: message ?? context.l10n.chatSpamUpdateFailed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.entry.message!;
    return ListItemPadding(
      child: AxiModalSurface(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.spamSourceProvider,
                style: context.textTheme.muted,
              ),
              Text(message.senderJid, style: context.textTheme.p),
              if (widget.entry.chat.accountJid case final String accountJid)
                Text(accountJid, style: context.textTheme.muted),
              Text(
                message.subject?.trim().isNotEmpty == true
                    ? message.subject!
                    : context.l10n.draftNoSubject,
                style: context.textTheme.h4,
              ),
              if (message.providerSpamMoveFailed)
                Text(
                  context.l10n.providerSpamMoveFailed,
                  style: context.textTheme.muted,
                )
              else if (message.providerSpamMoveTarget != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    context.l10n.providerSpamMoveQueued,
                    style: context.textTheme.muted,
                  ),
                ),
              if (!message.providerSpamCanMove &&
                  message.providerSpamMoveTarget == null)
                Text(
                  context.l10n.providerSpamMoveUnavailable,
                  style: context.textTheme.muted,
                ),
              SizedBox(height: context.spacing.s),
              Wrap(
                spacing: context.spacing.s,
                runSpacing: context.spacing.s,
                children: [
                  if (!message.hasRfc822BodyContent &&
                      !message.rfc822BodyContentUnavailable)
                    AxiButton.secondary(
                      loading: _operation?.network == true,
                      onPressed: _operation == null
                          ? () async {
                              final locate = context.read;
                              await _run(
                                () async {
                                  final prepared = await locate<ChatsCubit>()
                                      .prepareProviderSpamMessage(
                                        chatId: message.chatId,
                                        stanzaId: message.stanzaID,
                                      );
                                  if (!prepared) {
                                    throw DeltaOperationException(
                                      'Provider spam content is unavailable',
                                    );
                                  }
                                },
                                network: true,
                                failureMessage:
                                    context.l10n.emailHtmlPreparationFailed,
                              );
                            }
                          : null,
                      child: Text(context.l10n.commonDownload),
                    ),
                  AxiButton.secondary(
                    onPressed: _operation == null
                        ? () async {
                            if (_expanded) {
                              setState(() => _expanded = false);
                              return;
                            }
                            final locate = context.read;
                            await _run(() async {
                              await locate<ChatsCubit>().markProviderSpamRead(
                                chatId: message.chatId,
                                stanzaId: message.stanzaID,
                              );
                              if (mounted) setState(() => _expanded = true);
                            });
                          }
                        : null,
                    child: Text(
                      _expanded
                          ? context.l10n.providerSpamHide
                          : context.l10n.providerSpamPreview,
                    ),
                  ),
                  AxiButton.secondary(
                    onPressed:
                        _operation == null &&
                            message.providerSpamCanMove &&
                            (message.providerSpamMoveTarget == null ||
                                message.providerSpamMoveFailed)
                        ? () async {
                            final locate = context.read;
                            await _run(
                              () => locate<ChatsCubit>().setProviderMessageSpam(
                                chatId: message.chatId,
                                stanzaId: message.stanzaID,
                                spam: false,
                              ),
                            );
                          }
                        : null,
                    child: Text(context.l10n.providerSpamNotSpam),
                  ),
                ],
              ),
              if (_expanded) ...[
                SizedBox(height: context.spacing.m),
                SelectableText(
                  widget.entry.previewText,
                  style: context.textTheme.p,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
