// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

Future<void> showRecipientFolderRuleEditor(
  BuildContext context, {
  RecipientFolderRule? rule,
  String? accountJid,
  String? address,
}) {
  context.read<FoldersCubit>().clearRuleFailure();
  return _showRulesSheet(
    context,
    _RecipientRuleEditor(rule: rule, accountJid: accountJid, address: address),
  );
}

Future<void> showRecipientFolderRules(BuildContext context) =>
    _showRulesSheet(context, const _RecipientRulesList());

Future<void> _showRulesSheet(BuildContext context, Widget child) {
  final sheet = ShadTheme(
    data: ShadTheme.of(context),
    child: RepositoryProvider.value(
      value: context.read<XmppService>(),
      child: BlocProvider.value(
        value: context.read<FoldersCubit>(),
        child: child,
      ),
    ),
  );
  return showAdaptiveBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showCloseButton: false,
    surfacePadding: .zero,
    builder: (_) => sheet,
  );
}

class _RecipientRulesList extends StatelessWidget {
  const _RecipientRulesList();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<FoldersCubit>().state;
    final l10n = context.l10n;
    late final titles = state.activeCollectionTitles(l10n);
    late final mailboxes = state.mailboxes.toSet();
    return AxiSheetScaffold.scroll(
      header: AxiSheetHeader(
        title: Text(l10n.emailRecipientRules),
        onClose: () => Navigator.of(context).maybePop(),
      ),
      footer: Padding(
        padding: .all(context.spacing.m),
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
              crossAxisAlignment: .start,
              children: [
                if (rule.conditions.senders.isNotEmpty)
                  Text(
                    l10n.commonLabeledValue(
                      l10n.chatForwardedFromLabel,
                      rule.conditions.senders.join(', '),
                    ),
                  ),
                if (rule.conditions.recipients.isNotEmpty)
                  Text(
                    l10n.commonLabeledValue(
                      l10n.emailRecipientRuleAddress,
                      rule.conditions.recipients.join(', '),
                    ),
                  ),
                Text(rule.accountJid, style: context.textTheme.muted),
                Text(
                  l10n.emailRecipientRuleDestination(
                    titles[rule.collectionId] ??
                        l10n.emailRecipientFolderUnavailable,
                  ),
                  style: context.textTheme.muted,
                ),
                if (!rule.enabled)
                  Text(
                    l10n.emailRecipientRuleDisabled,
                    style: context.textTheme.muted,
                  ),
                if (!mailboxes.contains(rule.accountJid))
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
  final _from = TextEditingController();
  final _recipient = TextEditingController();
  final _senders = <String>{};
  final _recipients = <String>{};
  late final String _ruleId;
  String? _account;
  String? _collection;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _ruleId = rule == null ? const Uuid().v4() : rule.ruleId;
    _account = rule == null ? widget.accountJid : rule.accountJid;
    _collection = rule?.collectionId;
    _enabled = rule?.enabled ?? true;
    if (rule != null) {
      _senders.addAll(rule.conditions.senders);
      _recipients.addAll(rule.conditions.recipients);
    } else if (widget.address case final address?) {
      final normalized = RecipientRuleConditions.address(address);
      if (normalized == null) {
        _recipient.text = address;
      } else {
        _recipients.add(normalized);
      }
    }
  }

  @override
  void dispose() {
    _from.dispose();
    _recipient.dispose();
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
      conditions: rule.conditions,
      collectionId: rule.collectionId,
      enabled: rule.enabled,
      deleted: true,
    );
    if (!mounted || !deleted) return;
    Navigator.of(context).pop();
  }

  String? _recipientAddress(String raw) {
    final value = raw.trim();
    if (value.contains('@')) return RecipientRuleConditions.address(value);
    final mailbox = addressAutocompleteParts(validatedEmailAddress(_account));
    final tag = value.startsWith('+') ? value.substring(1) : value;
    if (mailbox == null || tag.isEmpty) return null;
    return RecipientRuleConditions.address(
      '${mailbox.localPart}+$tag@${mailbox.domainPart}',
    );
  }

  void _updateInput() {
    context.read<FoldersCubit>().clearRuleFailure();
    setState(() {});
  }

  bool _add(Set<String> addresses, String? address) {
    if (address == null) return false;
    context.read<FoldersCubit>().clearRuleFailure();
    setState(() => addresses.add(address));
    return true;
  }

  void _remove(Set<String> addresses, String key) {
    context.read<FoldersCubit>().clearRuleFailure();
    setState(() => addresses.remove(key));
  }

  Future<void> _save(RecipientRuleConditions conditions) async {
    if (context.explainDisabledEdit(context.settingOfflineReason)) return;
    final account = _account;
    final collection = _collection;
    if (account == null || collection == null) return;
    final saved = await context.read<FoldersCubit>().saveRecipientRule(
      ruleId: _ruleId,
      accountJid: account,
      conditions: conditions,
      collectionId: collection,
      enabled: _enabled,
    );
    if (!mounted || !saved) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<FoldersCubit>().state;
    final l10n = context.l10n;
    final titles = state.activeCollectionTitles(l10n);
    final mailboxes = state.mailboxes.toSet();
    final busy = state.ruleSaving || state.loadingActions.isNotEmpty;
    final offlineReason = context.settingOfflineReason;
    final from = RecipientRuleConditions.address(_from.text);
    final to = _recipientAddress(_recipient.text);
    final fromInvalid = _from.text.trim().isNotEmpty && from == null;
    final recipientInvalid = _recipient.text.trim().isNotEmpty && to == null;
    final conditions = fromInvalid || recipientInvalid
        ? null
        : RecipientRuleConditions.parse(
            senders: [..._senders, ?from],
            recipients: [..._recipients, ?to],
          );
    final editing = widget.rule != null;
    final saveButton = AxiButton.primary(
      widthBehavior: editing
          ? AxiButtonWidth.fitWithProgress
          : context.dialogSubmitWidth,
      loading: state.ruleSaving,
      disabledReason: offlineReason,
      onPressed:
          busy ||
              offlineReason != null ||
              !mailboxes.contains(_account) ||
              !titles.containsKey(_collection) ||
              conditions == null
          ? null
          : () => unawaited(_save(conditions)),
      child: Text(l10n.commonSave),
    );
    return AxiSheetScaffold.scroll(
      header: AxiSheetHeader(
        title: Text(
          widget.rule == null
              ? l10n.emailRecipientRuleCreate
              : l10n.emailRecipientRuleEdit,
        ),
        onClose: busy ? null : () => Navigator.of(context).maybePop(),
      ),
      footer: AxiSheetActions(
        primaryAction: editing ? null : saveButton,
        children: [
          if (editing)
            AxiButton.destructive(
              onPressed: busy || offlineReason != null
                  ? null
                  : () => unawaited(_delete()),
              child: Text(l10n.commonDelete),
            ),
          if (editing) const Spacer(),
          if (editing) saveButton,
        ],
      ),
      children: [
        if (editing) ...[
          AxiSettingsRow(
            title: l10n.emailRecipientRuleEnabled,
            control: SyncedEditControl(
              reason: offlineReason,
              child: AxiSwitch(
                value: _enabled,
                enabled: !busy && offlineReason == null,
                onChanged: (value) => setState(() => _enabled = value),
              ),
            ),
          ),
          SizedBox(height: context.spacing.s),
        ],
        _RequiredRuleLabel(l10n.emailRecipientMailbox),
        if (state.mailboxes.isEmpty)
          Text(
            l10n.emailRecipientRuleNoMailbox,
            style: context.textTheme.muted,
          ),
        SizedBox(height: context.spacing.s),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.sizing.inputHeight),
          child: AxiDropdown<String?>(
            widthBehavior: AxiButtonWidth.expand,
            buttonSize: AxiButtonSize.regular,
            value: _account,
            enabled: !busy && state.mailboxes.isNotEmpty,
            semanticLabel: l10n.emailRecipientMailbox,
            options: [
              AxiDropdownOption(
                value: null,
                label: l10n.emailRecipientMailboxChoose,
              ),
              for (final mailbox in mailboxes)
                AxiDropdownOption(value: mailbox, label: mailbox),
              if (_account case final account?
                  when !mailboxes.contains(account))
                AxiDropdownOption(
                  value: account,
                  label: account,
                  enabled: false,
                ),
            ],
            onChanged: (value) => setState(() => _account = value),
          ),
        ),
        SizedBox(height: context.spacing.m),
        Text(
          l10n.emailRecipientRuleConditions,
          style: context.textTheme.supporting,
        ),
        SizedBox(height: context.spacing.m),
        AxiSheetBodyItem(
          horizontalPadding: .zero,
          child: _RuleAddressBar(
            mailbox: _account,
            bySender: true,
            controller: _from,
            addresses: _senders,
            invalid: fromInvalid,
            enabled: !busy,
            onInputChanged: _updateInput,
            resolveAddress: RecipientRuleConditions.address,
            onAdd: (value) => _add(_senders, value),
            onRemove: (key) => _remove(_senders, key),
          ),
        ),
        SizedBox(height: context.spacing.m),
        AxiSheetBodyItem(
          horizontalPadding: .zero,
          child: _RuleAddressBar(
            mailbox: _account,
            bySender: false,
            controller: _recipient,
            addresses: _recipients,
            invalid: recipientInvalid,
            enabled: !busy,
            onInputChanged: _updateInput,
            resolveAddress: _recipientAddress,
            onAdd: (value) => _add(_recipients, value),
            onRemove: (key) => _remove(_recipients, key),
          ),
        ),
        SizedBox(height: context.spacing.s),
        Text(
          to != null && !_recipient.text.contains('@')
              ? to
              : l10n.emailRecipientRuleSubaddressHelp(
                  l10n.emailRecipientRuleExampleTag,
                  _recipientAddress(l10n.emailRecipientRuleExampleTag) ??
                      l10n.emailRecipientRuleExampleAddress,
                ),
          style: context.textTheme.supporting,
        ),
        SizedBox(height: context.spacing.m),
        AxiAdaptiveRow(
          leading: _RequiredRuleLabel(l10n.folderPickerTitle),
          trailing: AxiButton.ghost(
            size: AxiButtonSize.sm,
            minTapTargetHeight: context.sizing.iconButtonTapTarget,
            disabledReason: offlineReason,
            onPressed: busy || offlineReason != null
                ? null
                : () => unawaited(_createFolder()),
            leading: const Icon(LucideIcons.folderPlus),
            child: Text(l10n.folderCreateTitle),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.sizing.inputHeight),
          child: AxiDropdown<String?>(
            widthBehavior: AxiButtonWidth.expand,
            buttonSize: AxiButtonSize.regular,
            value: _collection,
            enabled: !busy,
            semanticLabel: l10n.folderPickerTitle,
            options: [
              AxiDropdownOption(
                value: null,
                label: l10n.emailRecipientFolderChoose,
              ),
              for (final entry in titles.entries)
                AxiDropdownOption(value: entry.key, label: entry.value),
              if (_collection case final id? when !titles.containsKey(id))
                AxiDropdownOption(
                  value: id,
                  label: l10n.emailRecipientFolderUnavailable,
                  enabled: false,
                ),
            ],
            onChanged: (value) => setState(() => _collection = value),
          ),
        ),
        SizedBox(height: context.spacing.s),
        Text(l10n.emailRecipientRuleScope, style: context.textTheme.supporting),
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

class _RuleAddressBar extends StatelessWidget {
  const _RuleAddressBar({
    required this.mailbox,
    required this.bySender,
    required this.controller,
    required this.addresses,
    required this.invalid,
    required this.enabled,
    required this.resolveAddress,
    required this.onAdd,
    required this.onInputChanged,
    required this.onRemove,
  });

  final String? mailbox;
  final bool bySender;
  final TextEditingController controller;
  final Set<String> addresses;
  final bool invalid;
  final bool enabled;
  final VoidCallback onInputChanged;
  final String? Function(String) resolveAddress;
  final bool Function(String?) onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocProvider(
      key: ValueKey(mailbox),
      create: (context) => EmailRecipientPickerCubit(
        messageService: context.read<XmppService>(),
        accountJid: mailbox,
        bySender: bySender,
      ),
      child: BlocBuilder<EmailRecipientPickerCubit, EmailRecipientPickerState>(
        builder: (_, state) => RecipientChipsBar(
          headerLabel: bySender
              ? l10n.chatForwardedFromLabel
              : l10n.emailRecipientRuleAddress,
          inputController: controller,
          onInputChanged: onInputChanged,
          inputHint: bySender
              ? l10n.externalEmailAccountAddressLabel
              : l10n.emailRecipientRuleAddressHint,
          inputError: invalid ? l10n.externalEmailAccountInvalidAddress : null,
          editingEnabled: enabled,
          suggestionScope: RecipientSuggestionScope.emailRules,
          deliveryMode: RecipientDeliveryMode.email,
          recipients: [
            for (final address in addresses)
              ComposerRecipient(
                target: Contact.address(
                  address: address,
                  transport: MessageTransport.email,
                ),
                recipientKey: ComposerRecipientKey(address),
              ),
          ],
          availableChats: const [],
          databaseSuggestionAddresses: state.matchingAddresses,
          latestStatuses: const {},
          selfIdentity: const SelfAvatar(),
          resolveRuleAddress: resolveAddress,
          onRecipientAdded: (value) => onAdd(resolveAddress(value)),
          onRecipientRemoved: onRemove,
        ),
      ),
    );
  }
}

class _RequiredRuleLabel extends StatelessWidget {
  const _RequiredRuleLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: context.spacing.s,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(label, style: context.textTheme.small.strong),
      Text(
        context.l10n.emailRecipientRuleRequired,
        style: context.textTheme.supporting,
      ),
    ],
  );
}
