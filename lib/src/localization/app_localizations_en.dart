// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get emailSenderImagePreferenceSaveFailed =>
      'Couldn’t save the image preference for this sender.';

  @override
  String get syncedSettingOffline =>
      'Reconnect this account to change this setting.';

  @override
  String get syncedContactOffline =>
      'Reconnect this account to change contacts.';

  @override
  String get emailExternalImagesHidden => 'External images are hidden';

  @override
  String get emailShowImagesOnce => 'Show once';

  @override
  String get emailAlwaysShowSenderImages => 'Always show for this sender';

  @override
  String get attachmentUseDefaults => 'Use defaults';

  @override
  String get attachmentDocumentsLabel => 'Documents';

  @override
  String get attachmentArchivesLabel => 'Archives';

  @override
  String attachmentDefaultTypes(String types) {
    return 'Default file types: $types';
  }

  @override
  String get attachmentNoAutoDownloads => 'No automatic downloads';

  @override
  String get attachmentRequestRestriction =>
      'Move this conversation to your inbox to download attachments.';

  @override
  String get attachmentSpamRestriction =>
      'Attachments are unavailable in Spam.';

  @override
  String get attachmentBlockRestriction =>
      'Unblock this conversation to download attachments.';

  @override
  String get attachmentImagesInChatsHint =>
      'Auto-download images in the inbox, including those from new senders.';

  @override
  String get recipientProtocolConflict =>
      'Remove this recipient before choosing a different delivery method.';

  @override
  String get recipientsPreferEmail => 'Prefer Email';

  @override
  String get recipientsPreferXmpp => 'Prefer XMPP';

  @override
  String get recipientProtocolFixed =>
      'This conversation already uses a different delivery method.';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return '$address can’t be blocked using $protocol.';
  }

  @override
  String get blocklistBlockOn => 'Block on';

  @override
  String get blocklistOwnXmppAddress =>
      'You can’t block your own XMPP address on this account.';

  @override
  String get blocklistAllMyAccounts => 'All my accounts';

  @override
  String get blocklistAddresses => 'Addresses';

  @override
  String get historySentLabel => 'Sent';

  @override
  String historyChecked(int n) {
    return '$n checked';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '$n/$total checked';
  }

  @override
  String get historyProviderSentFolder => 'Marked as Sent by your provider';

  @override
  String get historyFolderListHelp => 'Which folders are listed?';

  @override
  String get historyCountHelp => 'Why are the counts different?';

  @override
  String get historySkippedHelp =>
      'These emails weren’t added to a conversation. Possible reasons include unreadable content, addresses that couldn’t be matched, or a sending address awaiting confirmation.';

  @override
  String historyStoredCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n messages on this device',
      one: '1 message on this device',
      zero: 'No messages on this device yet',
    );
    return '$_temp0';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return 'Current Sent folder: $folder';
  }

  @override
  String get historyUseFolder => 'Use this folder';

  @override
  String get historyFolderOptions =>
      'Inbox is imported separately. The list shows other readable folders, except those marked as Trash, Junk, Drafts, All Mail or Flagged. The other folders stay on the server.';

  @override
  String get historyXmppCheckedHelp =>
      'The archive can also contain receipts, chat updates and messages already on this device.';

  @override
  String get historyEmailCheckedHelp =>
      'Emails already on this device are skipped when counting new imports.';

  @override
  String historyImportedTotal(int n) {
    return '$n imported';
  }

  @override
  String get historySyncFailed => 'History sync failed';

  @override
  String get historyRetry => 'Retry history';

  @override
  String get historyInboxLabel => 'Inbox';

  @override
  String get historyNoSentFolder => 'Sent folder unavailable';

  @override
  String get historyReviewAliases => 'Review aliases';

  @override
  String get historySelectSentFolder => 'Choose Sent folder';

  @override
  String get historySentUnavailable => 'No Sent folder is available to import.';

  @override
  String historyConfirmAlias(String address) {
    return 'Use $address as an alias for this mailbox’s history';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return 'The domain $domain is blocked. Manage this rule in Settings → Blocklist.';
  }

  @override
  String get blocklistManage => 'Manage blocking';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return 'Removed the block for $address ($scope).';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return 'Removed the block for $address ($scope). Still blocked on $remaining.';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => 'Mailing list';

  @override
  String get homeTabNew => 'New';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return 'Applies to $mailbox.';
  }

  @override
  String get emailGlobalBlockManagement =>
      'This sender is blocked on all email accounts. Manage this rule in Settings → Blocklist.';

  @override
  String get blocklistChooseTarget => 'Choose where to block';

  @override
  String get blocklistSaveFailed =>
      'The server applied the change. The blocklist could not be saved on this device.';

  @override
  String get emailBlockAllAccountsDescription =>
      'Applies to this sender across all your email accounts in Axichat.';

  @override
  String get emailBlockRuleChanged => 'The saved block setting changed.';

  @override
  String get emailBlockProjectionPending =>
      'Saved in Axichat. Mailbox changes are waiting to sync.';

  @override
  String get spamSourceProviderShort => 'Provider Spam';

  @override
  String get spamSourceAxichatShort => 'Axichat spam rule';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count sending accounts';
  }

  @override
  String get draftSendingAccountUnselected => 'Sending account not selected';

  @override
  String get senderNotSaved => 'Not in your contacts';

  @override
  String get senderSaved => 'Saved in Contacts';

  @override
  String get senderInChats => 'In inbox';

  @override
  String get senderActionUnavailable =>
      'This action is unavailable for this account.';

  @override
  String get senderContactRequired =>
      'Remove this contact before moving the conversation to Unknown senders.';

  @override
  String get senderContactUpdateFailed => 'Could not update this contact.';

  @override
  String get providerSpamMovedToInbox => 'Moved to the mailbox’s Inbox.';

  @override
  String get providerSpamMovedToSpam =>
      'Moved to the mailbox’s Spam/Junk folder.';

  @override
  String get spamProviderStillFiltered =>
      'This conversation is still filtered in Axichat.';

  @override
  String messageRequestsSummary(int conversations, int unread) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations conversations',
      one: '1 conversation',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unread,
      locale: localeName,
      other: '$unread unread messages',
      one: '1 unread message',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get chatAxichatInviteAddCompact => 'Add Axichat invitation';

  @override
  String get conversationAccountXmppOnly => 'XMPP only';

  @override
  String get recipientTransportsMixed => 'Mixed';

  @override
  String get recipientModeConflict =>
      'Move or remove recipients in the other section first.';

  @override
  String recipientMoveToTransport(String transport) {
    return 'Move to $transport';
  }

  @override
  String get noSendingAccountForRecipients =>
      'No account can reach all recipients.';

  @override
  String get conversationAccountEmailOnly => 'Email only';

  @override
  String get conversationAccountMixedTransports =>
      'Mixed recipients not supported';

  @override
  String get conversationAccountDisabled => 'Disabled in Settings';

  @override
  String get conversationAccountSignInRequired => 'Sign in again';

  @override
  String get conversationAccountAccessUnknown =>
      'Could not confirm email sending access';

  @override
  String get conversationAccountPlanRestricted =>
      'External sending access is unavailable';

  @override
  String get conversationAccountCurrent => 'Current';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return 'Remove $chatTitle from the chat list? Messages will be kept unless you also choose to delete them.';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Remove # chats from the chat list? Messages will be kept unless you also choose to delete them.',
      one:
          'Remove 1 chat from the chat list? Messages will be kept unless you also choose to delete them.',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => 'Sending access';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => 'Unavailable';

  @override
  String get settingsSubscriptionManagement =>
      'Manage your subscription at axi.chat.';

  @override
  String get chatSettingsChattingWith => 'Chatting with';

  @override
  String get chatSettingsSendingFrom => 'Sending from';

  @override
  String get linkedAccountsPushNotice =>
      'Notifications from connected accounts depend on this device checking for new messages.';

  @override
  String get meetingConferenceLabel => 'Online access';

  @override
  String get meetingConferenceLinkLabel => 'Video or call link';

  @override
  String get meetingJoinConference => 'Join meeting';

  @override
  String get meetingDialInLabel => 'Dial-in';

  @override
  String get meetingEventPageLabel => 'Event page';

  @override
  String get meetingConferenceInvalid => 'Enter a valid, complete call link.';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return 'Delete $chatTitle and its messages from this device only?';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete # chats and their messages from this device only?',
      one: 'Delete 1 chat and its messages from this device only?',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => 'Completed tasks hidden.';

  @override
  String get calendarCompletedTasksShown => 'Completed tasks shown.';

  @override
  String get calendarNothingToUndo => 'No changes to undo.';

  @override
  String get calendarNothingToRedo => 'No changes to redo.';

  @override
  String get calendarAlreadyOnToday => 'The calendar is already on today.';

  @override
  String get chatDeleteForMe => 'Delete on this device';

  @override
  String get chatDeleteForMeConfirm =>
      'Delete this message from this device? It will remain on your other devices.';

  @override
  String get chatDeleteEmail => 'Delete email';

  @override
  String get chatMailboxDeletionUnavailable =>
      'The mailbox copy of this email could not be identified.';

  @override
  String get chatDeleteEmailConfirm =>
      'Delete this email from this device and your mailbox? Downloaded copies on other devices may remain.';

  @override
  String get chatDeletionSuccess => 'Message deleted.';

  @override
  String get chatDeletionFailed => 'Could not delete the message. Try again.';

  @override
  String get notificationChannelTransfers => 'Transfers';

  @override
  String get calendarPriorityLabel => 'Priority';

  @override
  String get keyboardShortcutNextControl => 'Next control';

  @override
  String get keyboardShortcutPreviousControl => 'Previous control';

  @override
  String get keyboardShortcutNextRegion => 'Next section';

  @override
  String get keyboardShortcutPreviousRegion => 'Previous section';

  @override
  String get keyboardShortcutMoveWithinList => 'Move within lists and menus';

  @override
  String get keyboardShortcutCloseSurface => 'Close menu or dialog';

  @override
  String get keyboardShortcutAddRecipient => 'Add recipient';

  @override
  String get chatAxichatInviteAction => 'Invite to Axichat';

  @override
  String get chatAxichatInvitePrompt => 'Invite to Axichat';

  @override
  String get chatAxichatInviteAdd => 'Add invitation text';

  @override
  String get chatAxichatInviteDismiss => 'Dismiss invitation prompt';

  @override
  String chatAxichatInviteBody(String url) {
    return 'Message me on Axichat: $url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed =>
      'Couldn\'t update your invitation preference. Please try again.';

  @override
  String get calendarReminderInactiveStart =>
      'Inactive until a start time is set.';

  @override
  String get calendarReminderInactiveDeadline =>
      'Inactive until a deadline is set.';

  @override
  String get calendarReminderSelectionInactive =>
      'Reminders stay inactive on tasks without the corresponding start or deadline.';

  @override
  String get meetingLocalRemindersTitle => 'Your reminders';

  @override
  String get meetingReminderSaveFailed =>
      'Could not save your reminder preferences. Try again.';

  @override
  String get meetingEndedReadOnly =>
      'This meeting has ended. You can no longer change it.';

  @override
  String get meetingReminderNotSaved =>
      'Your reminder changes weren’t saved before the meeting ended.';

  @override
  String get meetingReviewOutdated =>
      'The meeting changed while you were reviewing it. Review it again before sending.';

  @override
  String get meetingPreviousSendCompleted =>
      'Previous email submitted for sending';

  @override
  String get meetingPreviousSendFailed => 'Previous send: failed';

  @override
  String get meetingPreviousSendNotAttempted => 'Previous send: not attempted';

  @override
  String get meetingFloatingTimeZoneHint =>
      'Leave blank for floating time (no time zone).';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => 'File';

  @override
  String get desktopMenuEdit => 'Edit';

  @override
  String get desktopMenuView => 'View';

  @override
  String get desktopMenuWindow => 'Window';

  @override
  String get desktopMenuSettings => 'Settings…';

  @override
  String get commonUndo => 'Undo';

  @override
  String get commonRedo => 'Redo';

  @override
  String get homeTabChats => 'Chats';

  @override
  String get homeTabContacts => 'Contacts';

  @override
  String get homeBottomNavHome => 'Home';

  @override
  String get homeTabDrafts => 'Drafts';

  @override
  String get homeTabFolders => 'Folders';

  @override
  String get homeTabImportant => 'Important';

  @override
  String get homeTabSpam => 'Spam';

  @override
  String get homeTabBlocked => 'Blocked';

  @override
  String get homeFoldersCustomComingSoon => 'Custom folders coming soon';

  @override
  String get folderPickerTitle => 'Add to folder';

  @override
  String get folderPickerEmpty => 'Create a folder to save this message.';

  @override
  String get folderPickerAddFailed =>
      'Could not add this message to the folder.';

  @override
  String get folderPickerUpdateFailed => 'Could not update this folder.';

  @override
  String get folderPickerRuleDerived => 'Applied by contact rule';

  @override
  String get folderSystemReceipts => 'Receipts';

  @override
  String get folderSystemMarketing => 'Marketing';

  @override
  String get folderSystemNewsletters => 'Newsletters';

  @override
  String get folderCreateTitle => 'New folder';

  @override
  String get folderCreateAction => 'Create';

  @override
  String get folderCreateAndAddAction => 'Create and add';

  @override
  String get folderCreateFailed => 'Could not create this folder.';

  @override
  String get folderNameLabel => 'Folder name';

  @override
  String get folderNameEmptyError => 'Enter a folder name.';

  @override
  String get folderNameReservedError => 'That folder name is reserved.';

  @override
  String get folderNameDuplicateError =>
      'A folder with that name already exists.';

  @override
  String get folderNameTooLongError =>
      'Folder names must be 128 bytes or less.';

  @override
  String get folderMessagesEmpty => 'No messages in this folder yet';

  @override
  String get folderRemoveMessage => 'Remove from folder';

  @override
  String get folderRemoveMessageFailed =>
      'Could not remove this message from the folder.';

  @override
  String get contactFolderRuleAction => 'File incoming items in...';

  @override
  String get contactFolderRuleMessagesAction => 'File incoming messages in...';

  @override
  String get contactFolderRuleEmailsAction => 'File incoming emails in...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction =>
      'File incoming messages and emails in...';

  @override
  String get contactFolderRuleTitle => 'File incoming items in folder';

  @override
  String get contactFolderRuleMessagesTitle =>
      'File incoming messages in folder';

  @override
  String get contactFolderRuleEmailsTitle => 'File incoming emails in folder';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle =>
      'File incoming messages and emails in folder';

  @override
  String get contactFolderRuleClear => 'Clear rule';

  @override
  String get contactFolderRuleFailed =>
      'Could not update this contact folder rule.';

  @override
  String get homeNoModules => 'No modules available';

  @override
  String get homeRailShowMenu => 'Show menu';

  @override
  String get homeRailHideMenu => 'Hide menu';

  @override
  String get homeSplitResizeLeftPane => 'Resize left pane';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return 'Left pane width: $percent%';
  }

  @override
  String get homeRailCalendar => 'Calendar';

  @override
  String get homeSyncTooltip => 'Sync now';

  @override
  String get homeSearchPlaceholderTabs => 'Search tabs';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return 'Search $tab';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder =>
      'Search on-device messages';

  @override
  String homeSearchFilterLabel(Object filter) {
    return 'Filter: $filter';
  }

  @override
  String get blocklistFilterAll => 'All blocked';

  @override
  String get draftsFilterAll => 'All drafts';

  @override
  String get draftsFilterAttachments => 'With attachments';

  @override
  String get chatsFilterAll => 'All';

  @override
  String get chatsFilterContacts => 'Contacts';

  @override
  String get chatsFilterNonContacts => 'Others';

  @override
  String get chatsFilterXmppOnly => 'Chat';

  @override
  String get chatsFilterEmailOnly => 'Email';

  @override
  String get chatsFilterHidden => 'Hidden';

  @override
  String get spamFilterAll => 'All spam';

  @override
  String get spamFilterEmail => 'Email';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => 'Direct only';

  @override
  String get chatFilterAllWithContact => 'All with contact';

  @override
  String get chatSearchMessages => 'Search messages';

  @override
  String get chatSearchOnDeviceEmailPlaceholder => 'Search on-device email';

  @override
  String get chatSearchSortNewestFirst => 'Newest first';

  @override
  String get chatSearchSortOldestFirst => 'Oldest first';

  @override
  String get chatSearchAnySubject => 'Any subject';

  @override
  String get chatSearchExcludeSubject => 'Exclude subject';

  @override
  String get chatSearchImportantOnly => 'Important only';

  @override
  String get chatSearchFailed => 'Search failed';

  @override
  String get chatSearchInProgress => 'Searching…';

  @override
  String get chatSearchEmptyPrompt =>
      'Matches will appear in the conversation below.';

  @override
  String get chatSearchNoMatches =>
      'No matches. Adjust filters or try another query.';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches shown below.',
      one: '$count match shown below.',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return 'Run email history import from $location to include older email.';
  }

  @override
  String filterTooltip(Object label) {
    return 'Filter • $label';
  }

  @override
  String get chatSearchClose => 'Close search';

  @override
  String get chatEmailWebViewTipTitle => 'View full email';

  @override
  String get chatEmailWebViewTipDescription =>
      'Tap the message bubble to open the full email view.';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonClear => 'Clear';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConnect => 'Connect';

  @override
  String get commonSort => 'Sort';

  @override
  String get commonFilter => 'Filter';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label: $value';
  }

  @override
  String get spamEmpty => 'No spam yet';

  @override
  String get spamMoveToInbox => 'Not spam';

  @override
  String get spamMoveToastTitle => 'Updated';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat no longer marks $chatTitle as spam.';
  }

  @override
  String get chatSpamUpdateFailed => 'Failed to update spam status.';

  @override
  String chatSpamSent(Object chatTitle) {
    return 'Sent $chatTitle to spam.';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return 'Removed the sender filter for $chatTitle.';
  }

  @override
  String get chatSpamReportedTitle => 'Reported';

  @override
  String get chatSpamRestoredTitle => 'Restored';

  @override
  String get chatMembersLoading => 'Loading members';

  @override
  String get chatMembersLoadingEllipsis => 'Loading members…';

  @override
  String get chatAttachmentConfirmTitle => 'Load attachment?';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return 'Only load attachments from senders you trust.\n\nContinue loading from $sender?';
  }

  @override
  String get chatAttachmentConfirmButton => 'Load';

  @override
  String get attachmentGalleryRosterTrustLabel =>
      'Automatically download files from this user';

  @override
  String get attachmentGalleryRosterTrustHint =>
      'You can turn this off later in chat settings.';

  @override
  String get attachmentGalleryChatTrustLabel =>
      'Always allow attachments in this chat';

  @override
  String get attachmentGalleryChatTrustHint =>
      'You can turn this off later in chat settings.';

  @override
  String get attachmentGalleryRosterErrorTitle => 'Unable to add contact';

  @override
  String get attachmentGalleryRosterErrorMessage =>
      'Downloaded this attachment once, but automatic downloads are still disabled.';

  @override
  String get attachmentGalleryErrorMessage => 'Unable to load attachments.';

  @override
  String get attachmentGallerySortFilterLabel => 'Sort';

  @override
  String get attachmentGalleryTypeFilterLabel => 'Type';

  @override
  String get attachmentGallerySourceFilterLabel => 'Source';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter: $value';
  }

  @override
  String get attachmentGalleryAllLabel => 'All';

  @override
  String get attachmentGalleryImagesLabel => 'Images';

  @override
  String get attachmentGalleryVideosLabel => 'Videos';

  @override
  String get attachmentGalleryFilesLabel => 'Files';

  @override
  String get attachmentGallerySentLabel => 'Sent';

  @override
  String get attachmentGalleryReceivedLabel => 'Received';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => 'Grid view';

  @override
  String get attachmentGalleryLayoutListLabel => 'List view';

  @override
  String get attachmentGallerySortNameAscLabel => 'Name A-Z';

  @override
  String get attachmentGallerySortNameDescLabel => 'Name Z-A';

  @override
  String get attachmentGallerySortSizeAscLabel => 'Size small to large';

  @override
  String get attachmentGallerySortSizeDescLabel => 'Size large to small';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder =>
      'Search on-device attachments';

  @override
  String get chatOpenLinkTitle => 'Open external link?';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return 'Open this address?\n$url\n\nDestination: $host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return 'Check this address carefully before opening it:\n$url\n\nDestination: $host';
  }

  @override
  String get chatOpenLinkConfirm => 'Open link';

  @override
  String chatInvalidLink(Object url) {
    return 'Invalid link: $url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return 'Unable to open $host';
  }

  @override
  String get chatSaveAsDraft => 'Save as draft';

  @override
  String get chatDraftUnavailable => 'Drafts are unavailable right now.';

  @override
  String get chatDraftMissingContent =>
      'Add a message, subject, or attachment before saving.';

  @override
  String get chatDraftSaved => 'Saved to Drafts.';

  @override
  String get chatDraftSaveFailed => 'Failed to save draft. Try again.';

  @override
  String get chatInvitePermissionDenied =>
      'You do not have permission to invite users to this room.';

  @override
  String get chatInviteDomainRestricted =>
      'Invitations are limited to your account’s domain.';

  @override
  String get chatInviteAlreadyMember => 'User is already a member.';

  @override
  String get chatInviteSent => 'Invite sent.';

  @override
  String get chatInviteSendFailed => 'Failed to send invite.';

  @override
  String get chatInviteRevoked => 'Invite revoked';

  @override
  String get chatInviteRevokeFailed => 'Failed to revoke invite.';

  @override
  String get chatInviteJoinSuccess => 'Joined room.';

  @override
  String get chatInviteJoinFailed => 'Could not join room.';

  @override
  String get chatNicknameUpdated => 'Nickname updated.';

  @override
  String get chatNicknameUpdateFailed => 'Could not change nickname.';

  @override
  String get chatLeaveRoomFailed => 'Could not leave room.';

  @override
  String get chatDestroyRoomFailed => 'Could not destroy room.';

  @override
  String get chatRoomAvatarPermissionDenied =>
      'You do not have permission to update the room avatar.';

  @override
  String get chatRoomAvatarUpdated => 'Room avatar updated.';

  @override
  String get chatRoomAvatarUpdateFailed => 'Could not update room avatar.';

  @override
  String get chatPinPermissionDenied =>
      'You do not have permission to pin messages in this room.';

  @override
  String get chatMessageSentAgain => 'Message sent again.';

  @override
  String get chatMessageForwarded => 'Message forwarded.';

  @override
  String get chatMessageForwardFailed => 'Unable to forward message.';

  @override
  String get chatMessageAddedToFolder => 'Message added to folder.';

  @override
  String get chatMessageAddToFolderFailed => 'Unable to add message to folder.';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return 'Requested $action for $nickname.';
  }

  @override
  String get chatModerationFailed =>
      'Could not complete that action. Check permissions or connectivity.';

  @override
  String get chatAttachmentInaccessible => 'Selected file is not accessible.';

  @override
  String get chatAttachmentFailed => 'Unable to attach file.';

  @override
  String get chatAttachmentView => 'View';

  @override
  String get chatAttachmentRetry => 'Retry upload';

  @override
  String get chatAttachmentRemove => 'Remove attachment';

  @override
  String get commonClose => 'Close';

  @override
  String get toastWhoopsTitle => 'Whoops';

  @override
  String get toastHeadsUpTitle => 'Heads up';

  @override
  String get toastAllSetTitle => 'All set';

  @override
  String get chatRoomMembers => 'Room members';

  @override
  String get chatCloseSettings => 'Close settings';

  @override
  String get chatSettings => 'Chat settings';

  @override
  String get chatEmptySearch => 'No matches';

  @override
  String get chatEmptyMessages => 'No messages';

  @override
  String get chatNoMessagePreview => 'No message preview';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      'Email is taking longer than usual to load. Check your connection. If older mail is missing, use Import message history in Settings → Data.';

  @override
  String get chatComposerEmailHint => 'Send email message';

  @override
  String get chatComposerEmailWatermark => 'Sent from Axichat';

  @override
  String get chatComposerDropFiles => 'Drop files';

  @override
  String get chatTransportChoiceTitle => 'Choose how to send';

  @override
  String chatTransportChoiceMessage(Object address) {
    return 'How do you want to send to $address?';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => 'Send message';

  @override
  String chatComposerFromHint(Object address) {
    return 'Sending from $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle => 'Start a new message?';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      'This reply cannot keep reliable email threading when sent from the selected account. You can remove the quote and send it as a new message instead.';

  @override
  String get chatCrossAccountReplyStartNew => 'Start new message';

  @override
  String get chatComposerEmptyMessage => 'Message cannot be empty.';

  @override
  String get chatComposerEmailUnavailable =>
      'Email sending is unavailable for this chat.';

  @override
  String get chatComposerFileUploadUnavailable =>
      'File upload is not available on this server.';

  @override
  String get chatComposerSelectRecipient => 'Select at least one recipient.';

  @override
  String get chatComposerEmailRecipientUnavailable =>
      'Email is unavailable for one or more recipients.';

  @override
  String get chatComposerEmailAttachmentRecipientRequired =>
      'Add an email recipient to send attachments.';

  @override
  String get chatComposerDraftRecipientsUnavailable =>
      'Unable to resolve recipients for this draft.';

  @override
  String get chatComposerSendFailed =>
      'Unable to send message. Please try again.';

  @override
  String composerSendFailedTo(String names) {
    return 'Couldn’t send to $names.';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return 'Couldn’t confirm the send to $names.';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return 'Send not attempted for $names.';
  }

  @override
  String get chatComposerPartialSendWarning =>
      'Some content may already have been sent. Sending this draft again may create duplicates.';

  @override
  String get chatComposerAttachmentBundleFailed =>
      'Unable to bundle attachments. Please try again.';

  @override
  String get chatEmailOfflineRetryMessage =>
      'Email is offline. Retry once sync recovers.';

  @override
  String get chatEmailOfflineDraftsFallback =>
      'Email is offline. Messages will be saved to Drafts until the connection returns.';

  @override
  String get chatEmailSyncRefreshing => 'Email sync is refreshing...';

  @override
  String get chatEmailSyncFailed => 'Email sync failed. Please try again.';

  @override
  String get chatReadOnly => 'Read only';

  @override
  String get chatUnarchivePrompt => 'Unarchive to send new messages.';

  @override
  String get chatEmojiPicker => 'Emoji picker';

  @override
  String get emojiSkinTone => 'Skin tone';

  @override
  String get emojiSkinToneAsShown => 'As shown';

  @override
  String get emojiSkinToneLight => 'Light';

  @override
  String get emojiSkinToneMediumLight => 'Medium light';

  @override
  String get emojiSkinToneMedium => 'Medium';

  @override
  String get emojiSkinToneMediumDark => 'Medium dark';

  @override
  String get emojiSkinToneDark => 'Dark';

  @override
  String get emojiNoRecents => 'No recent emoji';

  @override
  String get emojiCategoryRecent => 'Recent';

  @override
  String get emojiCategorySmileys => 'Smileys and people';

  @override
  String get emojiCategoryAnimals => 'Animals and nature';

  @override
  String get emojiCategoryFoods => 'Food and drink';

  @override
  String get emojiCategoryActivities => 'Activities';

  @override
  String get emojiCategoryTravel => 'Travel and places';

  @override
  String get emojiCategoryObjects => 'Objects';

  @override
  String get emojiCategorySymbols => 'Symbols';

  @override
  String get emojiCategoryFlags => 'Flags';

  @override
  String get emojiBackspace => 'Backspace';

  @override
  String get calendarLocationHistorySuggestion => 'From your tasks';

  @override
  String get calendarLocationSuggestedSuggestion => 'Suggested';

  @override
  String get chatShowingDirectOnly => 'Showing direct messages only';

  @override
  String get chatShowingAll => 'Showing all messages';

  @override
  String get chatMuteNotifications => 'Mute notifications';

  @override
  String get chatEnableNotifications => 'Enable notifications';

  @override
  String get chatMoveToInbox => 'Move to inbox';

  @override
  String get chatReportSpam => 'Mark as spam';

  @override
  String get chatInvite => 'Invite';

  @override
  String get chatReactionsNone => 'No reactions yet';

  @override
  String get chatReactionsPrompt => 'Tap a reaction to add or remove yours';

  @override
  String get chatReactionsPick => 'Pick an emoji to react';

  @override
  String get chatMucReferencePending =>
      'Waiting for room confirmation before replies, pins, and reactions are available.';

  @override
  String get chatMucReferenceUnavailable =>
      'Replies, pins, and reactions become available after the room confirms this message.';

  @override
  String get chatActionReply => 'Reply';

  @override
  String get chatActionForward => 'Forward';

  @override
  String get chatActionResend => 'Resend';

  @override
  String get chatActionSendAgain => 'Send again...';

  @override
  String get chatActionEdit => 'Edit';

  @override
  String get chatActionRevoke => 'Revoke';

  @override
  String get chatActionCopy => 'Copy';

  @override
  String get chatActionCopySubject => 'Copy subject';

  @override
  String get chatActionShare => 'Share';

  @override
  String get chatActionAddToCalendar => 'Add to calendar';

  @override
  String get chatCalendarTaskCopyActionLabel => 'Copy to calendar';

  @override
  String get chatCalendarTaskImportConfirmTitle => 'Add to calendar?';

  @override
  String get chatCalendarTaskImportConfirmMessage =>
      'This task came from chat. Add it to your calendar to manage or edit it.';

  @override
  String get chatCalendarTaskImportConfirmLabel => 'Add to calendar';

  @override
  String get chatCalendarTaskImportCancelLabel => 'Not now';

  @override
  String get chatCalendarTaskCopyUnavailableMessage =>
      'Calendar is unavailable.';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage => 'Task already added.';

  @override
  String get chatCalendarTaskCopySuccessMessage => 'Task copied.';

  @override
  String get chatActionDetails => 'Details';

  @override
  String get chatActionSelect => 'Select';

  @override
  String get chatActionReact => 'React';

  @override
  String get chatContactRenameAction => 'Rename';

  @override
  String get chatContactEditAction => 'Edit contact';

  @override
  String get chatContactRenameTooltip => 'Rename contact';

  @override
  String get chatVerifiedServerAnnouncementTooltip =>
      'Verified server announcement';

  @override
  String get chatContactRenameTitle => 'Rename contact';

  @override
  String get chatContactRenameDescription =>
      'Choose how this contact appears to you.';

  @override
  String get chatContactRenamePlaceholder => 'Display name';

  @override
  String get chatContactRenameReset => 'Reset to default';

  @override
  String get chatContactRenameSave => 'Save';

  @override
  String get chatContactRenameSuccess => 'Display name updated';

  @override
  String get chatContactRenameFailure => 'Could not rename contact';

  @override
  String get chatComposerSemantics => 'Message input';

  @override
  String get draftSaved => 'Draft saved';

  @override
  String get draftAutosaved => 'Saved';

  @override
  String get draftAutosaving => 'Autosaving…';

  @override
  String get draftAutosave => 'Autosave';

  @override
  String get draftErrorTitle => 'Whoops';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': 'Blue',
      'gray': 'Gray',
      'green': 'Green',
      'neutral': 'Neutral',
      'orange': 'Orange',
      'red': 'Red',
      'rose': 'Rose',
      'slate': 'Slate',
      'stone': 'Stone',
      'violet': 'Violet',
      'yellow': 'Yellow',
      'zinc': 'Zinc',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => 'Plan name unavailable';

  @override
  String get draftEmptyTitle => 'Empty draft';

  @override
  String settingsOverridesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chat overrides',
      one: '1 chat override',
    );
    return '$_temp0';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return 'Default sender name: $name';
  }

  @override
  String get chatEncryptionSummary =>
      'Encrypt message text and files with OMEMO.';

  @override
  String get emailRecipientRulesIntro =>
      'Group incoming email by its From, To, or Cc address.';

  @override
  String get draftNoRecipients => 'No recipients';

  @override
  String get draftSeparateEmails => 'Each recipient gets a separate email.';

  @override
  String get draftSeparateEmailsMixed =>
      'Email recipients get separate emails.';

  @override
  String get draftSubjectSemantics => 'Email subject';

  @override
  String get draftSubjectHintOptional => 'Subject (optional)';

  @override
  String get draftMessageSemantics => 'Message body';

  @override
  String get draftMessageHint => 'Message';

  @override
  String get draftSendingStatus => 'Sending...';

  @override
  String get draftSendingEllipsis => 'Sending…';

  @override
  String get draftSend => 'Send draft';

  @override
  String get emailSendConfirmTitle => 'Review email before sending';

  @override
  String get emailSendConfirmMessage =>
      'Confirm the recipients and body below before sending.';

  @override
  String get emailSendConfirmRecipientsLabel => 'Recipients';

  @override
  String get emailSendConfirmBodyLabel => 'Body';

  @override
  String get emailSendConfirmEmptyBody => '(No body)';

  @override
  String get emailSendConfirmDontShowAgain => 'Don\'t show this again';

  @override
  String get draftDiscard => 'Discard';

  @override
  String get draftGoBack => 'Go back';

  @override
  String get conversationSendingAccount => 'Sending account';

  @override
  String get conversationChooseAccount => 'Choose sending account';

  @override
  String get conversationOpenWith => 'Open with';

  @override
  String get conversationAccountUnavailable => 'Account unavailable';

  @override
  String conversationPrincipalOnly(String account) {
    return 'This action is available only through $account. Linked accounts are not supported.';
  }

  @override
  String get chatSettingsSafety => 'Safety';

  @override
  String get draftSave => 'Save draft';

  @override
  String get recipientOpenGroupChat =>
      'Open the group chat to send a message there.';

  @override
  String get draftGroupUnsupported =>
      'Saving drafts isn’t available for group chats.';

  @override
  String get draftDuplicate => 'Duplicate draft';

  @override
  String get draftDuplicated => 'Draft duplicated.';

  @override
  String get draftDuplicateFailed => 'Failed to duplicate draft.';

  @override
  String get draftUnsavedChangesTitle => 'Unsaved changes';

  @override
  String get draftAttachmentInaccessible => 'Selected file is not accessible.';

  @override
  String get draftAttachmentFailed => 'Unable to attach file.';

  @override
  String get draftDiscarded => 'Draft discarded.';

  @override
  String get draftDiscardFailed => 'Failed to discard draft. Try again.';

  @override
  String get draftSendFailed => 'Failed to send draft.';

  @override
  String get draftSendInProgress =>
      'This draft is still sending. Wait for the current send to finish before reopening or changing it.';

  @override
  String get draftConflictTitle => 'Choose which draft to keep';

  @override
  String get draftConflictDescription =>
      'This draft changed on more than one device. Choose one complete version. Versions will not be merged.';

  @override
  String get draftConflictDiscardedVersion => 'Discarded draft';

  @override
  String get draftConflictSentVersion => 'Sent draft';

  @override
  String get draftConflictKeepVersion => 'Keep this version';

  @override
  String get draftConflictChanged =>
      'The conflict changed. Review the latest versions.';

  @override
  String get draftConflictUnavailable =>
      'The draft conflict is unavailable. Try again.';

  @override
  String get draftConflictSendBlocked =>
      'Reopen this draft to review it before sending.';

  @override
  String get draftSyncPayloadTooLarge => 'Too large to sync';

  @override
  String get draftSyncAttachmentUnavailable => 'Attachment unavailable';

  @override
  String get messageXmppContentTooLong =>
      'This message is too large to send through XMPP. Shorten the message or quoted content.';

  @override
  String get messageEmailSubjectTooLong =>
      'The email subject is too long. Shorten it before sending.';

  @override
  String get messageReactionLimitReached =>
      'You have reached this message’s reaction limit. Remove one of your reactions before adding another.';

  @override
  String get draftSyncFailed => 'Couldn’t sync';

  @override
  String draftLastModified(String timestamp) {
    return 'Last modified: $timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry => 'Close this draft, then retry sync.';

  @override
  String get draftSyncRetryFailed => 'Draft sync could not be retried.';

  @override
  String get draftSearchOlder => 'Search older drafts';

  @override
  String get draftLoadOlder => 'Load older drafts';

  @override
  String get draftHistoryPageChecked => 'Older drafts checked';

  @override
  String get draftHistoryCheckAgain => 'No more drafts found';

  @override
  String get draftHistoryLoadFailed => 'Couldn’t load older drafts';

  @override
  String get draftRefreshIncomplete => 'Some draft updates haven’t loaded yet.';

  @override
  String get draftHistoryReconnect => 'Reconnect to load older drafts.';

  @override
  String get draftHistoryUnavailable =>
      'Draft history is unavailable for this account.';

  @override
  String get emailSubmissionUnknown =>
      'Axichat couldn’t confirm whether this email was sent. Sending it again could create a duplicate.';

  @override
  String get emailSubmissionLocalRecordFailed =>
      'The email was accepted for sending, but Axichat couldn’t save its status on this device.';

  @override
  String get draftOpen => 'Open draft';

  @override
  String get draftPartialSendNotice =>
      'Some content may already have been sent. Sending this draft again may create duplicates.';

  @override
  String get draftSent => 'Sent';

  @override
  String get draftSentClearFailed =>
      'Sent, but the saved draft could not be cleared. Discard it before composing again.';

  @override
  String get draftValidationNoContent =>
      'Add a subject, message, or attachment';

  @override
  String draftFileMissing(Object path) {
    return 'File no longer exists at $path.';
  }

  @override
  String get draftAttachmentPreview => 'Preview';

  @override
  String get draftRemoveAttachment => 'Remove attachment';

  @override
  String get draftNoAttachments => 'No attachments yet';

  @override
  String get draftAttachmentsLabel => 'Attachments';

  @override
  String get draftAddAttachment => 'Add attachment';

  @override
  String draftTaskDue(Object date) {
    return 'Due $date';
  }

  @override
  String get draftTaskNoSchedule => 'No schedule';

  @override
  String get draftTaskUntitled => 'Untitled task';

  @override
  String get chatBack => 'Back';

  @override
  String get chatErrorLabel => 'Error!';

  @override
  String get chatSelfTitle => 'Me';

  @override
  String get chatSenderYou => 'You';

  @override
  String get chatInviteAlreadyInRoom => 'Already in this room.';

  @override
  String get chatInviteWrongAccount => 'Invite is not for this account.';

  @override
  String get chatShareNoText => 'Message has no text to share';

  @override
  String get chatShareFallbackSubject => 'Axichat message';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return 'Shared from $chatTitle';
  }

  @override
  String get chatCalendarNoText => 'Message has no text to add to calendar';

  @override
  String get chatCalendarUnavailable => 'Calendar is unavailable right now';

  @override
  String get chatCopyNoText => 'Selected messages have no text to copy';

  @override
  String get chatCopySuccessMessage => 'Copied to clipboard';

  @override
  String get chatShareSelectedNoText =>
      'Selected messages have no text to share';

  @override
  String get chatForwardInviteForbidden => 'Invites cannot be forwarded.';

  @override
  String get chatForwardedMessageHeader => 'Forwarded message';

  @override
  String get chatForwardedFromLabel => 'From';

  @override
  String get chatForwardedDateLabel => 'Date';

  @override
  String get chatForwardedSubjectLabel => 'Subject';

  @override
  String get chatAddToCalendarNoText =>
      'Selected messages have no text to add to calendar';

  @override
  String get chatComposerAttachmentWarning =>
      'Large attachments are sent separately to each recipient and may take longer to deliver.';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'recipients',
      one: 'recipient',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return 'Subject \"$subject\" failed to send to $count $recipientLabel.';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return 'Failed to send to $count $recipientLabel.';
  }

  @override
  String get chatFanOutRetry => 'Retry';

  @override
  String get chatSubjectSemantics => 'Email subject';

  @override
  String get chatSubjectHint => 'Subject';

  @override
  String get chatCollapseLongEmails => 'Collapse long emails';

  @override
  String get chatExpandLongEmails => 'Expand long emails';

  @override
  String get chatAttachmentTooltip => 'Attachments';

  @override
  String get chatImportantMessagesTooltip => 'Important messages';

  @override
  String get chatPinnedMessagesTooltip => 'Pinned messages';

  @override
  String get chatPinnedMessagesTitle => 'Pinned messages';

  @override
  String get chatAddMessageToFolder => 'Add to folder...';

  @override
  String get chatPinMessage => 'Pin message';

  @override
  String get chatUnpinMessage => 'Unpin message';

  @override
  String get chatPinMessageUnavailable => 'This message cannot be pinned yet.';

  @override
  String get chatMessageAlreadyPinned => 'Already pinned.';

  @override
  String get chatMessagePinned => 'Message pinned.';

  @override
  String get chatMessageUnpinned => 'Message unpinned.';

  @override
  String get chatPinnedEmptyState => 'No pinned messages yet.';

  @override
  String get chatPinnedLoadFailure => 'Pinned messages failed to load.';

  @override
  String get chatPinnedMissingMessage => 'Pinned message is unavailable.';

  @override
  String get chatPinnedNoticeBanner => 'New pinned message';

  @override
  String get importantMessagesEmpty => 'No important messages yet';

  @override
  String get chatSendMessageTooltip => 'Send message';

  @override
  String get chatBlockAction => 'Block';

  @override
  String get chatReactionMore => 'More';

  @override
  String get chatQuotedNoContent => '(no content)';

  @override
  String get chatReplyingTo => 'RE:';

  @override
  String get chatReplyingToComposer => 'Replying to...';

  @override
  String get chatForwardPrefix => 'FWD:';

  @override
  String get chatCancelReply => 'Cancel reply';

  @override
  String get chatMessageRetracted => '(retracted)';

  @override
  String get chatMessageEdited => '(edited)';

  @override
  String get chatGuestAttachmentsDisabled =>
      'Attachments are disabled in preview.';

  @override
  String get chatGuestSubtitle => 'Guest preview • Stored locally';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more',
      one: '+1 more',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => 'Collapse';

  @override
  String recipientsSemantics(int count, Object state) {
    return 'Recipients $count, $state';
  }

  @override
  String get recipientsStateCollapsed => 'collapsed';

  @override
  String get recipientsStateExpanded => 'expanded';

  @override
  String get recipientsHintExpand => 'Press to expand';

  @override
  String get recipientsHintCollapse => 'Press to collapse';

  @override
  String get recipientsHeaderTitle => 'Send to...';

  @override
  String get recipientsFallbackLabel => 'Recipient';

  @override
  String get recipientsAddHint => 'Add...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return 'Remove $recipient';
  }

  @override
  String get chatGuestScriptWelcome =>
      'Welcome to Axichat: chat, email, and calendar in one place.';

  @override
  String get chatGuestScriptExternalQuestion =>
      'Looks clean. Can I message people who aren\'t on Axichat?';

  @override
  String get chatGuestScriptExternalAnswer =>
      'Yep: send chat-formatted email to Gmail, Outlook, Tuta, and more. If both of you use Axichat you also get groupchats, reactions, delivery receipts, and more.';

  @override
  String get chatGuestScriptOfflineQuestion =>
      'Does it work offline or in guest mode?';

  @override
  String get chatGuestScriptOfflineAnswer =>
      'Yes: offline functionality is built in, and the calendar even works in Guest Mode without an account or internet.';

  @override
  String get chatGuestScriptKeepUpQuestion =>
      'How does it help me keep up with everything?';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      'Our calendar provides explicit scheduling, Eisenhower Matrix triage, drag-and-drop, and reminders so you can focus on what matters.';

  @override
  String get chatGuestScriptBubbleTip =>
      'Press a message bubble to open options like forwarding, replying, and reacting.';

  @override
  String get calendarAddTaskTitle => 'Add task';

  @override
  String get calendarTaskNameRequired => 'Task name *';

  @override
  String get calendarTaskNameHint => 'Task name';

  @override
  String get calendarDescriptionHint => 'Description (optional)';

  @override
  String get calendarLocationHint => 'Location (optional)';

  @override
  String get calendarScheduleLabel => 'Schedule';

  @override
  String get calendarDeadlineLabel => 'Deadline';

  @override
  String get calendarInlineReminderDeadlineRequired =>
      'Choose a deadline and time.';

  @override
  String get calendarRepeatLabel => 'Repeat';

  @override
  String get calendarCancel => 'Cancel';

  @override
  String get calendarAddTaskAction => 'Add Task';

  @override
  String get calendarSelectionMode => 'Selection mode';

  @override
  String get calendarExit => 'Exit';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tasks selected',
      one: '# task selected',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => 'Actions';

  @override
  String get calendarSetPriority => 'Set priority';

  @override
  String get calendarClearSelection => 'Clear Selection';

  @override
  String get calendarExportSelected => 'Export selected';

  @override
  String get calendarDeleteSelected => 'Delete selected';

  @override
  String get calendarBatchEdit => 'Batch edit';

  @override
  String get calendarBatchTitle => 'Title';

  @override
  String get calendarBatchTitleHint => 'Set title for selected tasks';

  @override
  String get calendarBatchDescription => 'Description';

  @override
  String get calendarBatchDescriptionHint =>
      'Set description (leave blank to clear)';

  @override
  String get calendarBatchLocation => 'Location';

  @override
  String get calendarBatchLocationHint => 'Set location (leave blank to clear)';

  @override
  String get calendarApplyChanges => 'Apply changes';

  @override
  String get calendarAdjustTime => 'Adjust time';

  @override
  String get calendarSelectionRequired =>
      'Select tasks before applying changes.';

  @override
  String get calendarSelectionNone => 'Select tasks to export first.';

  @override
  String get calendarSelectionChangesApplied =>
      'Changes applied to selected tasks.';

  @override
  String get calendarSelectionNoPending => 'No pending changes to apply.';

  @override
  String get calendarSelectionTitleBlank => 'Title cannot be blank.';

  @override
  String get calendarSelectionUnsavedChangesTitle =>
      'Pending selection changes';

  @override
  String get calendarSelectionUnsavedChangesMessage =>
      'Apply changes before leaving selection mode?';

  @override
  String get calendarSelectionDiscardChanges => 'Discard';

  @override
  String get calendarExportReady => 'Export saved.';

  @override
  String calendarExportFailed(Object error) {
    return 'Failed to export selected tasks: $error';
  }

  @override
  String get commonBack => 'Back';

  @override
  String get commonGoBack => 'Go back';

  @override
  String get authVerifyPasswordAction => 'Verify password';

  @override
  String get emailEncryptionEnableAction => 'Enable encryption';

  @override
  String get emailEncryptionChooseKeyAction => 'Choose key setup';

  @override
  String get composeTitle => 'Compose';

  @override
  String get draftComposeMessage => 'Compose a message';

  @override
  String get draftCompose => 'Compose';

  @override
  String get draftNewMessage => 'New message';

  @override
  String get draftRestore => 'Restore';

  @override
  String get draftRestoreAction => 'Restore from draft';

  @override
  String get draftForwardConvertAction => 'Edit as plain text';

  @override
  String get draftForwardRemoveText => 'Remove forwarded text';

  @override
  String get draftMinimize => 'Minimize';

  @override
  String get draftUndo => 'Undo';

  @override
  String get draftRedo => 'Redo';

  @override
  String get draftExpand => 'Expand';

  @override
  String get draftExitFullscreen => 'Exit fullscreen';

  @override
  String get draftCloseComposer => 'Close composer';

  @override
  String get draftsEmpty => 'No drafts yet';

  @override
  String get draftsEmptyWithAttachments => 'No drafts with attachments';

  @override
  String get draftsDeleteConfirm => 'Delete draft?';

  @override
  String get draftNoSubject => '(no subject)';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recipients',
      one: '1 recipient',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => 'Creating your account…';

  @override
  String get authSecuringLogin => 'Securing your login…';

  @override
  String get authLoggingIn => 'Logging you in…';

  @override
  String get authCancelLogin => 'Cancel login';

  @override
  String get authToggleSignup => 'New? Sign up';

  @override
  String get authToggleLogin => 'Already registered? Log in';

  @override
  String get authGuestCalendarCta => 'Guest calendar';

  @override
  String get authLogin => 'Log in';

  @override
  String get authRememberMeLabel => 'Remember me on this device';

  @override
  String get authSignUp => 'Sign up';

  @override
  String get authToggleSelected => 'Current selection';

  @override
  String authToggleSelectHint(Object label) {
    return 'Activate to select $label';
  }

  @override
  String get authUsername => 'Username';

  @override
  String get authUsernameRequired => 'Enter a username';

  @override
  String get authUsernameRules =>
      'Use 4–20 characters. Start with a lowercase letter (a–z), then use lowercase letters, numbers (0–9), periods, underscores, or hyphens.';

  @override
  String get authUsernameCaseInsensitive => 'Use lowercase letters.';

  @override
  String get authPassword => 'Password';

  @override
  String get authPasswordConfirm => 'Confirm password';

  @override
  String get authPasswordRequired => 'Enter a password';

  @override
  String authPasswordMaxLength(Object max) {
    return 'Must be $max characters or fewer';
  }

  @override
  String get authPasswordsMismatch => 'Passwords don\'t match';

  @override
  String get authPasswordPending => 'Checking password safety';

  @override
  String get authPasswordStrength => 'Password strength';

  @override
  String get authPasswordBreached =>
      'This password has appeared in a data breach.';

  @override
  String get authPasswordSafetyUnavailable =>
      'Password safety could not be checked.';

  @override
  String get authPasswordStrengthNone => 'None';

  @override
  String get authPasswordStrengthWeak => 'Weak';

  @override
  String get authPasswordStrengthMedium => 'Medium';

  @override
  String get authPasswordStrengthStronger => 'Stronger';

  @override
  String get authPasswordRiskAcknowledgement => 'I understand the risk';

  @override
  String get authPasswordRiskError => 'Check the box above to continue.';

  @override
  String get authPasswordRiskAllowBreach =>
      'Allow this password even though it appeared in a breach.';

  @override
  String get authPasswordRiskAllowWeak =>
      'Allow this password even though it is considered weak.';

  @override
  String get authPasswordRiskAllowUnavailable =>
      'Allow this password even though its breach status could not be checked.';

  @override
  String get authSignupPending => 'Waiting for signup';

  @override
  String get authLoginPending => 'Waiting for login';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      'Welcome to the next evolution of messaging and email.\n\nAxichat is currently under the radar, so storage limits are low, and messages are only retained on the server for 31 days. Limits will be expanded over time. Please report bugs at https://github.com/axichat/axichat/issues.\n\nMany features are available by tapping message bubbles. Try tapping this one.\n\nFor reliable message delivery, we recommend turning on background notifications in the Settings screen.';

  @override
  String get signupTitle => 'Sign up';

  @override
  String get signupAccountChoiceTitle => 'Create an account';

  @override
  String get signupAccountChoiceDescription =>
      'Create your axi.im account on axi.chat, then return here to log in.';

  @override
  String get signupCreateOnWebsite => 'Create account on axi.chat';

  @override
  String get signupUseAnotherServer => 'Use another server';

  @override
  String get signupStepUsername => 'Choose username';

  @override
  String get signupStepPassword => 'Create password';

  @override
  String get signupStepCaptcha => 'Verify captcha';

  @override
  String get signupStepSetup => 'Setup';

  @override
  String signupErrorPrefix(Object message) {
    return 'Error: $message';
  }

  @override
  String get signupChooseServer => 'Choose server';

  @override
  String get signupCustomEndpointRequired => 'Choose a server to continue.';

  @override
  String get signupRegisterPrefix => 'Create your axi.im account at ';

  @override
  String get signupRegisterFormSuffix =>
      ', then log in here. Or choose a custom server.';

  @override
  String get signupCustomServerDomainRequired =>
      'Enter a custom server domain.';

  @override
  String get authCustomServerTrailingDot =>
      'Remove the dot at the end of the server domain.';

  @override
  String get signupCaptchaUnavailable => 'Captcha unavailable';

  @override
  String get signupCaptchaChallenge => 'Captcha challenge';

  @override
  String get signupCaptchaFailed =>
      'Captcha failed to load. Use reload to try again.';

  @override
  String get signupCaptchaLoading => 'Captcha loading';

  @override
  String get signupCaptchaInstructions =>
      'Enter the characters shown in this captcha image.';

  @override
  String get signupCaptchaReload => 'Reload captcha';

  @override
  String get signupCaptchaReloadHint =>
      'Get a new captcha image if you cannot read this one.';

  @override
  String get signupCaptchaPlaceholder => 'Enter the above text';

  @override
  String get signupCaptchaValidation => 'Enter the text from the image';

  @override
  String get signupContinue => 'Continue';

  @override
  String get signupProgressLabel => 'Signup progress';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return 'Step $current of $total: $currentLabel. $percent% complete.';
  }

  @override
  String get signupProgressSection => 'Account setup';

  @override
  String get signupPasswordStrength => 'Password strength';

  @override
  String get signupPasswordBreached =>
      'This password has been found in a hacked database.';

  @override
  String get signupStrengthNone => 'None';

  @override
  String get signupStrengthWeak => 'Weak';

  @override
  String get signupStrengthMedium => 'Medium';

  @override
  String get signupStrengthStronger => 'Stronger';

  @override
  String get signupRiskAcknowledgement => 'I understand the risk';

  @override
  String get signupRiskError => 'Check the box above to continue.';

  @override
  String get signupRiskAllowBreach =>
      'Allow this password even though it appeared in a breach.';

  @override
  String get signupRiskAllowWeak =>
      'Allow this password even though it is considered weak.';

  @override
  String get signupCaptchaErrorMessage =>
      'Unable to load captcha.\nTap refresh to try again.';

  @override
  String get signupAvatarRenderError => 'Could not render that avatar.';

  @override
  String get signupAvatarLoadError => 'Unable to load that avatar.';

  @override
  String get signupAvatarReadError => 'Could not read that image.';

  @override
  String get signupAvatarOpenError => 'Unable to open that file.';

  @override
  String get signupAvatarInvalidImage => 'That file is not a valid image.';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return 'Avatar must be under $kilobytes KB.';
  }

  @override
  String get signupAvatarProcessError => 'Unable to process that image.';

  @override
  String get signupAvatarEdit => 'Edit avatar';

  @override
  String get signupAvatarUploadImage => 'Upload image';

  @override
  String get signupAvatarUpload => 'Upload';

  @override
  String get signupAvatarShuffle => 'Shuffle';

  @override
  String get signupAvatarMenuDescription =>
      'We publish the avatar when your XMPP account is created.';

  @override
  String get avatarSaveAvatar => 'Save avatar';

  @override
  String get avatarUseThis => 'Set avatar';

  @override
  String get signupAvatarBackgroundColor => 'Change background';

  @override
  String get signupAvatarDefaultsTitle => 'Default avatars';

  @override
  String get signupAvatarCategoryAbstract => 'Abstract';

  @override
  String get signupAvatarCategoryScience => 'Science';

  @override
  String get signupAvatarCategorySports => 'Sports';

  @override
  String get signupAvatarCategoryMusic => 'Music';

  @override
  String get notificationsRestartTitle => 'Restart the app';

  @override
  String get notificationsRestartSubtitle =>
      'Permissions are enabled. Close and reopen Axichat to start background messaging.';

  @override
  String get notificationsMessageToggle => 'Background notifications';

  @override
  String get notificationsPermissionEnabled =>
      'Notifications are allowed on this device.';

  @override
  String get notificationsPermissionDisabled =>
      'Notifications are not allowed on this device.';

  @override
  String get notificationsPermissionEnable => 'Enable notifications';

  @override
  String get notificationsPermissionSettings => 'Open notification settings';

  @override
  String get notificationsPermissionFailed =>
      'Could not update notification permission. Try again.';

  @override
  String get notificationsRequiresRestart =>
      'Keep receiving messages while Axichat is in the background.';

  @override
  String get notificationsDialogTitle => 'Enable message notifications';

  @override
  String get notificationsDialogIgnore => 'Not now';

  @override
  String get notificationsDialogContinue => 'Enable notifications';

  @override
  String get notificationsDialogDescription =>
      'Keep receiving messages while Axichat is in the background. You can mute individual chats later.';

  @override
  String get calendarAdjustStartMinus => 'Start -15m';

  @override
  String get calendarAdjustStartPlus => 'Start +15m';

  @override
  String get calendarAdjustEndMinus => 'End -15m';

  @override
  String get calendarAdjustEndPlus => 'End +15m';

  @override
  String get calendarCopyToClipboardAction => 'Copy to Clipboard';

  @override
  String calendarCopyLocation(Object location) {
    return 'Location: $location';
  }

  @override
  String get calendarTaskCopied => 'Task copied';

  @override
  String get calendarTaskCopiedPasteInstructionPointer =>
      'Task copied. Right-click a calendar cell to paste.';

  @override
  String get calendarTaskCopiedPasteInstructionTouch =>
      'Task copied. Long-press a calendar cell to paste.';

  @override
  String get calendarTaskCopiedClipboard => 'Task copied to clipboard';

  @override
  String get calendarCopyTask => 'Copy Task';

  @override
  String get calendarDeleteTask => 'Delete Task';

  @override
  String get calendarSelectionNoneShort => 'No tasks selected.';

  @override
  String get calendarSelectionMixedRecurrence =>
      'Tasks have different recurrence settings. Updates will apply to all selected tasks.';

  @override
  String get calendarSelectionNoTasksHint =>
      'No tasks selected. Use the Select option in the calendar to pick tasks to edit.';

  @override
  String get calendarSelectionRemove => 'Remove from selection';

  @override
  String get calendarAdvancedLabel => 'Advanced';

  @override
  String get calendarTaskDetailsSection => 'Details';

  @override
  String get calendarTaskSortTooltip => 'Sort tasks';

  @override
  String get calendarTaskSortManual => 'Manual';

  @override
  String get calendarTaskOrderSaveFailed => 'Couldn’t save task order.';

  @override
  String get calendarReminderOrderSaveFailed => 'Couldn’t save reminder order.';

  @override
  String get calendarTaskSortDateAdded => 'Date added';

  @override
  String get calendarTaskSortImportance => 'Importance';

  @override
  String get calendarUnscheduledTitle => 'Unscheduled tasks';

  @override
  String get calendarUnscheduledEmptyLabel => 'No unscheduled tasks';

  @override
  String get calendarUnscheduledEmptyHint => 'Tasks you add will appear here';

  @override
  String get calendarRemindersTitle => 'Reminders';

  @override
  String get calendarRemindersEmptyLabel => 'No reminders yet';

  @override
  String get calendarRemindersEmptyHint =>
      'Add a deadline to create a reminder';

  @override
  String get calendarNothingHere => 'Nothing here yet';

  @override
  String get calendarTaskNotFound => 'Task not found';

  @override
  String get calendarDayEventsTitle => 'Day events';

  @override
  String get calendarDayEventsEmpty => 'No day-level events for this date';

  @override
  String get calendarMonthEmpty => 'No events or meetings this month';

  @override
  String get calendarMonthAgendaTitle => 'Meetings and all-day events';

  @override
  String get calendarMonthAgendaDescription =>
      'Open Day view for scheduled tasks.';

  @override
  String get calendarDayEventsAdd => 'Add day event';

  @override
  String get accessibilityNewContactLabel => 'Contact address';

  @override
  String get accessibilityNewContactHint => 'someone@example.com';

  @override
  String get accessibilityStartChat => 'Start chat';

  @override
  String get accessibilityStartChatHint =>
      'Submit this address to start a conversation.';

  @override
  String get accessibilityMessagesEmpty => 'No messages yet';

  @override
  String get accessibilityMessageNoContent => 'No message content';

  @override
  String get accessibilityActionsTitle => 'Actions';

  @override
  String get accessibilityReadNewMessages => 'Read new messages';

  @override
  String get accessibilityUnreadSummaryDescription =>
      'Focus on conversations with unread messages';

  @override
  String get accessibilityStartNewChat => 'Start a new chat';

  @override
  String get accessibilityStartNewChatDescription =>
      'Pick a contact or type an address';

  @override
  String get accessibilityInvitesTitle => 'Invites';

  @override
  String get accessibilityPendingInvites => 'Pending invites';

  @override
  String get accessibilityAcceptInvite => 'Accept invite';

  @override
  String get accessibilityInviteAccepted => 'Invite accepted';

  @override
  String get accessibilityInviteDismissed => 'Invite dismissed';

  @override
  String get accessibilityInviteUpdateFailed => 'Unable to update invite';

  @override
  String get accessibilityUnreadEmpty => 'No unread conversations';

  @override
  String get accessibilityInvitesEmpty => 'No pending invites';

  @override
  String get accessibilityMessagesTitle => 'Messages';

  @override
  String get accessibilityNoConversationSelected => 'No conversation selected';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return 'Messages with $name';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender at $timestamp: $body';
  }

  @override
  String get accessibilityMessageSent => 'Message sent.';

  @override
  String get accessibilityDiscardWarning =>
      'Leave again to discard your unsaved changes.';

  @override
  String get accessibilityDraftLoaded =>
      'Draft loaded. Press Escape to exit or Save to keep edits.';

  @override
  String accessibilityDraftLabel(Object id) {
    return 'Draft $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return 'Draft to $recipients';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return 'New message from $sender at $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return 'Attachment: $filename';
  }

  @override
  String get accessibilityAttachmentGeneric => 'Attachment';

  @override
  String get accessibilityUploadAvailable => 'Upload available';

  @override
  String get accessibilityUnknownContact => 'Unknown contact';

  @override
  String get accessibilityChooseContact => 'Choose a contact';

  @override
  String get accessibilityUnreadConversations => 'Unread conversations';

  @override
  String get accessibilityStartNewAddress => 'Start a new address';

  @override
  String accessibilityConversationWith(Object name) {
    return 'Conversation with $name';
  }

  @override
  String get accessibilityConversationLabel => 'Conversation';

  @override
  String get accessibilityDialogLabel => 'Accessibility actions dialog';

  @override
  String get accessibilityDialogHint =>
      'Press Tab to reach shortcut instructions, use arrow keys inside lists, Shift plus arrows to move between groups, or Escape to exit.';

  @override
  String get accessibilityNoActionsAvailable =>
      'No actions available right now';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return 'Step $position of $total: $label. Activate to jump to this step.';
  }

  @override
  String get accessibilityShortcutOpenMenu => 'Open menu';

  @override
  String get accessibilityShortcutBack => 'Back a step or close';

  @override
  String get accessibilityShortcutNextFocus => 'Next focus target';

  @override
  String get accessibilityShortcutPreviousFocus => 'Previous focus target';

  @override
  String get accessibilityShortcutActivateItem => 'Activate item';

  @override
  String get accessibilityShortcutNextItem => 'Next item';

  @override
  String get accessibilityShortcutPreviousItem => 'Previous item';

  @override
  String get accessibilityShortcutNextGroup => 'Next group';

  @override
  String get accessibilityShortcutPreviousGroup => 'Previous group';

  @override
  String get accessibilityShortcutFirstItem => 'First item';

  @override
  String get accessibilityShortcutLastItem => 'Last item';

  @override
  String get shortcutEnableTitle => 'Enable keyboard shortcuts?';

  @override
  String get shortcutEnableDescription =>
      'Enable shortcuts on this device and run the command now. You can change them in Settings.';

  @override
  String get shortcutEnable => 'Enable';

  @override
  String get shortcutKeepOff => 'Keep off';

  @override
  String get shortcutRestore => 'Restore defaults';

  @override
  String get shortcutUnassigned => 'Unassigned';

  @override
  String get shortcutRecord => 'Press a key combination. Escape cancels.';

  @override
  String get shortcutReserved =>
      'Choose another combination with Ctrl or ⌘ and a letter or number.';

  @override
  String get shortcutDuplicate => 'This shortcut is already in use.';

  @override
  String get shortcutNavigation => 'Keyboard navigation';

  @override
  String get shortcutZoomReset => 'Reset zoom';

  @override
  String get accessibilityKeyboardShortcutsTitle => 'Keyboard shortcuts';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return 'Keyboard shortcut: $description';
  }

  @override
  String get accessibilityTextFieldHint =>
      'Enter text. Use Tab to move forward or Escape to go back or close the menu.';

  @override
  String get accessibilityLoadingLabel => 'Loading';

  @override
  String get accessibilityComposerPlaceholder => 'Type a message';

  @override
  String accessibilityRecipientLabel(Object name) {
    return 'Recipient $name';
  }

  @override
  String get accessibilityRecipientRemoveHint =>
      'Press backspace or delete to remove';

  @override
  String get accessibilityMessageActionsLabel => 'Message actions';

  @override
  String get accessibilityMessageActionsHint =>
      'Save as draft or send this message';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return 'Message $position of $total';
  }

  @override
  String get accessibilityNoMessages => 'No messages';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return 'From $sender at $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return 'From $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      'Use arrow keys to move between messages. Shift plus arrows switches groups. Press Escape to exit.';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return '$section section with $count items';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return 'Accessibility action list with $count items';
  }

  @override
  String get accessibilityActionListHint =>
      'Use arrow keys to move, Shift plus arrows to switch groups, Home or End to jump, Enter to activate, Escape to exit.';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return 'Item $position of $total in $section';
  }

  @override
  String get accessibilityActionReadOnlyHint =>
      'Use arrow keys to move through the list';

  @override
  String get accessibilityActionActivateHint => 'Press Enter to activate';

  @override
  String get accessibilityDismissHighlight => 'Dismiss highlight';

  @override
  String get accessibilityNeedsAttention => 'Needs attention';

  @override
  String get profileJumpToTop => 'Back to top';

  @override
  String get settingsWebsiteLabel => 'Website';

  @override
  String get settingsDonateLabel => 'Donate';

  @override
  String get settingsSupportAxichat => 'Support Axichat';

  @override
  String get settingsDonationDescription =>
      'Donations help maintain Axichat and keep its servers running.';

  @override
  String get settingsDonationDonated => 'I donated';

  @override
  String get settingsDonationThanks => 'Thank you for supporting Axichat!';

  @override
  String get settingsDonationHidden =>
      'You can still donate on the Axichat website or in Settings → About → Donate.';

  @override
  String get profileFeedbackPromptTitle => 'Please help us improve Axichat';

  @override
  String get profileFeedbackReadAll => 'We read all feedback.';

  @override
  String get profileFeedbackIssueQuestion =>
      'Is there anything annoying or broken in Axichat?';

  @override
  String get profileFeedbackFeatureQuestion =>
      'Are there any features you would like added?';

  @override
  String get profileFeedbackAction => 'Feedback';

  @override
  String get profileFeedbackAlreadyResponded => 'Already responded';

  @override
  String get profileFeedbackHide => 'Hide';

  @override
  String get profileFeedbackDontAskAgain => 'Don\'t ask again';

  @override
  String get profileFeedbackAnswerPlaceholder => 'Write your feedback';

  @override
  String get profileFeedbackAnswerRequired =>
      'Answer at least one question before sending.';

  @override
  String get profileFeedbackEmailSubject => 'Axichat feedback';

  @override
  String get profileFeedbackThankYou =>
      'Thank you for helping us improve Axichat!';

  @override
  String get profileFeedbackSendFailed => 'Feedback could not be sent.';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      'This is your Jabber ID. Comprised of your username and domain, it\'s a unique address that represents you on the XMPP network.';

  @override
  String get profileResourceDescription =>
      'This is your XMPP resource. Every device you use has a different one, which is why your phone can have a different presence to your desktop.';

  @override
  String get profileStatusPlaceholder => 'Status message';

  @override
  String get profileArchives => 'View archives';

  @override
  String get profileEditAvatar => 'Edit avatar';

  @override
  String get profileLinkedEmailAccounts => 'Email accounts';

  @override
  String get externalEmailAccountsTitle => 'Connected email accounts';

  @override
  String get externalEmailAccountsDescription =>
      'Read and manage your existing email in Axichat.';

  @override
  String get externalEmailAccountsDeviceNotice =>
      'Connect each account separately on every device you use.';

  @override
  String get externalEmailAccountsEmpty =>
      'No external email accounts are connected on this device.';

  @override
  String get externalEmailAccountAdd => 'Connect email account';

  @override
  String get externalEmailAccountUpdatePassword => 'Edit account settings';

  @override
  String get externalEmailAccountAddressLabel => 'Email address';

  @override
  String get externalEmailAccountAppPasswordLabel => 'App password';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      'Create an app password in your email provider\'s security settings. Your normal account password may not work.';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      'For Gmail, turn on 2-Step Verification and create a 16-character app password for Axichat in your Google Account security settings.';

  @override
  String get externalEmailAccountStatusConnected => 'Connected';

  @override
  String get externalEmailAccountStatusAuthenticationRequired =>
      'Sign-in required';

  @override
  String get externalEmailAccountRemoveTitle =>
      'Remove email account from this device?';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat will stop connecting to $account on this device. Mail already imported into Axichat stays in your local history. The provider mailbox and connections on your other devices are unchanged.';
  }

  @override
  String get externalEmailAccountInvalidAddress =>
      'Enter a valid email address.';

  @override
  String get externalEmailAccountMissingPassword =>
      'Enter the password required by your provider.';

  @override
  String get externalEmailAccountDuplicate =>
      'That email account is already connected on this device.';

  @override
  String get externalEmailAccountPrincipalAddress =>
      'Connect an account other than your main Axichat account.';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      'The provider rejected sign-in. Check your login name, password, and the provider’s setup instructions.';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat could not configure that email account. Check the provider settings and try again.';

  @override
  String get externalEmailAccountUnavailable =>
      'Connecting external email accounts is currently unavailable.';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return 'Received at $mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return 'Received at $mailbox · Replying from $sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return 'Received through $mailbox';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      'Sending from this mailbox is currently unavailable. You can use your main account in a separate chat.';

  @override
  String get chatExternalMailboxUpgrade => 'Upgrade';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return 'Sent messages only · Connect $mailbox on this device for incoming mail and history.';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return 'Mail received at $mailbox is read-only on this plan.';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return 'Reply from $principal';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return 'Reconnect $sender to send this draft, or switch to $principal.';
  }

  @override
  String get profileBlocklistTitle => 'Blocklist';

  @override
  String get profileChangePassword => 'Change password';

  @override
  String get profileDeleteAccount => 'Delete account';

  @override
  String profileExportActionLabel(Object label) {
    return 'Export $label';
  }

  @override
  String get profileExportXmppMessagesLabel => 'XMPP messages';

  @override
  String get profileExportXmppContactsLabel => 'XMPP contacts';

  @override
  String get profileExportEmailMessagesLabel => 'Emails (.eml)';

  @override
  String get profileExportEmailContactsLabel => 'Email contacts';

  @override
  String profileExportShareText(Object label) {
    return 'Axichat export: $label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Axichat $label export';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return '$label export saved.';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return 'No $label to export.';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return 'Unable to export $label.';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return '$label export is too large to save on this device.';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return '$label export saved with warnings. Some email content or attachments were not included; see warnings.txt in the ZIP.';
  }

  @override
  String get profileMessageExportWarningTitle => 'Export messages';

  @override
  String get profileMessageExportWarningMessage =>
      'Message exports are unencrypted and may be readable by other apps or cloud services.';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return 'Sharing isn\'t available on this platform. $label export saved to $path.';
  }

  @override
  String get profileExportCopyPathAction => 'Copy path';

  @override
  String get profileExportPathCopiedMessage =>
      'Export path copied to clipboard.';

  @override
  String get profileExportFormatTitle => 'Choose export format';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle => 'Works with most address books.';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle => 'Standard contact cards.';

  @override
  String get profileExportCsvHeaderName => 'Name';

  @override
  String get profileExportCsvHeaderAddress => 'Address';

  @override
  String get profileExportContactsFilenameFallback => 'contacts';

  @override
  String get termsAcceptLabel => 'I accept the terms and conditions';

  @override
  String get termsAgreementPrefix => 'You agree to our ';

  @override
  String get termsAgreementTerms => 'terms';

  @override
  String get termsAgreementAnd => ' and ';

  @override
  String get termsAgreementPrivacy => 'privacy';

  @override
  String get termsAgreementError => 'You must accept the terms and conditions';

  @override
  String get commonContinue => 'Continue';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSave => 'Save';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonSend => 'Send';

  @override
  String get commonDismiss => 'Dismiss';

  @override
  String get settingsButtonLabel => 'Settings';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get settingsSectionData => 'Data';

  @override
  String get settingsSectionImportant => 'Important';

  @override
  String get settingsSectionAppearance => 'Appearance';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionSecurity => 'Security';

  @override
  String get settingsSyncStatusNotSynced => 'Not synced';

  @override
  String get settingsSaveStatusNotSaved => 'Not saved';

  @override
  String get settingsSyncStatusDeviceOnly => 'This device only';

  @override
  String get settingsSyncStatusSyncing => 'Syncing';

  @override
  String settingsOverridesList(Object chats) {
    return 'Chats with a different setting: $chats';
  }

  @override
  String get settingsOverridesResetAll => 'Reset chat overrides';

  @override
  String get settingsSyncFailureMessage =>
      'Setting saved locally, but sync failed.';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsThemeMode => 'Theme mode';

  @override
  String get settingsThemeModeSystem => 'System';

  @override
  String get settingsThemeModeLight => 'Light';

  @override
  String get settingsThemeModeDark => 'Dark';

  @override
  String get settingsColorScheme => 'Color scheme';

  @override
  String get settingsAppIcon => 'App icon';

  @override
  String get settingsAppIconWhiteOnBlack => 'White on black';

  @override
  String get settingsAppIconBlackOnWhite => 'Black on white';

  @override
  String get settingsAppIconChangeFailure => 'Couldn’t change the app icon.';

  @override
  String get settingsMessageAlignment => 'Message alignment';

  @override
  String get settingsMessageAlignmentAlternating => 'Left and right';

  @override
  String get settingsMessageAlignmentLeft => 'All left';

  @override
  String get settingsMessageTextSize => 'Message text size';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => 'Colorful avatars';

  @override
  String get settingsColorfulAvatarsDescription =>
      'Generate different background colors for each avatar.';

  @override
  String get settingsLowMotion => 'Reduce motion';

  @override
  String get settingsLowMotionDescription =>
      'Pauses decorative animations. Also follows your system setting.';

  @override
  String get settingsSyncNotices => 'Bottom-left progress overlays';

  @override
  String get settingsSyncNoticesDescription =>
      'Background sync updates. Encryption and action feedback stays visible.';

  @override
  String get settingsSyncNoticesAll => 'Show all';

  @override
  String get settingsSyncNoticesErrors => 'Errors only';

  @override
  String get settingsSyncNoticesHidden => 'Hide all';

  @override
  String get settingsSectionChats => 'Chat preferences';

  @override
  String get settingsSectionEmail => 'Email preferences';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsAboutAxichat => 'About Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\nThis program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.\n\nThis program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU Affero General Public License for more details.\n\nYou should have received a copy of the GNU Affero General Public License along with this program. If not, see <https://www.gnu.org/licenses/>.';

  @override
  String get settingsTermsLabel => 'Terms';

  @override
  String get settingsPrivacyLabel => 'Privacy';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications => 'Mute all notifications';

  @override
  String get settingsMuteAllNotificationsDescription =>
      'Turn off chat and email notifications on this device.';

  @override
  String get settingsMuteChatNotifications => 'Mute chat notifications';

  @override
  String get settingsMuteChatNotificationsDescription =>
      'Stop receiving chat message notifications on this device.';

  @override
  String get settingsMuteEmailNotifications => 'Mute email notifications';

  @override
  String get settingsMuteEmailNotificationsDescription =>
      'Stop receiving email message notifications on this device.';

  @override
  String get settingsMuteNotifications => 'Mute notifications';

  @override
  String get settingsMuteNotificationsDescription =>
      'Stop receiving message notifications.';

  @override
  String get settingsNotificationPreviews => 'Notification previews';

  @override
  String get settingsNotificationPreviewsDescription =>
      'Show message content in notifications and on the lock screen.';

  @override
  String get settingsChatReadReceipts => 'Send chat read receipts';

  @override
  String get settingsChatReadReceiptsDescription =>
      'When on, opening a chat while the app is active sends read receipts for visible messages.';

  @override
  String get settingsChatSendOnEnter => 'Send chat messages on Enter';

  @override
  String get settingsChatSendOnEnterDescription =>
      'When on, pressing Enter sends chat messages. Shift+Enter inserts a new line.';

  @override
  String get settingsEmailReadReceipts => 'Send email read receipts';

  @override
  String get settingsEmailReadReceiptsDescription =>
      'When on, opening an email chat while the app is active sends read receipts (MDNs) for visible messages.';

  @override
  String get settingsEmailSenderDisplayName => 'Email sender name';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      'The name recipients can see in the From field. This does not change your email address.';

  @override
  String get externalEmailSenderNameDefaultHint =>
      'Leave blank to send with just your email address.';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return 'Saved sender name: $displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => 'Email address only';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return 'Preferred: $displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => 'Edit';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle => 'Email sender name';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      'Choose the sender name to use for outgoing email.';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => 'Full name';

  @override
  String get settingsEmailSenderDisplayNameReset => 'Use address default';

  @override
  String get settingsEmailSenderDisplayNameInvalid => 'Enter a sender name.';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return 'Sender names must be $max $unit or less.';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure =>
      'Couldn\'t update the sender name. Try again.';

  @override
  String get settingsEmailSenderDisplayNameReadFailure =>
      'Couldn’t load the saved sender name.';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      'Couldn’t confirm the save. Refresh to check the saved name.';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => 'Not applied';

  @override
  String get settingsEmailSendOnEnter => 'Send email messages on Enter';

  @override
  String get settingsEmailSendOnEnterDescription =>
      'When on, pressing Enter sends email messages. Shift+Enter inserts a new line.';

  @override
  String get settingsEmailSendConfirmation => 'Confirm before sending email';

  @override
  String get settingsEmailSendConfirmationDescription =>
      'Show a review prompt with recipients and body before each email send.';

  @override
  String get settingsEmailComposerWatermark => 'Add “Sent from Axichat”';

  @override
  String get settingsEmailComposerWatermarkDescription =>
      'Start new emails with text you can edit or remove.';

  @override
  String get settingsTypingIndicators => 'Send typing indicators';

  @override
  String get settingsTypingIndicatorsDescription =>
      'Let other people in a chat see when you are typing.';

  @override
  String get authCustomServerTitle => 'Custom server';

  @override
  String get authCustomServerDescription =>
      'Choose the account domain. Leave it blank to keep the current domain. Use Reset to return to axi.im. For a custom server, enter its domain; setup steps are at https://github.com/axichat/selfhost.';

  @override
  String get authCustomServerSignupDescription =>
      'Enter the domain for the custom server you want to sign up on. Custom servers must be set up with https://github.com/axichat/selfhost before this app can create accounts on them.';

  @override
  String get authCustomServerLinkAccounts =>
      'To use an existing chat or email account, log in to Axichat, then open Settings → Account and choose Connect existing chat accounts or Connect existing email accounts.';

  @override
  String get authCustomServerDomainOrIp => 'Domain';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => 'Use DNS';

  @override
  String get authCustomServerUseSrv => 'Use SRV';

  @override
  String get authCustomServerRequireDnssec => 'Require DNSSEC';

  @override
  String get authCustomServerXmppHostPlaceholder => 'XMPP host (optional)';

  @override
  String get authCustomServerPortPlaceholder => 'Port';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'SMTP host (optional)';

  @override
  String get authCustomServerImapHostPlaceholder => 'IMAP host (optional)';

  @override
  String get authCustomServerApiPortPlaceholder => 'API port';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      'Email provisioning URL (optional)';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder =>
      'Email public token (optional)';

  @override
  String get authCustomServerReset => 'Reset to axi.im';

  @override
  String get authCustomServerOpenSettings => 'Open custom server settings';

  @override
  String get authCustomServerAdvancedHint =>
      'Advanced server options stay hidden until you tap the username suffix.';

  @override
  String get authUnregisterTitle => 'Unregister';

  @override
  String get authUnregisterConfirmTitle => 'Delete account?';

  @override
  String get authUnregisterConfirmMessage =>
      'This will permanently delete your account and local data. This cannot be undone.';

  @override
  String get authUnregisterConfirmAction => 'Delete account';

  @override
  String get authUnregisterProgressLabel => 'Waiting for account deletion';

  @override
  String get authPasswordPlaceholder => 'Password';

  @override
  String get authPasswordCurrentPlaceholder => 'Old password';

  @override
  String get authPasswordNewPlaceholder => 'New password';

  @override
  String get authPasswordConfirmNewPlaceholder => 'Confirm new password';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      'This account uses a device-managed password. Current password is not required on this device.';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      'This account uses a device-managed password. Axichat will use it automatically to confirm deletion.';

  @override
  String get authChangePasswordProgressLabel => 'Waiting for password change';

  @override
  String get authLogoutTitle => 'Log out';

  @override
  String get authLogoutNormal => 'Log out';

  @override
  String get authLogoutNormalDescription => 'Sign out of this account.';

  @override
  String get authLogoutInProgressDescription =>
      'Finishing logout. Please wait.';

  @override
  String get authLogoutBurn => 'Burn account';

  @override
  String get authLogoutBurnDescription =>
      'Sign out and clear local data for this account.';

  @override
  String get chatAttachmentBlockedTitle => 'Attachment blocked';

  @override
  String get chatEmailImageBlockedLabel => 'Images blocked';

  @override
  String get chatEmailImageFailedLabel => 'Image failed';

  @override
  String get chatEmailLoadImagesButton => 'Load images';

  @override
  String get chatEmailInteractiveContentBlockedLabel =>
      'Interactive content blocked for safety';

  @override
  String get chatEmailUnblockInteractiveContentButton => 'Unblock';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return 'On $timestamp, $sender wrote:';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender wrote:';
  }

  @override
  String get chatEmailExpandQuoted => 'Expand quoted';

  @override
  String get chatEmailCollapseQuoted => 'Collapse quoted';

  @override
  String get chatEmailViewOriginalButton => 'View original';

  @override
  String get chatEmailViewingOriginalButton => 'Viewing original';

  @override
  String get chatEmailOriginalContentConfirmTitle => 'View original email?';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      'Viewing the original email uses the sender’s raw HTML. Axichat keeps scripts blocked and remote images still follow your image setting, but links and remote content can expose tracking or unsafe destinations.';

  @override
  String get chatEmailInlineImagesUnsupportedLabel =>
      'Some inline email images cannot be shown.';

  @override
  String get chatAttachmentBlockedDescription =>
      'Load attachments from unknown contacts only if you trust them. We will fetch it once you approve.';

  @override
  String get chatAttachmentLoad => 'Load attachment';

  @override
  String get chatAttachmentUnavailable => 'Attachment unavailable';

  @override
  String get chatAttachmentSendFailed => 'Unable to send attachment.';

  @override
  String get chatAttachmentRetryUpload => 'Retry upload';

  @override
  String get chatAttachmentRemoveAttachment => 'Remove attachment';

  @override
  String get chatAttachmentStatusUploading => 'Uploading attachment…';

  @override
  String get chatAttachmentStatusQueued => 'Waiting to send';

  @override
  String get chatAttachmentStatusFailed => 'Upload failed';

  @override
  String get chatAttachmentLoading => 'Loading attachment';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return 'Loading $percent';
  }

  @override
  String get chatAttachmentDownload => 'Download attachment';

  @override
  String get commonDownload => 'Download';

  @override
  String get chatAttachmentPreview => 'Preview';

  @override
  String get attachmentPreviewUnavailable =>
      'Preview unavailable for this file.';

  @override
  String get chatAttachmentDownloadAndPreview => 'Download and preview';

  @override
  String get chatAttachmentDownloadAndOpen => 'Download and open';

  @override
  String get chatAttachmentDownloadAndSave => 'Download and save';

  @override
  String get chatAttachmentDownloadAndShare => 'Download and share';

  @override
  String get chatAttachmentExportTitle => 'Save attachment?';

  @override
  String get chatAttachmentExportMessage =>
      'This will copy the attachment to shared storage. Exports are unencrypted and may be readable by other apps. Continue?';

  @override
  String get chatAttachmentExportConfirm => 'Save';

  @override
  String get chatAttachmentExportCancel => 'Cancel';

  @override
  String get chatMediaMetadataWarningTitle => 'Media may include metadata';

  @override
  String get chatMediaMetadataWarningMessage =>
      'Photos and videos can include location and device details. Continue?';

  @override
  String get chatNotificationPreviewOptionInherit => 'Use app setting';

  @override
  String get chatNotificationPreviewOptionShow => 'Always show previews';

  @override
  String get chatNotificationPreviewOptionHide => 'Always hide previews';

  @override
  String get chatNotificationBehaviorOptionInherit => 'Inherit global';

  @override
  String get chatNotificationBehaviorOptionMute => 'Mute this chat';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify =>
      'Always notify this chat';

  @override
  String chatSettingInheritOption(Object value) {
    return 'Inherit ($value)';
  }

  @override
  String get chatSettingStateOn => 'On';

  @override
  String get chatSettingStateOff => 'Off';

  @override
  String get chatAttachmentUnavailableDevice =>
      'Attachment is no longer available on this device';

  @override
  String get chatAttachmentInvalidLink => 'Invalid attachment link';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return 'Could not open $target';
  }

  @override
  String get chatAttachmentTypeMismatchTitle => 'Attachment type mismatch';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return 'This attachment says it is $declared, but the file looks like $detected. Opening it could be unsafe. Continue?';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => 'Open anyway';

  @override
  String get chatAttachmentHighRiskTitle => 'Potentially unsafe file';

  @override
  String get chatAttachmentHighRiskMessage =>
      'This file type can be dangerous to open. We recommend saving it and scanning it before opening. Continue?';

  @override
  String get chatAttachmentUnknownSize => 'Unknown size';

  @override
  String get chatAttachmentOnThisDevice => 'On this device';

  @override
  String get chatAttachmentNotDownloadedYet => 'Not downloaded yet';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message ($fileName)';
  }

  @override
  String get chatAttachmentMenuHint => 'Open menu for actions.';

  @override
  String get accessibilityActionsLabel => 'Accessibility actions';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return 'Accessibility actions ($shortcut)';
  }

  @override
  String get shorebirdUpdateAvailable =>
      'Update available: log out and restart the app';

  @override
  String get updatePromptTitle => 'Update available';

  @override
  String get updatePromptStoreMessage =>
      'A newer version of Axichat is available. Update now to install the latest version.';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'Version $version of Axichat is available. Update now to install the latest version.';
  }

  @override
  String get updatePromptPatchReadyTitle => 'Patch ready';

  @override
  String get updatePromptPatchReadyMessage =>
      'The latest Axichat patch is ready. Restart the app to apply it.';

  @override
  String get updateStatusStoreAvailable => 'Update available';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return 'Update available: v$version';
  }

  @override
  String get updateStatusPatchReady => 'Patch ready: restart app to apply it';

  @override
  String get updateStatusInProgress => 'Update in progress.';

  @override
  String get updateActionShowStatus => 'Show update status';

  @override
  String get updateActionUpdate => 'Update';

  @override
  String get updateActionLater => 'Later';

  @override
  String get updateActionOk => 'OK';

  @override
  String get updateActionFailed => 'Could not start the update.';

  @override
  String get updateActionOpenFailed => 'Could not open the update page.';

  @override
  String get updateActionDeclined => 'Update was declined.';

  @override
  String get calendarEditTaskTitle => 'Edit task';

  @override
  String get calendarEditUnsavedChangesTitle => 'Unsaved changes';

  @override
  String get calendarEditUnsavedChangesMessage =>
      'Save changes before closing this task?';

  @override
  String get calendarEditDiscardChanges => 'Discard';

  @override
  String get calendarDateTimeLabel => 'Date & time';

  @override
  String get calendarSelectDate => 'Select date';

  @override
  String get calendarSelectTime => 'Select time';

  @override
  String get calendarDurationLabel => 'Duration';

  @override
  String get calendarSelectDuration => 'Select duration';

  @override
  String get calendarCriticalPathRepeatConflict =>
      'Tasks in a critical path can’t repeat. Turn off Repeat or remove the task from all active paths.';

  @override
  String get calendarAddToCriticalPath => 'Add to critical path';

  @override
  String get calendarNoCriticalPathMembership => 'Not in any critical paths';

  @override
  String get calendarGuestTitle => 'Guest calendar';

  @override
  String get calendarGuestBanner => 'Guest Mode - No Sync';

  @override
  String get calendarGuestModeLabel => 'Guest mode';

  @override
  String get calendarGuestModeDescription =>
      'Log in to sync tasks across devices and enable reminders.';

  @override
  String get calendarNoTasksForDate => 'No tasks for this date';

  @override
  String get calendarTapToCreateTask => 'Tap + to create a new task';

  @override
  String get calendarQuickStats => 'Quick stats';

  @override
  String get calendarDueReminders => 'Due reminders';

  @override
  String get calendarNextTaskLabel => 'Next task';

  @override
  String get calendarNone => 'None';

  @override
  String get calendarViewLabel => 'View';

  @override
  String get calendarViewDay => 'Day';

  @override
  String get calendarBackToDayView => 'Back to day view';

  @override
  String get calendarViewWeek => 'Week';

  @override
  String get calendarViewMonth => 'Month';

  @override
  String get calendarPreviousDate => 'Previous date';

  @override
  String get calendarNextDate => 'Next date';

  @override
  String calendarPreviousUnit(Object unit) {
    return 'Previous $unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return 'Next $unit';
  }

  @override
  String get calendarToday => 'Today';

  @override
  String get calendarUndo => 'Undo';

  @override
  String get calendarRedo => 'Redo';

  @override
  String get calendarOpeningCreator => 'Opening task creator...';

  @override
  String calendarWeekOf(Object date) {
    return 'Week of $date';
  }

  @override
  String get calendarStatusCompleted => 'Completed';

  @override
  String get calendarStatusOverdue => 'Overdue';

  @override
  String get calendarStatusDueSoon => 'Due soon';

  @override
  String get calendarStatusPending => 'Pending';

  @override
  String get calendarTaskCompletedMessage => 'Task completed!';

  @override
  String get calendarTaskUpdatedMessage => 'Task updated!';

  @override
  String get calendarErrorTitle => 'Error';

  @override
  String get calendarErrorTaskNotFound => 'Task not found';

  @override
  String get calendarErrorTitleEmpty => 'Title cannot be empty';

  @override
  String get calendarErrorTitleTooLong => 'Title too long';

  @override
  String get calendarErrorDescriptionTooLong => 'Description too long';

  @override
  String get calendarErrorInputInvalid => 'Input invalid';

  @override
  String get calendarErrorAddFailed => 'Failed to add task';

  @override
  String get calendarErrorUpdateFailed => 'Failed to update task';

  @override
  String get calendarErrorDeleteFailed => 'Failed to delete task';

  @override
  String get calendarErrorNetwork => 'Network error';

  @override
  String get calendarErrorStorage => 'Storage error';

  @override
  String get calendarErrorUnknown => 'Unknown error';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonOpen => 'Open';

  @override
  String get commonSelect => 'Select';

  @override
  String get commonExport => 'Export';

  @override
  String get commonFavorite => 'Favorite';

  @override
  String get commonUnfavorite => 'Unfavorite';

  @override
  String get commonArchive => 'Archive';

  @override
  String get commonUnarchive => 'Unarchive';

  @override
  String get commonShow => 'Show';

  @override
  String get chatMessageViewHtmlAction => 'Show HTML';

  @override
  String get chatMessageShowTextAction => 'Show text';

  @override
  String get commonHide => 'Hide';

  @override
  String get blocklistBlockUser => 'Block user';

  @override
  String get blocklistWaitingForUnblock => 'Awaiting unblock';

  @override
  String get blocklistUnblockAll => 'Unblock all';

  @override
  String get blocklistUnblock => 'Unblock';

  @override
  String get blocklistBlock => 'Block';

  @override
  String get blocklistAddTooltip => 'Add to blocklist';

  @override
  String get blocklistInvalidJid => 'Enter a valid address.';

  @override
  String get blocklistBlockedStatus => 'Blocked';

  @override
  String blocklistBlockFailed(Object address) {
    return 'Failed to block $address. Try again later.';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return 'Failed to block $count addresses. Try again later.';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return 'Failed to unblock $address. Try again later.';
  }

  @override
  String blocklistBlocked(Object address) {
    return 'Blocked $address.';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return 'Blocked $count addresses.';
  }

  @override
  String blocklistUnblocked(Object address) {
    return 'Unblocked $address.';
  }

  @override
  String get blocklistChangeUnconfirmed =>
      'Couldn’t confirm the change. Check the blocklist when this account reconnects.';

  @override
  String get blocklistBlockingUnsupported =>
      'Server does not support blocking.';

  @override
  String get blocklistUnblockingUnsupported =>
      'Server does not support unblocking.';

  @override
  String get blocklistUnblockAllFailed =>
      'Failed to unblock users. Try again later.';

  @override
  String get blocklistUnblockAllSuccess => 'Unblocked all.';

  @override
  String get mucChangeNickname => 'Change nickname';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return 'Change nickname (current: $current)';
  }

  @override
  String get mucLeaveRoom => 'Leave room';

  @override
  String get mucLeaveRoomConfirmTitle => 'Leave room?';

  @override
  String get mucLeaveRoomConfirmBody =>
      'You will leave this room and it will close locally until you join again.';

  @override
  String get mucDestroyRoom => 'Destroy room';

  @override
  String get mucDestroyRoomConfirmTitle => 'Destroy room?';

  @override
  String get mucDestroyRoomConfirmBody =>
      'This removes the room for every member, including people who are offline.';

  @override
  String get mucNoMembers => 'No members yet';

  @override
  String get mucInviteUsers => 'Invite users';

  @override
  String get mucSendInvites => 'Send invites';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      'Only 1:1 XMPP contacts on your account’s domain can be invited to rooms.';

  @override
  String get mucChangeNicknameTitle => 'Change nickname';

  @override
  String get mucEnterNicknamePlaceholder => 'Enter a nickname';

  @override
  String get mucUpdateNickname => 'Update';

  @override
  String get mucMembersTitle => 'Members';

  @override
  String get mucMemberListMayBeIncomplete =>
      'This list may be incomplete. Some room members can be hidden by the server or by your room role.';

  @override
  String get mucEditAvatar => 'Edit room avatar';

  @override
  String get mucAvatarMenuDescription => 'Room members will see this avatar.';

  @override
  String get mucInviteUser => 'Invite user';

  @override
  String get mucSectionOwners => 'Owners';

  @override
  String get mucSectionAdmins => 'Admins';

  @override
  String get mucSectionModerators => 'Moderators';

  @override
  String get mucSectionMembers => 'Members';

  @override
  String get mucSectionParticipants => 'Participants';

  @override
  String get mucSectionVisitors => 'Visitors';

  @override
  String get mucRoleOwner => 'Owner';

  @override
  String get mucRoleAdmin => 'Admin';

  @override
  String get mucRoleMember => 'Member';

  @override
  String get mucRoleParticipant => 'Participant';

  @override
  String get mucRoleVisitor => 'Visitor';

  @override
  String get mucRoleModerator => 'Moderator';

  @override
  String get mucActionOpenChat => 'Open DM';

  @override
  String get mucActionKick => 'Kick';

  @override
  String get mucActionBan => 'Ban';

  @override
  String get mucActionMakeMember => 'Make member';

  @override
  String get mucActionMakeAdmin => 'Make admin';

  @override
  String get mucActionMakeOwner => 'Make owner';

  @override
  String get mucActionGrantModerator => 'Grant moderator';

  @override
  String get mucActionRevokeModerator => 'Revoke moderator';

  @override
  String get chatsEmptyList => 'No chats yet';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return 'Delete $chatTitle and its messages from this device? Any emails will also be removed from your mailbox. Copies on other devices may remain.';
  }

  @override
  String get chatsDeleteMessagesOption => 'Also delete messages';

  @override
  String get chatsDeleteSuccess => 'Chat deleted.';

  @override
  String get chatsExportNoContent => 'No text content to export';

  @override
  String get chatsExportShareText => 'Chat export from Axichat';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return 'Chat with $chatTitle';
  }

  @override
  String get chatsExportSuccess => 'Chat exported';

  @override
  String get chatsExportIncomplete => 'Export saved with warnings';

  @override
  String get chatsExportIncompleteMessage =>
      'Some email content or attachments were not included; see warnings.txt in the ZIP.';

  @override
  String get chatsExportFailure => 'Unable to export chat';

  @override
  String get chatExportWarningTitle => 'Export chat history';

  @override
  String get chatExportWarningMessage =>
      'Chat exports are unencrypted and may be readable by other apps or cloud services.';

  @override
  String get chatsArchivedRestored => 'Chat restored';

  @override
  String get chatsArchivedHint => 'Chat archived (Settings → Archived chats)';

  @override
  String get chatsVisibleNotice => 'Chat is visible again';

  @override
  String get chatsHiddenNotice => 'Chat hidden (use filter to reveal)';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# unread messages',
      one: '# unread message',
      zero: 'No unread messages',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint => 'Press to unselect chat';

  @override
  String get chatsSemanticsSelectHint => 'Press to select chat';

  @override
  String get chatsSemanticsOpenHint => 'Press to open chat';

  @override
  String get chatsHideActions => 'Hide chat actions';

  @override
  String get chatsShowActions => 'Show chat actions';

  @override
  String get chatsSelectedLabel => 'Chat selected';

  @override
  String get chatsSelectLabel => 'Select chat';

  @override
  String get chatsExportFileLabel => 'chats';

  @override
  String get chatSelectionExportEmptyTitle => 'No messages to export';

  @override
  String get chatSelectionExportEmptyMessage =>
      'Select chats with text content';

  @override
  String get chatSelectionExportShareText => 'Chat exports from Axichat';

  @override
  String get chatSelectionExportShareSubject => 'Axichat chats export';

  @override
  String get chatSelectionExportReadyTitle => 'Export saved';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Saved # chats',
      one: 'Saved # chat',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => 'Export failed';

  @override
  String get chatSelectionExportFailedMessage =>
      'Unable to export selected chats';

  @override
  String get chatSelectionDeleteConfirmTitle => 'Delete chats?';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Delete # chats and their messages from this device? This also deletes email from your mailbox. Copies on other devices may remain.',
      one:
          'Delete 1 chat and its messages from this device? This also deletes email from your mailbox. Copies on other devices may remain.',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => 'Create group chat';

  @override
  String get chatsCreateGroupSuccess => 'Group chat created.';

  @override
  String get chatsCreateGroupFailure => 'Could not create group chat.';

  @override
  String get chatsCreateGroupAlreadyExists =>
      'A group chat with that name already exists.';

  @override
  String get chatsRefreshFailed => 'Sync failed.';

  @override
  String get chatsRoomLabel => 'Group';

  @override
  String get chatsCreateChatRoomTitle => 'Create chat room';

  @override
  String get chatsCreateChatRoomAction => 'Create room';

  @override
  String get chatsRoomNamePlaceholder => 'Name';

  @override
  String chatsRoomAccountHint(String account) {
    return 'This group will use $account. Linked accounts can’t create groups.';
  }

  @override
  String get chatsRoomNameRequiredError => 'Room name cannot be empty.';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return 'Room names cannot contain $character.';
  }

  @override
  String get chatUnavailable => 'This chat is no longer available.';

  @override
  String get chatsArchiveTitle => 'Archive';

  @override
  String get chatsArchiveEmpty => 'No archived chats yet';

  @override
  String calendarTileNow(Object title) {
    return 'Now: $title';
  }

  @override
  String calendarTileNext(Object title) {
    return 'Next: $title';
  }

  @override
  String get calendarTileNone => 'No upcoming tasks';

  @override
  String get calendarViewDayShort => 'D';

  @override
  String get calendarViewWeekShort => 'W';

  @override
  String get calendarViewMonthShort => 'M';

  @override
  String get calendarShowCompleted => 'Show completed';

  @override
  String get calendarHideCompleted => 'Hide completed';

  @override
  String get rosterAddTooltip => 'Add to roster';

  @override
  String get rosterAddLabel => 'Contact';

  @override
  String get rosterAddTitle => 'Add contact';

  @override
  String rosterAddedToContacts(Object user) {
    return '$user added to contacts.';
  }

  @override
  String get rosterEmpty => 'No contacts yet';

  @override
  String get rosterCompose => 'Compose';

  @override
  String rosterRemoveConfirm(Object jid) {
    return 'Remove $jid from contacts?';
  }

  @override
  String get rosterInvitesEmpty => 'No invites yet';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return 'Reject invite from $jid?';
  }

  @override
  String get rosterAddContactTooltip => 'Add contact';

  @override
  String get contactsDisplayNameLabel => 'Display name';

  @override
  String get contactsNewLabel => 'New';

  @override
  String get contactsLocalOnlyLabel => 'On this device';

  @override
  String get contactsNoLongerAvailable =>
      'This contact is no longer available.';

  @override
  String get contactsLoadFailed => 'Couldn’t load contacts.';

  @override
  String get contactsDetailsLoadFailed => 'Couldn’t load contact details.';

  @override
  String get contactsDetailsSectionTitle => 'Details';

  @override
  String get contactsFolderRoutingDetailLabel => 'Belongs in';

  @override
  String get contactsAddressLabel => 'Address';

  @override
  String get contactsShowAll => 'Show all contacts';

  @override
  String get contactsStoredLabel => 'Stored';

  @override
  String get contactsChatContactLabel => 'Chat contact';

  @override
  String get contactsEmailContactLabel => 'Email contact';

  @override
  String get contactsMessagesLabel => 'Messages';

  @override
  String get contactsEmailLabel => 'Email';

  @override
  String get contactsMessagesNameLabel => 'Messages name';

  @override
  String get contactsEmailNameLabel => 'Email name';

  @override
  String get contactsGivenNameLabel => 'First name';

  @override
  String get contactsAdditionalNameLabel => 'Middle name';

  @override
  String get contactsFamilyNameLabel => 'Last name';

  @override
  String get contactsPrefixLabel => 'Prefix';

  @override
  String get contactsSuffixLabel => 'Suffix';

  @override
  String get contactsNicknameLabel => 'Nickname';

  @override
  String get contactsOrganizationLabel => 'Organization';

  @override
  String get contactsBirthdayLabel => 'Birthday';

  @override
  String get contactsAnniversaryLabel => 'Anniversary';

  @override
  String get contactsEmailsLabel => 'Email addresses';

  @override
  String get contactsXmppAddressesLabel => 'Chat addresses';

  @override
  String get contactsPhonesLabel => 'Phone numbers';

  @override
  String get contactsUrlsLabel => 'Websites';

  @override
  String get contactsPostalAddressesLabel => 'Addresses';

  @override
  String get contactsNoteLabel => 'Notes';

  @override
  String get contactsOnePerLineHint => 'One per line';

  @override
  String get contactsDateValueHint => 'YYYY-MM-DD';

  @override
  String get contactsOpenChat => 'Open chat';

  @override
  String get contactsComposeEmail => 'Compose email';

  @override
  String get contactsEmailUnavailableLabel => 'Email is unavailable right now.';

  @override
  String get contactsRemoveContactLabel => 'Remove contact';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return 'Remove $jid from contacts?';
  }

  @override
  String get contactsRemoveXmppLabel => 'Remove chat contact';

  @override
  String get contactsRemoveEmailLabel => 'Remove email contact';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return 'Remove $jid from email contacts?';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => 'Enter a valid address.';

  @override
  String get sessionCapabilityChat => 'Chat';

  @override
  String get sessionCapabilityEmail => 'Email';

  @override
  String get sessionCapabilityStatusConnected => 'Connected';

  @override
  String get sessionCapabilityStatusConnecting => 'Connecting';

  @override
  String get sessionCapabilityStatusError => 'Error';

  @override
  String get sessionCapabilityStatusOffline => 'Offline';

  @override
  String get sessionCapabilityStatusOff => 'Off';

  @override
  String get sessionCapabilityStatusSyncing => 'Syncing';

  @override
  String get emailSyncMessageSyncing => 'Syncing email...';

  @override
  String get emailSyncMessageConnecting => 'Connecting to email servers...';

  @override
  String get emailSyncMessageDisconnected => 'Disconnected from email servers.';

  @override
  String get emailSyncMessageGroupMembershipChanged =>
      'Email group membership changed. Try reopening the chat.';

  @override
  String get emailSyncMessageHistorySyncing => 'Syncing email history...';

  @override
  String get emailSyncMessageRetrying => 'Email sync will retry shortly...';

  @override
  String get emailSyncMessageRefreshing =>
      'Refreshing email sync after interruption…';

  @override
  String get emailSyncMessageRefreshFailed =>
      'Email sync could not refresh. Try reopening the app.';

  @override
  String get authChangePasswordPending => 'Updating password...';

  @override
  String get authEndpointAdvancedHint => 'Advanced options';

  @override
  String get authEndpointApiPortPlaceholder => 'API port';

  @override
  String get authEndpointDescription =>
      'Configure XMPP/SMTP endpoints for this account.';

  @override
  String get authEndpointDomainPlaceholder => 'Domain';

  @override
  String get authEndpointPortPlaceholder => 'Port';

  @override
  String get authEndpointRequireDnssecLabel => 'Require DNSSEC';

  @override
  String get authEndpointReset => 'Reset';

  @override
  String get authEndpointSmtpHostPlaceholder => 'SMTP host';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => 'Endpoint configuration';

  @override
  String get authEndpointUseDnsLabel => 'Use DNS';

  @override
  String get authEndpointUseSrvLabel => 'Use SRV';

  @override
  String get authEndpointXmppHostPlaceholder => 'XMPP host';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => 'Unregistering...';

  @override
  String calendarAddTaskError(Object details) {
    return 'Could not add task: $details';
  }

  @override
  String get calendarBackToCalendar => 'Back to calendar';

  @override
  String get calendarLoadingMessage => 'Loading calendar...';

  @override
  String get calendarCriticalPathAddTask => 'Add task';

  @override
  String get calendarCriticalPathAddToTitle => 'Add to critical path';

  @override
  String get calendarCriticalPathCreatePrompt =>
      'Create a critical path to get started';

  @override
  String get calendarCriticalPathDragHint => 'Drag tasks to reorder';

  @override
  String get calendarTaskDragShowcaseTitle => 'Drag tasks';

  @override
  String get calendarTaskDragShowcaseDescription =>
      'Drag tasks to the grid to schedule them, to lists to move or reorder them, to screen edges to change pages, or to the bottom bar to switch views.';

  @override
  String get calendarTaskDragHoldShowcaseTitle => 'Hold to drag';

  @override
  String get calendarTaskDragHoldShowcaseDescription =>
      'Hold a task to start dragging it.';

  @override
  String get calendarTaskDragGridDropTipTitle => 'Schedule task';

  @override
  String get calendarTaskDragGridDropTipDescription =>
      'Drop on the grid to schedule the task.';

  @override
  String get calendarTaskDragListDropTipTitle => 'Move task';

  @override
  String get calendarTaskDragListDropTipDescription =>
      'Drop on a list to move or reorder the task.';

  @override
  String get calendarTaskDragPageEdgeTipTitle => 'Change page';

  @override
  String get calendarTaskDragPageEdgeTipDescription =>
      'Drag to the side of the grid to change pages.';

  @override
  String get calendarTaskDragBottomBarTipTitle => 'Switch view';

  @override
  String get calendarTaskDragBottomBarTipDescription =>
      'Drag to the bottom bar to switch between schedule and task lists.';

  @override
  String get calendarCriticalPathEmptyTasks => 'No tasks in this path yet';

  @override
  String get calendarCriticalPathNameEmptyError => 'Enter a name';

  @override
  String get calendarCriticalPathNamePlaceholder => 'Critical path name';

  @override
  String get calendarCriticalPathNamePrompt => 'Name';

  @override
  String get calendarCriticalPathTaskOrderTitle => 'Order tasks';

  @override
  String get calendarCriticalPathsAll => 'All paths';

  @override
  String get calendarCriticalPathsEmpty => 'No critical paths yet';

  @override
  String get calendarCriticalPathsNew => 'New critical path';

  @override
  String get calendarCriticalPathRenameTitle => 'Rename critical path';

  @override
  String get calendarCriticalPathDeleteTitle => 'Delete critical path';

  @override
  String get calendarCriticalPathsTitle => 'Critical paths';

  @override
  String get calendarCriticalPathShareAction => 'Share to chat';

  @override
  String get calendarCriticalPathShareTitle => 'Share critical path';

  @override
  String get calendarCriticalPathShareSubtitle =>
      'Send a critical path to a chat.';

  @override
  String get calendarCriticalPathShareTargetLabel => 'Share with';

  @override
  String get calendarCriticalPathShareButtonLabel => 'Share';

  @override
  String get calendarCriticalPathShareMissingChats => 'No chats available.';

  @override
  String get calendarCriticalPathShareMissingRecipient =>
      'Select a chat to share with.';

  @override
  String get calendarCriticalPathShareMissingService =>
      'Calendar sharing is unavailable.';

  @override
  String get calendarCriticalPathShareFailed =>
      'Failed to share critical path.';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks =>
      'A critical path needs at least two available tasks before it can be shared.';

  @override
  String get calendarCriticalPathShareSuccess => 'Critical path shared.';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$completed of $total tasks completed in order',
      one: '$completed of $total task completed in order',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint =>
      'Complete tasks in the listed order to advance';

  @override
  String get calendarCriticalPathProgressLabel => 'Progress';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => 'Focus';

  @override
  String get calendarCriticalPathUnfocus => 'Unfocus';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '\"$name\" is focused.';
  }

  @override
  String get calendarCriticalPathCompletedLabel => 'Completed';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return 'Will add to \"$name\" on save';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return 'Created \"$name\" and queued';
  }

  @override
  String get calendarCriticalPathUnavailable =>
      'Critical paths are unavailable in this view.';

  @override
  String get calendarCriticalPathAddAfterSaveFailed =>
      'Task saved but could not be added to a critical path.';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count tasks to \"$name\".',
      one: 'Added to \"$name\".',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Created \"$name\" and added tasks.',
      one: 'Created \"$name\" and added task.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unable to add tasks to a critical path.',
      one: 'Unable to add task to a critical path.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tasks already in this critical path.',
      one: 'Task already in this critical path.',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed =>
      'Unable to create a critical path.';

  @override
  String get calendarTaskSearchTitle => 'Search tasks';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return 'Add to $name';
  }

  @override
  String get calendarTaskSearchSubtitle =>
      'Search titles, descriptions, locations, categories, priorities, and deadlines.';

  @override
  String get calendarTaskSearchAddToSubtitle =>
      'Tap a task to append it to the critical path order.';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt => 'Start typing to search tasks';

  @override
  String get calendarTaskSearchEmptyNoResults => 'No matching tasks';

  @override
  String get calendarTaskSearchEmptyHint =>
      'Use filters like title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => 'Scheduled';

  @override
  String get calendarTaskSearchFilterUnscheduled => 'Unscheduled';

  @override
  String get calendarTaskSearchFilterReminders => 'Reminders';

  @override
  String get calendarTaskSearchFilterOpen => 'Open';

  @override
  String get calendarTaskSearchFilterCompleted => 'Completed';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return 'Due $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return 'Overdue · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get calendarErrorTitleEmptyFriendly => 'Title cannot be empty';

  @override
  String get calendarExportFormatIcsSubtitle =>
      'Compatible with other apps (recurrence & checklists excluded)';

  @override
  String get calendarExportFormatIcsTitle => 'Export .ics';

  @override
  String calendarRemovePathConfirm(Object name) {
    return 'Remove this task from \"$name\"?';
  }

  @override
  String get calendarSandboxHint =>
      'Plan tasks here before assigning them to a path.';

  @override
  String get chatAlertHide => 'Hide';

  @override
  String get chatAlertIgnore => 'Ignore';

  @override
  String get chatAttachmentTapToLoad => 'Tap to load';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return 'Added $recipient';
  }

  @override
  String get chatMessageAddRecipients => 'Add recipients';

  @override
  String get chatMessageCreateChat => 'Create chat';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return 'Could not create chat: $reason';
  }

  @override
  String get chatMessageInfoDevice => 'Device';

  @override
  String get chatMessageInfoError => 'Error';

  @override
  String get chatMessageInfoProtocol => 'Protocol';

  @override
  String get chatMessageInfoTimestamp => 'Timestamp';

  @override
  String get chatMessageOpenChat => 'Open chat';

  @override
  String get chatMessageStatusDisplayed => 'Read';

  @override
  String get chatMessageStatusReceived => 'Received';

  @override
  String get chatMessageStatusSent => 'Sent';

  @override
  String get commonActions => 'Actions';

  @override
  String get commonNext => 'Next';

  @override
  String get commonPrevious => 'Previous';

  @override
  String emailDemoAccountLabel(Object account) {
    return 'Account: $account';
  }

  @override
  String get emailDemoDefaultMessage => 'Hello from Axichat';

  @override
  String get emailDemoDisplayNameSelf => 'Self';

  @override
  String get emailDemoErrorMissingPassphrase => 'Missing database passphrase.';

  @override
  String get emailDemoErrorMissingPrefix => 'Missing database prefix.';

  @override
  String get emailDemoErrorMissingProfile =>
      'No primary profile found. Log in first.';

  @override
  String get emailDemoMessageLabel => 'Demo message';

  @override
  String get emailDemoProvisionButton => 'Provision Email';

  @override
  String get emailDemoSendButton => 'Send Demo Message';

  @override
  String get emailDemoStatusIdle => 'Idle';

  @override
  String emailDemoStatusLabel(Object status) {
    return 'Status: $status';
  }

  @override
  String get emailDemoStatusLoginToProvision => 'Log in to provision email.';

  @override
  String get emailDemoStatusNotProvisioned => 'Not provisioned';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return 'Provisioning failed: $error';
  }

  @override
  String get emailDemoStatusProvisionFirst => 'Provision an account first.';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return 'Provisioned $address';
  }

  @override
  String get emailDemoStatusProvisioning => 'Provisioning email account…';

  @override
  String get emailDemoStatusReady => 'Ready';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return 'Send failed: $error';
  }

  @override
  String get emailDemoStatusSending => 'Sending demo message…';

  @override
  String emailDemoStatusSent(Object id) {
    return 'Sent demo message (id=$id)';
  }

  @override
  String get emailDemoTitle => 'Email Transport Demo';

  @override
  String get verificationAddLabelPlaceholder => 'Add label';

  @override
  String get verificationFingerprintChanged =>
      'This device key changed. Check the new fingerprint before verifying it.';

  @override
  String get verificationFailed =>
      'Could not update encryption. Please try again.';

  @override
  String get verificationCurrentDevice => 'Current device';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'ID: $id';
  }

  @override
  String get verificationNotTrusted => 'Not trusted';

  @override
  String get verificationRegenerateDevice => 'Regenerate device';

  @override
  String get verificationRegenerateWarning =>
      'Only do this if you are an expert.';

  @override
  String get verificationTrustBlind => 'Blind trust';

  @override
  String get verificationTrustNone => 'No trust';

  @override
  String get verificationTrustVerified => 'Verified';

  @override
  String get verificationTrusted => 'Trusted';

  @override
  String get avatarSavedMessage => 'Avatar saved.';

  @override
  String get avatarOpenError => 'Unable to open that file.';

  @override
  String get avatarReadError => 'Could not read that file.';

  @override
  String get avatarInvalidImageError => 'That file is not a valid image.';

  @override
  String get avatarProcessError => 'Unable to process that image.';

  @override
  String get avatarTemplateLoadError => 'Failed to load that avatar option.';

  @override
  String get avatarMissingDraftError => 'Pick or build an avatar first.';

  @override
  String get avatarXmppDisconnectedError =>
      'Connect to XMPP before saving your avatar.';

  @override
  String get avatarPublishRejectedError =>
      'Your server rejected avatar publishing.';

  @override
  String get avatarPublishTimeoutError =>
      'Avatar upload timed out. Please try again.';

  @override
  String get avatarPublishGenericError =>
      'Could not publish avatar. Check your connection and try again.';

  @override
  String get avatarPublishUnexpectedError =>
      'Unexpected error while uploading avatar.';

  @override
  String get avatarCropTitle => 'Crop & focus';

  @override
  String get avatarCropDescription =>
      'Drag or resize the square to set your crop. Reset to center and follow the circle to match the saved avatar.';

  @override
  String get avatarCropPlaceholder =>
      'Add a photo or pick a default avatar to adjust the framing.';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return '$pixels px crop';
  }

  @override
  String get avatarCropSavedSize => 'Saved at 256×256 • < 64 KB';

  @override
  String get avatarBackgroundTitle => 'Background color';

  @override
  String get avatarBackgroundDescription =>
      'Use the wheel or presets to tint transparent avatars before saving.';

  @override
  String get avatarBackgroundWheelTitle => 'Wheel & hex';

  @override
  String get avatarBackgroundWheelDescription =>
      'Drag the wheel or enter a hex value.';

  @override
  String get avatarBackgroundTransparent => 'Transparent';

  @override
  String get avatarBackgroundPreview => 'Preview saved circle tint.';

  @override
  String get avatarDefaultsTitle => 'Default avatars';

  @override
  String get avatarCategoryAbstract => 'Abstract';

  @override
  String get avatarCategoryStem => 'STEM';

  @override
  String get avatarCategorySports => 'Sports';

  @override
  String get avatarCategoryMusic => 'Music';

  @override
  String get avatarCategoryMisc => 'Hobbies & Games';

  @override
  String avatarTemplateAbstract(Object index) {
    return 'Abstract $index';
  }

  @override
  String get avatarTemplateAtom => 'Atom';

  @override
  String get avatarTemplateBeaker => 'Beaker';

  @override
  String get avatarTemplateCompass => 'Compass';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => 'Gear';

  @override
  String get avatarTemplateGlobe => 'Globe';

  @override
  String get avatarTemplateLaptop => 'Laptop';

  @override
  String get avatarTemplateMicroscope => 'Microscope';

  @override
  String get avatarTemplateRobot => 'Robot';

  @override
  String get avatarTemplateStethoscope => 'Stethoscope';

  @override
  String get avatarTemplateTelescope => 'Telescope';

  @override
  String get avatarTemplateArchery => 'Archery';

  @override
  String get avatarTemplateBaseball => 'Baseball';

  @override
  String get avatarTemplateBasketball => 'Basketball';

  @override
  String get avatarTemplateBoxing => 'Boxing';

  @override
  String get avatarTemplateCycling => 'Cycling';

  @override
  String get avatarTemplateDarts => 'Darts';

  @override
  String get avatarTemplateFootball => 'Football';

  @override
  String get avatarTemplateGolf => 'Golf';

  @override
  String get avatarTemplatePingPong => 'Ping Pong';

  @override
  String get avatarTemplateSkiing => 'Skiing';

  @override
  String get avatarTemplateSoccer => 'Soccer';

  @override
  String get avatarTemplateTennis => 'Tennis';

  @override
  String get avatarTemplateVolleyball => 'Volleyball';

  @override
  String get avatarTemplateDrums => 'Drums';

  @override
  String get avatarTemplateElectricGuitar => 'Electric Guitar';

  @override
  String get avatarTemplateGuitar => 'Guitar';

  @override
  String get avatarTemplateMicrophone => 'Microphone';

  @override
  String get avatarTemplatePiano => 'Piano';

  @override
  String get avatarTemplateSaxophone => 'Saxophone';

  @override
  String get avatarTemplateViolin => 'Violin';

  @override
  String get avatarTemplateCards => 'Cards';

  @override
  String get avatarTemplateChess => 'Chess';

  @override
  String get avatarTemplateChessAlt => 'Chess Alt';

  @override
  String get avatarTemplateDice => 'Dice';

  @override
  String get avatarTemplateDiceAlt => 'Dice Alt';

  @override
  String get avatarTemplateEsports => 'Esports';

  @override
  String get avatarTemplateSword => 'Sword';

  @override
  String get avatarTemplateVideoGames => 'Video Games';

  @override
  String get avatarTemplateVideoGamesAlt => 'Video Games Alt';

  @override
  String get commonDone => 'Done';

  @override
  String get commonRename => 'Rename';

  @override
  String get calendarHour => 'Hour';

  @override
  String get calendarMinute => 'Minute';

  @override
  String get calendarPasteTaskHere => 'Paste Task Here';

  @override
  String get calendarQuickAddTask => 'Quick Add Task';

  @override
  String get calendarSplitTaskAt => 'Split task at';

  @override
  String get calendarAddDayEvent => 'Add day event';

  @override
  String get calendarZoomOut => 'Zoom out (Ctrl/Cmd + -)';

  @override
  String get calendarZoomIn => 'Zoom in (Ctrl/Cmd + +)';

  @override
  String get calendarChecklistItem => 'Checklist item';

  @override
  String get calendarRemoveItem => 'Remove item';

  @override
  String get calendarChecklistAddHint => 'Add an item';

  @override
  String get calendarAddChecklistItem => 'Add checklist item';

  @override
  String get calendarRepeatTimes => 'Repeat times';

  @override
  String get calendarDayEventHint => 'Birthday, holiday, or note';

  @override
  String get calendarOptionalDetails => 'Optional details';

  @override
  String get calendarDates => 'Dates';

  @override
  String get calendarTaskEntryHint => 'What needs doing?';

  @override
  String get calendarDescriptionLabel => 'Description';

  @override
  String get calendarLocationLabel => 'Location';

  @override
  String get calendarSetDeadline => 'Set deadline';

  @override
  String get calendarTaskTitleHint => 'Task title';

  @override
  String get calendarDescriptionOptionalHint => 'Description (optional)';

  @override
  String get calendarLocationOptionalHint => 'Location (optional)';

  @override
  String get calendarCloseTooltip => 'Close';

  @override
  String get calendarBranch => 'Branch';

  @override
  String get calendarPickDifferentTask => 'Pick a different task for this slot';

  @override
  String get calendarSyncRequest => 'Request';

  @override
  String get calendarSyncPush => 'Push';

  @override
  String get calendarImportant => 'Important';

  @override
  String get calendarUrgent => 'Urgent';

  @override
  String get calendarClearSchedule => 'Clear schedule';

  @override
  String get calendarEditTaskTooltip => 'Edit task';

  @override
  String get calendarDeleteTaskTooltip => 'Delete task';

  @override
  String get calendarBackToChats => 'Back to chats';

  @override
  String get calendarBackToLogin => 'Back to login';

  @override
  String get calendarRemindersSection => 'Reminders';

  @override
  String get settingsAutoLoadEmailImages => 'Auto-load email images';

  @override
  String get settingsAutoLoadEmailImagesDescription =>
      'May reveal your IP address to senders';

  @override
  String get settingsAutoDownloadImages => 'Auto-download images';

  @override
  String get settingsAutoDownloadImagesDescription =>
      'Applies when this chat allows automatic downloads.';

  @override
  String get settingsAutoDownloadVideos => 'Auto-download videos';

  @override
  String get settingsAutoDownloadVideosDescription =>
      'Applies when this chat allows automatic downloads.';

  @override
  String get settingsAutoDownloadDocuments => 'Auto-download documents';

  @override
  String get settingsAutoDownloadDocumentsDescription =>
      'Applies when this chat allows automatic downloads.';

  @override
  String get settingsAutoDownloadArchives => 'Auto-download archives';

  @override
  String get settingsAutoDownloadArchivesDescription =>
      'Applies when this chat allows automatic downloads.';

  @override
  String get settingsAutoDownloadScopeAlways => 'Always';

  @override
  String get settingsAutoDownloadScopeTrustedContacts =>
      'Only for trusted contacts.';

  @override
  String get emailEncryptionBetaLabel => 'Email encryption';

  @override
  String get emailEncryptionBetaChip => 'Experimental';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return 'On for $address';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return 'Off for $address';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return 'Off for $address; existing key on this device';
  }

  @override
  String get emailEncryptionBetaEnableAction => 'Turn on';

  @override
  String get emailEncryptionBetaDisableAction => 'Turn off';

  @override
  String get emailEncryptionBetaWarningTitle => 'Email encryption';

  @override
  String get emailEncryptionBetaWarningBody =>
      'Only turn this on if you understand OpenPGP keys. This is a one-way key setup: if this device does not already have an email encryption key, the key you import or create next becomes the local self key for this email account. Treat this as your only chance to import your own private key for this account; after a self key exists, Axichat will use that key and will not offer replacement here. This beta can make email less convenient: encryption is opportunistic, not every outgoing email will be encrypted, and encrypted mail is harder to use across devices. Each device must manually import the same private key, or it may not be able to read encrypted messages. This setting only affects email sends. Regular chat/XMPP sends do not use this OpenPGP email encryption unless you send as email from the send button long-press menu or turn on email sending in that chat\'s settings. If you want the normal email experience, leave this off.';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      'This device already has an OpenPGP email key for this account. Turning this on will use that existing key; Axichat will not offer import or replacement here. You can turn beta off later for future sends, but that will not delete or change the key. This setting only affects email sends. Regular chat/XMPP sends do not use this OpenPGP email encryption unless you send as email from the send button long-press menu or turn on email sending in that chat\'s settings.';

  @override
  String get emailEncryptionBetaChooseActionTitle => 'Choose key setup';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      'This is your only chance to import your own private key for this account. Import an unencrypted ASCII-armored OpenPGP private key now, or create a new key and save the exported archive.';

  @override
  String get emailEncryptionBetaImportAction => 'Import key';

  @override
  String get emailEncryptionBetaCreateAction => 'Create key';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      'Use an unencrypted ASCII-armored OpenPGP private key. Passphrase-protected and binary .gpg keys are unsupported in this beta.';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      'That archive has multiple possible private keys. Export archives need exactly one default private key.';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      'No ASCII-armored OpenPGP private key was found.';

  @override
  String get emailEncryptionBetaImportFailed =>
      'Key import failed. Passphrase-protected keys are unsupported in this beta.';

  @override
  String get emailEncryptionBetaExportFailed => 'Key export failed.';

  @override
  String get emailEncryptionBetaSaveFailed => 'The key archive was not saved.';

  @override
  String get emailEncryptionBetaNoActiveAccount =>
      'Set up email before enabling email encryption beta.';

  @override
  String get emailEncryptionBetaActivationSuccess =>
      'Email encryption beta is on for this device.';

  @override
  String get emailEncryptionBetaDisableSuccess =>
      'Email encryption beta is off for future new sends.';

  @override
  String get emailEncryptionKeyIdentityWarningTitle => 'Confirm key identity';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return 'This private key does not list the active email address. Fingerprint: $fingerprint. Identities: $identities. Continue only if you verified this key belongs to the active account.';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities => 'No identities in key';

  @override
  String get contactEmailEncryptionTitle => 'Email encryption key';

  @override
  String get contactEmailEncryptionActive => 'Active';

  @override
  String get contactEmailEncryptionInactiveBetaOff => 'Saved';

  @override
  String get contactEmailEncryptionNoKey =>
      'Add a contact public key to encrypt future new email when your email encryption beta is on.';

  @override
  String get contactEmailEncryptionNoActiveAccount =>
      'Set up email before adding contact public keys.';

  @override
  String get contactEmailEncryptionAddPublicKey => 'Add public key';

  @override
  String get contactEmailEncryptionReplacePublicKey => 'Replace public key';

  @override
  String get contactEmailEncryptionRemovePublicKey => 'Remove key';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return 'Remove the saved public key for $address? Future new email will use normal Autocrypt behavior.';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return 'Fingerprint: $fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle =>
      'Confirm contact key';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return 'This public key does not list $address. Fingerprint: $fingerprint. Identities: $identities. Continue only if you verified this key belongs to this contact.';
  }

  @override
  String get contactEmailEncryptionImportSuccess => 'Contact public key saved.';

  @override
  String get contactEmailEncryptionRemoveSuccess =>
      'Contact public key removed.';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      'Use one unencrypted ASCII-armored OpenPGP public key file.';

  @override
  String get contactEmailEncryptionImportFailed =>
      'Contact public key import failed.';

  @override
  String get contactEmailEncryptionRemoveFailed =>
      'Contact public key removal failed.';

  @override
  String get emailContactsImportTitle => 'Import contacts';

  @override
  String get historyCorrectAccountAddress =>
      'Correct the address and sign in again. Existing conversations stay with their original account.';

  @override
  String get historyEmailWindow =>
      'Inbox is checked in batches. Sent is checked for the same period.';

  @override
  String get historyImportPaused => 'Import paused.';

  @override
  String get historyChooseSentFolder =>
      'Choose the folder where this account saves sent copies. Axichat checks one folder for sent mail. You can change it later.';

  @override
  String get historyIndexingSent => 'Checking dates in Sent';

  @override
  String get historyImportingSent => 'Importing sent mail';

  @override
  String get historyWindowComplete => 'Finished this history window';

  @override
  String historyInboxCount(int n, int limit) {
    return 'Inbox checked $n of up to $limit';
  }

  @override
  String historySentCount(int n, int total) {
    return 'Sent checked $n of $total';
  }

  @override
  String historySentSince(String date) {
    return 'Sent since $date';
  }

  @override
  String historyAddedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n messages imported',
      one: '1 message imported',
    );
    return '$_temp0';
  }

  @override
  String historyUnplacedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n emails skipped',
      one: '1 email skipped',
    );
    return '$_temp0';
  }

  @override
  String get historyImportTitle => 'Import message history';

  @override
  String get historyImportDescription =>
      'Choose an account and how many older entries to check, starting with the most recent available.';

  @override
  String get historyImportLimit => 'Messages per import';

  @override
  String get historyImportUnavailable => 'Account unavailable';

  @override
  String get historyImportQueued => 'Waiting to start';

  @override
  String get historyImportChecking => 'Checking the server';

  @override
  String get historyImportSaving => 'Saving messages on this device';

  @override
  String get historyImportMore => 'More history is available';

  @override
  String get historyImportEmpty => 'No older entries found';

  @override
  String get historyImportExhausted => 'Reached the beginning of the archive';

  @override
  String get historyImportFailed =>
      'Import interrupted. You can retry from the last saved page.';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return 'Checked $checked of up to $limit · Added $added';
  }

  @override
  String get emailHistoryImportTitle => 'Import email history';

  @override
  String get emailHistoryImportBannerBody =>
      'If this mailbox already has email, import it onto this device. Keep the app open until the import finishes. Large mailboxes can take a while.';

  @override
  String get emailHistoryImportBannerAction => 'Import';

  @override
  String get emailHistoryImportBannerRetry => 'Try again';

  @override
  String get emailHistoryImportBannerDismiss => 'Not now';

  @override
  String get emailHistoryImportCompletedTitle => 'Email history check finished';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat finished checking for older mail and added what was available. If email still seems missing, run it again from $location.';
  }

  @override
  String get emailHistoryImportFailedTitle => 'Email import did not finish';

  @override
  String get emailHistoryImportFailedBody =>
      'Import could not finish. Check your connection, keep the app open, and try again.';

  @override
  String get emailHistoryImportStartedMessage =>
      'Email history import started.';

  @override
  String get emailHistoryImportFailedMessage =>
      'Could not start email history import.';

  @override
  String get emailContactsImportSubtitle =>
      'Gmail, Outlook, Yahoo CSVs, or vCards.';

  @override
  String get emailContactsImportFileAccessError =>
      'Unable to access the selected file.';

  @override
  String get emailContactsImportAction => 'Import';

  @override
  String get emailContactsImportFormatLabel => 'Format';

  @override
  String get emailContactsImportFileLabel => 'File';

  @override
  String get emailContactsImportNoFile => 'No file selected';

  @override
  String get emailContactsImportChooseFile => 'Choose file';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => 'Generic CSV';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts => 'No valid contacts found.';

  @override
  String get emailContactsImportAccountRequired =>
      'Set up email before importing contacts.';

  @override
  String get emailContactsImportEmptyFile => 'The selected file is empty.';

  @override
  String get emailContactsImportReadFailure => 'Couldn\'t read that file.';

  @override
  String get emailContactsImportFileTooLarge =>
      'This file is too large to import.';

  @override
  String get emailContactsImportUnsupportedFile => 'Unsupported file type.';

  @override
  String get emailContactsImportNoContacts => 'No contacts found in that file.';

  @override
  String get emailContactsImportTooManyContacts =>
      'This file contains too many contacts to import.';

  @override
  String get emailContactsImportFailed => 'Import failed.';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return 'Imported $imported contacts. $duplicates duplicates, $invalid invalid, $failed failed.';
  }

  @override
  String get fanOutErrorNoRecipients => 'Select at least one recipient.';

  @override
  String get fanOutErrorResolveFailed => 'Couldn\'t resolve recipients.';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return 'Too many recipients (max $max).';
  }

  @override
  String get fanOutErrorEmptyMessage =>
      'Add a message or attachment before sending.';

  @override
  String get emailForwardingGuideTitle => 'Forward existing email';

  @override
  String get emailForwardingGuideSubtitle =>
      'Forward mail from Gmail, Outlook, or any provider.';

  @override
  String get emailForwardingWelcomeTitle => 'Welcome to Axichat';

  @override
  String get emailForwardingGuideIntro =>
      'Receive forwarded messages at your Axichat address. Forwarding does not synchronize the original mailbox or send as that address.';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle =>
      'Set up email forwarding';

  @override
  String get emailForwardingGuideAddressHint =>
      'Enter this address in your provider\'s forwarding settings.';

  @override
  String get emailForwardingGuideAddressFallback =>
      'Your Axichat address will appear here.';

  @override
  String get emailForwardingGuideLinksTitle =>
      'This must be done in your existing email client. Your provider should have instructions. If you use Gmail or Outlook, here are their guides:';

  @override
  String get emailForwardingGuideLinksSubtitle =>
      'Search your provider\'s help docs, or start here:';

  @override
  String get emailForwardingWelcomeSetupFrom => 'Setup forwarding from:';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      'If you use another provider, their website should have instructions as well.';

  @override
  String get emailForwardingGuideNotificationsTitle => 'Message notifications';

  @override
  String get emailForwardingGuideSettingsHint =>
      'You can do this later in settings.';

  @override
  String get emailForwardingGuideSkipLabel => 'Skip for now';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => 'Choose text to add';

  @override
  String get notificationChannelMessages => 'Messages';

  @override
  String get notificationNewMessageTitle => 'New message';

  @override
  String get notificationNewEmailTitle => 'New email';

  @override
  String get notificationOpenAction => 'Open notification';

  @override
  String get notificationAttachmentLabel => 'Attachment';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return 'Attachment: $filename';
  }

  @override
  String get notificationReactionFallback => 'New reaction';

  @override
  String notificationReactionLabel(String reaction) {
    return 'Reaction: $reaction';
  }

  @override
  String get notificationWebxdcFallback => 'New update';

  @override
  String get notificationBackgroundConnectionDisabledTitle =>
      'Background connection disabled';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android blocked Axichat\'s message service. Re-enable overlay and battery optimization permissions to restore background messaging.';

  @override
  String get calendarReminderDeadlineNow => 'Deadline now';

  @override
  String calendarReminderDueIn(Object duration) {
    return 'Due in $duration';
  }

  @override
  String get calendarReminderStartingNow => 'Starting now';

  @override
  String calendarReminderStartsIn(Object duration) {
    return 'Starts in $duration';
  }

  @override
  String get calendarReminderHappeningToday => 'Happening today';

  @override
  String calendarReminderIn(Object duration) {
    return 'In $duration';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '$count hour',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => 'Export calendar';

  @override
  String get calendarBackupCalendar => 'Back up calendar';

  @override
  String get calendarImportCalendar => 'Import calendar';

  @override
  String get calendarSyncStatusSyncing => 'Syncing...';

  @override
  String get calendarSyncStatusFailed => 'Sync failed';

  @override
  String get calendarSyncStatusSynced => 'Synced';

  @override
  String get calendarSyncStatusIdle => 'Not synced yet';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return 'Split task at $time';
  }

  @override
  String get calendarSplitSelectTime => 'Select split time';

  @override
  String get calendarTaskMarkIncomplete => 'Mark incomplete';

  @override
  String get calendarTaskCompleteAction => 'Complete';

  @override
  String get calendarTaskMarkComplete => 'Mark complete';

  @override
  String get calendarTaskRemoveImportant => 'Remove important flag';

  @override
  String get calendarTaskMarkImportant => 'Mark as important';

  @override
  String get calendarTaskRemoveUrgent => 'Remove urgent flag';

  @override
  String get calendarTaskMarkUrgent => 'Mark as urgent';

  @override
  String get calendarDeselectTask => 'Deselect task';

  @override
  String get calendarAddTaskToSelection => 'Add task to selection';

  @override
  String get calendarSelectTask => 'Select task';

  @override
  String get calendarDeselectAllRepeats => 'Deselect all repeats';

  @override
  String get calendarAddAllRepeats => 'Add all repeats';

  @override
  String get calendarSelectAllRepeats => 'Select all repeats';

  @override
  String get calendarAddToSelection => 'Add to selection';

  @override
  String get calendarSelectAllTasks => 'Select all tasks';

  @override
  String get calendarExitSelectionMode => 'Exit selection mode';

  @override
  String get calendarSplitTask => 'Split task';

  @override
  String get calendarCopyTemplate => 'Copy template';

  @override
  String calendarTaskAddedMessage(Object title) {
    return 'Task \"$title\" added';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tasks added',
      one: '# task added',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return 'Task \"$title\" removed';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tasks removed',
      one: '# task removed',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => 'Task removed';

  @override
  String get calendarDeadlinePlaceholder => 'Set deadline (optional)';

  @override
  String get calendarTaskDescriptionHint => 'Description (optional)';

  @override
  String get calendarTaskLocationHint => 'Location (optional)';

  @override
  String get calendarPickDateLabel => 'Pick date';

  @override
  String get calendarPickTimeLabel => 'Pick time';

  @override
  String get calendarReminderLabel => 'Reminder';

  @override
  String get calendarEditDayEventTitle => 'Edit day event';

  @override
  String get calendarNewDayEventTitle => 'New day event';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonTitle => 'Title';

  @override
  String get calendarShareUnavailable => 'Calendar sharing is unavailable.';

  @override
  String get calendarShareAvailability => 'Share availability';

  @override
  String get calendarShortcutUndo => 'Ctrl/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Ctrl/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip ($shortcut)';
  }

  @override
  String get calendarDragCanceled => 'Drag canceled';

  @override
  String get calendarDensity => 'Calendar density';

  @override
  String get calendarZoomLabelCompact => 'Compact';

  @override
  String get calendarZoomLabelComfort => 'Comfort';

  @override
  String get calendarZoomLabelExpanded => 'Expanded';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '${minutes}m';
  }

  @override
  String get calendarGuestModeNotice => 'Guest mode saves on this device only';

  @override
  String get calendarGuestTryAction => 'Try guest calendar';

  @override
  String get calendarGuestSignUpToSync => 'Sign Up to Sync';

  @override
  String get calendarGuestExportNoData =>
      'No calendar data available to export.';

  @override
  String get calendarGuestExportTitle => 'Export guest calendar';

  @override
  String get calendarGuestExportShareSubject => 'Axichat guest calendar export';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Axichat guest calendar export ($format)';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return 'Failed to export calendar: $error';
  }

  @override
  String get calendarGuestImportTitle => 'Import calendar';

  @override
  String get calendarGuestImportWarningMessage =>
      'Importing will merge data and override matching items in your current calendar. Continue?';

  @override
  String get calendarGuestImportConfirmLabel => 'Import';

  @override
  String get calendarGuestImportFileAccessError =>
      'Unable to access the selected file.';

  @override
  String get calendarGuestImportNoData =>
      'No calendar data detected in the selected file.';

  @override
  String get calendarGuestImportFailed => 'Import failed to apply changes.';

  @override
  String get calendarGuestImportSuccess => 'Imported calendar data.';

  @override
  String get calendarGuestImportNoTasks =>
      'No tasks detected in the selected file.';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tasks',
      one: '# task',
    );
    return 'Imported $_temp0.';
  }

  @override
  String calendarGuestImportError(Object error) {
    return 'Import failed: $error';
  }

  @override
  String get blocklistEmpty => 'Nobody blocked';

  @override
  String get chatMessageSubjectLabel => 'Subject';

  @override
  String get chatMessageRecipientsLabel => 'Recipients';

  @override
  String get chatMessageAlsoSentToLabel => 'Also sent to';

  @override
  String chatMessageFromLabel(Object sender) {
    return 'From $sender';
  }

  @override
  String get chatMessageReactionsLabel => 'Reactions';

  @override
  String get commonClearSelection => 'Clear selection';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '$count selected',
    );
    return '$_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'OMEMO device fingerprint';

  @override
  String get profileFingerprintUnavailable => 'Fingerprint unavailable';

  @override
  String get axiVersionCurrentFeatures => 'Current features:';

  @override
  String get axiVersionCurrentFeaturesList => 'Messaging, presence';

  @override
  String get axiVersionComingNext => 'Coming next:';

  @override
  String get axiVersionComingNextList => 'Groupchat, multimedia';

  @override
  String get commonMoreOptions => 'More options';

  @override
  String get commonAreYouSure => 'Are you sure?';

  @override
  String get commonAll => 'All';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageChineseSimplified => '简体中文';

  @override
  String get languageChineseHongKong => '繁體中文 (香港)';

  @override
  String get languageSystemShort => 'SYS';

  @override
  String get languageEnglishShort => 'EN';

  @override
  String get languageGermanShort => 'DE';

  @override
  String get languageSpanishShort => 'ES';

  @override
  String get languageFrenchShort => 'FR';

  @override
  String get languageChineseSimplifiedShort => 'ZH';

  @override
  String get languageChineseHongKongShort => 'ZH-HK';

  @override
  String get languageSystemFlag => '🌐';

  @override
  String get languageEnglishFlag => '🇺🇸';

  @override
  String get languageGermanFlag => '🇩🇪';

  @override
  String get languageSpanishFlag => '🇪🇸';

  @override
  String get languageFrenchFlag => '🇫🇷';

  @override
  String get languageChineseSimplifiedFlag => '🇨🇳';

  @override
  String get languageChineseHongKongFlag => '🇭🇰';

  @override
  String get transferStageSelecting => 'Choose destination';

  @override
  String get transferStageReading => 'Reading';

  @override
  String get transferStageDecoding => 'Decoding';

  @override
  String get transferStagePreparing => 'Preparing';

  @override
  String get transferStageEncoding => 'Encoding';

  @override
  String get transferStageWriting => 'Writing';

  @override
  String get transferCancelled => 'Cancelled';

  @override
  String get transferSaved => 'Saved';

  @override
  String get transferReplaceTitle => 'Replace existing file?';

  @override
  String transferReplaceMessage(String path) {
    return 'Replacing this file will permanently remove its current contents.\n$path';
  }

  @override
  String get transferReplace => 'Replace';

  @override
  String get transferOpenFolder => 'Open folder';

  @override
  String get transferOpenFailed => 'Couldn’t open the saved file or folder.';

  @override
  String transferOpenInFiles(String filename) {
    return 'Open in the Files app.\n$filename';
  }

  @override
  String get transferFailed => 'Unable to save';

  @override
  String get calendarImportFormatsDescription =>
      'Import .ics calendars or restore an Axichat .json backup.';

  @override
  String get calendarExportIcsDescription => 'Use in other calendar apps.';

  @override
  String get calendarBackupJsonDescription =>
      'Fuller Axichat backup for restoration here.';

  @override
  String get calendarTransferNoDataExport =>
      'No calendar data available to export.';

  @override
  String get calendarTransferExportSubject => 'Axichat calendar export';

  @override
  String calendarTransferExportText(String format) {
    return 'Axichat calendar export ($format)';
  }

  @override
  String get calendarTransferExportReady => 'Export saved.';

  @override
  String calendarTransferExportFailed(String error) {
    return 'Failed to export calendar: $error';
  }

  @override
  String get calendarTransferImportWarning =>
      'Import adds new items and applies saved changes to matching items. Matching items may be updated or removed.';

  @override
  String get calendarTransferImportConfirm => 'Import';

  @override
  String get calendarTransferFileAccessFailed =>
      'Unable to access the selected file.';

  @override
  String get calendarTransferNoDataImport =>
      'No calendar data detected in the selected file.';

  @override
  String get calendarTransferImportFailed => 'Import failed to apply changes.';

  @override
  String get calendarTransferImportSuccess => 'Imported calendar data.';

  @override
  String get calendarTransferNoTasksDetected =>
      'No tasks detected in the selected file.';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Imported $count task$_temp0.';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return 'Import failed: $error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => 'Availability windows';

  @override
  String get calendarAvailabilityWindowsSubtitle =>
      'Define the time ranges you want to share.';

  @override
  String get calendarAvailabilityWindowsLabel => 'Windows';

  @override
  String get calendarAvailabilityNoWindows => 'No windows yet.';

  @override
  String get calendarAvailabilityWindowLabel => 'Window';

  @override
  String get calendarAvailabilitySummaryLabel => 'Summary';

  @override
  String get calendarAvailabilitySummaryHint => 'Optional label';

  @override
  String get calendarAvailabilityNotesLabel => 'Notes';

  @override
  String get calendarAvailabilityNotesHint => 'Optional details';

  @override
  String get calendarAvailabilityAddWindow => 'Add window';

  @override
  String get calendarAvailabilitySaveWindows => 'Save windows';

  @override
  String get calendarAvailabilityEmptyWindowsError =>
      'Add at least one availability window.';

  @override
  String get calendarAvailabilityInvalidRangeError =>
      'Check the window ranges before saving.';

  @override
  String get calendarTaskShareTitle => 'Share task';

  @override
  String get calendarTaskShareSubtitle => 'Send this task to a chat.';

  @override
  String get calendarTaskShareTarget => 'Share with';

  @override
  String get calendarTaskShareMissingChats => 'No chats available.';

  @override
  String get calendarTaskShareMissingRecipient =>
      'Select a chat to share with.';

  @override
  String get calendarTaskShareServiceUnavailable =>
      'Calendar sharing is unavailable.';

  @override
  String get calendarTaskShareSendFailed => 'Failed to share task.';

  @override
  String get calendarTaskShareSuccess => 'Task shared.';

  @override
  String get commonTimeJustNow => 'Just now';

  @override
  String commonTimeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count min$_temp0 ago';
  }

  @override
  String commonTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count hour$_temp0 ago';
  }

  @override
  String commonTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count day$_temp0 ago';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count week$_temp0 ago';
  }

  @override
  String get commonTimeMonthsAgo => 'Months ago';

  @override
  String get connectivityStatusConnected => 'Connected';

  @override
  String get connectivityStatusConnecting => 'Connecting...';

  @override
  String get connectivityStatusNotConnected => 'Not connected.';

  @override
  String get connectivityStatusFailed => 'Failed to connect.';

  @override
  String get commonShare => 'Share';

  @override
  String get commonRecipients => 'Recipients';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => 'owner';

  @override
  String commonDurationMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count min$_temp0';
  }

  @override
  String commonDurationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count hour$_temp0';
  }

  @override
  String commonDurationMinutesShort(int count) {
    return '${count}m';
  }

  @override
  String commonDurationHoursShort(int count) {
    return '${count}h';
  }

  @override
  String commonDateTimeLabel(String date, String time) {
    return '$date · $time';
  }

  @override
  String get calendarAvailabilityShareTitle => 'Share availability';

  @override
  String get calendarAvailabilityShareSubtitle =>
      'Pick a range, edit free/busy, then share.';

  @override
  String get calendarAvailabilityShareChatSubtitle =>
      'Pick a range, edit free/busy, then share in this chat.';

  @override
  String get calendarAvailabilityShareRangeLabel => 'Range';

  @override
  String get calendarAvailabilityShareEditHint =>
      'Tap to split, drag to resize, or toggle free/busy.';

  @override
  String get calendarAvailabilityShareSavePreset => 'Save as preset';

  @override
  String get calendarAvailabilitySharePresetNameTitle => 'Save free/busy sheet';

  @override
  String get calendarAvailabilitySharePresetNameLabel => 'Name';

  @override
  String get calendarAvailabilitySharePresetNameHint => 'Team hours';

  @override
  String get calendarAvailabilitySharePresetNameMissing =>
      'Enter a name to save this sheet.';

  @override
  String get calendarAvailabilityShareInvalidRange =>
      'Select a valid range to share.';

  @override
  String get calendarAvailabilityShareMissingJid =>
      'Calendar sharing is unavailable.';

  @override
  String get calendarAvailabilityShareRecipientsRequired =>
      'Select at least one recipient.';

  @override
  String get calendarAvailabilityShareMissingChats => 'No chats available.';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable =>
      'Availability cannot be sent to Notes.';

  @override
  String get calendarAvailabilityShareSuccess => 'Availability shared.';

  @override
  String get calendarAvailabilityShareFailed => 'Failed to share availability.';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      'This calendar\'s time zone could not be resolved. Nothing was sent.';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime =>
      'Availability can only be shared with absolute dates and times.';

  @override
  String get calendarAvailabilitySharePartialFailure =>
      'Some shares failed to send.';

  @override
  String get calendarAvailabilitySharePresetLabel => 'Recent sheets';

  @override
  String get calendarAvailabilitySharePresetEmpty => 'No recent sheets yet.';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return 'Shared $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty => 'No availability intervals.';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return 'and $count more';
  }

  @override
  String get calendarTaskTitleRequired =>
      'Enter a task title before continuing.';

  @override
  String calendarTaskTitleTooLong(int max) {
    return 'Task title is too long. Please use fewer than $max characters.';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return 'Task titles are limited to $max characters. Shorten this text or move details into the description before saving.';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit characters';
  }

  @override
  String get axiVersionWelcomeTitle => 'Welcome to Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle => 'Calendar sync';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      'Calendar snapshot unavailable. Export your calendar JSON from another device and import it here to restore.';

  @override
  String get calendarSyncWarningArchiveTitle => 'Calendar sync';

  @override
  String get calendarSyncWarningArchiveMessage =>
      'Calendar history sync incomplete. Axichat will retry automatically.';

  @override
  String commonLabelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => 'Requested time';

  @override
  String get calendarAvailabilityShareFallback => 'Shared availability';

  @override
  String get calendarAvailabilityRequestFallback => 'Availability request';

  @override
  String get calendarAvailabilityResponseAcceptedFallback =>
      'Availability accepted';

  @override
  String get calendarAvailabilityResponseDeclinedFallback =>
      'Availability declined';

  @override
  String get calendarFreeBusyFree => 'Free';

  @override
  String get calendarFreeBusyBusy => 'Busy';

  @override
  String get calendarFreeBusyTentative => 'Tentative';

  @override
  String get calendarFreeBusyEditTitle => 'Edit availability';

  @override
  String get calendarFreeBusyEditSubtitle =>
      'Adjust the time range and status.';

  @override
  String get calendarFreeBusyToggleLabel => 'Free/Busy';

  @override
  String get calendarFreeBusySplitLabel => 'Split';

  @override
  String get calendarFreeBusySplitTooltip => 'Split segment';

  @override
  String get calendarFreeBusyMarkFree => 'Mark free';

  @override
  String get calendarFreeBusyMarkBusy => 'Mark busy';

  @override
  String get calendarFreeBusyRangeLabel => 'Range';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday $day';
  }

  @override
  String get calendarFragmentChecklistLabel => 'Checklist';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return 'Checklist: $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return 'Checklist: $summary and $count more';
  }

  @override
  String get calendarFragmentRemindersLabel => 'Reminders';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return 'Start: $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return 'Deadline: $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return 'Reminders: $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => 'Untitled event';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (Day event: $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (Window: $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => 'Critical path';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return 'Critical path: $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total done';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (Critical path: $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (Availability: $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return 'Availability: $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count more';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value%';
  }

  @override
  String get commonStart => 'Start';

  @override
  String get commonEnd => 'End';

  @override
  String get commonSelectStart => 'Select start';

  @override
  String get commonSelectEnd => 'Select end';

  @override
  String get commonTimeLabel => 'Time';

  @override
  String get commonListSeparator => ', ';

  @override
  String get commonClauseSeparator => '; ';

  @override
  String get commonSentenceSeparator => '. ';

  @override
  String get commonSentenceTerminator => '.';

  @override
  String commonListAnd(String head, String tail) {
    return '$head and $tail';
  }

  @override
  String get calendarAlarmsTitle => 'Alarms';

  @override
  String get calendarAlarmsHelper =>
      'Reminders are exported as display alarms.';

  @override
  String get calendarAlarmsEmpty => 'No alarms yet';

  @override
  String get calendarAlarmAddTooltip => 'Add alarm';

  @override
  String get calendarAlarmRemoveTooltip => 'Remove alarm';

  @override
  String calendarAlarmItemLabel(int index) {
    return 'Alarm $index';
  }

  @override
  String get calendarAlarmActionLabel => 'Action';

  @override
  String get calendarAlarmActionDisplay => 'Display';

  @override
  String get calendarAlarmActionAudio => 'Audio';

  @override
  String get calendarAlarmActionEmail => 'Email';

  @override
  String get calendarAlarmActionProcedure => 'Procedure';

  @override
  String get calendarAlarmActionProcedureHelper =>
      'Procedure alarm actions are not imported.';

  @override
  String get calendarAlarmTriggerLabel => 'Trigger';

  @override
  String get calendarAlarmTriggerRelative => 'Relative';

  @override
  String get calendarAlarmTriggerAbsolute => 'Absolute';

  @override
  String get calendarAlarmAbsolutePlaceholder => 'Pick date and time';

  @override
  String get calendarAlarmRelativeToLabel => 'Relative to';

  @override
  String get calendarAlarmRelativeToStart => 'Start';

  @override
  String get calendarAlarmRelativeToEnd => 'End';

  @override
  String get calendarAlarmDirectionLabel => 'Direction';

  @override
  String get calendarAlarmDirectionBefore => 'Before';

  @override
  String get calendarAlarmDirectionAfter => 'After';

  @override
  String get calendarAlarmOffsetLabel => 'Offset';

  @override
  String get calendarAlarmOffsetHint => 'Amount';

  @override
  String get calendarAlarmRepeatLabel => 'Repeat';

  @override
  String get calendarAlarmRepeatCountHint => 'Times';

  @override
  String get calendarAlarmRepeatEveryLabel => 'Every';

  @override
  String get calendarAlarmRecipientsLabel => 'Recipients';

  @override
  String get calendarAlarmRecipientAddressHint => 'Add email';

  @override
  String get calendarAlarmRecipientNameHint => 'Name (optional)';

  @override
  String get calendarAlarmRecipientRemoveTooltip => 'Remove recipient';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => 'Acknowledged';

  @override
  String get calendarAlarmUnitMinutes => 'Minutes';

  @override
  String get calendarAlarmUnitHours => 'Hours';

  @override
  String get calendarAlarmUnitDays => 'Days';

  @override
  String get calendarAlarmUnitWeeks => 'Weeks';

  @override
  String get taskShareTitleFallback => 'Untitled task';

  @override
  String taskShareTitleLabel(String title) {
    return 'Task \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return 'Task \"$title\" ($qualifiers)';
  }

  @override
  String get taskShareQualifierDone => 'done';

  @override
  String get taskSharePriorityImportant => 'important';

  @override
  String get taskSharePriorityUrgent => 'urgent';

  @override
  String get taskSharePriorityCritical => 'critical';

  @override
  String taskShareLocationClause(String location) {
    return ' at $location';
  }

  @override
  String get taskShareScheduleNoTime => ' with no set time';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' on $date from $startTime to $endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' from $startDateTime to $endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' on $date at $time for $duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' on $date at $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' ending $dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' every other day';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: 'day',
    );
    return ' every $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weekdays',
      one: 'weekday',
    );
    return ' every $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: 'week',
    );
    return ' every $_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: 'month',
    );
    return ' every $_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' every other year';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: 'year',
    );
    return ' every $_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' on $days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' until $date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' for $count occurrences';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return ', due by $dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' Notes: $notes.';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' Changes: $changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return 'move to $dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return 'for $duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return 'end at $dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return 'priority $priority';
  }

  @override
  String get taskShareOverrideCancelled => 'cancelled';

  @override
  String get taskShareOverrideDone => 'done';

  @override
  String taskShareOverrideRenameTo(String title) {
    return 'rename to \"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return 'notes \"$notes\"';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return 'location \"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => 'no changes';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return 'On $dateTime: $actions';
  }

  @override
  String get calendarTaskCopiedToClipboard => 'Task copied to clipboard';

  @override
  String get calendarTaskSplitRequiresSchedule =>
      'Task must be scheduled to use split.';

  @override
  String get calendarTaskSplitTooShort => 'Task is too short to split.';

  @override
  String get calendarTaskSplitUnable => 'Unable to split task at that time.';

  @override
  String get calendarDayEventsLabel => 'Day events';

  @override
  String get calendarCompletedLabel => 'Completed';

  @override
  String get calendarDeadlineDueToday => 'Due today';

  @override
  String get calendarDeadlineDueTomorrow => 'Due tomorrow';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_tasks';

  @override
  String get chatTaskViewTitle => 'Task details';

  @override
  String get chatTaskViewSubtitle => 'Calendar attachment.';

  @override
  String get chatTaskViewPreviewLabel => 'Preview';

  @override
  String get chatTaskViewActionsLabel => 'Task actions';

  @override
  String get chatTaskViewCopyLabel => 'Copy to calendar';

  @override
  String get chatTaskCopyTitle => 'Copy task';

  @override
  String get chatTaskCopySubtitle =>
      'Choose which calendars should receive it.';

  @override
  String get chatTaskCopyPreviewLabel => 'Preview';

  @override
  String get chatTaskCopyCalendarsLabel => 'Calendars';

  @override
  String get chatTaskCopyPersonalLabel => 'Add to personal calendar';

  @override
  String get chatTaskCopyChatLabel => 'Add to chat calendar';

  @override
  String get chatTaskCopyConfirmLabel => 'Copy';

  @override
  String get chatTaskCopyMissingSelectionMessage =>
      'Select at least one calendar.';

  @override
  String get chatCriticalPathCopyTitle => 'Copy critical path';

  @override
  String get chatCriticalPathCopySubtitle =>
      'Choose which calendars should receive it.';

  @override
  String get chatCriticalPathCopyPreviewLabel => 'Preview';

  @override
  String get chatCriticalPathCopyCalendarsLabel => 'Calendars';

  @override
  String get chatCriticalPathCopyPersonalLabel => 'Add to personal calendar';

  @override
  String get chatCriticalPathCopyChatLabel => 'Add to chat calendar';

  @override
  String get chatCriticalPathCopyConfirmLabel => 'Copy';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage =>
      'Select at least one calendar.';

  @override
  String get chatCriticalPathCopyUnavailableMessage =>
      'Calendar is unavailable.';

  @override
  String get chatCriticalPathCopySuccessMessage => 'Critical path copied.';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => 'Messages shown';

  @override
  String get chatFilterDirectOnlyLabel => 'Direct only';

  @override
  String get chatFilterAllLabel => 'All';

  @override
  String get calendarFragmentTaskLabel => 'Task';

  @override
  String get calendarFragmentDayEventLabel => 'Day event';

  @override
  String get calendarFragmentFreeBusyLabel => 'Free/busy';

  @override
  String get calendarFragmentAvailabilityLabel => 'Availability';

  @override
  String get calendarFragmentScheduledLabel => 'Scheduled';

  @override
  String get calendarFragmentDueLabel => 'Due';

  @override
  String get calendarFragmentUntitledLabel => 'Untitled';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'and $count more',
      one: 'and 1 more',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => ': ';

  @override
  String get commonUnknownLabel => 'Unknown';

  @override
  String get commonYesLabel => 'Yes';

  @override
  String get commonNoLabel => 'No';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => 'Sender address';

  @override
  String get chatMessageEncrypted => 'Encrypted message';

  @override
  String get chatMessageUnencrypted => 'Unencrypted message';

  @override
  String get chatMessageDetailsMetadataLabel => 'Message metadata';

  @override
  String get chatMessageDetailsHeadersLabel => 'Raw headers';

  @override
  String get chatMessageDetailsHeadersActionLabel => 'View headers';

  @override
  String get chatMessageDetailsHeadersNote =>
      'Headers are loaded from the original RFC822 message.';

  @override
  String get chatMessageDetailsHeadersLoadingLabel => 'Loading headers...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel =>
      'Headers unavailable.';

  @override
  String get chatMessageDetailsDebugDumpLabel => 'Delta debug dump';

  @override
  String get chatMessageDetailsDebugDumpActionLabel => 'View debug dump';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      'Shows Axichat-stored fields and Delta\'s parsed message payload. This is not the full raw MIME source.';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel => 'Loading debug dump...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel =>
      'Debug dump unavailable.';

  @override
  String get chatMessageDetailsStanzaIdLabel => 'Stanza ID';

  @override
  String get chatMessageDetailsOriginIdLabel => 'Origin ID';

  @override
  String get chatMessageDetailsOccupantIdLabel => 'Occupant ID';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'Delta account ID';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'Delta message ID';

  @override
  String get chatMessageDetailsLocalIdLabel => 'Local message ID';

  @override
  String get chatCalendarFragmentShareDeniedMessage =>
      'Calendar cards are disabled for your role in this room.';

  @override
  String get chatAvailabilityRequestAccountMissingMessage =>
      'Availability requests are unavailable right now.';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage =>
      'Availability is unavailable for email chats.';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage =>
      'Availability request time is invalid.';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage =>
      'Calendar is unavailable.';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      'Chat calendar is unavailable.';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => 'Requested time';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => 'CC';

  @override
  String get chatEmailDeliveryInfoLabel => 'Email delivery';

  @override
  String get chatInviteRoomFallbackLabel => 'group chat';

  @override
  String get chatInviteBodyLabel => 'You have been invited to a group chat';

  @override
  String get chatInviteRevokedLabel => 'Invite revoked';

  @override
  String get chatInviteAcceptedLabel => 'Invite accepted';

  @override
  String chatInviteActionLabel(String roomName) {
    return 'Join \'$roomName\'';
  }

  @override
  String get chatInviteActionFallbackLabel => 'Join';

  @override
  String get chatInviteConfirmTitle => 'Accept invite?';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return 'Join \'$roomName\'?';
  }

  @override
  String get chatInviteConfirmLabel => 'Accept';

  @override
  String get chatChooseTextToAddHint =>
      'Select a portion of the message to send to the calendar or edit it first.';

  @override
  String get chatAttachmentAutoDownloadLabel =>
      'Automatically download attachments';

  @override
  String get chatAttachmentAutoDownloadHintOn =>
      'Attachments in this chat will download automatically.';

  @override
  String get chatAttachmentAutoDownloadHintOff =>
      'Attachments are blocked until you approve them.';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 $filename ($size)';
  }

  @override
  String get chatAttachmentFallbackLabel => 'Attachment';

  @override
  String get commonFileSizeUnitBytes => 'B';

  @override
  String get commonFileSizeUnitKilobytes => 'KB';

  @override
  String get commonFileSizeUnitMegabytes => 'MB';

  @override
  String get commonFileSizeUnitGigabytes => 'GB';

  @override
  String get commonFileSizeUnitTerabytes => 'TB';

  @override
  String get chatAttachmentTooLargeMessageDefault =>
      'Attachment exceeds the server limit.';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return 'Attachment exceeds the server limit ($limit).';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label: \"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => 'New';

  @override
  String get chatEmailEncryptionStatusLabel =>
      'Emails are end-to-end encrypted.';

  @override
  String get messageErrorServiceUnavailableTooltip =>
      'The service reported a temporary issue.';

  @override
  String get messageErrorServiceUnavailable => 'Service unavailable';

  @override
  String get messageErrorServerNotFound => 'Server not found';

  @override
  String get messageErrorServerTimeout => 'Server timed out';

  @override
  String get messageErrorUnknown => 'Unknown error';

  @override
  String get messageErrorNotEncryptedForDevice =>
      'Not encrypted for this device';

  @override
  String get messageErrorMalformedKey => 'Malformed encryption key';

  @override
  String get messageErrorUnknownSignedPrekey => 'Unknown signed prekey';

  @override
  String get messageErrorNoDeviceSession => 'No device session';

  @override
  String get messageErrorSkippingTooManyKeys => 'Too many keys skipped';

  @override
  String get messageErrorInvalidHmac => 'Invalid HMAC';

  @override
  String get messageErrorMalformedCiphertext => 'Malformed ciphertext';

  @override
  String get messageErrorNoKeyMaterial => 'Missing key material';

  @override
  String get messageErrorNoDecryptionKey => 'Missing decryption key';

  @override
  String get messageErrorInvalidKex => 'Invalid key exchange';

  @override
  String get messageErrorUnknownOmemo => 'Unknown OMEMO error';

  @override
  String get messageErrorInvalidAffixElements => 'Invalid affix elements';

  @override
  String get messageErrorEmptyDeviceList => 'Empty device list';

  @override
  String get messageErrorOmemoUnsupported => 'OMEMO not supported';

  @override
  String get messageErrorEncryptionFailure => 'Encryption failed';

  @override
  String get messageErrorInvalidEnvelope => 'Invalid envelope';

  @override
  String get messageErrorFileDownloadFailure => 'File download failed';

  @override
  String get messageErrorFileUploadFailure => 'File upload failed';

  @override
  String get messageErrorFileDecryptionFailure => 'File decryption failed';

  @override
  String get messageErrorFileEncryptionFailure => 'File encryption failed';

  @override
  String get messageErrorPlaintextFileInOmemo =>
      'Plaintext file in OMEMO message';

  @override
  String get chatEmailDeliveryFailed => 'Email failed';

  @override
  String get chatXmppDeliveryFailed => 'XMPP failed';

  @override
  String get chatDeliveryKnownXmpp =>
      'This contact uses XMPP. Try sending that way.';

  @override
  String get chatDeliveryTryXmpp =>
      'If this contact uses XMPP, try sending that way.';

  @override
  String get chatDeliveryKnownEmail =>
      'This contact uses email. Try sending that way.';

  @override
  String get chatDeliveryTryEmail =>
      'If this contact accepts email at this address, try sending an email.';

  @override
  String get messageErrorEmailSendFailure => 'Email send failed';

  @override
  String get messageErrorEmailAttachmentTooLarge =>
      'Email attachment too large';

  @override
  String get messageErrorEmailRecipientRejected => 'Email recipient rejected';

  @override
  String get messageErrorEmailAuthenticationFailed =>
      'Email authentication failed';

  @override
  String get messageErrorEmailBounced => 'Email bounced';

  @override
  String get messageErrorEmailThrottled => 'Email throttled';

  @override
  String get messageErrorNotDelivered => 'Not delivered';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat could not publish this device\'s encryption keys. Reconnect and try again.';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      'No usable encryption devices are published for this recipient. They may need to open an OMEMO-capable client.';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      'The recipient\'s encryption keys could not be retrieved. Try again shortly.';

  @override
  String get messageErrorOmemoUntrustedDevice =>
      'The recipient has an untrusted encryption device.';

  @override
  String get messageErrorOmemoCompromisedDevice =>
      'The recipient has a device marked as compromised.';

  @override
  String get chatEmailResendFailedDetails => 'Unable to resend the email.';

  @override
  String get authEnableXmppOrSmtp => 'Enable XMPP or SMTP to continue.';

  @override
  String get authUsernamePasswordMismatch =>
      'Enter both your username and password.';

  @override
  String get authStoredCredentialsOutdated =>
      'Stored credentials are outdated. Please log in manually.';

  @override
  String get authMissingDatabaseSecrets =>
      'Local database secrets are missing for this account. Axichat cannot open your existing chats. Restore the original install or reset local data to continue.';

  @override
  String get authInvalidCredentials => 'Incorrect username or password';

  @override
  String get authGenericError => 'Error. Please try again later.';

  @override
  String get authConnectionUnavailable =>
      'Unable to connect. Check your internet connection and try again.';

  @override
  String get authStorageLocked =>
      'Storage is locked by another Axichat instance. Close other windows or processes and try again.';

  @override
  String get authCredentialStorageUnavailable =>
      'Secure credential storage is unavailable. Relaunch Axichat to try again.';

  @override
  String get authLoginCredentialsStorageFailed =>
      'This device failed to store login credentials. Next time you open the app, you may have to sign in again.';

  @override
  String get authEmailServerUnreachable =>
      'Unable to reach the email server. Please try again.';

  @override
  String get authEmailSetupFailed => 'Email setup failed. Please try again.';

  @override
  String get authEmailPasswordMissing =>
      'Stored email password missing. Please log in manually.';

  @override
  String get authEmailAuthFailed =>
      'Email authentication failed. Please log in again.';

  @override
  String get signupContactAdmin =>
      'Something went wrong during registration. Please contact your server administrator.';

  @override
  String get signupFailedTryAgain => 'Failed to register, try again later.';

  @override
  String get authPasswordMismatch => 'New passwords do not match.';

  @override
  String get authPasswordChangeEmailNotReady =>
      'Connect email before changing your password.';

  @override
  String get authPasswordChangeDisabled =>
      'Password changes are disabled for this account.';

  @override
  String get authPasswordChangeRejected =>
      'Current password is incorrect, or the new password does not meet server requirements.';

  @override
  String get authPasswordChangeFailed =>
      'Unable to change password. Please try again later.';

  @override
  String get authPasswordChangeSuccess => 'Password changed successfully.';

  @override
  String get authPasswordChangeReconnectPending =>
      'Password changed. Email is reconnecting in the background.';

  @override
  String get authPasswordIncorrect => 'Incorrect password. Please try again.';

  @override
  String get authDeviceOnlyPasswordUnavailable =>
      'Device-managed password is unavailable on this device. Account recovery is not possible.';

  @override
  String get authAccountNotFound => 'Account not found.';

  @override
  String get authAccountAlreadyExists => 'Account already exists.';

  @override
  String get authAccountDeletionDisabled =>
      'Account deletion is disabled for this account.';

  @override
  String get authSelfHostedAccountDeletionNotice =>
      'To delete this self-hosted account, contact your server administrator.';

  @override
  String get authAccountDeletionFailed =>
      'Unable to delete account. Please try again later.';

  @override
  String get authDemoModeFailed =>
      'Failed to start demo mode. Please try again.';

  @override
  String authLoginBackoff(Object seconds) {
    return 'Too many attempts. Wait $seconds seconds before trying again.';
  }

  @override
  String get signupAvatarCropTitle => 'Crop & focus';

  @override
  String get signupAvatarCropHint =>
      'Only the area inside the circle will appear in the final avatar.';

  @override
  String get xmppOperationPubSubBookmarksStart => 'Syncing bookmarks...';

  @override
  String get xmppOperationPubSubBookmarksSuccess => 'Bookmarks synced';

  @override
  String get xmppOperationPubSubBookmarksFailure => 'Bookmarks sync failed';

  @override
  String get xmppOperationPubSubConversationsStart => 'Syncing chats list...';

  @override
  String get xmppOperationPubSubConversationsSuccess => 'Chats list synced';

  @override
  String get xmppOperationPubSubConversationsFailure =>
      'Chats list sync failed';

  @override
  String get xmppOperationPubSubDraftsStart => 'Syncing drafts...';

  @override
  String get xmppOperationPubSubDraftsSuccess => 'Drafts synced';

  @override
  String get xmppOperationPubSubDraftsFailure => 'Drafts sync failed';

  @override
  String get xmppOperationDraftSaveStart => 'Saving draft...';

  @override
  String get xmppOperationDraftSaveSuccess => 'Draft saved';

  @override
  String get xmppOperationDraftSaveFailure => 'Draft save failed';

  @override
  String get xmppOperationPubSubSpamStart => 'Syncing spam list...';

  @override
  String get xmppOperationPubSubSpamSuccess => 'Spam list synced';

  @override
  String get xmppOperationPubSubSpamFailure => 'Spam list sync failed';

  @override
  String get xmppOperationPubSubEmailBlocklistStart =>
      'Syncing email blocklist...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess =>
      'Email blocklist synced';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure =>
      'Email blocklist sync failed';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart => 'Syncing calendar...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess => 'Calendar synced';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure =>
      'Calendar sync failed';

  @override
  String get xmppOperationPubSubAvatarMetadataStart =>
      'Syncing avatar details...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess =>
      'Avatar details synced';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure =>
      'Avatar details sync failed';

  @override
  String get xmppOperationPubSubFetchStart => 'Syncing account updates...';

  @override
  String get xmppOperationPubSubFetchSuccess => 'Account updates synced';

  @override
  String get xmppOperationPubSubFetchFailure => 'Account updates sync failed';

  @override
  String get xmppOperationMamLoginStart => 'Syncing messages...';

  @override
  String get xmppOperationMamLoginSuccess => 'Messages synced';

  @override
  String get xmppOperationMamLoginFailure => 'Message sync failed';

  @override
  String get xmppOperationMamGlobalStart => 'Syncing full history...';

  @override
  String get xmppOperationMamGlobalSuccess => 'History synced';

  @override
  String get xmppOperationMamGlobalFailure => 'History sync failed';

  @override
  String get xmppOperationMamMucStart => 'Syncing room history...';

  @override
  String get xmppOperationMamMucSuccess => 'Room history synced';

  @override
  String get xmppOperationMamMucFailure => 'Room history sync failed';

  @override
  String get xmppOperationMamFetchStart => 'Fetching archived messages...';

  @override
  String get xmppOperationMamFetchSuccess => 'Archive fetched';

  @override
  String get xmppOperationMamFetchFailure => 'Archive fetch failed';

  @override
  String get xmppOperationMucCreateStart => 'Creating room...';

  @override
  String get xmppOperationMucCreateSuccess => 'Room created';

  @override
  String get xmppOperationMucCreateFailure => 'Room creation failed';

  @override
  String get xmppOperationMucJoinStart => 'Joining room...';

  @override
  String get xmppOperationMucJoinSuccess => 'Room joined';

  @override
  String get xmppOperationMucJoinFailure => 'Room join failed';

  @override
  String get xmppOperationMucAvatarUpdateStart => 'Updating room avatar...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess => 'Room avatar updated';

  @override
  String get xmppOperationMucAvatarUpdateFailure => 'Room avatar update failed';

  @override
  String get xmppOperationSelfAvatarPublishStart => 'Publishing avatar...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => 'Avatar published';

  @override
  String get xmppOperationSelfAvatarPublishFailure => 'Avatar publish failed';

  @override
  String get xmppOperationOmemoInitializationStart => 'Preparing encryption...';

  @override
  String get xmppOperationOmemoInitializationSuccess => 'Encryption ready';

  @override
  String get xmppOperationOmemoInitializationFailure =>
      'Encryption setup failed';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart =>
      'Updating encryption device...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess =>
      'Encryption device updated';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure =>
      'Encryption device update failed';

  @override
  String get xmppOperationOmemoDeviceRefreshStart =>
      'Refreshing encryption devices...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess =>
      'Encryption devices refreshed';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure =>
      'Encryption device refresh failed';

  @override
  String get xmppOperationOmemoSessionStart => 'Preparing secure session...';

  @override
  String get xmppOperationOmemoSessionSuccess => 'Secure session ready';

  @override
  String get xmppOperationOmemoSessionFailure => 'Secure session setup failed';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label ($succeeded/$total)';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart =>
      'Rotating encryption pre-keys...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess =>
      'Encryption pre-keys rotated';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure =>
      'Encryption pre-key rotation failed';

  @override
  String get chatCapabilityReadReceipts => 'Read receipts';

  @override
  String get chatCapabilityTypingIndicators => 'Typing indicators';

  @override
  String get chatCapabilityMessageHistory => 'Message history';

  @override
  String get chatCapabilityGroupChat => 'Group chat';

  @override
  String get chatSettingsCapabilitiesTitle => 'Capabilities';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return 'Last checked: $timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => 'No features reported';

  @override
  String get commonChange => 'Change';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get authForgotUsernameOrPassword => 'Forgot username or password?';

  @override
  String get authAccountRepairRequired =>
      'Account repair is required. Contact support or your server administrator.';

  @override
  String get authIdempotencyConflict =>
      'This request no longer matches the previous attempt. Check the form and try again.';

  @override
  String get authRateLimited => 'Too many attempts. Try again later.';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat is currently under the radar, so axi.im accounts can\'t be created in the app.';

  @override
  String get recoveryTitle => 'Account recovery';

  @override
  String get recoverySettingsTitle => 'Account recovery';

  @override
  String get recoverySettingsDescription =>
      'Review or change the recovery methods for this axi.im account.';

  @override
  String get recoverySettingsPasswordDescription =>
      'Enter your password to manage account recovery.';

  @override
  String get recoveryWelcomeTitle => 'Set up account recovery';

  @override
  String get recoveryWelcomeDescription =>
      'Add a recovery email or authenticator app for password resets.';

  @override
  String get recoveryAddEmailAction => 'Add recovery email';

  @override
  String get recoveryAddTotpAction => 'Add authenticator app';

  @override
  String get recoverySkipForNow => 'Skip for now';

  @override
  String get recoveryChooseMethod => 'Choose recovery method';

  @override
  String get recoveryEmailCodeAction => 'Email code';

  @override
  String get recoveryAuthenticatorCodeAction => 'Authenticator code';

  @override
  String get recoveryUsernamePlaceholder => 'Username or axi.im address';

  @override
  String get recoveryAxiAccountRequired => 'Enter an axi.im account.';

  @override
  String get recoveryEmailPlaceholder => 'Recovery email';

  @override
  String get recoveryEmailRequired => 'Enter a recovery email.';

  @override
  String recoveryCodeLabel(int length) {
    return '$length-digit code';
  }

  @override
  String get recoveryCodeRequired => 'Enter the code.';

  @override
  String get recoveryCodeIncomplete => 'Enter the 6-digit code.';

  @override
  String get recoveryNeutralEmailSent =>
      'If the account and recovery email match, a code was sent. Check your inbox and spam folder.';

  @override
  String get recoveryAuthenticatorCodeHint =>
      'Enter the code from your authenticator app.';

  @override
  String get recoveryNewPasswordHint =>
      'Choose a new password for this account.';

  @override
  String get recoveryPasswordResetComplete =>
      'Password reset complete. You can log in with the new password.';

  @override
  String get recoveryRestartRequired =>
      'Restart account recovery and try again.';

  @override
  String get recoveryInvalidCode => 'The code is not valid.';

  @override
  String get recoveryChallengeExpired =>
      'That code expired. Restart this step.';

  @override
  String get recoveryChallengeFailed =>
      'Too many incorrect codes. Restart this step.';

  @override
  String get recoveryNotConfigured =>
      'Account recovery is not configured for this account.';

  @override
  String get recoveryGenericError => 'Account recovery failed. Try again.';

  @override
  String get recoveryEmailTitle => 'Recovery email';

  @override
  String get recoveryTotpTitle => 'Authenticator app';

  @override
  String get recoveryEnabled => 'Enabled';

  @override
  String get recoveryNotSet => 'Not set';

  @override
  String get recoveryEmailSetupCodeHint =>
      'Enter the code sent to your recovery email. If you don’t see the email, check your spam folder.';

  @override
  String get recoveryTotpSetupHint =>
      'Add this secret to your authenticator app, then enter the 6-digit code.';

  @override
  String get recoveryTotpSetupStartHint =>
      'Generate an authenticator secret for this account, then enter the 6-digit code from your app.';

  @override
  String get recoveryCreateNewTotpAction => 'Create new';

  @override
  String get recoveryRemoveEmailTitle => 'Remove recovery email';

  @override
  String get recoveryRemoveTotpTitle => 'Remove authenticator app';

  @override
  String get recoveryRemoveConfirmMessage => 'Remove this recovery method?';

  @override
  String get calendarSyncedReminderNoticeTitle => 'Reminder alerts disabled';

  @override
  String get calendarSyncedReminderNoticeMessage =>
      'Allow notifications to receive reminders.';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      'Allow “Alarms & reminders” for alerts when Axichat is closed.';

  @override
  String get calendarSyncedReminderEnableAction => 'Enable';

  @override
  String get calendarReminderLimitedTitle => 'Reminder alerts limited';

  @override
  String get calendarReminderCapacityMessage =>
      'Some alerts don’t fit on this device. Open Axichat regularly to schedule more as space becomes available.';

  @override
  String get calendarReminderAppOnlyMessage =>
      'Keep Axichat running to receive reminders on this device.';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      'Some alerts are waiting for space. Keep Axichat running to receive reminders and schedule the next ones.';

  @override
  String get calendarReminderUnavailableMessage =>
      'This device couldn’t schedule some reminders. Reopen Axichat to try again.';

  @override
  String get calendarReminderBeforeStartLabel => 'Before start';

  @override
  String get calendarReminderBeforeDeadlineLabel => 'Before deadline';

  @override
  String get calendarReminderAtStartLabel => 'At start';

  @override
  String get calendarReminderAtDeadlineLabel => 'At deadline';

  @override
  String get calendarReminderAdvancedAlarms => 'Advanced alarms';

  @override
  String get calendarReminderAdvancedAlarmsActive => 'Active';

  @override
  String get calendarReminderAdvancedAlarmsApplied => 'Advanced alarms applied';

  @override
  String get calendarReminderNotificationsRequiredTitle =>
      'Reminders need notifications';

  @override
  String get calendarReminderNotificationsRequiredMessage =>
      'Turn on notifications to add reminders on this device.';

  @override
  String get calendarReminderOpenSettings => 'Open Settings';

  @override
  String get calendarReminderMixedLabel => 'Mixed';

  @override
  String get calendarLinkGeoSectionTitle => 'Link & geo';

  @override
  String get calendarLinkHint => 'Link';

  @override
  String get calendarLatitudeHint => 'Latitude';

  @override
  String get calendarLongitudeHint => 'Longitude';

  @override
  String get calendarAvailabilityCardShareLabel => 'Availability';

  @override
  String get calendarAvailabilityCardShareSubtitle => 'Tap to view free/busy.';

  @override
  String get calendarAvailabilityViewerSourceLabel => 'Compare with';

  @override
  String get calendarAvailabilityViewerPersonalLabel => 'Personal calendar';

  @override
  String get calendarAvailabilityViewerChatLabel => 'Chat calendar';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return 'Chat calendar: $label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint =>
      'Tap mutual time to request.';

  @override
  String get calendarAvailabilityViewerTitleFallback => 'Free/busy';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return 'Free/busy for $owner';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return 'Busy: $owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => 'Mutual';

  @override
  String commonDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '$count week',
    );
    return '$_temp0';
  }

  @override
  String commonDurationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String get calendarCategoriesSectionTitle => 'Categories';

  @override
  String get calendarCategoriesHint => 'Add category';

  @override
  String get calendarAttachmentsTitle => 'Attachments';

  @override
  String get calendarChecklistTitle => 'Checklist';

  @override
  String get calendarParticipantRoleChair => 'Chair';

  @override
  String get calendarParticipantRoleRequired => 'Required';

  @override
  String get calendarParticipantRoleOptional => 'Optional';

  @override
  String get calendarParticipantRoleNonParticipant => 'Non-participant';

  @override
  String get calendarParticipantStatusNeedsAction => 'Needs action';

  @override
  String get calendarParticipantStatusAccepted => 'Accepted';

  @override
  String get calendarParticipantStatusDeclined => 'Declined';

  @override
  String get calendarParticipantStatusTentative => 'Tentative';

  @override
  String get calendarParticipantStatusDelegated => 'Delegated';

  @override
  String get calendarParticipantStatusCompleted => 'Completed';

  @override
  String get calendarParticipantStatusInProcess => 'In process';

  @override
  String get calendarInvitationStatusTitle => 'Invitation status';

  @override
  String get calendarInvitationMethodLabel => 'Method';

  @override
  String get calendarInvitationSequenceLabel => 'Sequence';

  @override
  String get calendarInvitationRequestStatusLabel => 'Request status';

  @override
  String get meetingRequestsTitle => 'Meeting requests';

  @override
  String get meetingRequestsEmpty => 'No meeting requests';

  @override
  String get meetingsTitle => 'Meetings';

  @override
  String get meetingsEmpty => 'No meetings yet';

  @override
  String get meetingsNewAction => 'New meeting';

  @override
  String get meetingsRequestsTab => 'Requests';

  @override
  String get meetingsUpcomingTab => 'Upcoming';

  @override
  String get meetingsHistoryTab => 'History';

  @override
  String get meetingsUpcomingEmpty => 'No upcoming meetings';

  @override
  String get meetingsHistoryEmpty => 'No meeting history';

  @override
  String get meetingBasicsLabel => 'Basics';

  @override
  String get meetingGuestsLabel => 'Guests';

  @override
  String get meetingAccountRequired => 'Choose an email account.';

  @override
  String get meetingGuestsRequired => 'Add at least one guest.';

  @override
  String get meetingTimeZoneInvalid => 'Enter a valid time zone.';

  @override
  String get meetingDateRangeInvalid => 'End must be after start.';

  @override
  String get meetingRemovedRecipientsHelp =>
      'These guests will receive a cancellation when you send this update.';

  @override
  String get meetingPeopleLabel => 'People';

  @override
  String get meetingGuestRoleRequired =>
      'Choose Required or Optional for each guest under Guest roles.';

  @override
  String get meetingGuestRolesLabel => 'Guest roles';

  @override
  String get meetingGuestAddressHint => 'Add any email address';

  @override
  String get meetingRequestResponsesLabel => 'Ask guests to respond';

  @override
  String get meetingTitleHint => 'Meeting title';

  @override
  String get meetingUntitledTitle => 'Untitled meeting';

  @override
  String get meetingAccountUnavailable =>
      'This meeting’s email account is unavailable.';

  @override
  String get meetingAllDayLabel => 'All day';

  @override
  String get calendarTimeZoneSetting => 'Calendar time zone';

  @override
  String get calendarUseDeviceTimeZone => 'Use device time zone';

  @override
  String get calendarTimeZoneInvalidSlot =>
      'This time does not exist in the selected time zone.';

  @override
  String get meetingTimeZoneLabel => 'Time zone';

  @override
  String get meetingTimeZoneSearchHint => 'Search city or time zone';

  @override
  String get meetingLocationMissing => 'No location added';

  @override
  String get meetingOpenLink => 'Open meeting link';

  @override
  String get meetingLocationFieldLabel => 'Location';

  @override
  String get meetingUrlFieldLabel => 'Meeting link';

  @override
  String get meetingDescriptionFieldLabel => 'Description';

  @override
  String get meetingTypeTask => 'Task';

  @override
  String get meetingTypeMeeting => 'Meeting';

  @override
  String get meetingConvertAction => 'Create meeting from this item';

  @override
  String get meetingScheduleAgain => 'Schedule again';

  @override
  String get meetingScheduleAgainInvalid =>
      'That time is unavailable on this date. Choose another date.';

  @override
  String get meetingEditAction => 'Edit meeting';

  @override
  String get meetingRelayWarning =>
      'The email was relayed by a different sender. The RSVP identity came from the calendar reply.';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return 'Meeting actions for $mailbox are unavailable on this device.';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address accepted';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address may attend';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address declined';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return 'Organizer: $address';
  }

  @override
  String meetingLocationLabel(String location) {
    return 'Location: $location';
  }

  @override
  String get meetingAcceptAction => 'Accept';

  @override
  String get meetingRespondAction => 'Send response';

  @override
  String get meetingTentativeAction => 'Tentative';

  @override
  String get meetingDeclineAction => 'Decline';

  @override
  String get meetingStatusDraft => 'Draft';

  @override
  String get meetingStatusScheduled => 'Scheduled';

  @override
  String get meetingStatusPast => 'Past';

  @override
  String get meetingStatusNeedsAction => 'Needs response';

  @override
  String get meetingStatusAccepted => 'Accepted';

  @override
  String get meetingStatusTentative => 'Tentative';

  @override
  String get meetingStatusDeclined => 'Declined';

  @override
  String get meetingStatusCancelled => 'Cancelled';

  @override
  String get meetingStatusInvalid => 'Invalid invitation';

  @override
  String meetingResponseSubject(String title) {
    return 'Re: $title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return 'Accepted: $title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return 'Tentatively accepted: $title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return 'Declined: $title';
  }

  @override
  String get meetingSendFailed =>
      'Some meeting emails could not be sent. Check the recipients and try again.';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return 'The meeting email subject must be $max $unit or less. Shorten the meeting title and try again.';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return 'The meeting invitation is too large (maximum $max $unit). Shorten its details and try again.';
  }

  @override
  String get meetingInvitationUnsupported =>
      'This invitation cannot be processed safely.';

  @override
  String get meetingUnavailable => 'This meeting is no longer available.';

  @override
  String get meetingViewOriginalEmail => 'View original email';

  @override
  String get meetingOriginalEmailTitle => 'Original email';

  @override
  String get meetingViewInChat => 'View in chat';

  @override
  String get meetingSourceUnavailable =>
      'The original meeting message is unavailable.';

  @override
  String get meetingEmailAwaitingSend => 'Waiting for email send confirmation.';

  @override
  String get meetingInvitationsUseEmail => 'Invitations are sent by email.';

  @override
  String get meetingSendInvitationAction => 'Send invitation';

  @override
  String meetingRequestSubject(String title) {
    return 'Invitation: $title';
  }

  @override
  String get meetingRequestComposerSubtitle =>
      'Send a meeting request by email.';

  @override
  String get meetingEmailActionSubtitle =>
      'Cancellation emails will be sent to the selected guests.';

  @override
  String get meetingEmailMessageLabel => 'Email message';

  @override
  String get meetingRemovedRecipientsLabel => 'Removed guests';

  @override
  String get meetingRequestSent => 'Meeting email submitted for sending.';

  @override
  String get meetingDetailsTitle => 'Meeting details';

  @override
  String meetingAttendeesLabel(String addresses) {
    return 'Attendees: $addresses';
  }

  @override
  String get meetingSendUpdateAction => 'Send update';

  @override
  String get meetingCancelAction => 'Cancel meeting';

  @override
  String meetingUpdateSubject(String title) {
    return 'Updated: $title';
  }

  @override
  String meetingUpdateBody(String title) {
    return 'Meeting updated: $title';
  }

  @override
  String get meetingRescheduleTitle => 'Reschedule meeting?';

  @override
  String meetingRescheduleMessage(String title) {
    return 'This will update $title and email every guest shown below.';
  }

  @override
  String get meetingRescheduleCurrentTime => 'Current time';

  @override
  String get meetingRescheduleNewTime => 'New time';

  @override
  String get meetingRescheduleAction => 'Reschedule';

  @override
  String meetingCancelSubject(String title) {
    return 'Cancelled: $title';
  }

  @override
  String meetingCancelBody(String title) {
    return 'Meeting cancelled: $title';
  }

  @override
  String get meetingScheduleRequired =>
      'Schedule the item before sending a meeting invitation.';

  @override
  String get calendarMethodPublish => 'Publish';

  @override
  String get calendarMethodRequest => 'Request';

  @override
  String get calendarMethodReply => 'Reply';

  @override
  String get calendarMethodCancel => 'Cancel';

  @override
  String get calendarMethodAdd => 'Add';

  @override
  String get calendarMethodRefresh => 'Refresh';

  @override
  String get calendarMethodCounter => 'Counter';

  @override
  String get calendarMethodDeclineCounter => 'Decline counter';

  @override
  String get calendarIcsDiagnosticsTitle => 'ICS diagnostics';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => 'Metadata';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle => 'Raw properties';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle => 'Raw components';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => 'Not set';

  @override
  String get calendarIcsDiagnosticsParametersLabel => 'Parameters';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => 'Properties';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => 'Subcomponents';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => 'Property';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => 'Component';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => 'Parameter';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count properties',
      one: '$count property',
    );
    return '$_temp0';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subcomponents',
      one: '$count subcomponent',
    );
    return '$_temp0';
  }

  @override
  String get calendarRecurrenceFrequencyNever => 'Never';

  @override
  String get calendarRecurrenceFrequencyDaily => 'Daily';

  @override
  String get calendarRecurrenceFrequencyWeekdays => 'Weekdays';

  @override
  String get calendarRecurrenceFrequencyWeekly => 'Weekly';

  @override
  String get calendarRecurrenceFrequencyMonthly => 'Monthly';

  @override
  String get calendarRecurrenceFrequencyYearly => 'Yearly';

  @override
  String get calendarRecurrenceIntervalDays => 'day(s)';

  @override
  String get calendarRecurrenceIntervalWeeks => 'week(s)';

  @override
  String get calendarRecurrenceIntervalMonths => 'month(s)';

  @override
  String get calendarRecurrenceIntervalYears => 'year(s)';

  @override
  String get calendarRecurrenceIntervalTimes => 'time(s)';

  @override
  String get calendarRecurrenceRepeatEveryLabel => 'Repeat every';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => 'Advanced rules';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel => 'Advanced rules applied';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => 'Active';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => 'Weekday rules';

  @override
  String get calendarRecurrenceWeekdayRulesHelper =>
      'Add weekday rules like every Monday or 1st Friday.';

  @override
  String get calendarRecurrenceMonthsLabel => 'Months';

  @override
  String get calendarRecurrenceMonthDaysLabel => 'Month days';

  @override
  String get calendarRecurrenceMonthDaysHint => 'e.g. 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => 'Year days';

  @override
  String get calendarRecurrenceYearDaysHint => 'e.g. 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => 'Week numbers';

  @override
  String get calendarRecurrenceWeekNumbersHint => 'e.g. 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => 'Set positions';

  @override
  String get calendarRecurrenceSetPositionsHint => 'e.g. 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => 'Additional dates';

  @override
  String get calendarRecurrenceAdditionalDatesHint => 'Pick a date to add';

  @override
  String get calendarRecurrenceExcludedDatesLabel => 'Excluded dates';

  @override
  String get calendarRecurrenceExcludedDatesHint => 'Pick a date to exclude';

  @override
  String get calendarRecurrenceTimeFiltersLabel => 'Time filters';

  @override
  String get calendarRecurrenceHoursLabel => 'Hours';

  @override
  String get calendarRecurrenceMinutesLabel => 'Minutes';

  @override
  String get calendarRecurrenceSecondsLabel => 'Seconds';

  @override
  String get calendarRecurrenceEndHeaderLabel => 'End';

  @override
  String get calendarRecurrenceEndModeNever => 'Never';

  @override
  String get calendarRecurrenceEndModeUntil => 'On date';

  @override
  String get calendarRecurrenceEndModeCount => 'After N occurrences';

  @override
  String get calendarRecurrenceOccurrences => 'occurrences';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '≈ $count occurrences';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return 'Ends on $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => 'Every';

  @override
  String get calendarRecurrenceOrdinalFirst => '1st';

  @override
  String get calendarRecurrenceOrdinalSecond => '2nd';

  @override
  String get calendarRecurrenceOrdinalThird => '3rd';

  @override
  String get calendarRecurrenceOrdinalFourth => '4th';

  @override
  String get calendarRecurrenceOrdinalFifth => '5th';

  @override
  String get calendarRecurrenceOrdinalLast => 'Last';

  @override
  String get calendarRecurrenceOrdinalSecondLast => '2nd last';

  @override
  String get calendarRecurrenceOrdinalThirdLast => '3rd last';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '4th last';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '5th last';

  @override
  String get serviceAdvisoryIncidentTitle => 'axi.im service incident';

  @override
  String get serviceAdvisoryMaintenanceTitle => 'axi.im scheduled maintenance';

  @override
  String get serviceAdvisoryIncidentLabel => 'Service incident';

  @override
  String get serviceAdvisoryMaintenanceLabel => 'Scheduled maintenance';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return 'Scheduled for $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return 'Active until $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return 'Active since $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return 'Updated $time';
  }

  @override
  String get serviceAdvisoryViewStatus => 'View status';

  @override
  String get serviceAdvisoryDismiss => 'Dismiss status notice';

  @override
  String get linkedXmppAccountsTitle => 'Linked XMPP accounts';

  @override
  String get linkedXmppAccountsDescription =>
      'Send and receive direct messages from your other XMPP accounts.';

  @override
  String get linkedXmppAccountsReplyNotice =>
      'Choosing another account opens its separate chat with this contact. This chat keeps its original account and history.';

  @override
  String get linkedXmppAccountsDeviceNotice =>
      'Connect each account separately on every device you use.';

  @override
  String get linkedXmppLoadOlderConversations => 'Load older conversations';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      'Includes older direct messages you sent and received. Attachment files are not downloaded.';

  @override
  String get linkedXmppOlderConversationsExhausted =>
      'All available linked history is loaded.';

  @override
  String get linkedXmppAccountsEmpty => 'No linked XMPP accounts.';

  @override
  String get linkedXmppAddAccount => 'Link XMPP account';

  @override
  String get linkedXmppEditAccount => 'Linked account settings';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint =>
      'Password (leave blank to keep the current password)';

  @override
  String get linkedXmppRememberPasswordLabel =>
      'Remember this password on this device';

  @override
  String get linkedXmppRememberPasswordDescription =>
      'If this is off, enter the password again after signing out or restarting Axichat.';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      'Your main account is not remembered, so this password is kept only until you sign out or restart Axichat.';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat could not safely access, store, or remove a linked XMPP password. Check this device\'s secure storage before continuing.';

  @override
  String get linkedXmppAdvancedOptions => 'Advanced server options';

  @override
  String get linkedXmppHostPlaceholder => 'XMPP host (optional)';

  @override
  String get linkedXmppEndpointSecurityLabel => 'Connection security';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => 'Direct TLS';

  @override
  String get linkedXmppDiscoveryDescription =>
      'Leave the server fields empty to use the account domain\'s DNS settings.';

  @override
  String get mucRoomBookmarkPending => 'Room bookmark awaiting sync';

  @override
  String get draftSyncProtectedContent =>
      'Kept on this device to protect the conversation';

  @override
  String get contactsSortAlphabetical => 'Alphabetical';

  @override
  String get contactsSortRecentlyAdded => 'Recently added';

  @override
  String get contactsSortRecentlyMessaged => 'Recently messaged';

  @override
  String get contactsSaveDestination => 'Save to';

  @override
  String get rosterRejectionUnconfirmed =>
      'Couldn’t confirm the rejection. Try again.';

  @override
  String get contactsChooseRoster => 'Choose a roster';

  @override
  String get contactsRoomNotAllowed =>
      'Group chats can’t be added as contacts.';

  @override
  String contactsRosterNameMismatch(String name) {
    return 'The server saved “$name”. Continue to keep that name and request online status.';
  }

  @override
  String get contactsRosterNameMissing =>
      'The server saved the contact without a name. Continue to request online status.';

  @override
  String get contactsRosterAddIncomplete =>
      'Contact saved. Try again to request their online status.';

  @override
  String contactsAlreadyInRoster(String account) {
    return 'This contact is already saved to $account.';
  }

  @override
  String get linkedXmppEnableAccount => 'Enable';

  @override
  String get linkedXmppDisableAccount => 'Disable account';

  @override
  String get linkedXmppStatusDisabled => 'Disabled';

  @override
  String get linkedXmppStatusPaused => 'Paused in background';

  @override
  String get linkedXmppStatusNeedsPassword => 'Password needed';

  @override
  String get linkedXmppStatusEncryptionUnavailable =>
      'Connected; OMEMO unavailable';

  @override
  String get linkedAccountCheckInternet =>
      'Check your internet connection and try again.';

  @override
  String get linkedAccountReconnectPassword =>
      'Enter your password to reconnect.';

  @override
  String get linkedXmppStatusConnectionFailed => 'Connection failed';

  @override
  String get linkedXmppMamUnsupportedError =>
      'Archive import is unavailable because this account\'s server does not support XMPP message archives (XEP-0313).';

  @override
  String get linkedXmppRemoveTitle => 'Remove linked account?';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat will stop connecting to $account. Imported messages will stay in your history.';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      'The account was removed from Axichat, but its OMEMO device could not be removed from the external server. Axichat will reuse that device if you link the account again, and will retry removal the next time you remove it.';

  @override
  String get linkedXmppPrincipalAccountError =>
      'Link an account other than your main Axichat account.';

  @override
  String get linkedAxiImAccountError => 'You can’t link an @axi.im account.';

  @override
  String get linkedXmppPortError => 'Enter a port from 1 to 65535.';

  @override
  String get linkedXmppServerFieldsError =>
      'Enter both an XMPP host and port, or leave both blank.';

  @override
  String get chatEncryptionTitle => 'Message encryption';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => 'Plaintext';

  @override
  String get chatPlaintextConfirmation =>
      'New messages in this chat will be sent without end-to-end encryption.';

  @override
  String get chatEncryptionDescription =>
      'OMEMO encrypts message bodies and files, but new devices may not decrypt older archived messages. Reactions and invitations require compatible devices. Servers can still see typing indicators, delivery and read receipts, and routing metadata.';

  @override
  String get chatEncryptionEnableAction => 'Encrypt messages';

  @override
  String get chatEncryptionDisableAction => 'Turn off encryption';

  @override
  String get chatEncryptionLearnMore => 'Learn more';

  @override
  String get chatEncryptionShowLess => 'Show less';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      'This message was encrypted for other devices. This is normal for older messages when you sign in on a new device. A device that received it may still show it. Repairing encryption or turning it off cannot unlock this message.';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      'This device does not have the key needed to read this message. Repair cannot recreate that key. Another device that received it may still have a readable copy.';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      'This device does not have the encryption session needed to read this message. This can happen after reinstalling or resetting encryption. Another device that received it may still have a readable copy.';

  @override
  String get chatEncryptionRepairExplanation =>
      'The encryption session with the sending device could not process this message. Repair sets up a fresh session for future messages; it does not guarantee recovery of this one. The sender may need to send it again.';

  @override
  String get chatEncryptionRecipientExplanation =>
      'No compatible encryption devices are available for this contact. They may need to open a client that supports legacy OMEMO. Retry once their devices are available. Turning off encryption changes future sends; it does not resend this message.';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat could not retrieve usable encryption keys for this contact\'s devices. Their client or server may be temporarily unavailable. Try again after reconnecting or after your contact opens their client.';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat could not publish this device\'s encryption keys to your server. Contacts need them to send you encrypted messages. Reconnect and try again.';

  @override
  String get chatComposerEncryptedMessageHint => 'Send encrypted message';

  @override
  String get chatComposerPlaintextMessageHint => 'Send plaintext message';

  @override
  String chatReceivedThroughLabel(String address) {
    return 'Received through $address';
  }

  @override
  String chatSendingFromLabel(String address) {
    return 'Sending from $address';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => 'Received through';

  @override
  String get chatMessageDetailsSendingFromLabel => 'Sending from';

  @override
  String get chatsAllAccounts => 'All accounts';

  @override
  String get chatsFilterAccounts => 'Filter by account';

  @override
  String chatsAccountLabel(String address) {
    return 'Account: $address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      'Reconnect this mailbox in Settings to send from it, or continue from your main account.';

  @override
  String get chatExternalMailboxUnavailable =>
      'This mailbox is unavailable on this device. You can continue from your main account.';

  @override
  String get chatLinkedContinueFailed =>
      'Could not open the chat for your main account. Your message has been kept here. Try again.';

  @override
  String chatLinkedContinueAs(String address) {
    return 'Continue as $address';
  }

  @override
  String get chatLinkedContinueDescription =>
      'Open a separate chat with this contact using your main account. This chat keeps its original account and history.';

  @override
  String get chatLinkedRelatedHistory => 'Linked account history';

  @override
  String get chatLinkedViewHistory => 'View conversation';

  @override
  String get chatHistoryImage => 'Image';

  @override
  String get chatHistoryVideo => 'Video';

  @override
  String get chatHistoryFile => 'File';

  @override
  String chatLinkedUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread linked messages',
      one: '1 unread linked message',
    );
    return '$_temp0';
  }

  @override
  String get omemoFallbackBody =>
      'I sent you an OMEMO-encrypted message, but your client does not support it.';

  @override
  String get commonWorking => 'Working';

  @override
  String get composerPendingRecipientRequired =>
      'Add or clear the pending recipient before continuing.';

  @override
  String get chatsUnreadOnly => 'Unread only';

  @override
  String get chatsUnreadFilteredEmpty =>
      'No unread conversations match these filters';

  @override
  String get focusRegionNavigation => 'Navigation';

  @override
  String get focusRegionList => 'Active list';

  @override
  String get focusRegionComposer => 'Message composer';

  @override
  String get calendarMonthViewAllEvents => 'View all events';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date: $eventCount events, $meetingCount meetings';
  }

  @override
  String get chatHistoryFirstUnread => 'First unread';

  @override
  String get chatHistoryLatest => 'Latest';

  @override
  String get chatHistoryLoadOlder => 'Load older messages';

  @override
  String get chatHistoryWrite => 'Write a message';

  @override
  String get chatHistoryEnterMessage => 'Read message';

  @override
  String get chatHistoryReturnToMessage => 'Return to message';

  @override
  String get chatHistoryTargetUnavailable =>
      'This message is no longer available.';

  @override
  String contactsRequestsAction(int count) {
    return 'XMPP contact invitations ($count)';
  }

  @override
  String get contactsRequestsTitle => 'XMPP contact invitations';

  @override
  String get rosterAcceptRequest => 'Accept';

  @override
  String get rosterRejectRequest => 'Reject';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return 'Accept contact request from $jid';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return 'Reject contact request from $jid';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return 'Task: $title, $date, $timeRange, $status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return 'Meeting: $title, $date, $timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return 'All-day event: $title, $date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return 'All-day meeting: $title, $date';
  }

  @override
  String get commonPlay => 'Play';

  @override
  String get commonPause => 'Pause';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get debugDeleteStoredCredentials => 'Delete stored credentials';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return 'Remove from $name';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab and Shift+Tab move between controls. F6 and Shift+F6 move between app regions.';

  @override
  String get keyboardHelpCollections =>
      'Use arrow keys and Home/End within lists and menus. Tab leaves the list. Enter or Space activates an action.';

  @override
  String get keyboardHelpReading =>
      'In message history, Enter opens a message’s content. Escape or Return to message returns to its summary. Text fields keep their normal editing keys.';

  @override
  String get keyboardHelpSurfaces =>
      'Escape closes the innermost menu or dialog and returns to its opener. Back and Close controls are also available.';

  @override
  String get keyboardHelpRecipients =>
      'Accept a recipient with Enter, a suggestion, or Add. Tab never adds one. Resolve pending recipient text before sending.';

  @override
  String get emailHtmlPreparing => 'Preparing message…';

  @override
  String get emailHtmlPreparationFailed =>
      'The message could not be prepared. Try again.';

  @override
  String get emailHtmlBudgetExceeded =>
      'This message is too large or complex to display completely.';

  @override
  String get emailHtmlRowHeader => 'Row header';

  @override
  String get recoveryCopySecret => 'Copy authenticator secret';

  @override
  String get recoveryCopySetupUri => 'Copy authenticator setup link';

  @override
  String get avatarCropLeftLabel => 'Left position (pixels)';

  @override
  String get avatarCropTopLabel => 'Top position (pixels)';

  @override
  String get avatarCropSideLabel => 'Square size (pixels)';

  @override
  String get avatarCropApply => 'Apply crop';

  @override
  String get avatarCropReset => 'Center crop';

  @override
  String get avatarCropInvalid =>
      'Enter a square crop within the image bounds.';

  @override
  String get attachmentPdfLoading => 'Loading document…';

  @override
  String get attachmentPdfOpenFailed => 'This document could not be opened.';

  @override
  String get attachmentPdfPasswordRequired => 'Enter the document password.';

  @override
  String get attachmentPdfPasswordIncorrect =>
      'The password was not accepted. Try again.';

  @override
  String get attachmentPdfPasswordLabel => 'Document password';

  @override
  String get attachmentPdfUnlock => 'Unlock document';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return 'Page $page of $pageCount';
  }

  @override
  String get attachmentPdfPreviousPage => 'Previous page';

  @override
  String get attachmentPdfNextPage => 'Next page';

  @override
  String get attachmentPdfShowText => 'Read page text';

  @override
  String get attachmentPdfShowDocument => 'Show document';

  @override
  String get attachmentPdfPageLoading => 'Loading page text…';

  @override
  String get attachmentPdfPageFailed =>
      'Text could not be read from this page.';

  @override
  String get attachmentPdfImageOnly =>
      'This page has no extractable text. It may contain an image or scanned text.';

  @override
  String get attachmentPdfEmpty => 'This document has no pages.';

  @override
  String get attachmentPdfPageLinks => 'Page links';

  @override
  String attachmentPdfGoToPage(int page) {
    return 'Go to page $page';
  }

  @override
  String get attachmentPdfTextTruncated =>
      'Only the beginning of this page is shown.';

  @override
  String get attachmentDownloadVideo => 'Download video';

  @override
  String get attachmentPlayVideo => 'Play video';

  @override
  String get attachmentPauseVideo => 'Pause video';

  @override
  String get avatarApplyColor => 'Apply color';

  @override
  String get avatarColorCodeLabel => 'Color code (AARRGGBB)';

  @override
  String get avatarColorCodeInvalid =>
      'Enter 8 hexadecimal digits: alpha, red, green, blue.';

  @override
  String get avatarColorPresetAccent => 'Accent';

  @override
  String get avatarColorPresetPrimary => 'Primary';

  @override
  String get avatarColorPresetSecondary => 'Secondary';

  @override
  String get avatarColorPresetCard => 'Card';

  @override
  String get avatarColorPresetBackground => 'Background';

  @override
  String get avatarColorPresetForeground => 'Muted foreground';

  @override
  String get accessibilityMoveUp => 'Move up';

  @override
  String get accessibilityMoveDown => 'Move down';

  @override
  String get accessibilityMoveFirst => 'Move to first';

  @override
  String get accessibilityMoveLast => 'Move to last';

  @override
  String get calendarSidebarWidth => 'Sidebar width';

  @override
  String get calendarSidebarWidthNarrow => 'Narrow';

  @override
  String get calendarSidebarWidthDefault => 'Default';

  @override
  String get calendarSidebarWidthWide => 'Wide';

  @override
  String get calendarDayEventEditSeries => 'Edit series';

  @override
  String get calendarDayEventSeriesScope =>
      'Changes apply to every occurrence in this series.';

  @override
  String get calendarDayEventSaveSeries => 'Save series';

  @override
  String get calendarDayEventDeleteSeries => 'Delete series';

  @override
  String get calendarOccurrenceScopeTitle => 'Apply schedule changes to';

  @override
  String get calendarOccurrenceScopeInstance => 'This instance';

  @override
  String get calendarOccurrenceScopeFuture => 'This and future instances';

  @override
  String get calendarOccurrenceSeriesScope =>
      'Completion applies to this instance. Title, description, location, priority, checklist, deadline, reminders, recurrence, and other details apply to the entire series.';

  @override
  String get calendarTaskUnavailable =>
      'This task is no longer available. Close the editor and select it again.';

  @override
  String get calendarPasteTask => 'Paste task…';

  @override
  String get attachmentZoomIn => 'Zoom in';

  @override
  String get attachmentZoomOut => 'Zoom out';

  @override
  String get attachmentFitImage => 'Fit image';

  @override
  String get attachmentEnterFullscreen => 'Enter fullscreen';

  @override
  String get attachmentExitFullscreen => 'Exit fullscreen';

  @override
  String get attachmentAlreadyZoomedIn => 'Already zoomed in';

  @override
  String get attachmentAlreadyZoomedOut => 'Already zoomed out';

  @override
  String get attachmentImageNavigationHint => 'Use arrow keys to pan.';

  @override
  String get backgroundMessagingWaitingForNetwork => 'Waiting for network';

  @override
  String get backgroundMessagingPartiallyConnected =>
      'Some messaging accounts are disconnected';

  @override
  String get backgroundMessagingActionRequired =>
      'Open Axichat to restore messaging';

  @override
  String get backgroundMessagingReconnecting => 'Reconnecting…';

  @override
  String chatsThruAccount(String address) {
    return 'Thru: $address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return 'Linked through: $address';
  }

  @override
  String get calendarQuickAddTitle => 'Quick add';

  @override
  String get calendarQuickAddMeeting => 'Quick add meeting';

  @override
  String get profileConnectChatAccounts => 'Connect existing chat accounts';

  @override
  String get profileConnectEmailAccounts => 'Connect existing email accounts';

  @override
  String get calendarLinkFormatHint =>
      'Include the link scheme, for example https://example.com.';

  @override
  String get calendarLatitudeFormatHint => 'Decimal degrees, −90 to 90.';

  @override
  String get calendarLongitudeFormatHint => 'Decimal degrees, −180 to 180.';

  @override
  String get calendarCoordinatesInvalid =>
      'Enter both coordinates within the indicated ranges.';

  @override
  String get meetingTimedLabel => 'Timed';

  @override
  String get meetingWhenLabel => 'When';

  @override
  String get meetingWhereLabel => 'Location and joining';

  @override
  String get meetingLocalAccountLabel => 'Your account';

  @override
  String get meetingAttendeesTitle => 'Attendees';

  @override
  String get meetingYourResponseTitle => 'Respond to invitation';

  @override
  String get meetingManageTitle => 'Manage meeting';

  @override
  String get meetingInvitationStatusLabel => 'Invitation status';

  @override
  String get meetingDisplayedTimeZoneLabel => 'Displayed time zone';

  @override
  String get meetingInvitationTimeZoneLabel => 'Invitation time zone';

  @override
  String get meetingFloatingTimeLabel => 'Floating time (no time zone)';

  @override
  String get meetingPrivateAttendanceHint =>
      'Your attendance is private. No email will be sent.';

  @override
  String get meetingOrganizerNotNotified =>
      'Attendance saved. Organizer not notified.';

  @override
  String get meetingAttendanceSaveFailed =>
      'Could not save your attendance. Try again.';

  @override
  String get meetingAttendanceTitle => 'Your attendance';

  @override
  String get meetingOrganizerTitle => 'Organizer';

  @override
  String get verificationAdvancedTitle => 'Advanced encryption';

  @override
  String get verificationCompareDescription =>
      'Only mark a device verified after its fingerprint matches one you checked in person or through a trusted channel. If you verify a device here, new fingerprints for that address will need your approval on this installation.';

  @override
  String get verificationRefresh => 'Refresh devices';

  @override
  String get verificationOwnDevices => 'Your devices';

  @override
  String get verificationContactDevices => 'Contact’s devices';

  @override
  String get verificationInactiveDevices => 'Inactive devices';

  @override
  String get verificationInactive => 'Inactive';

  @override
  String get verificationNeedsReview => 'Needs review';

  @override
  String get verificationAllowed => 'Allowed, not verified';

  @override
  String get verificationBlocked => 'Blocked';

  @override
  String get verificationCompromised => 'Compromised';

  @override
  String get verificationMarkVerified => 'Mark verified';

  @override
  String get verificationAllowUnverified => 'Allow without verification';

  @override
  String get verificationBlock => 'Block device';

  @override
  String get verificationRepair => 'Repair encryption';

  @override
  String get verificationKeyUnavailable =>
      'Encryption key unavailable. Refresh devices to try again.';

  @override
  String get verificationReviewNotice => 'New encryption device needs review';

  @override
  String get messageErrorOmemoSessionRepairRequired =>
      'Could not decrypt this message.';

  @override
  String get verificationRepairDescription =>
      'Repair reconnects this device’s encryption session. It cannot recover messages that were never encrypted for this device.';

  @override
  String get verificationRepairRequested => 'Repair requested';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider (unavailable)';
  }

  @override
  String get emailProviderOther => 'Other / custom domain';

  @override
  String get linkedXmppCredentialsRejected =>
      'The server rejected sign-in. Check the account address and password.';

  @override
  String get emailPresetMismatch =>
      'Choose the provider for this email domain or select Other / custom domain.';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain doesn’t match the $provider preset. Change the address or choose another provider.';
  }

  @override
  String get emailChooseProvider => 'Choose your email provider';

  @override
  String get emailProviderHelpLink => 'Provider setup and troubleshooting';

  @override
  String get emailProviderGmailHelp =>
      'Use an app password with 2-Step Verification. Some managed accounts and Advanced Protection accounts cannot create app passwords.';

  @override
  String get emailProviderFastmailHelp =>
      'Create an app password with mail access. The Basic plan does not include IMAP/SMTP access.';

  @override
  String get emailProviderAppPasswordHelp =>
      'Create a password for this email app in your provider’s security settings. Enable IMAP access if required. See the provider’s instructions for account restrictions.';

  @override
  String get emailProviderEnableImapHelp =>
      'Enable IMAP in your provider’s settings. Use an app password where required. Check regional server settings in the provider’s guide.';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP requires mail.com Premium and must be enabled in mailbox settings. Use an app password if your account requires one.';

  @override
  String get emailProviderZohoHelp =>
      'This preset uses Zoho’s US personal-account servers. For organization accounts or another region, use manual settings with the server names shown in Zoho Mail. Enable IMAP and check your plan’s eligibility.';

  @override
  String get emailProviderTelekomHelp =>
      'Use Telekom’s separate password for email programs, not your web login password.';

  @override
  String get emailProviderPasswordHelp =>
      'Use the credentials specified by your provider. With two-factor authentication, a separate app password may be required. For aliases or custom domains, check the required login name.';

  @override
  String get emailProviderMicrosoftUnsupported =>
      'Direct Outlook and Microsoft 365 connections are not supported yet. You can forward incoming mail to your axi.im address instead. Forwarding does not synchronize the original mailbox.';

  @override
  String get emailProviderOtherHelp =>
      'Use a provider that allows password-based IMAP and SMTP with TLS or STARTTLS. Open Advanced settings and enter the server details supplied by your provider. Automatic discovery is not available.';

  @override
  String get emailSetupPreset => 'Provider preset';

  @override
  String get emailSetupManual => 'Manual settings';

  @override
  String get emailServerSettings => 'Server settings';

  @override
  String get emailIncomingServer => 'Incoming mail (IMAP)';

  @override
  String get emailOutgoingServer => 'Outgoing mail (SMTP)';

  @override
  String get emailServerHost => 'Server hostname';

  @override
  String get emailServerPort => 'Port';

  @override
  String get emailServerUsername => 'Login name';

  @override
  String get emailSameCredentials =>
      'Use the incoming password for outgoing mail';

  @override
  String get emailOutgoingPassword => 'Outgoing mail password';

  @override
  String get emailAccountConfigured => 'Configured';

  @override
  String get emailAccountConnecting => 'Connecting';

  @override
  String get emailAccountOffline => 'Not connected';

  @override
  String get emailAccountError => 'Connection error';

  @override
  String get emailSetupMissingOutgoingPassword =>
      'Enter the outgoing mail password in Advanced settings.';

  @override
  String get emailSetupInvalidSettings =>
      'Open Advanced settings and check both server names, ports, security modes, and login names.';

  @override
  String get emailSetupNetworkError =>
      'Could not reach the mail server. Check your connection and server settings, then try again.';

  @override
  String get emailSetupTimeout =>
      'The connection timed out. Check your internet connection and server settings, then try again.';

  @override
  String get emailSetupCertificateError =>
      'The server’s secure connection could not be verified. Check the server name and certificate with your provider.';

  @override
  String get emailSetupStorageError =>
      'Account settings could not be saved. Check available storage and try again.';

  @override
  String get emailInitializationError =>
      'Email storage could not be opened on this device. Restart Axichat and try again.';

  @override
  String get emailSetupBusy =>
      'Another account operation is still running. Please wait for it to finish.';

  @override
  String get emailSetupRecoveryRequired =>
      'The account operation is still finishing. Its result is not yet known. Wait before making another change. If this persists, restart Axichat and check the account settings.';

  @override
  String get emailAdvancedSettings => 'Advanced settings';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return 'Cannot connect to $provider for $address.';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return 'There is a connection problem with $provider for $address.';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return 'Sign in again to $provider for $address in email account settings.';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider ($address): $message';
  }

  @override
  String get shareIntentTextTooLong =>
      'The shared text is too long. Select less text and share it again.';

  @override
  String get shareIntentInvalidText =>
      'The shared text contains unsupported characters. Share it again from the original app.';

  @override
  String shareIntentTooManyAttachments(int count) {
    return 'You can share up to $count attachments at once. Select fewer files and try again.';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      'One or more shared attachments could not be read. Share the files again from the original app.';

  @override
  String get shareIntentPreparationFailed =>
      'This share could not be opened. Try sharing it again from the original app.';

  @override
  String get designPreviewTitle => 'Design preview';

  @override
  String get designPreviewDescription =>
      'Compare the refined interface with the current design on this device.';

  @override
  String get designPreviewRefined => 'Refined UI';

  @override
  String get chatAddSubject => 'Add subject';

  @override
  String get chatHideSubject => 'Hide subject';

  @override
  String get recoverySendCodeAction => 'Send recovery code';

  @override
  String get recoveryVerifyCodeAction => 'Verify code';

  @override
  String get recoveryResetPasswordAction => 'Reset password';

  @override
  String get attachmentVideoBack => 'Back 10 seconds';

  @override
  String get attachmentVideoForward => 'Forward 10 seconds';

  @override
  String draftAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attachments',
      one: '1 attachment',
    );
    return '$_temp0';
  }

  @override
  String get toastExpand => 'Expand notification';

  @override
  String get toastCollapse => 'Collapse notification';

  @override
  String toastStackPosition(int position, int count) {
    return '$position of $count';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return 'Encryption stopped because an account lists more than $limit devices. The account owner needs to remove unused devices before you retry.';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut =>
      'Encryption setup timed out. Try again.';

  @override
  String get notificationsPermissionDescription =>
      'Allow message notifications on this device.';

  @override
  String get notificationsRestartAcknowledgement => 'Got it';

  @override
  String get meetingRequestResponsesDescription =>
      'Invitations are sent either way.';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      'These are the default attachment-download preferences. Individual chats can override them.';

  @override
  String get attachmentCalendarShowSource => 'Show calendar source (.ics)';

  @override
  String get attachmentCalendarHideSource => 'Hide calendar source';

  @override
  String get accountWebsitePlansAction => 'View plans';

  @override
  String get accountWebsiteBillingAction => 'Manage subscription on website';

  @override
  String get settingsAllowOfflineAccess => 'Allow offline login';

  @override
  String get settingsAllowOfflineAccessDescription =>
      'Only allow offline login on devices you trust.';

  @override
  String get settingsOfflineAccessRequiresRememberMe => 'Requires Remember me.';

  @override
  String get settingsOfflineAccessUnavailable =>
      'Saved login is unavailable on this device.';

  @override
  String get chatsFavoriteAdded => 'Added to favorites';

  @override
  String get chatsFavoriteRemoved => 'Removed from favorites';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return 'Invitation time: $time ($zone)';
  }

  @override
  String get unknownSenderTitle => 'Unknown sender';

  @override
  String get messageRequestsTitle => 'Unknown senders';

  @override
  String get messageRequestsEmpty => 'No unknown senders';

  @override
  String get messageRequestMoveToRequests => 'Move to Unknown senders';

  @override
  String get messageRequestUpdateFailed =>
      'Failed to update this message request.';

  @override
  String get settingsUnknownSendersChats => 'Show unknown senders in the inbox';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return 'When off, messages go to $destination.';
  }

  @override
  String messageRequestsWithCount(int count) {
    return 'Unknown senders ($count)';
  }

  @override
  String get providerSpamNotSpam => 'Not spam';

  @override
  String get providerSpamPreview => 'Read message';

  @override
  String get providerSpamHide => 'Hide message';

  @override
  String get providerSpamMoveQueued => 'Move queued. Waiting for mailbox sync.';

  @override
  String get providerSpamMoveFailed =>
      'The move could not finish during mailbox sync. It is still queued.';

  @override
  String get providerSpamMoveUnavailable =>
      'This email or its Spam folder is unavailable. Reconnect the mailbox in Settings, then try again.';

  @override
  String get providerSpamMoveToSpam => 'Spam';

  @override
  String get spamSourceAxichat => 'Axichat sender filter';

  @override
  String get spamSourceProvider => 'In your provider’s Spam/Junk folder';

  @override
  String get hostedAccessAllowed => 'External email sending enabled';

  @override
  String get hostedAccessIncluded =>
      'External sending is included at no charge';

  @override
  String get hostedAccessRestricted =>
      'External email sending unavailable on this account';

  @override
  String get hostedAccessUnknown => 'Sending access has not been confirmed';

  @override
  String get hostedAccessSelfHosted => 'All client features enabled';

  @override
  String get hostedAccessRefresh => 'Refresh access';

  @override
  String get hostedAccessCredentialsRequired =>
      'Enter your axi.im account password to check sending access. External email provider passwords are not needed.';

  @override
  String get hostedAccessAuthenticationFailed =>
      'The account password was not accepted. Your chat session remains signed in.';

  @override
  String get hostedAccessInvalidResponse =>
      'Sending access could not be checked because the billing response was invalid. Try refreshing again.';

  @override
  String get hostedAccessBillingUnavailable =>
      'The Axichat server can’t check sending access right now.';

  @override
  String get hostedAccessRateLimited =>
      'Too many access checks. Wait before refreshing again.';

  @override
  String get hostedAccessTemporaryFailure =>
      'Sending access could not be checked. Try again when connected to Axichat.';

  @override
  String get hostedAccessSyncPending =>
      'The billing provider has not finished updating this account. We will check again shortly.';

  @override
  String get hostedAccessMailPassword => 'axi.im mail password';

  @override
  String get hostedAccessXmppPassword =>
      'axi.im chat password (only if different)';

  @override
  String get chatActionReplyAll => 'Reply all';

  @override
  String get chatReplyAllUnavailable =>
      'Reply recipients could not be read. Try again when the original email is available.';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      'Deleting your Axichat account does not cancel a separate Stripe subscription. Manage that subscription separately on the website. Account deletion does not require billing to be available.';

  @override
  String get unknownSendersViewAll => 'View all';

  @override
  String get unknownSendersDescription =>
      'Review conversations before adding them to your inbox.';

  @override
  String get searchNoMatches => 'No results found.';

  @override
  String get chatMarkSenderSpam => 'Mark sender as spam';

  @override
  String get unknownSenderPrivacy =>
      'Move to inbox or reply to accept. Your privacy settings apply.';

  @override
  String get emailReaderContentUnavailable =>
      'The original email is unavailable on this device. Reconnect this mailbox or open the email in your mail provider.';

  @override
  String get emailReaderDownloadRequired =>
      'Download the email to read its contents.';

  @override
  String get searchClear => 'Clear search';

  @override
  String get checkSendingAccess => 'Check email sending';

  @override
  String get manageSendingAccess => 'Email sending';

  @override
  String get unknownSenderReplyNotice =>
      'Replying also moves this conversation to your inbox.';

  @override
  String get spamNotSpamAxichat => 'Not spam in Axichat';

  @override
  String get spamRestoreAxichatDescription =>
      'Stops filtering this sender for your main account. Provider Spam/Junk is unchanged.';

  @override
  String get spamFilterSenderDescription =>
      'Filters this sender for your main account in Axichat. Provider folders are unchanged.';

  @override
  String get commonActionInProgress =>
      'Please wait for the current action to finish.';

  @override
  String get commonActionUnavailable => 'This action is unavailable right now.';

  @override
  String get chatNavigationFailed => 'Couldn’t change chats. Try again.';

  @override
  String get emailAddressedTo => 'Addressed to';

  @override
  String emailAddressedToValue(String address) {
    return 'Addressed to: $address';
  }

  @override
  String get emailRecipientSearchPlaceholder => 'Email address or +tag';

  @override
  String emailRecipientFindExact(String address) {
    return 'Find messages addressed to $address';
  }

  @override
  String get emailRecipientNoSuggestions =>
      'No matching addresses in downloaded mail. Enter a full email address to search.';

  @override
  String get emailRecipientRules => 'Rules';

  @override
  String get emailRecipientRuleCreate => 'Create folder rule…';

  @override
  String get emailRecipientRuleEdit => 'Edit folder rule';

  @override
  String get emailRecipientRuleScope =>
      'Matching incoming emails appear in this folder and stay in their conversations.';

  @override
  String get emailRecipientRulesEmpty => 'No folder rules yet.';

  @override
  String emailRecipientRuleDestination(String folder) {
    return 'Folder: $folder';
  }

  @override
  String get emailRecipientRuleDisabled => 'Disabled';

  @override
  String get emailRecipientMailboxUnavailable =>
      'Receiving mailbox is no longer configured.';

  @override
  String get emailRecipientMailbox => 'Receiving mailbox';

  @override
  String get emailRecipientMailboxChoose => 'Choose a mailbox';

  @override
  String get emailRecipientExactAddress => 'Full recipient email address';

  @override
  String get emailRecipientFolderChoose => 'Choose a folder';

  @override
  String get emailRecipientRuleEnabled => 'Enabled';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return 'Show mail matching $address in $folder.';
  }

  @override
  String get emailRecipientRuleSaveFailed =>
      'Could not save this rule. Check the address, receiving mailbox, and folder, then try again.';

  @override
  String get emailRecipientFolderUnavailable => 'Folder is unavailable';

  @override
  String get emailRecipientFindMessages => 'Find messages';

  @override
  String get emailRecipientTo => 'To';

  @override
  String get emailFolderRuleHeader => 'Match address in';

  @override
  String get emailRecipientRuleAddress => 'To or Cc';

  @override
  String get emailRecipientCc => 'Cc';

  @override
  String get folderLoadMore => 'Load more';

  @override
  String get folderLoadMessagesFailed =>
      'Messages could not be loaded. Try again.';

  @override
  String get chatPinRetention => 'Pins last 31 days';

  @override
  String get draftHistoryLoading => 'Loading older drafts…';

  @override
  String get draftHistoryLoadMore => 'Load more drafts';

  @override
  String get draftHistoryRetry => 'Retry loading older drafts';

  @override
  String get draftSentStatusNotSynced => 'Sent status couldn’t sync';

  @override
  String get folderLoadingMore => 'Loading more messages…';

  @override
  String get folderSearchOlder => 'Search older';

  @override
  String get chatMessageNoTextPreview => 'No text preview';

  @override
  String get historyEmailTitle => 'Email history';

  @override
  String get historyOlderAvailable => 'More history available';

  @override
  String get historyOlderExhausted => 'No older messages remain';

  @override
  String get historyOlderUnknown => 'Remaining history unknown';

  @override
  String get historyCheckingEmail => 'Checking email history';

  @override
  String get historyImportingEmail => 'Importing email';

  @override
  String get emailSentAs => 'Sent as';

  @override
  String get emailRecipientRuleNoMailbox =>
      'Connect an email account to create a rule.';

  @override
  String get emailRecipientRuleConditions =>
      'Fill in one or both fields. Each filled field must match at least one address.';

  @override
  String get emailRecipientRuleRequired => 'Required';

  @override
  String get emailRecipientRuleAddressHint => 'Email address or tag';

  @override
  String get emailRecipientRuleExampleTag => 'shopping';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+shopping@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return 'Type $tag or +$tag to match $example.';
  }
}
