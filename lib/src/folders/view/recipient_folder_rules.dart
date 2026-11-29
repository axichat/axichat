// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> showRecipientFolderRuleEditor(
  BuildContext context, {
  RecipientFolderRule? rule,
  String? accountJid,
  String? address,
}) {
  final locate = context.read;
  locate<FoldersCubit>().clearRuleFailure();
  final theme = ShadTheme.of(context);
  return showAdaptiveBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showCloseButton: false,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => ShadTheme(
      data: theme,
      child: BlocProvider.value(
        value: locate<FoldersCubit>(),
        child: _RecipientRuleEditor(
          rule: rule,
          accountJid: accountJid,
          address: address,
        ),
      ),
    ),
  );
}

Future<void> showRecipientFolderRules(BuildContext context) {
  final locate = context.read;
  final theme = ShadTheme.of(context);
  return showAdaptiveBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showCloseButton: false,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => ShadTheme(
      data: theme,
      child: BlocProvider.value(
        value: locate<FoldersCubit>(),
        child: const _RecipientRulesList(),
      ),
    ),
  );
}

class _RecipientRulesList extends StatelessWidget {
  const _RecipientRulesList();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<FoldersCubit>().state;
    final l10n = context.l10n;
    return AxiSheetScaffold.scroll(
      header: AxiSheetHeader(
        title: Text(l10n.emailRecipientRules),
        onClose: () => Navigator.of(context).maybePop(),
      ),
      footer: Padding(
        padding: EdgeInsets.all(context.spacing.m),
        child: AxiButton.outline(
          onPressed: state.ruleSaving
              ? null
              : () => unawaited(showRecipientFolderRuleEditor(context)),
          leading: const Icon(LucideIcons.plus),
          child: Text(l10n.emailRecipientRuleCreate),
        ),
      ),
      children: [
        Text(l10n.emailRecipientRulesIntro, style: context.textTheme.muted),
        SizedBox(height: context.spacing.m),
        if (state.recipientRules.isEmpty) Text(l10n.emailRecipientRulesEmpty),
        for (final rule in state.recipientRules)
          AxiListButton(
            onPressed: state.ruleSaving
                ? null
                : () => unawaited(
                    showRecipientFolderRuleEditor(context, rule: rule),
                  ),
            leading: Icon(
              rule.enabled ? LucideIcons.filter : LucideIcons.pause,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.commonLabeledValue(
                    rule.matchFrom
                        ? l10n.chatForwardedFromLabel
                        : l10n.emailRecipientRuleAddress,
                    rule.address,
                  ),
                ),
                Text(rule.accountJid, style: context.textTheme.muted),
                Text(
                  l10n.emailRecipientRuleDestination(
                    state.collectionTitle(rule.collectionId, l10n),
                  ),
                  style: context.textTheme.muted,
                ),
                if (!rule.enabled)
                  Text(
                    l10n.emailRecipientRuleDisabled,
                    style: context.textTheme.muted,
                  ),
                if (!state.mailboxes.contains(rule.accountJid))
                  Text(
                    l10n.emailRecipientMailboxUnavailable,
                    style: context.textTheme.muted,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RecipientRuleEditor extends StatefulWidget {
  const _RecipientRuleEditor({this.rule, this.accountJid, this.address});

  final RecipientFolderRule? rule;
  final String? accountJid;
  final String? address;

  @override
  State<_RecipientRuleEditor> createState() => _RecipientRuleEditorState();
}

class _RecipientRuleEditorState extends State<_RecipientRuleEditor> {
  late final TextEditingController _address;
  String? _account;
  String? _collection;
  bool _enabled = true;
  bool _matchFrom = false;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    if (rule == null) {
      _account = widget.accountJid;
      _address = TextEditingController(text: widget.address);
    } else {
      _account = rule.accountJid;
      _collection = rule.collectionId;
      _address = TextEditingController(text: rule.address);
      _enabled = rule.enabled;
      _matchFrom = rule.matchFrom;
    }
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _createFolder() async {
    final collection = await showFolderCreateDialog(context);
    if (!mounted || collection == null) return;
    setState(() => _collection = collection.id);
  }

  Future<void> _delete() async {
    final rule = widget.rule;
    if (rule == null) return;
    final deleted = await context.read<FoldersCubit>().saveRecipientRule(
      ruleId: rule.ruleId,
      accountJid: rule.accountJid,
      address: rule.address,
      collectionId: rule.collectionId,
      enabled: rule.enabled,
      matchFrom: rule.matchFrom,
      deleted: true,
    );
    if (!mounted || !deleted) return;
    Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final account = _account;
    final collection = _collection;
    if (account == null || collection == null) return;
    final saved = await context.read<FoldersCubit>().saveRecipientRule(
      ruleId: widget.rule?.ruleId,
      accountJid: account,
      address: _address.text,
      collectionId: collection,
      enabled: _enabled,
      matchFrom: _matchFrom,
    );
    if (!mounted || !saved) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<FoldersCubit>().state;
    final l10n = context.l10n;
    final folders = state.activeCollections;
    final collections = <String>{
      for (final folder in folders) folder.id,
      ?_collection,
    };
    final mailboxes = <String>{...state.mailboxes, ?_account};
    final busy = state.ruleSaving || state.loadingActions.isNotEmpty;
    return AxiSheetScaffold.scroll(
      header: AxiSheetHeader(
        title: Text(
          widget.rule == null
              ? l10n.emailRecipientRuleCreate
              : l10n.emailRecipientRuleEdit,
        ),
        onClose: busy ? null : () => Navigator.of(context).maybePop(),
      ),
      footer: Row(
        children: [
          if (widget.rule != null)
            AxiButton.destructiveGhost(
              onPressed: busy ? null : () => unawaited(_delete()),
              child: Text(l10n.commonDelete),
            ),
          const Spacer(),
          AxiButton(
            variant: AxiButtonVariant.primary,
            onPressed: busy || _account == null || _collection == null
                ? null
                : () => unawaited(_save()),
            child: Text(l10n.commonSave),
          ),
        ],
      ),
      children: [
        Text(l10n.emailRecipientMailbox, style: context.textTheme.small.strong),
        SizedBox(height: context.spacing.s),
        AxiDropdown<String?>(
          value: _account,
          enabled: !busy,
          semanticLabel: l10n.emailRecipientMailbox,
          options: [
            AxiDropdownOption(
              value: null,
              label: l10n.emailRecipientMailboxChoose,
            ),
            for (final mailbox in mailboxes)
              AxiDropdownOption(
                value: mailbox,
                label: mailbox,
                enabled: state.mailboxes.contains(mailbox),
              ),
          ],
          onChanged: (value) => setState(() => _account = value),
        ),
        SizedBox(height: context.spacing.m),
        Text(l10n.emailFolderRuleHeader, style: context.textTheme.small.strong),
        SizedBox(height: context.spacing.s),
        AxiDropdown<bool>(
          value: _matchFrom,
          enabled: !busy,
          semanticLabel: l10n.emailFolderRuleHeader,
          options: [
            AxiDropdownOption(
              value: false,
              label: l10n.emailRecipientRuleAddress,
            ),
            AxiDropdownOption(value: true, label: l10n.chatForwardedFromLabel),
          ],
          onChanged: (value) => setState(() => _matchFrom = value),
        ),
        SizedBox(height: context.spacing.m),
        Text(
          l10n.externalEmailAccountAddressLabel,
          style: context.textTheme.small.strong,
        ),
        SizedBox(height: context.spacing.s),
        AxiInput(
          controller: _address,
          onChanged: (_) {
            context.read<FoldersCubit>().clearRuleFailure();
            setState(() {});
          },
          enabled: !busy,
          semanticsLabel: l10n.externalEmailAccountAddressLabel,
          placeholder: Text(l10n.emailRecipientExactAddress),
        ),
        SizedBox(height: context.spacing.m),
        Text(l10n.folderPickerTitle, style: context.textTheme.small.strong),
        SizedBox(height: context.spacing.s),
        AxiDropdown<String?>(
          value: _collection,
          enabled: !busy,
          semanticLabel: l10n.folderPickerTitle,
          options: [
            AxiDropdownOption(
              value: null,
              label: l10n.emailRecipientFolderChoose,
            ),
            for (final id in collections)
              AxiDropdownOption(
                value: id,
                label: state.collectionTitle(id, l10n),
                enabled: folders.any((folder) => folder.id == id),
              ),
          ],
          onChanged: (value) => setState(() => _collection = value),
        ),
        SizedBox(height: context.spacing.s),
        AxiButton.ghost(
          onPressed: busy ? null : () => unawaited(_createFolder()),
          leading: const Icon(LucideIcons.folderPlus),
          child: Text(l10n.folderCreateTitle),
        ),
        SizedBox(height: context.spacing.m),
        Row(
          children: [
            Expanded(child: Text(l10n.emailRecipientRuleEnabled)),
            AxiSwitch(
              value: _enabled,
              onChanged: busy
                  ? null
                  : (value) => setState(() => _enabled = value),
            ),
          ],
        ),
        SizedBox(height: context.spacing.m),
        Text(l10n.emailRecipientRuleScope, style: context.textTheme.muted),
        if (_collection case final collection?) ...[
          SizedBox(height: context.spacing.s),
          Text(
            l10n.emailRecipientRuleSummary(
              _address.text,
              state.collectionTitle(collection, l10n),
            ),
            style: context.textTheme.muted,
          ),
        ],
        if (state.ruleFailed) ...[
          SizedBox(height: context.spacing.s),
          Text(
            l10n.emailRecipientRuleSaveFailed,
            style: context.textTheme.small.copyWith(
              color: context.colorScheme.destructive,
            ),
          ),
        ],
      ],
    );
  }
}
