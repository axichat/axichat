// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/database.dart';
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
    child: BlocProvider.value(
      value: context.read<FoldersCubit>(),
      child: child,
    ),
  );
  return showAdaptiveBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showCloseButton: false,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => sheet,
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
                if (rule.recipientAddress case final recipient?)
                  Text(
                    l10n.commonLabeledValue(
                      l10n.emailRecipientRuleAddress,
                      recipient,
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

enum _RuleRecipientCondition { address, subaddress }

class _RecipientRuleEditorState extends State<_RecipientRuleEditor> {
  late final TextEditingController _from;
  late final TextEditingController _recipient;
  late final TextEditingController _tag;
  late final String _ruleId;
  String? _account;
  String? _collection;
  late bool _enabled;
  _RuleRecipientCondition _condition = _RuleRecipientCondition.address;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _ruleId = rule == null ? const Uuid().v4() : rule.ruleId;
    _account = rule == null ? widget.accountJid : rule.accountJid;
    _collection = rule?.collectionId;
    _enabled = rule?.enabled ?? true;
    _from = TextEditingController(
      text: rule?.matchFrom == true ? rule!.address : null,
    );
    final recipient = switch (rule) {
      null => widget.address,
      final rule when rule.matchFrom => rule.recipientAddress,
      final rule => rule.address,
    };
    _recipient = TextEditingController(text: recipient);
    final mailbox = _account;
    final tag = mailbox != null && recipient != null
        ? emailSubaddressTag(recipient, mailbox: mailbox)
        : null;
    if (tag != null) {
      _condition = _RuleRecipientCondition.subaddress;
    }
    _tag = TextEditingController(text: tag);
  }

  @override
  void dispose() {
    _from.dispose();
    _recipient.dispose();
    _tag.dispose();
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
      recipientAddress: rule.recipientAddress,
      deleted: true,
    );
    if (!mounted || !deleted) return;
    Navigator.of(context).pop();
  }

  String? _subaddressForTag(String tag) {
    final account = addressAutocompleteParts(validatedEmailAddress(_account));
    if (account == null || tag.isEmpty) return null;
    return validatedEmailAddress(
      '${account.localPart}+$tag@${account.domainPart}',
    );
  }

  String? get _recipientAddress => switch (_condition) {
    _RuleRecipientCondition.address => validatedEmailAddress(_recipient.text),
    _RuleRecipientCondition.subaddress => _subaddressForTag(_tag.text.trim()),
  };

  void _updateInput(String _) {
    context.read<FoldersCubit>().clearRuleFailure();
    setState(() {});
  }

  Future<void> _save() async {
    if (context.explainDisabledEdit(context.settingOfflineReason)) return;
    final account = _account;
    final collection = _collection;
    final from = validatedEmailAddress(_from.text);
    final recipient = _recipientAddress;
    if (account == null || collection == null) return;
    final String address;
    if (from != null) {
      address = from;
    } else if (recipient != null) {
      address = recipient;
    } else {
      return;
    }
    final saved = await context.read<FoldersCubit>().saveRecipientRule(
      ruleId: _ruleId,
      accountJid: account,
      address: address,
      collectionId: collection,
      enabled: _enabled,
      matchFrom: from != null,
      recipientAddress: from == null ? null : recipient,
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
    final offlineReason = context.settingOfflineReason;
    final validFrom = validatedEmailAddress(_from.text);
    final validRecipient = _recipientAddress;
    final enteredRecipient = _condition == _RuleRecipientCondition.address
        ? _recipient.text.trim()
        : _tag.text.trim();
    final fromInvalid = _from.text.trim().isNotEmpty && validFrom == null;
    final recipientInvalid =
        enteredRecipient.isNotEmpty && validRecipient == null;
    final validConditions =
        !fromInvalid &&
        !recipientInvalid &&
        (validFrom != null || validRecipient != null);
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
              !state.mailboxes.contains(_account) ||
              !folders.any((folder) => folder.id == _collection) ||
              !validConditions
          ? null
          : () => unawaited(_save()),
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
                AxiDropdownOption(
                  value: mailbox,
                  label: mailbox,
                  enabled: state.mailboxes.contains(mailbox),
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
        Text(
          l10n.chatForwardedFromLabel,
          style: context.textTheme.small.strong,
        ),
        SizedBox(height: context.spacing.s),
        AxiInput(
          controller: _from,
          onChanged: _updateInput,
          enabled: !busy,
          variant: AxiInputVariant.outlined,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          semanticsLabel: l10n.chatForwardedFromLabel,
          placeholder: Text(l10n.externalEmailAccountAddressLabel),
        ),
        if (fromInvalid) AxiErrorText(l10n.externalEmailAccountInvalidAddress),
        SizedBox(height: context.spacing.m),
        Text(
          l10n.recipientsFallbackLabel,
          style: context.textTheme.small.strong,
        ),
        SizedBox(height: context.spacing.s),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.sizing.inputHeight),
          child: AxiDropdown<_RuleRecipientCondition>(
            widthBehavior: AxiButtonWidth.expand,
            buttonSize: AxiButtonSize.regular,
            value: _condition,
            enabled: !busy,
            semanticLabel: l10n.recipientsFallbackLabel,
            options: [
              AxiDropdownOption(
                value: _RuleRecipientCondition.address,
                label: l10n.emailRecipientRuleAddress,
              ),
              AxiDropdownOption(
                value: _RuleRecipientCondition.subaddress,
                label: l10n.emailRecipientRuleSubaddress,
              ),
            ],
            onChanged: (value) => setState(() => _condition = value),
          ),
        ),
        SizedBox(height: context.spacing.s),
        if (_condition == _RuleRecipientCondition.address)
          AxiInput(
            controller: _recipient,
            onChanged: _updateInput,
            enabled: !busy,
            variant: AxiInputVariant.outlined,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            semanticsLabel: l10n.emailRecipientRuleAddress,
            placeholder: Text(l10n.externalEmailAccountAddressLabel),
          )
        else ...[
          AxiInput(
            controller: _tag,
            onChanged: _updateInput,
            enabled: !busy && _account != null,
            variant: AxiInputVariant.outlined,
            autocorrect: false,
            semanticsLabel: l10n.emailRecipientRuleTag,
            placeholder: Text(l10n.emailRecipientRuleTag),
          ),
          if (validRecipient != null)
            Text(validRecipient, style: context.textTheme.supporting),
          Text(
            l10n.emailRecipientRuleSubaddressHelp(switch (_subaddressForTag(
              l10n.emailRecipientRuleExampleTag,
            )) {
              final example? => example,
              null => l10n.emailRecipientRuleExampleAddress,
            }),
            style: context.textTheme.supporting,
          ),
        ],
        if (recipientInvalid)
          AxiErrorText(l10n.externalEmailAccountInvalidAddress),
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
              for (final id in collections)
                AxiDropdownOption(
                  value: id,
                  label: state.collectionTitle(id, l10n),
                  enabled: folders.any((folder) => folder.id == id),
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
